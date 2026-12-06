-- SlimFrames: Spickzettel der Klick-Zauber (/slim spick)
--   Kleines, verschiebbares Fenster: Zeile je Taste (vorerst nur Oben vorn/hinten, Seite vorn: SHOWN), Spalte je Modifier, zwei Bloecke
--   Freund und Feind (Feind in der aktuellen Form: eigene Form-Belegung, sonst "Alle").
--   Feste Felder als Buchstabe (Z = Ziel, M = Menue, A = Autolaufen), die Spalte des gehaltenen
--   Modifiers ist hervorgehoben. Felder wie auf der Aktionsleiste (RefreshUsable/RefreshCooldowns/
--   RefreshActive/RefreshRange): grau = nicht nutzbar, blau = zu wenig Mana, rot = Feind-Feld ausser
--   Reichweite des Ziels, Abklingzeit inkl. GCD, gelber Rahmen solange aktiv (Autoangriff, Form,
--   vorgemerkter Zauber), Anzahl bei Gegenstaenden. Makros zaehlen als ihr Zauber/Gegenstand.
--   Belegen: hineinziehen oder mit Zauber am Cursor anklicken = belegen (tauscht),
--   herausziehen = aufnehmen, Rechtsklick = leeren. Feind-Felder schreiben in die aktuelle Form
--   (Normalgestalt = "Alle"); geerbte Felder aus "Alle" werden in einer Form nicht geleert.
--   Symbol ueberfahren zeigt den Tooltip, Ziehen am Hintergrund verschiebt.
--   Sichtbarkeit und Position je Charakter (SlimFramesCharDB: sheet, sheetPos).
--   Fixiert (SlimFramesCharDB: sheetLocked): nur Icons und goldener Spaltenrahmen, kein Hintergrund,
--   keine Beschriftung, nicht verschiebbar (der Hintergrund klickt durch). Wie Bartender fixiert:
--   herausziehen nur mit Shift, hineinziehen geht immer, Rechtsklick leert nicht; Tooltip bleibt.
--   SetupClickSheet() nach SetupClickCast, ToggleClickSheet() (/slim spick),
--   IsClickSheetShown/SetClickSheetShown, IsClickSheetLocked/SetClickSheetLocked,
--   IsClickSheetHarmLeft/SetClickSheetHarmLeft (Feind-Block links, sheetHarmLeft),
--   GetClickSheetScale/SetClickSheetScale (Icongroesse als Faktor; Optionen, Config.lua),
--   RefreshClickSheet() ruft ClickCast.lua nach jeder Aenderung (ueber ns, wird spaeter geladen)
--
-- Inhalt: Hilfen (Label, FormName) - Felder (Locked, SlotOnEnter, Belegen: Target/Drop/Take/Clear, Chrome, CreateSlot) - Zustand wie Aktionsleiste
--   (Resolve, UsableRaw, RefreshUsable, RefreshCooldowns, RefreshActive, RefreshRange, RefreshCounts) - Refresh -
--   Layout (Groesse/Lage nach ICON), Build (Aufbau, Ereignisse nur solange sichtbar) - Toggle/Setup/Optionen (ApplyLock, Scale)

local ADDON, ns = ...
local FLAT, FONT = ns.FLAT, ns.FONT -- Core.lua
local MODS, KEYS, SlotId = ns.ClickMods, ns.ClickKeys, ns.ClickSlotId -- ClickCast.lua
local IsReserved, RESERVED = ns.ClickIsReserved, ns.ClickReserved -- ClickCast.lua
local BindingIcon, SpellName, ClickDB = ns.ClickBindingIcon, ns.ClickSpellName, ns.ClickDB -- ClickCast.lua
local SetSpellTooltip = ns.ClickSetSpellTooltip -- ClickCast.lua
local SetClickBinding, DropCursor = ns.SetClickBinding, ns.ClickDropCursor -- ClickCast.lua
local PickupBinding, VoidHint = ns.ClickPickupBinding, ns.ClickVoidHint -- ClickCast.lua

-- Vorerst nur diese Tasten im Zettel (Links, Rechts, Seite hinten, Mitte bleiben weg);
-- Reihenfolge wie in KEYS
local SHOWN = { PageUp = true, PageDown = true, ["5"] = true }
local ROWS = {}
for _, k in ipairs(KEYS) do
    if SHOWN[k.key] then ROWS[#ROWS + 1] = k end
end

-- Standardgroesse der Aktionsleiste. Zeilen ohne Abstand; zwischen den Spalten 2 px fuer den
-- goldenen Rahmen (1 px) um die ganze Spalte des gehaltenen Modifiers
local ICON_BASE, GAP = 36, 2
local ICON = ICON_BASE -- aktuelle Feldgroesse = ICON_BASE * Faktor (SlimFramesCharDB: sheetScale)
local ROW_W = 70        -- Breite der Tastennamen
local BLOCK_GAP = 10    -- Abstand zwischen Freund und Feind
local TOP = -32         -- erste Zeile unter Titel und Modifier-Namen
local MOD_SHORT = { "-", "Sh", "Strg", "Alt" } -- Spaltenkoepfe, Reihenfolge wie MODS
local SHORT = { ["1"] = "Z", ["2"] = "M", ["4"] = "A" } -- feste Felder: Ziel, Menue, Autolaufen

local RANGE_INTERVAL = 0.2 -- Sekunden zwischen Reichweiten-Pruefungen

local sheet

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
    local form = GetShapeshiftForm() or 0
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
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if IsReserved(self.mod, self.k) then GameTooltip:SetText("Fest: " .. RESERVED[self.k.key])
    elseif b and b.kind == "spell" then SetSpellTooltip(b.id)
    elseif b and b.kind == "item" then GameTooltip:SetItemByID(b.id)
    elseif b then GameTooltip:SetText(b.name) GameTooltip:AddLine("Makro", 1, 1, 1)
    else GameTooltip:SetText("frei", 0.6, 0.6, 0.6) end
    local form = FormName()
    GameTooltip:AddLine(self.mod.label .. " + " .. self.k.label .. (not self.harm and " (Freund)"
        or form and (" (Feind in " .. form .. ")") or " (Feind, alle Formen)"), 0.6, 0.6, 0.6)
    local void = self.harm and VoidHint(self.mod, self.k, self.id)
    if void then GameTooltip:AddLine(void, 1, 0.82, 0) end
    if self.inherited then
        GameTooltip:AddLine("Geerbt aus \"Alle\" - hineinziehen belegt nur diese Form,", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("leeren in Normalgestalt", 0.6, 0.6, 0.6)
    end
    if not IsReserved(self.mod, self.k) then
        if Locked() then
            GameTooltip:AddLine("Fixiert: hineinziehen = belegen, Shift + herausziehen = aufnehmen", 0.6, 0.6, 0.6)
        else
            GameTooltip:AddLine("Hineinziehen = belegen, Rechtsklick = leeren", 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:Show()
end

-- Wohin schreibt ein Feld? Freund: Grundbelegung; Feind: aktuelle Form (Normalgestalt = "Alle")
local function Target(s)
    return s.harm, GetShapeshiftForm() or 0, s.id
end

-- Eigene Belegung des Felds (nicht die geerbte aus "Alle")
local function Own(s)
    return not s.inherited and s.b or nil
end

local function Drop(s)
    if IsReserved(s.mod, s.k) then return end
    local harm, form, id = Target(s)
    DropCursor(harm, form, id, Own(s)) -- tauscht wie auf der Aktionsleiste
end

-- Herausziehen: eigene Belegung aufnehmen und leeren; geerbte nur aufnehmen (Kopie)
-- Fixiert nur mit Shift (wie Bartender)
local function Take(s)
    if IsReserved(s.mod, s.k) or not s.b then return end
    if Locked() and not IsShiftKeyDown() then return end
    local b = s.b
    if s.inherited then PickupBinding(b) return end
    local harm, form, id = Target(s)
    if SetClickBinding(harm, form, id, nil) then PickupBinding(b) end
end

local function Clear(s)
    if Locked() or IsReserved(s.mod, s.k) or not Own(s) then return end
    SetClickBinding(Target(s)) -- ohne Bindung = leeren
end

local function StartMove() sheet:StartMoving() end
local function StopMove()
    sheet:StopMovingOrSizing()
    local p, _, rp, x, y = sheet:GetPoint()
    ClickDB().sheetPos = { p, rp, x, y }
end

-- Teil, der im fixierten Zettel verschwindet (Beschriftung, Feld-Hintergrund)
local function Chrome(region)
    sheet.chrome[#sheet.chrome + 1] = region
    return region
end

local function CreateSlot(mod, k, harm)
    local s = CreateFrame("Frame", nil, sheet)
    s.mod, s.k, s.harm, s.id = mod, k, harm, SlotId(mod, k)
    local bg = Chrome(s:CreateTexture(nil, "BACKGROUND"))
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.8)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetAllPoints() -- volle Feldgroesse, ohne Rand
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- Abklingzeit (inkl. GCD), ohne Zahlen: dafuer sind die Felder zu klein
    s.cd = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
    s.cd:SetAllPoints(s.icon)
    s.cd:SetDrawEdge(false)
    if s.cd.SetHideCountdownNumbers then s.cd:SetHideCountdownNumbers(true) end
    -- gelber Rahmen solange aktiv, wie das "checked" der Aktionsleiste
    s.active = s:CreateTexture(nil, "OVERLAY")
    s.active:SetAllPoints()
    s.active:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    s.active:SetBlendMode("ADD")
    s.active:Hide()
    -- Anzahl (Gegenstaende), ueber der Abklingzeit
    local over = CreateFrame("Frame", nil, s)
    over:SetAllPoints()
    over:SetFrameLevel(s.cd:GetFrameLevel() + 1)
    s.count = Label(over, "", 8)
    s.count:SetPoint("BOTTOMRIGHT", 0, 1)
    if IsReserved(mod, k) then
        local t = Chrome(Label(s, SHORT[k.key] or "?", 10))
        t:SetPoint("CENTER")
        t:SetTextColor(0.5, 0.5, 0.5)
    end
    s:EnableMouse(true)
    s:RegisterForDrag("LeftButton")
    s:SetScript("OnDragStart", Take)
    s:SetScript("OnReceiveDrag", Drop)
    s:SetScript("OnMouseUp", function(self, button)
        if not self:IsMouseOver() then return end
        if GetCursorInfo() then Drop(self)
        elseif button == "RightButton" then Clear(self) end
    end)
    s:SetScript("OnEnter", SlotOnEnter)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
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

local function RefreshClickSheet()
    if not sheet or not sheet:IsShown() then return end
    local db = ClickDB()
    -- Feind: eigene Belegung der aktuellen Form, sonst die aus "Alle" (geerbt)
    local formSet = db.forms[GetShapeshiftForm() or 0]
    for _, s in ipairs(sheet.slots) do
        local b, inherited
        if IsReserved(s.mod, s.k) then
            b = nil
        elseif not s.harm then
            b = db.bind[s.id]
        else
            b = formSet and formSet[s.id]
            if not b then
                b = db.forms[0][s.id]
                inherited = b ~= nil and formSet ~= db.forms[0]
            end
        end
        s.b, s.inherited = b, inherited or false
        s.kind, s.rid = Resolve(b)
        local icon = BindingIcon(b)
        s.icon:SetTexture(icon or nil)
        s.icon:SetShown(icon ~= nil)
    end
    local form = FormName()
    sheet.harmTitle:SetText(form and ("Feind: " .. form) or "Feind")
    -- gehaltener Modifier (Alt vor Strg vor Shift)
    local held = IsAltKeyDown() and 4 or IsControlKeyDown() and 3 or IsShiftKeyDown() and 2 or 1
    for c, col in ipairs(sheet.cols) do
        local on = c == held
        for _, t in ipairs(col.bg) do t:SetAlpha(on and 1 or 0) end
        for _, fs in ipairs(col.labels) do fs:SetTextColor(on and 1 or 0.6, on and 0.82 or 0.6, on and 0 or 0.6) end
    end
    RefreshRange()
    RefreshUsable()
    RefreshCooldowns()
    RefreshActive()
    RefreshCounts()
end

------------------------------------------------------------------------
-- Build
------------------------------------------------------------------------
-- Feind-Block links statt rechts? (SlimFramesCharDB: sheetHarmLeft)
local function HarmLeft()
    local db = ClickDB()
    return db ~= nil and db.sheetHarmLeft == true
end

-- x einer Spalte; block 0 = Freund, 1 = Feind (bei "Feind links" getauscht)
local function ColX(block, c)
    if HarmLeft() then block = 1 - block end
    return 6 + ROW_W + block * (#MODS * (ICON + GAP) + BLOCK_GAP) + (c - 1) * (ICON + GAP)
end

-- Groesse und Lage aller Teile nach ICON (beim Aufbau und wenn sich der Faktor aendert)
local function Layout()
    sheet:SetSize(math.max(ColX(0, #MODS), ColX(1, #MODS)) + ICON + 6, -TOP + #ROWS * ICON + 6)
    sheet.friendTitle:ClearAllPoints()
    sheet.harmTitle:ClearAllPoints()
    sheet.friendTitle:SetPoint("TOPLEFT", ColX(0, 1), -4)
    sheet.harmTitle:SetPoint("TOPLEFT", ColX(1, 1), -4)
    for c, col in ipairs(sheet.cols) do
        for block = 0, 1 do
            local x = ColX(block, c)
            local fs, bg = col.labels[block + 1], col.bg[block + 1]
            fs:ClearAllPoints()
            fs:SetPoint("BOTTOM", sheet, "TOPLEFT", x + ICON / 2, TOP - 2)
            -- Rahmen 1 px ausserhalb der Spalte
            bg:ClearAllPoints()
            bg:SetPoint("TOPLEFT", x - 1, TOP + 1)
            bg:SetSize(ICON + 2, #ROWS * ICON + 2)
        end
    end
    for r, fs in ipairs(sheet.rowLabels) do
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", sheet, "TOPLEFT", 6, TOP - (r - 1) * ICON - ICON / 2)
    end
    for _, s in ipairs(sheet.slots) do
        s:SetSize(ICON, ICON)
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", ColX(s.block, s.col), TOP - (s.row - 1) * ICON)
    end
end

local function Build()
    sheet = CreateFrame("Frame", "SlimFrames_ClickSheet", UIParent, "BackdropTemplate")
    sheet:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    sheet:SetBackdropColor(0.05, 0.05, 0.07, 0.85)
    sheet:SetBackdropBorderColor(0, 0, 0, 1)
    sheet:SetMovable(true); sheet:EnableMouse(true); sheet:SetClampedToScreen(true)
    sheet:RegisterForDrag("LeftButton")
    sheet:SetScript("OnDragStart", StartMove)
    sheet:SetScript("OnDragStop", StopMove)
    sheet.chrome = {}
    local pos = ClickDB().sheetPos
    if pos then sheet:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else sheet:SetPoint("LEFT", 20, 0) end

    -- Titel je Block
    sheet.friendTitle = Chrome(Label(sheet, "Freund", 10))
    sheet.friendTitle:SetTextColor(0.4, 1, 0.4)
    sheet.harmTitle = Chrome(Label(sheet, "Feind", 10))
    sheet.harmTitle:SetTextColor(1, 0.35, 0.35)

    -- Spalten: Kopf + Hintergrund (hervorgehoben, solange der Modifier gehalten wird)
    sheet.cols = {}
    for c = 1, #MODS do
        local col = { bg = {}, labels = {} }
        for block = 0, 1 do
            col.labels[block + 1] = Chrome(Label(sheet, MOD_SHORT[c], 8))
            -- goldener Rahmen aus vier 1-px-Kanten (keine Flaeche: leere Felder bleiben leer)
            local bg = CreateFrame("Frame", nil, sheet)
            for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
                                 { "TOPLEFT", "BOTTOMLEFT", "w" }, { "TOPRIGHT", "BOTTOMRIGHT", "w" } }) do
                local t = bg:CreateTexture(nil, "OVERLAY")
                t:SetColorTexture(1, 0.82, 0, 0.9)
                t:SetPoint(e[1]); t:SetPoint(e[2])
                if e[3] == "h" then t:SetHeight(1) else t:SetWidth(1) end
            end
            bg:SetAlpha(0)
            col.bg[block + 1] = bg
        end
        sheet.cols[c] = col
    end

    -- Zeilen: Tastenname + Felder fuer Freund und Feind
    sheet.slots, sheet.rowLabels = {}, {}
    for r, k in ipairs(ROWS) do
        sheet.rowLabels[r] = Chrome(Label(sheet, k.label, 10))
        for block = 0, 1 do
            for c, mod in ipairs(MODS) do
                local s = CreateSlot(mod, k, block == 1)
                s.block, s.col, s.row = block, c, r
                sheet.slots[#sheet.slots + 1] = s
            end
        end
    end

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
        PLAYER_TARGET_CHANGED = RefreshRange, BAG_UPDATE_DELAYED = RefreshCounts,
    }
    sheet:SetScript("OnEvent", function(_, event)
        local fn = ONLY[event]
        if fn then fn() else RefreshClickSheet() end
    end)
    -- Reichweite aendert sich ohne Ereignis (Laufen): gedrosselt nachsehen
    local elapsed = 0
    sheet:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < RANGE_INTERVAL then return end
        elapsed = 0
        RefreshRange()
    end)
    sheet:SetScript("OnShow", function(self)
        -- pcall: nicht jedes Ereignis gibt es in jedem Client
        for _, event in ipairs(FULL) do pcall(self.RegisterEvent, self, event) end
        for event in pairs(ONLY) do
            if event ~= "UNIT_POWER_FREQUENT" then pcall(self.RegisterEvent, self, event) end
        end
        self:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
        RefreshClickSheet()
    end)
    sheet:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    sheet:Hide()
end

------------------------------------------------------------------------
-- Toggle/Setup
------------------------------------------------------------------------
local function IsClickSheetShown()
    return sheet ~= nil and sheet:IsShown()
end

local function SetClickSheetShown(show)
    if not sheet then return end
    sheet:SetShown(show)
    ClickDB().sheet = show or nil
end

local function ToggleClickSheet()
    SetClickSheetShown(not IsClickSheetShown())
end

-- Fixiert: nur Icons + goldener Rahmen, Hintergrund klickt durch; sonst voller Zettel
local function ApplyLock()
    local locked = Locked()
    for _, r in ipairs(sheet.chrome) do r:SetShown(not locked) end
    sheet:SetBackdropColor(0.05, 0.05, 0.07, locked and 0 or 0.85)
    sheet:SetBackdropBorderColor(0, 0, 0, locked and 0 or 1)
    sheet:EnableMouse(not locked) -- Felder bleiben bedienbar (Tooltip, Belegen)
end

local function SetClickSheetLocked(locked)
    if not sheet then return end
    ClickDB().sheetLocked = locked or nil
    ApplyLock()
end

local function SetClickSheetHarmLeft(on)
    if not sheet then return end
    ClickDB().sheetHarmLeft = on or nil
    Layout()
end

-- Faktor fuer die Icongroesse (0.1 .. 2)
local function GetClickSheetScale()
    local db = ClickDB()
    return db and db.sheetScale or 1
end

local function SetClickSheetScale(f)
    if not sheet then return end
    ClickDB().sheetScale = f ~= 1 and f or nil
    ICON = math.max(1, math.floor(ICON_BASE * f + 0.5))
    Layout()
end

local function SetupClickSheet()
    Build()
    SetClickSheetScale(GetClickSheetScale())
    ApplyLock()
    if ClickDB().sheet then sheet:Show() end
end

-- fuer die anderen Dateien
ns.SetupClickSheet = SetupClickSheet
ns.ToggleClickSheet = ToggleClickSheet
ns.IsClickSheetShown = IsClickSheetShown
ns.SetClickSheetShown = SetClickSheetShown
ns.IsClickSheetLocked = Locked
ns.SetClickSheetLocked = SetClickSheetLocked
ns.IsClickSheetHarmLeft = HarmLeft
ns.SetClickSheetHarmLeft = SetClickSheetHarmLeft
ns.GetClickSheetScale = GetClickSheetScale
ns.SetClickSheetScale = SetClickSheetScale
ns.RefreshClickSheet = RefreshClickSheet
