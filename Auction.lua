-- SlimFrames: Auktionshaus - was habe ich fuer wie viel verkauft, was ging zurueck (/slim verkauft)
--   Verkauft: beim Oeffnen des Briefkastens (MAIL_SHOW, MAIL_INBOX_UPDATE) liest ScanInbox jede
--   Rechnung vom Typ "seller" (GetInboxInvoiceInfo: Gegenstand, Verkaufspreis, Anzahlung,
--   Anteil des Auktionshauses, Anzahl) und den ausgezahlten Betrag (GetInboxHeaderInfo).
--   Gebuehr = Anteil des Auktionshauses (consignment); die Anzahlung kommt beim Verkauf zurueck:
--   ausgezahlt = Preis + Anzahlung - Gebuehr. Die Ankuendigung vor der Auszahlung
--   ("seller_temp_invoice") zaehlt noch nicht; der Verkauf erscheint mit dem Brief mit dem Geld.
--   Nicht verkauft: Briefe mit dem Betreff "Auktion abgelaufen: X" bzw. "Auktion abgebrochen: X"
--   (AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_REMOVED_MAIL_SUBJECT); Anzahl aus dem Anhang. Die Anzahlung
--   ist dann verloren, steht aber nicht im Brief: darum merkt sich OnPost beim Einstellen Gegenstand,
--   Anzahl, Anzahlung und Sofortkauf (posted). Ein Ruecklaeufer bekommt die aelteste passende
--   Einstellung (gleicher Gegenstand und Anzahl, vor dem Brief eingestellt), ein Verkauf verbraucht
--   sie ebenso. Ohne passende Einstellung (vor diesem Modul eingestellt) bleibt die Anzahlung "-".
--   Einstellen: alte API PostAuction/StartAuction (Gegenstand aus GetAuctionSellItemInfo, bei
--   NEW_AUCTION_UPDATE vorgemerkt; Anzahlung CalculateAuctionDeposit, angenommen als Summe aller
--   Stapel) und neue API C_AuctionHouse.PostItem/PostCommodity - was das Spiel hat, wird eingehakt.
--   Zeit eines Briefs = jetzt - (30 Tage - Resttage); derselbe Brief wird beim naechsten Lesen
--   wiedererkannt (Match: Zeit +-5 min, Verkauf: Gegenstand/Preis/Anzahl, Ruecklaeufer: Gegenstand/Art;
--   je Lesen ordnet sich jeder Eintrag hoechstens einem Brief zu, gleiche Stapel bleiben getrennt).
--   Den Kaeufer liest das Modul nicht (unwichtig; kam beim ersten Lesen auch oft leer an).
--   Neue Eintraege meldet eine Chatzeile.
--   Gespeichert je Charakter (SlimFramesCharDB): sales = { {t, item, n, price, fee, deposit, net} },
--   failed = { {t, item, n, kind ("expired"/"cancelled"), deposit, buyout} }, je neueste zuerst;
--   posted = { {t, item, n, deposit, buyout} } (nach 35 Tagen verworfen); salesPos = Fensterlage.
--   Fenster: Reiter "Verkauft" und "Nicht verkauft" (beide immer da, der aktive leuchtet).
--   Oben Summen (heute, 7 Tage, gesamt) in den Spalten der Liste, darunter je Eintrag eine Zeile.
--   Verkauft: Datum, Gegenstand, Preis, Stueckpreis, Gebuehr, ausgezahlt. Nicht verkauft: Datum,
--   Gegenstand, Art, angeboten (Sofortkauf), Stueckpreis davon, Anzahlung verloren. Stueckpreis =
--   Betrag / Anzahl, auf Kupfer gerundet; in den Summen leer. Gegenstand ueberfahren zeigt den
--   Tooltip, wenn das Spiel ihn kennt. Rechtsklick auf eine Zeile entfernt sie, "Leeren" leert den
--   aktiven Reiter, beides mit Rueckfrage. Betraege als Text (Money aus AuctionScan.lua).
--   Unten links Knopf "Preise scannen" mit Stand (StartScan/ScanStatus aus AuctionScan.lua; immer da,
--   ausgegraut ohne offenes Auktionshaus oder in der Wartezeit).
--   ToggleSales() (/slim verkauft)
--
-- Inhalt: Speicher (List, Money, Insert, Match) - Einstellen (TakePosting, OnPost, HookPosting) - Briefe lesen
--   (SubjectPattern, ScanInbox) - Fenster (TABS, Place, Row, Refresh, Build) - Toggle, Ereignisse

local ADDON, ns = ...
local FLAT = ns.FLAT -- Core.lua
local Money, StartScan, ScanStatus = ns.Money, ns.StartScan, ns.ScanStatus -- AuctionScan.lua
local OnScanChange, ScanTooltip = ns.OnScanChange, ns.ScanTooltip -- AuctionScan.lua

local MAIL_DAYS = 30           -- so lange liegt ein Brief des Auktionshauses im Briefkasten
local SAME_WINDOW = 300        -- Sekunden: Brief mit so naher Zeit = derselbe
local POSTED_KEEP = 35 * 86400 -- Einstellungen ohne Brief so lange merken
local ROW_H, WIDTH, HEIGHT = 16, 680, 400

-- ---------------------------------------------------------------------------
-- Speicher je Charakter; SlimFramesCharDB gibt es erst nach ADDON_LOADED
-- ---------------------------------------------------------------------------

local function List(key)
    SlimFramesCharDB = SlimFramesCharDB or {}
    SlimFramesCharDB[key] = SlimFramesCharDB[key] or {}
    return SlimFramesCharDB[key]
end

-- nach Zeit einsortieren (neueste zuerst)
local function Insert(list, e)
    local pos = #list + 1
    for j, o in ipairs(list) do
        if e.t > o.t then pos = j break end
    end
    table.insert(list, pos, e)
end

-- schon gespeichert? same(o) prueft die Felder, die Zeit wird hier verglichen; naechster
-- passender Eintrag, der in diesem Lesen noch keinem Brief zugeordnet ist (used)
local function Match(list, t, used, same)
    local best, bestDt
    for _, o in ipairs(list) do
        local dt = math.abs(o.t - t)
        if dt <= SAME_WINDOW and not used[o] and same(o) and (not bestDt or dt < bestDt) then
            best, bestDt = o, dt
        end
    end
    if best then used[best] = true end
    return best
end

-- ---------------------------------------------------------------------------
-- Einstellen: Anzahlung merken
-- ---------------------------------------------------------------------------

-- aelteste Einstellung zu diesem Gegenstand (und dieser Anzahl), vor t; wird entfernt
local function TakePosting(item, n, t)
    local posted, best = List("posted"), nil
    for j, p in ipairs(posted) do
        if p.item == item and (not n or p.n == n) and p.t <= t and (not best or p.t < posted[best].t) then
            best = j
        end
    end
    if best then return table.remove(posted, best) end
end

local function OnPost(item, n, stacks, deposit, buyout)
    if not item then return end
    stacks = math.max(1, stacks or 1)
    local posted, now = List("posted"), time()
    for _ = 1, stacks do
        posted[#posted + 1] = { t = now, item = item, n = n or 1,
                                deposit = deposit and math.floor(deposit / stacks) or nil, buyout = buyout }
    end
end

local sellCache -- alte API: Gegenstand im Verkaufsfeld (NEW_AUCTION_UPDATE)

local function SellItem()
    if not GetAuctionSellItemInfo then return end
    local ok, name, _, count = pcall(GetAuctionSellItemInfo)
    if ok and name then return name, count end
end

local function HookPosting()
    -- alte API (Verkaufsfeld)
    local function Old(minBid, buyout, runTime, stackSize, numStacks)
        local name, count = SellItem()
        if not name and sellCache then name, count = sellCache[1], sellCache[2] end
        local deposit
        if CalculateAuctionDeposit then
            local ok, d = pcall(CalculateAuctionDeposit, runTime, stackSize, numStacks)
            if ok and type(d) == "number" then deposit = d end
        end
        OnPost(name, stackSize or count, numStacks, deposit, buyout)
    end
    if PostAuction then hooksecurefunc("PostAuction", Old)
    elseif StartAuction then hooksecurefunc("StartAuction", Old) end
    -- neue API (ItemLocation)
    local AH = C_AuctionHouse
    if AH and AH.PostItem and C_Item and C_Item.GetItemName then
        hooksecurefunc(AH, "PostItem", function(loc, duration, quantity, bid, buyout)
            local ok, name = pcall(C_Item.GetItemName, loc)
            local okD, d = pcall(AH.CalculateItemDeposit, loc, duration, quantity)
            OnPost(ok and name or nil, quantity, 1, okD and d or nil, buyout)
        end)
    end
    if AH and AH.PostCommodity and C_Item and C_Item.GetItemName then
        hooksecurefunc(AH, "PostCommodity", function(loc, duration, quantity, unitPrice)
            local ok, name = pcall(C_Item.GetItemName, loc)
            local okI, id = pcall(C_Item.GetItemID, loc)
            local okD, d = pcall(AH.CalculateCommodityDeposit, okI and id or nil, duration, quantity)
            OnPost(ok and name or nil, quantity, 1, okD and d or nil, unitPrice and quantity and unitPrice * quantity)
        end)
    end
end

-- ---------------------------------------------------------------------------
-- Briefe lesen
-- ---------------------------------------------------------------------------

-- "Auktion abgelaufen: %s" -> Lua-Muster mit Fang fuer den Gegenstand
local function SubjectPattern(fmt)
    if type(fmt) ~= "string" then return end
    local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)")
    return "^" .. p .. "$"
end
local EXPIRED = SubjectPattern(AUCTION_EXPIRED_MAIL_SUBJECT)
local REMOVED = SubjectPattern(AUCTION_REMOVED_MAIL_SUBJECT)

local Refresh -- Fenster neu fuellen (unten)

local function ScanInbox()
    if not GetInboxNumItems or not GetInboxHeaderInfo then return end
    local sales, failed, now, added, used = List("sales"), List("failed"), time(), 0, {}
    local okN, num = pcall(GetInboxNumItems)
    if not okN or not num then return end
    -- alte Einstellungen verwerfen
    local posted = List("posted")
    for j = #posted, 1, -1 do
        if posted[j].t < now - POSTED_KEEP then table.remove(posted, j) end
    end
    for i = 1, num do
        local okH, _, _, _, subject, money, _, daysLeft = pcall(GetInboxHeaderInfo, i)
        local t = now
        if okH and daysLeft then t = math.floor(now - (MAIL_DAYS - daysLeft) * 86400) end
        local ok, kind, item, bid, deposit, consignment, count, _
        if GetInboxInvoiceInfo then ok, kind, item, _, bid, _, deposit, consignment, _, _, _, count = pcall(GetInboxInvoiceInfo, i) end
        if ok and kind == "seller" and item then
            local s = { t = t, item = item, n = count or 1, price = bid or 0, fee = consignment,
                        deposit = deposit, net = (okH and money) or 0 }
            local old = Match(sales, t, used, function(o)
                return o.item == s.item and o.price == s.price and o.n == s.n
            end)
            if old then
                -- aeltere Eintraege ergaenzen (vor der Gebuehren-Spalte gespeichert)
                if (old.net or 0) == 0 and s.net > 0 then old.net = s.net end
                if old.fee == nil and s.fee then old.fee, old.deposit = s.fee, s.deposit end
            else
                TakePosting(s.item, s.n, t)
                Insert(sales, s)
                added = added + 1
                print(("|cff66ccffSlimFrames|r verkauft: %s%s fuer %s (Gebuehr %s)"):format(
                    s.n > 1 and (s.n .. "x ") or "", s.item, Money(s.price), Money(s.fee)))
            end
        elseif okH and type(subject) == "string" then
            local name, what = EXPIRED and subject:match(EXPIRED), "expired"
            if not name and REMOVED then name, what = subject:match(REMOVED), "cancelled" end
            if name then
                local old = Match(failed, t, used, function(o) return o.item == name and o.kind == what end)
                if not old then
                    local n
                    if GetInboxItem then
                        local okI, _, _, _, c = pcall(GetInboxItem, i, 1)
                        if okI then n = c end
                    end
                    local p = TakePosting(name, n, t) or TakePosting(name, nil, t)
                    local f = { t = t, item = name, n = n or (p and p.n) or 1, kind = what,
                                deposit = p and p.deposit, buyout = p and p.buyout }
                    Insert(failed, f)
                    added = added + 1
                    print(("|cff66ccffSlimFrames|r %s: %s%s (Anzahlung verloren: %s)"):format(
                        what == "expired" and "abgelaufen" or "abgebrochen",
                        f.n > 1 and (f.n .. "x ") or "", f.item, Money(f.deposit)))
                end
            end
        end
    end
    if added > 0 and Refresh then Refresh() end
end

-- ---------------------------------------------------------------------------
-- Fenster
-- ---------------------------------------------------------------------------

-- Reiter: Spalten (Titel, Breite, Ausrichtung), Zeile -> Texte, Summen -> Texte
local KIND = { expired = "Abgelaufen", cancelled = "Abgebrochen" }

-- Preis je Stueck, auf Kupfer gerundet
local function Each(total, n)
    if not total or not n or n <= 0 then return nil end
    return math.floor(total / n + 0.5)
end
local TABS = {
    {
        key = "sales", label = "Verkauft",
        cols = { { "Datum", 70 }, { "Gegenstand", 170 }, { "Preis", 90, "RIGHT" }, { "Stueckpreis", 80, "RIGHT" },
                 { "Gebuehr", 80, "RIGHT" },
                 { "Ausgezahlt", 90, "RIGHT" } },
        add = function(s, e)
            s[1] = s[1] + (e.price or 0) s[2] = s[2] + (e.fee or 0) s[3] = s[3] + (e.net or 0)
        end,
        sum = function(s) return { nil, nil, Money(s[1]), nil, Money(s[2]), Money(s[3]) } end,
        cells = function(e) return { Money(e.price), Money(Each(e.price, e.n or 1)), Money(e.fee), Money(e.net) } end,
        empty = "Noch keine Verkaeufe. Sie erscheinen, wenn du den Briefkasten oeffnest.",
        hint = "Gebuehr = Anteil des Auktionshauses (Anzahlung kommt zurueck). Rechtsklick entfernt eine Zeile",
        clear = "Alle gespeicherten Verkaeufe dieses Charakters loeschen?",
    },
    {
        key = "failed", label = "Nicht verkauft",
        cols = { { "Datum", 70 }, { "Gegenstand", 170 }, { "Art", 80 }, { "Angeboten", 90, "RIGHT" },
                 { "Stueckpreis", 80, "RIGHT" },
                 { "Anzahlung weg", 110, "RIGHT" } },
        add = function(s, e) s[1] = s[1] + 1 s[2] = s[2] + (e.deposit or 0) end,
        sum = function(s)
            return { nil, nil, s[1] > 0 and (s[1] .. (s[1] == 1 and " Auktion" or " Auktionen")) or "-", nil, nil, Money(s[2]) }
        end,
        cells = function(e)
            return { KIND[e.kind] or e.kind, Money(e.buyout), Money(Each(e.buyout, e.n or 1)), Money(e.deposit) }
        end,
        empty = "Noch nichts zurueckgekommen. Ruecklaeufer erscheinen, wenn du den Briefkasten oeffnest.",
        hint = "Anzahlung nur bekannt, wenn mit diesem Modul eingestellt. Rechtsklick entfernt eine Zeile",
        clear = "Alle gespeicherten Ruecklaeufer dieses Charakters loeschen?",
    },
}
local tab = TABS[1]

local win, content
local sums, heads, rows, tabButtons = {}, {}, {}, {}
local MAX_COLS = 6

-- Zelle i an die Spalte i des aktiven Reiters setzen (oder verstecken)
local function Place(fs, parent, i, yOff)
    local c = tab.cols[i]
    if not c then fs:Hide() return end
    local x = 2
    for j = 1, i - 1 do x = x + tab.cols[j][2] + 4 end
    fs:ClearAllPoints()
    if yOff then fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 12 + x, yOff)
    else fs:SetPoint("LEFT", parent, "LEFT", x, 0) end
    fs:SetWidth(c[2])
    fs:SetJustifyH(c[3] or "LEFT")
    fs:Show()
end

local function Cell(row, font)
    local fs = row:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetWordWrap(false)
    return fs
end

-- Farbe der Seltenheit, wenn das Spiel den Gegenstand kennt
local function ItemLabel(name)
    local _, link, quality = GetItemInfo(name)
    if quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
        return ITEM_QUALITY_COLORS[quality].hex .. name .. "|r", link
    end
    return name, link
end

local function Row(i)
    local row = rows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, content)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("RIGHT", content, "RIGHT")
    if i % 2 == 0 then
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetTexture(FLAT)
        bg:SetVertexColor(1, 1, 1, 0.04)
    end
    row.c = {}
    for j = 1, MAX_COLS do row.c[j] = Cell(row) end
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.link)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self, button)
        if button ~= "RightButton" or not self.entry then return end
        local dlg = StaticPopup_Show("SLIMFRAMES_DEL_SALE", self.entry.item)
        if dlg then dlg.data = { key = tab.key, entry = self.entry } end
    end)
    rows[i] = row
    return row
end

Refresh = function()
    if not win or not win:IsShown() then return end
    local list, now = List(tab.key), time()
    local d = date("*t", now)
    local dayStart = time({ year = d.year, month = d.month, day = d.day, hour = 0 })
    local sum = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } } -- heute, 7 Tage, gesamt
    for i, e in ipairs(list) do
        local row = Row(i)
        local label, link = ItemLabel(e.item)
        row.link, row.entry = link, e
        local texts = { date("%d.%m. %H:%M", e.t), (e.n or 1) > 1 and (e.n .. "x " .. label) or label }
        for _, v in ipairs(tab.cells(e)) do texts[#texts + 1] = v end
        for j = 1, MAX_COLS do
            Place(row.c[j], row, j)
            row.c[j]:SetText(texts[j] or "")
        end
        row:Show()
        tab.add(sum[3], e)
        if e.t >= now - 7 * 86400 then tab.add(sum[2], e) end
        if e.t >= dayStart then tab.add(sum[1], e) end
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(1, #list * ROW_H))
    for i, s in ipairs(sum) do
        local texts = tab.sum(s)
        texts[2] = sums[i].label
        for j = 1, MAX_COLS do
            Place(sums[i].c[j], sums[i].row, j)
            sums[i].c[j]:SetText(texts[j] or "")
        end
    end
    for j = 1, MAX_COLS do
        Place(heads[j], win, j, -86)
        heads[j]:SetText(tab.cols[j] and tab.cols[j][1] or "")
    end
    for _, b in ipairs(tabButtons) do
        b:SetText(("%s (%d)"):format(b.tab.label, #List(b.tab.key)))
        if b.tab == tab then b:LockHighlight() else b:UnlockHighlight() end
    end
    win.empty:SetText(tab.empty)
    win.empty:SetShown(#list == 0)
    win.hint:SetText(tab.hint)
    win.clear:SetEnabled(#list > 0)
end

StaticPopupDialogs["SLIMFRAMES_CLEAR_SALES"] = {
    text = "%s",
    button1 = YES, button2 = NO,
    OnAccept = function(_, data)
        wipe(List(data))
        Refresh()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

StaticPopupDialogs["SLIMFRAMES_DEL_SALE"] = {
    text = "Diese Zeile entfernen: %s?",
    button1 = YES, button2 = NO,
    OnAccept = function(_, data)
        local list = List(data.key)
        for j, e in ipairs(list) do
            if e == data.entry then table.remove(list, j) break end
        end
        Refresh()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

local function Build()
    win = CreateFrame("Frame", "SlimFramesSales", UIParent, "BackdropTemplate")
    win:SetSize(WIDTH, HEIGHT)
    win:SetFrameStrata("HIGH")
    win:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    win:SetBackdropColor(0.05, 0.05, 0.06, 0.92)
    win:SetBackdropBorderColor(0, 0, 0, 1)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        SlimFramesCharDB = SlimFramesCharDB or {}
        SlimFramesCharDB.salesPos = { p, rp, x, y }
    end)
    local pos = SlimFramesCharDB and SlimFramesCharDB.salesPos
    if pos then win:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else win:SetPoint("CENTER") end
    tinsert(UISpecialFrames, "SlimFramesSales") -- Escape schliesst

    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("Auktionshaus")

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    -- Reiter (immer beide da; der aktive leuchtet)
    local prev
    for _, t in ipairs(TABS) do
        local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
        b:SetSize(130, 20)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", title, "RIGHT", 16, 0) end
        b.tab = t
        b:SetScript("OnClick", function() tab = t Refresh() end)
        tabButtons[#tabButtons + 1] = b
        prev = b
    end

    -- Summen: drei Zeilen, Beschriftung in der Spalte Gegenstand
    for i, label in ipairs({ "Heute", "7 Tage", "Gesamt" }) do
        local row = CreateFrame("Frame", nil, win)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", 12, -32 - (i - 1) * ROW_H)
        row:SetPoint("RIGHT", win, "RIGHT", -12, 0)
        local c = {}
        for j = 1, MAX_COLS do c[j] = Cell(row, j == 2 and "GameFontNormalSmall" or nil) end
        sums[i] = { row = row, c = c, label = label }
    end

    for j = 1, MAX_COLS do heads[j] = Cell(win, "GameFontNormalSmall") end

    local scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -102)
    scroll:SetPoint("BOTTOMRIGHT", -30, 54)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 42, 1)
    scroll:SetScrollChild(content)

    win.empty = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.empty:SetPoint("CENTER", scroll, "CENTER")

    win.clear = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    win.clear:SetSize(90, 22)
    win.clear:SetPoint("BOTTOMRIGHT", -10, 10)
    win.clear:SetText("Leeren")
    win.clear:SetScript("OnClick", function()
        local dlg = StaticPopup_Show("SLIMFRAMES_CLEAR_SALES", tab.clear)
        if dlg then dlg.data = tab.key end
    end)

    win.hint = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.hint:SetPoint("BOTTOMLEFT", 12, 38)

    -- Preise scannen (Auktionshaus muss offen sein)
    local scanBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    scanBtn:SetSize(120, 22)
    scanBtn:SetPoint("BOTTOMLEFT", 10, 10)
    scanBtn:SetText("Preise scannen")
    scanBtn:SetMotionScriptsWhileDisabled(true)
    scanBtn:SetScript("OnClick", function() StartScan() end)
    scanBtn:SetScript("OnEnter", ScanTooltip)
    scanBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local scanText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scanText:SetPoint("LEFT", scanBtn, "RIGHT", 8, 0)
    local function UpdateScan()
        if not win:IsShown() then return end
        local text, can = ScanStatus()
        scanText:SetText(text)
        scanBtn:SetEnabled(can)
        if GameTooltip:IsOwned(scanBtn) then ScanTooltip(scanBtn) end
    end
    OnScanChange(UpdateScan)
    win:HookScript("OnShow", UpdateScan)

    win:SetScript("OnShow", Refresh)
    win:Hide()
end

local function ToggleSales()
    if not win then Build() end
    win:SetShown(not win:IsShown())
end

-- ---------------------------------------------------------------------------
-- Ereignisse
-- ---------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("MAIL_SHOW")
ev:RegisterEvent("MAIL_INBOX_UPDATE")
pcall(ev.RegisterEvent, ev, "NEW_AUCTION_UPDATE") -- gibt es nur mit der alten API
ev:SetScript("OnEvent", function(_, event)
    if event == "NEW_AUCTION_UPDATE" then
        local name, count = SellItem()
        if name then sellCache = { name, count } end
    else
        ScanInbox()
    end
end)
HookPosting()

ns.ToggleSales = ToggleSales
