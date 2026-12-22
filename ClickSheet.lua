-- SlimFrames: Spickzettel der Klick-Zauber (/slim spick)
--   Zwei kleine, getrennt verschiebbare Fenster: Freund und Feind (Feind in der aktuellen Form, Reise-/Wassergestalt = Normalgestalt;
--   in einer Form gilt nur, was dort belegt ist). Je Fenster Zeile je Taste (vorerst nur Oben
--   vorn/hinten, Seite vorn: SHOWN), Spalte je Modifier.
--   Feste Felder als Buchstabe (Z = Ziel, M = Menue, A = Autolaufen), die Spalte des gehaltenen
--   Modifiers bekommt oben und unten einen goldenen Strich (1 px, GoldLines). Felder wie auf der Aktionsleiste (RefreshUsable/
--   RefreshCooldowns/RefreshActive/RefreshRange): grau = nicht nutzbar, blau = zu wenig Mana,
--   rot = Feind-Feld ausser Reichweite des Ziels, Abklingzeit inkl. GCD, gelber Rahmen solange
--   aktiv (Autoangriff, Form, vorgemerkter Zauber), Anzahl bei Gegenstaenden. Makros zaehlen als
--   ihr Zauber/Gegenstand. Rotes "!" mit weissem Rand oben links: hoeherer Rang im Zauberbuch (nur bei offenem
--   Zauberbuch, RefreshRanks; Haken an SpellBookFrame/PlayerSpellsFrame, HookBooks).
--   Klickbar: Linksklick auf ein Feld wirkt die Belegung (sichere Buttons, auch im Kampf; ClickSheetAction):
--   Feind aufs feindliche Ziel in der aktuellen Form (wie ins Leere, rote Meldung ohne Treffer),
--   Freund wie die Aktionsleiste (freundliches Ziel, sonst Selbstzauber). Attribute nur ausserhalb
--   des Kampfs (ApplyCast); im Kampf gesperrt: Verschieben, Ein-/Ausblenden, Fixieren, Groesse.
--   Belegen: hineinziehen oder mit Zauber am Cursor anklicken = belegen (tauscht),
--   herausziehen = aufnehmen, Rechtsklick = leeren. Feind-Felder schreiben in die aktuelle Form
--   (0 = Normalgestalt). Symbol ueberfahren zeigt den Tooltip, Ziehen am Hintergrund verschiebt.
--   Ausblenden wie Player/Pet (UpdateSheetFade, Regeln in Core.lua): beim Erholen (Gasthaus/Hauptstadt)
--   per Alpha weg, sichtbar im Kampf, mit Ziel, verletzt oder bei Mouseover; Test-/Verschiebemodus voll.
--   Sichtbarkeit je Fenster und Positionen je Charakter (SlimFramesCharDB: sheetFriend, sheetHarm,
--   sheetPos, sheetHarmPos; alte Option sheet = beide wird beim Laden umgestellt).
--   Fixiert (SlimFramesCharDB: sheetLocked): nur Icons und goldene Spaltenstriche, kein Hintergrund,
--   keine Beschriftung, nicht verschiebbar (der Hintergrund klickt durch). Wie Bartender fixiert:
--   herausziehen nur mit Shift, hineinziehen geht immer, Rechtsklick leert nicht; Tooltip bleibt.
--   SetupClickSheet() nach SetupClickCast, ToggleClickSheet() (/slim spick),
--   IsClickSheetShown(block)/SetClickSheetShown(block, an) (0 = Freund, 1 = Feind), IsClickSheetLocked/SetClickSheetLocked,
--   GetClickSheetScale/SetClickSheetScale (Icongroesse als Faktor; Optionen, Config.lua),
--   GetClickSheetGap/SetClickSheetGap (Abstand zwischen den Feldern -1 .. 5 px, Standard 0; je Charakter: sheetGap),
--   GetClickSheetCdFrom/SetClickSheetCdFrom (Abklingzahlen ab diesem Faktor, Standard 0.5; Schrift waechst mit ICON),
--   RefreshClickSheet() ruft ClickCast.lua nach jeder Aenderung (ueber ns, wird spaeter geladen)
--   Masque (optional, OptionalDeps): Felder in der Gruppe "SlimFrames > Spickzettel" (CreateSlot),
--   nach jeder Groessenaenderung ReSkin (Layout). Ohne Masque bleibt alles wie bisher.
--
-- Inhalt: Hilfen (Label, FormName) - Felder (Locked, SlotOnEnter, Belegen: Target/Drop/Take/Clear, ApplyCast, Chrome, CreateSlot) - Zustand wie Aktionsleiste
--   (Resolve, UsableRaw, RefreshUsable, RefreshCooldowns, RefreshActive, RefreshRange, RefreshCounts), Rang-Warnung (RankOf, BookRanks, RefreshRanks, HookBooks) - Refresh -
--   Layout (Groesse/Lage nach ICON), Build (Hub fuer Ereignisse + zwei Fenster) - Toggle/Setup/Optionen (ApplyLock, Scale, CdNumbers)

local ADDON, ns = ...
local S = ns.state
local FLAT, FONT = ns.FLAT, ns.FONT -- Core.lua
local FadeTo, UpdatePlayerVisibility = ns.FadeTo, ns.UpdatePlayerVisibility -- Core.lua
local MODS, KEYS, SlotId = ns.ClickMods, ns.ClickKeys, ns.ClickSlotId -- ClickCast.lua
local IsReserved, RESERVED = ns.ClickIsReserved, ns.ClickReserved -- ClickCast.lua
local BindingIcon, SpellName, ClickDB = ns.ClickBindingIcon, ns.ClickSpellName, ns.ClickDB -- ClickCast.lua
local SetSpellTooltip, SpellSubtext = ns.ClickSetSpellTooltip, ns.ClickSpellSubtext -- ClickCast.lua
local SetClickBinding, DropCursor = ns.SetClickBinding, ns.ClickDropCursor -- ClickCast.lua
local PickupBinding, HarmForm = ns.ClickPickupBinding, ns.ClickHarmForm -- ClickCast.lua
local SheetAction, VoidFeedback = ns.ClickSheetAction, ns.ClickVoidFeedback -- ClickCast.lua
local NotInCombat = ns.NotInCombat -- UnitFrame.lua

-- Vorerst nur diese Tasten im Zettel (Links, Rechts, Seite hinten, Mitte bleiben weg);
-- Reihenfolge wie in KEYS
local SHOWN = { PageUp = true, PageDown = true, ["5"] = true }
local ROWS = {}
for _, k in ipairs(KEYS) do
    if SHOWN[k.key] then ROWS[#ROWS + 1] = k end
end

-- Standardgroesse der Aktionsleiste; GAP = Abstand zwischen den Feldern (Regler, SlimFramesCharDB: sheetGap)
local ICON_BASE, GAP = 36, 0
local ICON = ICON_BASE -- aktuelle Feldgroesse = ICON_BASE * Faktor (SlimFramesCharDB: sheetScale)
local ROW_W = 70        -- Breite der Tastennamen
local TOP = -32         -- erste Zeile unter Titel und Modifier-Namen
local MOD_SHORT = { "-", "Sh", "Strg", "Alt" } -- Spaltenkoepfe, Reihenfolge wie MODS
local SHORT = { ["1"] = "Z", ["2"] = "M", ["4"] = "A" } -- feste Felder: Ziel, Menue, Autolaufen

local RANGE_INTERVAL = 0.2 -- Sekunden zwischen Reichweiten-Pruefungen
local CD_FROM = 0.5 -- Standard: Abklingzahlen ab diesem Icon-Faktor (SlimFramesCharDB: sheetCdFrom)

-- Schrift der Abklingzahlen fuer alle Felder; Groesse folgt ICON (ApplyCdNumbers)
local cdFont = CreateFont("SlimFrames_SheetCdFont")
cdFont:SetFont(FONT, 16, "OUTLINE") -- vorlaeufig, bis SetClickSheetScale die Groesse setzt

-- sheet: unsichtbarer Hub (Ereignisse, Sichtbarkeit beider Fenster) mit
--   sheet.wins[0] = Freund, sheet.wins[1] = Feind; sheet.slots/.chrome ueber beide Fenster
local sheet
-- Masque (optional): eigene Gruppe "SlimFrames > Spickzettel", Skin waehlt man in /masque
local LibStub = _G.LibStub
local MSQ = LibStub and LibStub("Masque", true)
local msqGroup = MSQ and MSQ:Group(ADDON, "Spickzettel")
local WIN_POS = { [0] = "sheetPos", [1] = "sheetHarmPos" } -- gespeicherte Position je Fenster
local WIN_SHOWN = { [0] = "sheetFriend", [1] = "sheetHarm" } -- gespeicherte Sichtbarkeit je Fenster

------------------------------------------------------------------------
-- Hilfen
------------------------------------------------------------------------
local function Label(parent, text, size)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT, size or 10, "")
    fs:SetText(text)
    return fs
end

local function FormName()
    local form = HarmForm() -- Reise-/Wassergestalt: Normalgestalt
    if form == 0 then return nil end
    local _, _, _, spellID = GetShapeshiftFormInfo(form)
    return type(spellID) == "number" and SpellName(spellID) or ("Form " .. form)
end

------------------------------------------------------------------------
-- Felder
------------------------------------------------------------------------
-- Fixiert? (auch fuer die Felder; Optionen weiter unten)
local function Locked()
    local db = ClickDB()
    return db ~= nil and db.sheetLocked == true
end

local function SlotOnEnter(self)
    local b = self.b
    if not b and not IsReserved(self.mod, self.k) then return end -- leeres Feld: kein Tooltip
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if IsReserved(self.mod, self.k) then GameTooltip:SetText("Fest: " .. RESERVED[self.k.key])
    elseif b and b.kind == "spell" then SetSpellTooltip(b.id)
    elseif b and b.kind == "item" then GameTooltip:SetItemByID(b.id)
    else GameTooltip:SetText(b.name) GameTooltip:AddLine("Makro", 1, 1, 1) end
    if self.higher then
        GameTooltip:AddLine("Hoeherer Rang im Zauberbuch: Rang " .. self.higher, 1, 0.2, 0.2)
    end
    GameTooltip:Show()
end

-- Wohin schreibt ein Feld? Freund: Grundbelegung; Feind: aktuelle Form (0 = Normalgestalt, auch Reise-/Wassergestalt)
local function Target(s)
    return s.harm, HarmForm(), s.id
end

local function Drop(s)
    if IsReserved(s.mod, s.k) then return end
    local harm, form, id = Target(s)
    DropCursor(harm, form, id, s.b) -- tauscht wie auf der Aktionsleiste
end

-- Herausziehen: Belegung aufnehmen und leeren; fixiert nur mit Shift (wie Bartender)
local function Take(s)
    if IsReserved(s.mod, s.k) or not s.b then return end
    if Locked() and not IsShiftKeyDown() then return end
    local b = s.b
    local harm, form, id = Target(s)
    if SetClickBinding(harm, form, id, nil) then PickupBinding(b) end
end

local function Clear(s)
    if Locked() or IsReserved(s.mod, s.k) or not s.b then return end
    SetClickBinding(Target(s)) -- ohne Bindung = leeren
end

-- Klick wirkt die Belegung: Attribute des sicheren Feld-Buttons (nur ausserhalb des Kampfs).
-- "*": mit jedem Modifier - das Feld steht ja schon in der Spalte seines Modifiers
local function ApplyCast(s)
    if InCombatLockdown() then return end
    local attr, value
    if not IsReserved(s.mod, s.k) then attr, value = SheetAction(s.harm, s.id) end
    s:SetAttribute("*type1", attr and "macro" or nil)
    s:SetAttribute("*macro1", attr == "macro" and value or nil)
    s:SetAttribute("*macrotext1", attr == "macrotext" and value or nil)
end

-- Linksklick mit etwas am Cursor = belegen statt wirken: vor dem Klick die Wirkung abschalten,
-- danach belegen (SetClickBinding setzt die Attribute neu; ApplyCast falls nichts belegt wurde).
-- Belegen geht nur ausserhalb des Kampfs; im Kampf wirkt der Klick wie immer
local function SlotPreClick(self)
    if InCombatLockdown() or not GetCursorInfo() then return end
    self:SetAttribute("*type1", nil)
    self.dropOnClick = true
end

local function SlotPostClick(self, button)
    if self.dropOnClick then
        self.dropOnClick = nil
        Drop(self)
        ApplyCast(self)
    elseif self.harm then
        VoidFeedback(self, button) -- Feind ohne Treffer: rote Meldung mit Grund
    end
end

-- Fenster mit sicheren Feldern: im Kampf nicht verschiebbar
local function StartMove(win)
    if InCombatLockdown() then return end
    win:StartMoving()
end
local function StopMove(win)
    win:StopMovingOrSizing()
    local p, _, rp, x, y = win:GetPoint()
    ClickDB()[WIN_POS[win.block]] = { p, rp, x, y }
end

-- Masque-Rahmen eines Felds: im fixierten Zettel bei leerem Feld unsichtbar (wie der Feld-Hintergrund)
local function MsqEmpty(s)
    if not msqGroup then return end
    local a = (Locked() and not s.icon:IsShown()) and 0 or 1
    for _, get in ipairs({ "GetNormal", "GetBackdrop", "GetGloss", "GetShadow" }) do
        local r = MSQ[get] and MSQ[get](MSQ, s)
        if r then r:SetAlpha(a) end
    end
end

local function MsqEmptyAll()
    if sheet then for _, s in ipairs(sheet.slots) do MsqEmpty(s) end end
end

-- Teil, der im fixierten Zettel verschwindet (Beschriftung, Feld-Hintergrund)
local function Chrome(region)
    sheet.chrome[#sheet.chrome + 1] = region
    return region
end

local function CreateSlot(win, mod, k, harm)
    -- sicherer Button: Linksklick wirkt die Belegung (ApplyCast)
    local s = CreateFrame("Button", nil, win, "SecureActionButtonTemplate")
    s.mod, s.k, s.harm, s.id = mod, k, harm, SlotId(mod, k)
    s:SetAttribute("useOnKeyDown", false) -- beim Loslassen, wie die Frames
    s:RegisterForClicks("LeftButtonUp")
    local bg = Chrome(s:CreateTexture(nil, "BACKGROUND"))
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.8)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetAllPoints() -- volle Feldgroesse, ohne Rand
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- Abklingzeit (inkl. GCD)
    s.cd = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
    s.cd:SetAllPoints(s.icon)
    s.cd:SetDrawEdge(false)
    -- Zahlen erst ab einer Icongroesse (ApplyCdNumbers), in eigener Schrift passend zur Feldgroesse
    if s.cd.SetCountdownFont then s.cd:SetCountdownFont("SlimFrames_SheetCdFont") end
    -- gelber Rahmen solange aktiv, wie das "checked" der Aktionsleiste
    s.active = s:CreateTexture(nil, "OVERLAY")
    s.active:SetAllPoints()
    s.active:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    s.active:SetBlendMode("ADD")
    s.active:Hide()
    -- Hervorhebung beim Ueberfahren, wie auf der Aktionsleiste
    s:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    -- beim Druecken kurz dunkler, wie ein Aktionsbutton: der Klick ist angekommen
    s:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    -- Anzahl (Gegenstaende), ueber der Abklingzeit
    local over = CreateFrame("Frame", nil, s)
    over:SetAllPoints()
    over:SetFrameLevel(s.cd:GetFrameLevel() + 1)
    s.count = Label(over, "", 8)
    s.count:SetPoint("BOTTOMRIGHT", 0, 1)
    -- hoeherer Rang im Zauberbuch (nur bei offenem Zauberbuch, RefreshRanks)
    -- kraeftiges Rot mit weissem Rand: vier weisse Kopien, je 1 px versetzt, hinter dem roten "!"
    s.rankWarn = CreateFrame("Frame", nil, over)
    s.rankWarn:SetAllPoints()
    for _, d in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 }, { 0, 0 } }) do
        local fs = s.rankWarn:CreateFontString(nil, "OVERLAY", nil, d[1] == 0 and d[2] == 0 and 2 or 1)
        fs:SetFont(FONT, 20, "")
        fs:SetText("!")
        fs:SetPoint("TOPLEFT", 3 + d[1], -2 + d[2])
        if d[1] == 0 and d[2] == 0 then fs:SetTextColor(1, 0, 0) else fs:SetTextColor(1, 1, 1) end
    end
    s.rankWarn:Hide()
    if IsReserved(mod, k) then
        local t = Chrome(Label(s, SHORT[k.key] or "?", 10))
        t:SetPoint("CENTER")
        t:SetTextColor(0.5, 0.5, 0.5)
    end
    s:EnableMouse(true)
    s:RegisterForDrag("LeftButton")
    s:SetScript("OnDragStart", Take)
    s:SetScript("OnReceiveDrag", Drop)
    -- Rechtsklick: mit Cursor belegen, sonst leeren; Linksklick laeuft ueber Pre-/PostClick
    s:SetScript("OnMouseUp", function(self, button)
        if button ~= "RightButton" or not self:IsMouseOver() then return end
        if GetCursorInfo() then Drop(self) else Clear(self) end
    end)
    s:HookScript("PreClick", SlotPreClick)
    s:HookScript("PostClick", SlotPostClick)
    s:SetScript("OnEnter", SlotOnEnter)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Masque zeichnet Rahmen, Hervorhebung, Gedrueckt und Aktiv im gewaehlten Skin
    if msqGroup then
        msqGroup:AddButton(s, {
            Icon = s.icon, Cooldown = s.cd, Count = s.count, Checked = s.active,
            Highlight = s:GetHighlightTexture(), Pushed = s:GetPushedTexture(),
        })
    end
    return s
end

------------------------------------------------------------------------
-- Refresh
------------------------------------------------------------------------
-- Was steckt hinter der Belegung? Makros zaehlen als ihr Zauber bzw. Gegenstand
-- -> "spell", id | "item", id | nil (nicht pruefbar)
local function Resolve(b)
    if not b then return nil end
    if b.kind == "spell" or b.kind == "item" then return b.kind, b.id end
    if b.kind ~= "macro" or not b.name then return nil end
    local a, _, c = GetMacroSpell(b.name) -- neu: spellID; alt: Name, Rang, spellID
    local sid = type(a) == "number" and a or type(c) == "number" and c
    if sid then return "spell", sid end
    local _, link = GetMacroItem(b.name)
    local iid = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if iid then return "item", iid end
end

-- Nutzbar wie auf der Aktionsleiste? -> usable, noMana
local function UsableRaw(kind, id)
    if kind == "spell" then
        if C_Spell and C_Spell.IsSpellUsable then return C_Spell.IsSpellUsable(id) end
        return IsUsableSpell(id)
    elseif kind == "item" then
        if C_Item and C_Item.IsUsableItem then return C_Item.IsUsableItem(id) end
        return IsUsableItem(id)
    end
    return true -- nicht pruefbar
end

-- Farbe wie auf der Aktionsleiste: rot ausser Reichweite, grau nicht nutzbar, blau zu wenig Mana
local function Paint(s)
    local usable, noMana = true, false
    if s.kind then
        local ok, u, m = pcall(UsableRaw, s.kind, s.rid)
        if ok then usable, noMana = u == true, m == true end -- im Zweifel (Fehler) normal zeigen
    end
    local r, g, b = 1, 1, 1
    if s.outOfRange then r, g, b = 0.8, 0.1, 0.1
    elseif not usable and noMana then r, g, b = 0.5, 0.5, 1
    elseif not usable then r, g, b = 0.5, 0.5, 0.5 end
    s.icon:SetDesaturated(not usable and not noMana and not s.outOfRange)
    s.icon:SetVertexColor(r, g, b)
end

-- laeuft bei jeder Ressourcen-Aenderung
local function RefreshUsable()
    if not sheet or not sheet:IsShown() then return end
    for _, s in ipairs(sheet.slots) do Paint(s) end
end

-- Neuer Weg (wie Blizzards Aktionsleiste): Dauer-Objekt statt Start/Dauer. Im Kampf sind
-- Start/Dauer secret values, die SetCooldown nicht nimmt (z. B. Wutanfall, nur im Kampf genutzt);
-- das Dauer-Objekt darf der Cooldown-Frame trotzdem anzeigen. -> true, wenn gesetzt
local function SetCdFromDuration(s)
    if not (C_Spell and C_Spell.GetSpellCooldownDuration and s.cd.SetCooldownFromDurationObject) then
        return false
    end
    local d = C_Spell.GetSpellCooldownDuration(s.rid)
    if not d then return false end
    s.cd:SetCooldownFromDurationObject(d, true) -- true: bei Dauer 0 leeren
    return true
end

-- Werte nur durchreichen (koennen secret sein), daher alles in pcall
local function SetCd(s)
    if s.kind == "spell" then
        local ok, set = pcall(SetCdFromDuration, s)
        if ok and set then return end
        if C_Spell and C_Spell.GetSpellCooldown then
            local c = C_Spell.GetSpellCooldown(s.rid)
            if c then s.cd:SetCooldown(c.startTime, c.duration, c.modRate) return end
        else
            local start, dur = GetSpellCooldown(s.rid)
            if start then s.cd:SetCooldown(start, dur) return end
        end
    elseif s.kind == "item" then
        local get = C_Container and C_Container.GetItemCooldown or GetItemCooldown
        local start, dur = get(s.rid)
        if start then s.cd:SetCooldown(start, dur) return end
    end
    s.cd:Clear()
end

local function RefreshCooldowns()
    if not sheet or not sheet:IsShown() then return end
    for _, s in ipairs(sheet.slots) do
        if not pcall(SetCd, s) then s.cd:Clear() end
    end
end

-- Aktiv: Autoangriff/Autoschuss, vorgemerkter Zauber (naechster Schlag), aktuelle Form
local function IsActive(s)
    if s.kind ~= "spell" then return false end
    local id = s.rid
    if (C_Spell and C_Spell.IsCurrentSpell or IsCurrentSpell)(id) then return true end
    if IsAutoRepeatSpell and IsAutoRepeatSpell(id) then return true end
    local form = GetShapeshiftForm() or 0
    if form > 0 then
        local _, active, _, fid = GetShapeshiftFormInfo(form)
        if active and fid == id then return true end
    end
    return false
end

local function RefreshActive()
    if not sheet or not sheet:IsShown() then return end
    for _, s in ipairs(sheet.slots) do
        local ok, on = pcall(IsActive, s)
        s.active:SetShown(ok and on == true)
    end
end

-- Reichweite nur fuer Feind-Felder zum Ziel (Freund-Felder haben kein festes Ziel)
local function OutOfRange(s)
    if not s.harm or s.kind ~= "spell" or not UnitExists("target") then return false end
    local r
    if C_Spell and C_Spell.IsSpellInRange then r = C_Spell.IsSpellInRange(s.rid, "target")
    else r = IsSpellInRange(SpellName(s.rid), "target") end
    return r == false or r == 0
end

local function RefreshRange()
    if not sheet or not sheet:IsShown() then return end
    for _, s in ipairs(sheet.slots) do
        local ok, out = pcall(OutOfRange, s)
        out = ok and out == true
        if out ~= s.outOfRange then s.outOfRange = out; Paint(s) end
    end
end

-- Anzahl bei Gegenstaenden (wie auf der Aktionsleiste)
local function RefreshCounts()
    if not sheet or not sheet:IsShown() then return end
    for _, s in ipairs(sheet.slots) do
        local n = s.kind == "item" and (C_Item and C_Item.GetItemCount or GetItemCount)(s.rid)
        s.count:SetText(type(n) == "number" and n > 1 and n or "")
    end
end

-- Rang-Warnung: hoeherer Rang des Zaubers im Zauberbuch, nur solange das Zauberbuch offen ist
-- Rangnummer aus "Rang 3" / "Rank 3"; nil = Zauber ohne Rang
local function RankOf(id)
    local sub = SpellSubtext(id)
    local n = sub and sub:match("%d+")
    return n and tonumber(n)
end

-- Hoechster gelernter Rang je Zaubername im Zauberbuch: { [Name] = Rang }
local function BookRanks()
    local best = {}
    local function add(id)
        if type(id) ~= "number" then return end
        local name, r = SpellName(id), RankOf(id)
        if name and r and r > (best[name] or 0) then best[name] = r end
    end
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local bank = Enum.SpellBookSpellBank.Player
        local SPELL = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
        for t = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local line = C_SpellBook.GetSpellBookSkillLineInfo(t)
            if line then
                for i = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                    local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    -- nur Gelerntes (kein "FutureSpell")
                    if info and (not SPELL or info.itemType == SPELL) then add(info.spellID) end
                end
            end
        end
    elseif GetNumSpellTabs then
        for t = 1, GetNumSpellTabs() do
            local _, _, offset, num = GetSpellTabInfo(t)
            for i = offset + 1, offset + num do
                local kind, id = GetSpellBookItemInfo(i, BOOKTYPE_SPELL or "spell")
                if kind == "SPELL" then add(id) end
            end
        end
    end
    return best
end

local BOOKS = { "SpellBookFrame", "PlayerSpellsFrame" } -- alter und neuer Client
local function BookOpen()
    for _, name in ipairs(BOOKS) do
        local f = _G[name]
        if f and f:IsShown() then return true end
    end
    return false
end

local function RefreshRanks()
    if not sheet or not sheet:IsShown() then return end
    local ok, best = false, nil
    if BookOpen() then ok, best = pcall(BookRanks) end
    for _, s in ipairs(sheet.slots) do
        local higher
        if ok and best and s.kind == "spell" then
            local r = RankOf(s.rid)
            local top = r and best[SpellName(s.rid)]
            if top and top > r then higher = top end
        end
        s.higher = higher
        s.rankWarn:SetShown(higher ~= nil)
    end
end

-- Zauberbuch auf/zu: Haken an beide Fenster, sobald es sie gibt (das neue laedt erst bei Bedarf)
local hooked = {}
local function HookBooks()
    for _, name in ipairs(BOOKS) do
        local f = _G[name]
        if f and not hooked[name] then
            hooked[name] = true
            f:HookScript("OnShow", RefreshRanks)
            f:HookScript("OnHide", RefreshRanks)
        end
    end
end

local function RefreshClickSheet()
    if not sheet or not sheet:IsShown() then return end
    local db = ClickDB()
    -- Feind: nur die Belegung der aktuellen Form (keine Vererbung aus der Normalgestalt)
    local formSet = db.forms[HarmForm()]
    for _, s in ipairs(sheet.slots) do
        local b
        if IsReserved(s.mod, s.k) then
            b = nil
        elseif not s.harm then
            b = db.bind[s.id]
        else
            b = formSet and formSet[s.id]
        end
        s.b = b
        s.kind, s.rid = Resolve(b)
        local icon = BindingIcon(b)
        s.icon:SetTexture(icon or nil)
        s.icon:SetShown(icon ~= nil)
        MsqEmpty(s)
        ApplyCast(s)
    end
    local form = FormName()
    sheet.wins[1].title:SetText(form and ("Feind: " .. form) or "Feind")
    -- gehaltener Modifier (Alt vor Strg vor Shift)
    local held = IsAltKeyDown() and 4 or IsControlKeyDown() and 3 or IsShiftKeyDown() and 2 or 1
    for block = 0, 1 do
        for c, col in ipairs(sheet.wins[block].cols) do
            local on = c == held
            col.frame:SetAlpha(on and 1 or 0)
            col.label:SetTextColor(on and 1 or 0.6, on and 0.82 or 0.6, on and 0 or 0.6)
        end
    end
    RefreshRange()
    RefreshUsable()
    RefreshCooldowns()
    RefreshActive()
    RefreshCounts()
    RefreshRanks()
end

------------------------------------------------------------------------
-- Build
------------------------------------------------------------------------
-- x einer Spalte im Fenster
local function ColX(c)
    return 6 + ROW_W + (c - 1) * (ICON + GAP)
end

-- y (Oberkante) einer Zeile im Fenster
local function RowY(r)
    return TOP - (r - 1) * (ICON + GAP)
end

-- Goldener Strich (LINE_H) ueber und unter der Spalte des gehaltenen Modifiers, so breit wie die Spalte
local LINE_H = 1
local function GoldLines(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent) -- gueltiges Rechteck; die Striche haengen am Fenster (Layout)
    f.top = f:CreateTexture(nil, "OVERLAY")
    f.bot = f:CreateTexture(nil, "OVERLAY")
    for _, t in ipairs({ f.top, f.bot }) do t:SetColorTexture(1, 0.82, 0, 1) end
    f:SetAlpha(0)
    return f
end

-- Goldene Striche ausserhalb der Spalte: direkt ueber dem obersten und unter dem untersten Feld.
-- Mit Masque an der Aussenkante des Skin-Rahmens (Normal-Textur; Simplicity z. B. 42 px bei 36 px Icon),
-- sonst lagen sie auf dem Rahmen; ohne Masque an der Feldkante. Nach Layout und Skin-Wechsel.
local function PlaceGoldLines()
    if not sheet then return end
    for _, s in ipairs(sheet.slots) do
        if s.row == 1 or s.row == #ROWS then
            local lines = sheet.wins[s.harm and 1 or 0].cols[s.col].frame
            local edge = msqGroup and MSQ.GetNormal and MSQ:GetNormal(s) or s
            local t = s.row == 1 and lines.top or lines.bot
            -- die Rahmen-Textur hat aussen einen durchsichtigen Saum (Simplicity: 1 von 42): um ihn nach
            -- innen, mindestens 1 Bildschirmpixel; ohne Masque kein Saum
            local d = msqGroup and ICON / 36 or 0
            local m = msqGroup and 1 or 0
            local point = PixelUtil and PixelUtil.SetPoint or function(r, p1, rel, p2, x, y) r:SetPoint(p1, rel, p2, x, y) end
            t:ClearAllPoints()
            if t == lines.top then
                point(t, "BOTTOMLEFT", edge, "TOPLEFT", d, -d, m, m)
                point(t, "BOTTOMRIGHT", edge, "TOPRIGHT", -d, -d, m, m)
            else
                point(t, "TOPLEFT", edge, "BOTTOMLEFT", d, d, m, m)
                point(t, "TOPRIGHT", edge, "BOTTOMRIGHT", -d, d, m, m)
            end
            -- PixelUtil: auf echte Bildschirmpixel einrasten, sonst verschwimmt der duenne Strich
            if PixelUtil then PixelUtil.SetHeight(t, LINE_H) else t:SetHeight(LINE_H) end
        end
    end
end

-- Groesse und Lage aller Teile nach ICON (beim Aufbau und wenn sich der Faktor aendert)
local function Layout()
    for block = 0, 1 do
        local win = sheet.wins[block]
        win:SetSize(ColX(#MODS) + ICON + 6, -RowY(#ROWS) + ICON + 6)
        win.title:ClearAllPoints()
        win.title:SetPoint("TOPLEFT", ColX(1), -4)
        for c, col in ipairs(win.cols) do
            local x = ColX(c)
            col.label:ClearAllPoints()
            col.label:SetPoint("BOTTOM", win, "TOPLEFT", x + ICON / 2, TOP - 2)
        end
        for r, fs in ipairs(win.rowLabels) do
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", win, "TOPLEFT", 6, RowY(r) - ICON / 2)
        end
    end
    for _, s in ipairs(sheet.slots) do
        s:SetSize(ICON, ICON)
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", ColX(s.col), RowY(s.row))
    end
    if msqGroup then msqGroup:ReSkin(); MsqEmptyAll() end -- Masque richtet sich nach der Feldgroesse
    PlaceGoldLines()
end


-- Ein Fenster: block 0 = Freund, 1 = Feind. Ohne gespeicherte Position steht Feind rechts neben Freund.
local function BuildWindow(block)
    local win = CreateFrame("Frame", block == 0 and "SlimFrames_ClickSheet" or "SlimFrames_ClickSheetHarm",
        sheet, "BackdropTemplate")
    win.block = block
    win.unit = "player" -- fuer die Verletzt-Regel beim Ausblenden (SetFadeAlpha, Core.lua)
    win:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    win:SetMovable(true); win:EnableMouse(true); win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", StartMove)
    win:SetScript("OnDragStop", StopMove)
    local pos = ClickDB()[WIN_POS[block]]
    if pos then win:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    elseif block == 0 then win:SetPoint("LEFT", UIParent, "LEFT", 20, 0)
    else win:SetPoint("TOPLEFT", sheet.wins[0], "TOPRIGHT", 10, 0) end

    win.title = Chrome(Label(win, block == 0 and "Freund" or "Feind", 10))
    if block == 0 then win.title:SetTextColor(0.4, 1, 0.4) else win.title:SetTextColor(1, 0.35, 0.35) end

    -- Spalten: Kopf + goldene Striche oben und unten (solange der Modifier gehalten wird)
    win.cols = {}
    for c = 1, #MODS do
        win.cols[c] = { label = Chrome(Label(win, MOD_SHORT[c], 8)), frame = GoldLines(win) }
    end

    -- Zeilen: Tastenname + Felder
    win.rowLabels = {}
    for r, k in ipairs(ROWS) do
        win.rowLabels[r] = Chrome(Label(win, k.label, 10))
        for c, mod in ipairs(MODS) do
            local s = CreateSlot(win, mod, k, block == 1)
            s.col, s.row = c, r
            sheet.slots[#sheet.slots + 1] = s
        end
    end
    return win
end

-- Ausblenden wie Player/Pet: Regeln in UpdatePlayerVisibility (Core.lua); win.hover setzt der Hub-OnUpdate.
-- inCombat nil = InCombatLockdown() (bei PLAYER_REGEN_DISABLED ist der Lockdown noch nicht aktiv)
local function UpdateSheetFade(inCombat, instant)
    if not sheet then return end
    if inCombat == nil then inCombat = InCombatLockdown() end
    for block = 0, 1 do
        local win = sheet.wins[block]
        if S.unlocked or S.testMode then
            FadeTo(win, 1, 0)
        else
            UpdatePlayerVisibility(win, inCombat, instant)
        end
    end
end

-- Maus ueber einem Fenster oder Test-/Verschiebemodus an/aus? Dann neu ausblenden.
-- IsMouseOver statt OnEnter: die Felder fangen die Maus, und fixiert klickt der Hintergrund durch.
local function CheckSheetHover()
    local mode = (S.unlocked or S.testMode) and true or false
    local changed = mode ~= sheet.fadeMode
    sheet.fadeMode = mode
    for block = 0, 1 do
        local win = sheet.wins[block]
        local over = win:IsShown() and win:IsMouseOver() or false -- (globales MouseIsOver gibt es hier nicht)
        if over ~= (win.hover or false) then
            win.hover = over
            changed = true
        end
    end
    if changed then UpdateSheetFade() end
end

local function Build()
    -- Hub: unsichtbar, traegt die Ereignisse und blendet beide Fenster gemeinsam ein/aus
    sheet = CreateFrame("Frame", nil, UIParent)
    sheet:SetAllPoints(UIParent) -- gueltiges Rechteck; faengt keine Maus (EnableMouse aus)
    sheet.chrome, sheet.slots, sheet.wins = {}, {}, {}
    sheet.wins[0] = BuildWindow(0)
    sheet.wins[1] = BuildWindow(1)

    -- Ereignisse nur, solange der Zettel sichtbar ist: FULL baut alles neu, ONLY nur einen Teil
    local FULL = { "MODIFIER_STATE_CHANGED", "UPDATE_SHAPESHIFT_FORM", "UPDATE_MACROS",
                   "GET_ITEM_INFO_RECEIVED", "SPELLS_CHANGED" }
    local ONLY = {
        SPELL_UPDATE_USABLE = RefreshUsable, UNIT_POWER_FREQUENT = RefreshUsable,
        SPELL_UPDATE_COOLDOWN = RefreshCooldowns, ACTIONBAR_UPDATE_COOLDOWN = RefreshCooldowns,
        BAG_UPDATE_COOLDOWN = RefreshCooldowns,
        CURRENT_SPELL_CAST_CHANGED = RefreshActive, START_AUTOREPEAT_SPELL = RefreshActive,
        STOP_AUTOREPEAT_SPELL = RefreshActive, PLAYER_ENTER_COMBAT = RefreshActive,
        PLAYER_LEAVE_COMBAT = RefreshActive,
        PLAYER_TARGET_CHANGED = function() RefreshRange(); UpdateSheetFade() end,
        BAG_UPDATE_DELAYED = RefreshCounts,
        -- Ausblenden wie Player/Pet
        PLAYER_REGEN_DISABLED = function() UpdateSheetFade(true) end,
        PLAYER_REGEN_ENABLED = function() RefreshClickSheet(); UpdateSheetFade(false) end, -- Attribute nachholen
        PLAYER_UPDATE_RESTING = function() UpdateSheetFade() end,
        UNIT_HEALTH = function() UpdateSheetFade() end, -- verletzt/voll
        UNIT_MAXHEALTH = function() UpdateSheetFade() end,
    }
    local UNIT_ONLY = { UNIT_POWER_FREQUENT = true, UNIT_HEALTH = true, UNIT_MAXHEALTH = true } -- nur "player"
    sheet:SetScript("OnEvent", function(_, event)
        local fn = ONLY[event]
        if fn then fn() else RefreshClickSheet() end
    end)
    -- Reichweite aendert sich ohne Ereignis (Laufen): gedrosselt nachsehen
    local elapsed = 0
    sheet:SetScript("OnUpdate", function(_, dt)
        CheckSheetHover() -- jedes Bild: Mouseover soll sofort einblenden
        elapsed = elapsed + dt
        if elapsed < RANGE_INTERVAL then return end
        elapsed = 0
        RefreshRange()
    end)
    sheet:SetScript("OnShow", function(self)
        -- pcall: nicht jedes Ereignis gibt es in jedem Client
        for _, event in ipairs(FULL) do pcall(self.RegisterEvent, self, event) end
        for event in pairs(ONLY) do
            if UNIT_ONLY[event] then
                pcall(self.RegisterUnitEvent, self, event, "player")
            else
                pcall(self.RegisterEvent, self, event)
            end
        end
        RefreshClickSheet()
        UpdateSheetFade(nil, true)
    end)
    sheet:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    sheet:Hide()
    -- neuer Skin in /masque macht den Rahmen wieder sichtbar: danach leere Felder erneut ausblenden
    if msqGroup then
        msqGroup:RegisterCallback(function() C_Timer.After(0, function() MsqEmptyAll(); PlaceGoldLines() end) end)
    end
end

------------------------------------------------------------------------
-- Toggle/Setup
------------------------------------------------------------------------
-- Jedes Fenster einzeln an/aus (block 0 = Freund, 1 = Feind); der Hub ist sichtbar, solange eins an ist
local function IsClickSheetShown(block)
    local db = ClickDB()
    return sheet ~= nil and db ~= nil and db[WIN_SHOWN[block]] == true
end

local function ApplyShown()
    local any = false
    for block = 0, 1 do
        local on = IsClickSheetShown(block)
        sheet.wins[block]:SetShown(on)
        any = any or on
    end
    sheet:SetShown(any)
    UpdateSheetFade(nil, true)
end

local function SetClickSheetShown(block, show)
    if not sheet or not NotInCombat() then return end
    ClickDB()[WIN_SHOWN[block]] = show or nil
    ApplyShown()
end

-- /slim spick: ist eins an, beide aus; sonst beide an
local function ToggleClickSheet()
    if not sheet or not NotInCombat() then return end
    local show = not (IsClickSheetShown(0) or IsClickSheetShown(1))
    local db = ClickDB()
    db[WIN_SHOWN[0]], db[WIN_SHOWN[1]] = show or nil, show or nil
    ApplyShown()
end

-- Fixiert: nur Icons + goldene Spaltenstriche, Hintergrund klickt durch; sonst voller Zettel
local function ApplyLock()
    local locked = Locked()
    for _, r in ipairs(sheet.chrome) do r:SetShown(not locked) end
    MsqEmptyAll()
    for block = 0, 1 do
        local win = sheet.wins[block]
        win:SetBackdropColor(0.05, 0.05, 0.07, locked and 0 or 0.85)
        win:SetBackdropBorderColor(0, 0, 0, locked and 0 or 1)
        win:EnableMouse(not locked) -- Felder bleiben bedienbar (Tooltip, Belegen)
    end
end

local function SetClickSheetLocked(locked)
    if not sheet or not NotInCombat() then return end
    ClickDB().sheetLocked = locked or nil
    ApplyLock()
end

-- Faktor fuer die Icongroesse (0.1 .. 2)
local function GetClickSheetScale()
    local db = ClickDB()
    return db and db.sheetScale or 1
end

-- Abklingzahlen ab welchem Icon-Faktor (0.1 .. 2)
local function GetClickSheetCdFrom()
    local db = ClickDB()
    return db and db.sheetCdFrom or CD_FROM
end

-- Zahlen an/aus je nach Faktor, Schrift passend zu ICON (etwa halbe Feldhoehe, mit Kontur)
local function ApplyCdNumbers()
    local show = GetClickSheetScale() >= GetClickSheetCdFrom() - 0.001 -- Regler-Schritte sind Kommazahlen
    cdFont:SetFont(FONT, math.max(6, math.floor(ICON * 0.45 + 0.5)), "OUTLINE")
    for _, s in ipairs(sheet.slots) do
        if s.cd.SetHideCountdownNumbers then s.cd:SetHideCountdownNumbers(not show) end
    end
end

local function SetClickSheetCdFrom(f)
    if not sheet then return end
    ClickDB().sheetCdFrom = f ~= CD_FROM and f or nil
    ApplyCdNumbers()
end

-- Abstand zwischen den Feldern in px (-1 .. 5; negativ = Rahmen ueberlappen)
local function GetClickSheetGap()
    local db = ClickDB()
    return db and db.sheetGap or 0
end

local function SetClickSheetGap(v)
    if not sheet or InCombatLockdown() then return end -- Schieberegler: ohne Meldung je Schritt
    ClickDB().sheetGap = v ~= 0 and v or nil
    GAP = v
    Layout()
end

local function SetClickSheetScale(f)
    if not sheet or InCombatLockdown() then return end -- Schieberegler: ohne Meldung je Schritt
    ClickDB().sheetScale = f ~= 1 and f or nil
    ICON = math.max(1, math.floor(ICON_BASE * f + 0.5))
    Layout()
    ApplyCdNumbers()
end

local function SetupClickSheet()
    local db = ClickDB()
    db.sheetHarmLeft = nil -- alte Option "Feind links" (jetzt zwei Fenster)
    if db.sheet then db.sheetFriend, db.sheetHarm = true, true end -- alte Option "Spickzettel" (beide)
    db.sheet = nil
    Build()
    GAP = GetClickSheetGap()
    SetClickSheetScale(GetClickSheetScale())
    ApplyLock()
    ApplyShown()
    HookBooks()
    local watch = CreateFrame("Frame")
    watch:RegisterEvent("ADDON_LOADED") -- Zauberbuch-Fenster, das erst bei Bedarf laedt
    watch:SetScript("OnEvent", HookBooks)
end

-- fuer die anderen Dateien
ns.SetupClickSheet = SetupClickSheet
ns.ToggleClickSheet = ToggleClickSheet
ns.IsClickSheetShown = IsClickSheetShown
ns.SetClickSheetShown = SetClickSheetShown
ns.IsClickSheetLocked = Locked
ns.SetClickSheetLocked = SetClickSheetLocked
ns.GetClickSheetScale = GetClickSheetScale
ns.SetClickSheetScale = SetClickSheetScale
ns.GetClickSheetGap = GetClickSheetGap
ns.SetClickSheetGap = SetClickSheetGap
ns.GetClickSheetCdFrom = GetClickSheetCdFrom
ns.SetClickSheetCdFrom = SetClickSheetCdFrom
ns.RefreshClickSheet = RefreshClickSheet
