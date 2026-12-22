-- SlimFrames: Auktionshaus-Preise - Komplett-Scan und Preis im Tooltip (/slim scan)
--   Scan: C_AuctionHouse.ReplicateItems() holt alle Angebote auf einmal (das Spiel erlaubt das
--   hoechstens alle 15 Minuten, SCAN_COOLDOWN; nur bei offenem Auktionshaus). Nach
--   REPLICATE_ITEM_LIST_UPDATE liest ReadBatch je Bild BATCH Angebote (GetReplicateItemInfo:
--   Anzahl [3], Sofortkauf [10], itemID [17], alle Daten da [18]; Name aus dem Link).
--   Angebote ohne geladene Daten fordert Retry an (C_Item.RequestLoadItemDataByID) und liest sie
--   nach RETRY_WAIT Sekunden noch einmal, hoechstens RETRY_MAX Runden; der Rest faellt weg.
--   Angebote ohne Sofortkauf (nur Gebot) zaehlen nicht. Schliesst das Auktionshaus mitten im
--   Scan, ist er verloren (Meldung).
--   Schluessel = itemID .. ":" .. Name aus dem Link; der Name traegt die Zufalls-Endung
--   ("... des Baeren"), so bekommen Varianten eigene Preise (Forever hat solche Endungen).
--   Speicher fuer alle Charaktere (SavedVariables SlimFramesPrices), je Server und Fraktion
--   (das Auktionshaus ist in Forever je Fraktion getrennt): { last = Zeit des letzten Scans,
--   items = { [Schluessel] = { Stueckpreis (niedrigster Sofortkauf je Stueck), Menge, Zeit } } }.
--   Was beim Scan nicht im Auktionshaus war, behaelt seinen alten Preis samt Zeit.
--   Tooltip: Verkaufspreis und Auktionshaus schreibt das Modul selbst als zwei Textzeilen mit
--   Muenzsymbolen, die Betraege spaltenweise untereinander (AddLines). Der Haendlerpreis
--   kommt aus den Tooltip-Daten (Zeile vom Typ SellPrice, Preis des ganzen Stapels); Blizzards
--   eigene Zeile dafuer ist ein Geld-Rahmen, der das Spiel verseucht (Taint) - die unterdrueckt ein
--   AddLinePreCall. Hat Bagnon die Zeile schon als Text geschrieben, wird sie uebernommen und neu
--   gesetzt. Beide Preise stehen in EINER Tooltip-Zeile (Text mit Zeilenumbruch), sonst schreiben
--   andere Addons (GearQuest) dazwischen; ohne Bagnon legt der AddLinePreCall die Zeile an der Stelle von
--   Blizzards Verkaufspreis an. Spalten (Rows): Beschriftung, dann je Muenze (Gold, Silber, Kupfer) eine Spalte,
--   rechtsbuendig, fehlende Teile leer - Silber steht unter Silber. Abstaende sind unsichtbare Bilder
--   (Gap, Media\\Leer.tga) in Pixelbreite (Width misst in der Tooltip-Schrift).
--   Auktionshaus-Betrag fuer dieselbe Menge wie der Haendlerpreis: Stueckpreis x Stapelgroesse
--   (Stapel = Haendlerpreis / Haendlerpreis je Stueck aus GetItemInfo). Preisspannen (maxPrice)
--   bleiben unangetastet.
--   Money(copper) = "1g 2s 3k" in Muenzfarben (auch fuer Auction.lua).
--   StartScan(), ScanStatus() -> Text, kann starten (true/false) und Grund; OnScanChange(fn) meldet
--   jede Aenderung (Auction.lua zeichnet damit seinen Knopf neu), ScanTooltip(owner).
--
--   Knopf "Preise scannen" ueber dem Auktionshaus-Fenster (AhButton, beim ersten Oeffnen gebaut;
--   immer da, ausgegraut solange kein Scan geht, Tooltip nennt Stand und Grund).
--
-- Inhalt: Money, Age - Speicher (Prices, Key) - Scan (Finish, ReadOne, ReadBatch, Retry, StartScan, ScanStatus) -
--   Tooltip (Width, Gap, Parts, Rows, SellFromData, FindSellLine, AddLines, HookTooltip) - Knopf am Auktionshaus (AhButton) - Ereignisse

local ADDON, ns = ...

local SCAN_COOLDOWN = 15 * 60 -- Sekunden zwischen zwei Komplett-Scans (Vorgabe des Spiels)
local BATCH = 250             -- Angebote je Bild
local RETRY_WAIT, RETRY_MAX = 2, 3
local ANSWER_WAIT = 30        -- Sekunden ohne Antwort auf ReplicateItems = gedrosselt
local PASSIVE_AFTER = 5 * 60  -- fremden Scan mitlesen, wenn der eigene Stand so alt ist

-- Kupfer als "1g 2s 3k" in Muenzfarben (GetCoinTextureString zeigt hier keine Symbole)
local function Money(copper)
    if not copper or copper <= 0 then return "-" end
    copper = math.floor(copper + 0.5)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "|cffffd700g|r" end
    if s > 0 then parts[#parts + 1] = s .. "|cffc7c7cfs|r" end
    if c > 0 then parts[#parts + 1] = c .. "|cffeda55fk|r" end
    return table.concat(parts, " ")
end

-- "vor 5 Min" / "vor 3 Std" / "vor 2 Tagen"
local function Age(t)
    local d = time() - t
    if d < 3600 then return ("vor %d Min"):format(math.max(1, math.floor(d / 60))) end
    if d < 86400 then return ("vor %d Std"):format(math.floor(d / 3600)) end
    local days = math.floor(d / 86400)
    return days == 1 and "vor 1 Tag" or ("vor %d Tagen"):format(days)
end

-- ---------------------------------------------------------------------------
-- Speicher
-- ---------------------------------------------------------------------------

local function Prices()
    SlimFramesPrices = SlimFramesPrices or {}
    local realm = (GetRealmName() or "?") .. " " .. (UnitFactionGroup("player") or "?")
    local p = SlimFramesPrices[realm]
    if not p then
        p = { items = {} }
        SlimFramesPrices[realm] = p
    end
    return p
end

-- Schluessel aus itemID und dem Namen im Link (mit Zufalls-Endung)
local function Key(itemID, link)
    local name = type(link) == "string" and link:match("|h%[(.-)%]|h")
    if not itemID or not name or name == "" then return nil end
    return itemID .. ":" .. name
end

-- ---------------------------------------------------------------------------
-- Scan
-- ---------------------------------------------------------------------------

local scan          -- laufender Scan: { total, found = {key -> {preis, menge}}, missing = {index}, round }
local listeners = {}
local ahOpen = false

local function Changed()
    for _, fn in ipairs(listeners) do pcall(fn) end
end

local function Msg(text) print("|cff66ccffSlimFrames|r " .. text) end

local function Finish()
    local p, now, n = Prices(), time(), 0
    for key, v in pairs(scan.found) do
        p.items[key] = { v[1], v[2], now }
        n = n + 1
    end
    Msg(("Scan fertig: %d Gegenstaende, %d Angebote%s."):format(n, scan.total,
        #scan.missing > 0 and (", " .. #scan.missing .. " ohne Daten uebersprungen") or ""))
    scan = nil
    Changed()
end

-- ein Angebot lesen; false = Daten noch nicht da
local function ReadOne(i)
    local info = { C_AuctionHouse.GetReplicateItemInfo(i) }
    local count, buyout, itemID, hasAll = info[3], info[10], info[17], info[18]
    if not itemID then return true end -- kaputter Eintrag: ueberspringen
    if not hasAll then return false end
    if not buyout or buyout <= 0 or not count or count <= 0 then return true end -- nur Gebot
    local key = Key(itemID, C_AuctionHouse.GetReplicateItemLink(i))
    if not key then return false end
    local each = buyout / count
    local v = scan.found[key]
    if not v then
        scan.found[key] = { each, count }
    else
        if each < v[1] then v[1] = each end
        v[2] = v[2] + count
    end
    return true
end

local Retry

local function ReadBatch(first, last)
    if not scan then return end
    local stop = math.min(first + BATCH - 1, last)
    for i = first, stop do
        local ok, done = pcall(ReadOne, i)
        if ok and not done then scan.missing[#scan.missing + 1] = i end
    end
    scan.read = stop + 1
    Changed()
    if stop < last then
        C_Timer.After(0, function() ReadBatch(stop + 1, last) end)
    else
        Retry()
    end
end

-- Angebote ohne Daten nachladen und noch einmal lesen
Retry = function()
    if not scan then return end
    if #scan.missing == 0 or scan.round >= RETRY_MAX then Finish() return end
    scan.round = scan.round + 1
    local todo = scan.missing
    scan.missing = {}
    for _, i in ipairs(todo) do
        local info = { pcall(C_AuctionHouse.GetReplicateItemInfo, i) }
        local ok, itemID = info[1], info[18] -- [1] = pcall, dann Werte ab [2]
        if ok and itemID and C_Item and C_Item.RequestLoadItemDataByID then
            pcall(C_Item.RequestLoadItemDataByID, itemID)
        end
    end
    C_Timer.After(RETRY_WAIT, function()
        if not scan then return end
        for _, i in ipairs(todo) do
            local ok, done = pcall(ReadOne, i)
            if ok and not done then scan.missing[#scan.missing + 1] = i end
        end
        Retry()
    end)
end

-- Text fuer Knopf/Status, kann starten?, Grund wenn nicht
local function ScanStatus()
    local p = Prices()
    if scan then
        if not scan.total then return "Scan: warte auf das Auktionshaus ...", false, "Scan laeuft" end
        return ("Scan: %d / %d"):format(math.min(scan.read or 0, scan.total), scan.total), false, "Scan laeuft"
    end
    local stand = p.last and ("Preise " .. Age(p.last)) or "noch kein Scan"
    if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems) then
        return stand, false, "Das Spiel bietet keinen Komplett-Scan"
    end
    if not ahOpen then return stand, false, "Nur bei offenem Auktionshaus" end
    local wait = p.last and (p.last + SCAN_COOLDOWN - time()) or 0
    if wait > 0 then
        return stand, false, ("Naechster Scan in %d:%02d"):format(math.floor(wait / 60), wait % 60)
    end
    return stand, true
end

local function StartScan()
    local _, can, why = ScanStatus()
    if not can then Msg(why .. ".") return end
    scan = { found = {}, missing = {}, round = 0 }
    Prices().last = time()
    local ok = pcall(C_AuctionHouse.ReplicateItems)
    if not ok then
        scan = nil
        Msg("Scan konnte nicht gestartet werden.")
    else
        Msg("Scan gestartet ...")
        local mine = scan
        C_Timer.After(ANSWER_WAIT, function()
            if scan == mine and not scan.total then
                scan = nil
                Msg("Keine Antwort vom Auktionshaus (gedrosselt?). Spaeter noch einmal.")
                Changed()
            end
        end)
    end
    Changed()
end

local function OnScanChange(fn) listeners[#listeners + 1] = fn end

-- ---------------------------------------------------------------------------
-- Tooltip
-- ---------------------------------------------------------------------------

local SELL_LABEL = format("%s:", SELL_PRICE or "Verkaufspreis")
local AH_LABEL = "Auktionshaus:"
local BLANK = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Leer"
local measure -- versteckter Text zum Messen

-- Breite eines Textes in der Schrift von fs
local function Width(fs, text)
    if not measure then
        measure = UIParent:CreateFontString(nil, "OVERLAY")
        measure:Hide()
    end
    local font, size, flags = fs:GetFont()
    if not font then return 0 end
    measure:SetFont(font, size, flags)
    measure:SetText(text)
    return measure:GetStringWidth()
end

-- unsichtbarer Abstand von px Pixeln
local function Gap(px)
    px = math.floor(px + 0.5)
    return px > 0 and ("|T%s:1:%d|t"):format(BLANK, px) or ""
end

local COIN = {
    "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t",
    "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t",
    "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t",
}

-- Betrag in drei Teile (Gold, Silber, Kupfer); Null-Teile fehlen
local function Parts(copper)
    local v = { math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100 }
    local t = {}
    for i = 1, 3 do
        if v[i] > 0 then
            local n = (i == 1 and BreakUpLargeNumbers) and BreakUpLargeNumbers(v[i]) or tostring(v[i])
            t[i] = n .. COIN[i]
        end
    end
    return t
end

-- Zeilen { label, copper } als Text fuer EINE Tooltip-Zeile (mit \n getrennt), die Betraege
-- spaltenweise untereinander: Beschriftungen gleich breit, dann je Muenze eine Spalte
-- (rechtsbuendig, fehlende Teile leer). Gemessen in der Schrift von fs.
local function Rows(fs, rows)
    local labelW, colW, used = 0, { 0, 0, 0 }, {}
    for _, r in ipairs(rows) do
        r.parts = Parts(r[2])
        labelW = math.max(labelW, Width(fs, r[1]))
        for i = 1, 3 do
            if r.parts[i] then
                used[i] = true
                colW[i] = math.max(colW[i], Width(fs, r.parts[i]))
            end
        end
    end
    local space, out = Width(fs, " "), {}
    for _, r in ipairs(rows) do
        local text = r[1] .. Gap(labelW - Width(fs, r[1]))
        for i = 1, 3 do
            if used[i] then
                local part = r.parts[i] or ""
                text = text .. Gap(space + colW[i] - (part ~= "" and Width(fs, part) or 0)) .. part
            end
        end
        out[#out + 1] = text
    end
    return table.concat(out, "\n")
end

-- Haendlerpreis aus den Tooltip-Daten (fuer den ganzen Stapel; nil bei Preisspanne)
local function SellFromData(data)
    if not data or not data.lines or not Enum.TooltipDataLineType then return nil end
    for _, l in ipairs(data.lines) do
        if l.type == Enum.TooltipDataLineType.SellPrice and l.price and l.price > 0 then
            if l.maxPrice and l.maxPrice >= 1 then return nil end
            return l.price
        end
    end
end

-- Zeile, die schon den Verkaufspreis als Text zeigt (Bagnon), sonst nil
local function FindSellLine(tt)
    local name = tt:GetName()
    for i = 1, tt:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if type(text) == "string" and text:sub(1, #SELL_LABEL) == SELL_LABEL then return fs end
    end
end

local function AddLines(tt, data)
    if not tt or not tt.GetItem or not tt:GetName() then return end
    local ok, _, link = pcall(tt.GetItem, tt)
    if not ok or type(link) ~= "string" then return end
    local itemID = tonumber(link:match("item:(%d+)"))
    local key = Key(itemID, link)
    local v = key and Prices().items[key]
    local sell = SellFromData(data)
    if not sell and not v then return end

    -- Menge: Haendlerpreis des Stapels / Haendlerpreis je Stueck
    local count = 1
    local unitSell = select(11, GetItemInfo(link))
    if sell and unitSell and unitSell > 0 then count = math.max(1, math.floor(sell / unitSell + 0.5)) end

    -- Beide Preise in EINE Tooltip-Zeile (zweizeilig), damit kein anderes Addon dazwischen
    -- schreibt: die Verkaufspreis-Zeile an ihrer Stelle (vom AddLinePreCall oder Bagnon), sonst neu am Ende
    local name = tt:GetName()
    local fs = sell and FindSellLine(tt)
    if not fs then
        tt:AddLine(" ", 1, 1, 1)
        fs = _G[name .. "TextLeft" .. tt:NumLines()]
    end
    local rows = {}
    if sell then rows[#rows + 1] = { SELL_LABEL, sell } end
    if v then rows[#rows + 1] = { AH_LABEL, math.floor(v[1] * count + 0.5) } end
    fs:SetText(Rows(fs, rows))
    tt:Show() -- Groesse neu berechnen
end

local function HookTooltip()
    local P = TooltipDataProcessor
    if P and P.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        -- Blizzards Verkaufspreis (Geld-Rahmen, Taint) durch eine Textzeile an derselben Stelle
        -- ersetzen; AddLines fuellt sie. Mit Bagnon schreibt Bagnon diese Zeile (sonst doppelt).
        -- Preisspannen (maxPrice) bleiben bei Blizzard/Bagnon.
        local IsLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
        if P.AddLinePreCall and Enum.TooltipDataLineType then
            P.AddLinePreCall(Enum.TooltipDataLineType.SellPrice, function(tt, data)
                if (tt == GameTooltip or tt == ItemRefTooltip) and data.price and data.price > 0
                    and not (data.maxPrice and data.maxPrice >= 1) and not tt.isShopping
                    and not (IsLoaded and IsLoaded("BagBrother")) then
                    tt:AddLine(SELL_LABEL, 1, 1, 1)
                    return true
                end
            end)
        end
        P.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
            if tt == GameTooltip or tt == ItemRefTooltip then pcall(AddLines, tt, data) end
        end)
    else
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
            tt:HookScript("OnTooltipSetItem", function(self) pcall(AddLines, self, nil) end)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Knopf am Auktionshaus
-- ---------------------------------------------------------------------------

local ahButton

local function ScanTooltip(owner)
    local text, can, why = ScanStatus()
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine("Auktionshaus-Preise")
    GameTooltip:AddLine(text, 1, 1, 1)
    if not can and why then GameTooltip:AddLine(why, 1, 0.3, 0.3) end
    GameTooltip:Show()
end

local function UpdateButton(b)
    if not b then return end
    local _, can = ScanStatus()
    b:SetEnabled(can)
    if b:IsMouseOver() and GameTooltip:IsOwned(b) then ScanTooltip(b) end
end

local function AhButton()
    if ahButton or not AuctionHouseFrame then return end
    ahButton = CreateFrame("Button", nil, AuctionHouseFrame, "UIPanelButtonTemplate")
    ahButton:SetSize(120, 22)
    ahButton:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", 0, 2)
    ahButton:SetText("Preise scannen")
    ahButton:SetMotionScriptsWhileDisabled(true)
    ahButton:SetScript("OnClick", function() StartScan() end)
    ahButton:SetScript("OnEnter", ScanTooltip)
    ahButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    listeners[#listeners + 1] = function() UpdateButton(ahButton) end
end

-- ---------------------------------------------------------------------------
-- Ereignisse
-- ---------------------------------------------------------------------------

local ev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_SHOW" then
        ahOpen = true
        AhButton()
        Changed()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ahOpen = false
        if scan then
            scan = nil
            Msg("Scan abgebrochen: Auktionshaus geschlossen. Neuer Versuch erst nach 15 Minuten.")
        end
        Changed()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        if scan and scan.total then return end -- nur einmal je Scan
        if not scan then
            -- Scan eines anderen Addons mitlesen
            local p = Prices()
            if p.last and time() - p.last < PASSIVE_AFTER then return end
            scan = { found = {}, missing = {}, round = 0 }
            p.last = time()
            Msg("Komplett-Scan eines anderen Addons erkannt, lese mit ...")
        end
        local ok, total = pcall(C_AuctionHouse.GetNumReplicateItems)
        scan.total = ok and total or 0
        scan.read = 0
        if scan.total == 0 then Finish() return end
        -- Angebote zaehlen ab 0
        ReadBatch(0, scan.total - 1)
    end
end)
HookTooltip()

-- Waehrend der Wartezeit den Countdown im Knopf aktuell halten
C_Timer.NewTicker(1, function() if ahOpen then Changed() end end)

ns.Money = Money
ns.StartScan = StartScan
ns.ScanStatus = ScanStatus
ns.OnScanChange = OnScanChange
ns.ScanTooltip = ScanTooltip
