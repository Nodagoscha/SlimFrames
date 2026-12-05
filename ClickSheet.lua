-- SlimFrames: Spickzettel der Klick-Zauber (/slim spick)
--   Kleines, verschiebbares Fenster: Zeile je Taste (vorerst nur Oben vorn/hinten, Seite vorn: SHOWN), Spalte je Modifier, zwei Bloecke
--   Freund und Feind (Feind in der aktuellen Form: eigene Form-Belegung, sonst "Alle").
--   Feste Felder als Buchstabe (Z = Ziel, M = Menue, A = Autolaufen), die Spalte des gehaltenen
--   Modifiers ist hervorgehoben. Faehigkeiten, fuer die die Ressource nicht reicht (oder die
--   Form nicht passt), sind ausgegraut wie auf der Aktionsleiste (RefreshUsable). Symbol ueberfahren zeigt den Tooltip, Ziehen verschiebt.
--   Sichtbarkeit und Position je Charakter (SlimFramesCharDB: sheet, sheetPos).
--   SetupClickSheet() nach SetupClickCast, ToggleClickSheet() (/slim spick),
--   RefreshClickSheet() ruft ClickCast.lua nach jeder Aenderung (ueber ns, wird spaeter geladen)
--
-- Inhalt: Hilfen (Label, HarmNow, FormName) - Felder (SlotOnEnter, CreateSlot) - Refresh (UsableRaw, RefreshUsable) -
--   Build (Aufbau, Ereignisse nur solange sichtbar) - Toggle/Setup

local ADDON, ns = ...
local FLAT, FONT = ns.FLAT, ns.FONT -- Core.lua
local MODS, KEYS, SlotId = ns.ClickMods, ns.ClickKeys, ns.ClickSlotId -- ClickCast.lua

-- Vorerst nur diese Tasten im Zettel (Links, Rechts, Seite hinten, Mitte bleiben weg);
-- Reihenfolge wie in KEYS
local SHOWN = { PageUp = true, PageDown = true, ["5"] = true }
local ROWS = {}
for _, k in ipairs(KEYS) do
    if SHOWN[k.key] then ROWS[#ROWS + 1] = k end
end
local IsReserved, RESERVED = ns.ClickIsReserved, ns.ClickReserved -- ClickCast.lua
local BindingIcon, SpellName, ClickDB = ns.ClickBindingIcon, ns.ClickSpellName, ns.ClickDB -- ClickCast.lua

local ICON, GAP = 18, 2
local ROW_W = 70        -- Breite der Tastennamen
local BLOCK_GAP = 10    -- Abstand zwischen Freund und Feind
local TOP = -32         -- erste Zeile unter Titel und Modifier-Namen
local MOD_SHORT = { "-", "Sh", "Strg", "Alt" } -- Spaltenkoepfe, Reihenfolge wie MODS
local SHORT = { ["1"] = "Z", ["2"] = "M", ["4"] = "A" } -- feste Felder: Ziel, Menue, Autolaufen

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

-- Feind-Belegung, die in der aktuellen Form gilt (eigene Form-Belegung, sonst "Alle")
local function HarmNow(db, id)
    local form = GetShapeshiftForm() or 0
    local t = form > 0 and db.forms[form]
    return t and t[id] or db.forms[0][id]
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
local function SlotOnEnter(self)
    local b = self.b
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if IsReserved(self.mod, self.k) then GameTooltip:SetText("Fest: " .. RESERVED[self.k.key])
    elseif b and b.kind == "spell" then GameTooltip:SetSpellByID(b.id)
    elseif b and b.kind == "item" then GameTooltip:SetItemByID(b.id)
    elseif b then GameTooltip:SetText(b.name) GameTooltip:AddLine("Makro", 1, 1, 1)
    else GameTooltip:SetText("frei", 0.6, 0.6, 0.6) end
    GameTooltip:AddLine(self.mod.label .. " + " .. self.k.label .. (self.harm and " (Feind)" or " (Freund)"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function StartMove() sheet:StartMoving() end
local function StopMove()
    sheet:StopMovingOrSizing()
    local p, _, rp, x, y = sheet:GetPoint()
    ClickDB().sheetPos = { p, rp, x, y }
end

local function CreateSlot(mod, k, harm, x, y)
    local s = CreateFrame("Frame", nil, sheet)
    s:SetSize(ICON, ICON)
    s:SetPoint("TOPLEFT", x, y)
    s.mod, s.k, s.harm, s.id = mod, k, harm, SlotId(mod, k)
    local bg = s:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.8)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetPoint("TOPLEFT", 1, -1); s.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if IsReserved(mod, k) then
        local t = Label(s, SHORT[k.key] or "?", 10)
        t:SetPoint("CENTER")
        t:SetTextColor(0.5, 0.5, 0.5)
    end
    s:EnableMouse(true)
    s:RegisterForDrag("LeftButton") -- Ziehen am Feld verschiebt den Zettel
    s:SetScript("OnDragStart", StartMove)
    s:SetScript("OnDragStop", StopMove)
    s:SetScript("OnEnter", SlotOnEnter)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return s
end

------------------------------------------------------------------------
-- Refresh
------------------------------------------------------------------------
-- Nutzbar wie auf der Aktionsleiste? (false = Ressource reicht nicht oder falsche Form)
local function UsableRaw(b)
    if b.kind == "spell" then
        if C_Spell and C_Spell.IsSpellUsable then return (C_Spell.IsSpellUsable(b.id)) end
        return (IsUsableSpell(b.id))
    elseif b.kind == "item" then
        if C_Item and C_Item.IsUsableItem then return (C_Item.IsUsableItem(b.id)) end
        return (IsUsableItem(b.id))
    end
    return true -- Makros: nicht pruefbar
end

-- Nicht nutzbare Faehigkeiten ausgrauen (entsaettigt und dunkler); laeuft bei jeder Ressourcen-Aenderung
local function RefreshUsable()
    if not sheet or not sheet:IsShown() then return end
    for _, s in ipairs(sheet.slots) do
        local usable = true
        if s.b then
            local ok, u = pcall(UsableRaw, s.b)
            usable = not ok or u == true -- im Zweifel (Fehler) normal zeigen
        end
        s.icon:SetDesaturated(not usable)
        s.icon:SetVertexColor(usable and 1 or 0.5, usable and 1 or 0.5, usable and 1 or 0.5)
    end
end

local function RefreshClickSheet()
    if not sheet or not sheet:IsShown() then return end
    local db = ClickDB()
    for _, s in ipairs(sheet.slots) do
        local b
        if not IsReserved(s.mod, s.k) then
            if s.harm then b = HarmNow(db, s.id) else b = db.bind[s.id] end
        end
        s.b = b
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
    RefreshUsable()
end

------------------------------------------------------------------------
-- Build
------------------------------------------------------------------------
local function ColX(block, c)
    return 6 + ROW_W + block * (#MODS * (ICON + GAP) + BLOCK_GAP) + (c - 1) * (ICON + GAP)
end

local function Build()
    local w = ColX(1, #MODS) + ICON + 6
    local h = -TOP + #ROWS * (ICON + GAP) + 4
    sheet = CreateFrame("Frame", "SlimFrames_ClickSheet", UIParent, "BackdropTemplate")
    sheet:SetSize(w, h)
    sheet:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    sheet:SetBackdropColor(0.05, 0.05, 0.07, 0.85)
    sheet:SetBackdropBorderColor(0, 0, 0, 1)
    sheet:SetMovable(true); sheet:EnableMouse(true); sheet:SetClampedToScreen(true)
    sheet:RegisterForDrag("LeftButton")
    sheet:SetScript("OnDragStart", StartMove)
    sheet:SetScript("OnDragStop", StopMove)
    local pos = ClickDB().sheetPos
    if pos then sheet:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else sheet:SetPoint("LEFT", 20, 0) end

    -- Titel je Block
    local friendTitle = Label(sheet, "Freund", 10)
    friendTitle:SetPoint("TOPLEFT", ColX(0, 1), -4)
    friendTitle:SetTextColor(0.4, 1, 0.4)
    sheet.harmTitle = Label(sheet, "Feind", 10)
    sheet.harmTitle:SetPoint("TOPLEFT", ColX(1, 1), -4)
    sheet.harmTitle:SetTextColor(1, 0.35, 0.35)

    -- Spalten: Kopf + Hintergrund (hervorgehoben, solange der Modifier gehalten wird)
    sheet.cols = {}
    for c = 1, #MODS do
        local col = { bg = {}, labels = {} }
        for block = 0, 1 do
            local x = ColX(block, c)
            local fs = Label(sheet, MOD_SHORT[c], 8)
            fs:SetPoint("BOTTOM", sheet, "TOPLEFT", x + ICON / 2, TOP - 2)
            col.labels[#col.labels + 1] = fs
            local bg = sheet:CreateTexture(nil, "BORDER")
            bg:SetPoint("TOPLEFT", x - 1, TOP + 1)
            bg:SetSize(ICON + 2, #ROWS * (ICON + GAP) - GAP + 2)
            bg:SetColorTexture(1, 0.82, 0, 0.35)
            bg:SetAlpha(0)
            col.bg[#col.bg + 1] = bg
        end
        sheet.cols[c] = col
    end

    -- Zeilen: Tastenname + Felder fuer Freund und Feind
    sheet.slots = {}
    for r, k in ipairs(ROWS) do
        local y = TOP - (r - 1) * (ICON + GAP)
        local fs = Label(sheet, k.label, 10)
        fs:SetPoint("LEFT", sheet, "TOPLEFT", 6, y - ICON / 2)
        for block = 0, 1 do
            for c, mod in ipairs(MODS) do
                sheet.slots[#sheet.slots + 1] = CreateSlot(mod, k, block == 1, ColX(block, c), y)
            end
        end
    end

    -- Ereignisse nur, solange der Zettel sichtbar ist
    sheet:SetScript("OnEvent", function(_, event)
        if event == "SPELL_UPDATE_USABLE" or event == "UNIT_POWER_FREQUENT" then RefreshUsable() -- nur Grau neu
        else RefreshClickSheet() end
    end)
    sheet:SetScript("OnShow", function(self)
        self:RegisterEvent("MODIFIER_STATE_CHANGED")
        self:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
        self:RegisterEvent("UPDATE_MACROS")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("SPELL_UPDATE_USABLE")
        self:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
        RefreshClickSheet()
    end)
    sheet:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    sheet:Hide()
end

------------------------------------------------------------------------
-- Toggle/Setup
------------------------------------------------------------------------
local function ToggleClickSheet()
    if not sheet then return end
    local show = not sheet:IsShown()
    sheet:SetShown(show)
    ClickDB().sheet = show or nil
end

local function SetupClickSheet()
    Build()
    if ClickDB().sheet then sheet:Show() end
end

-- fuer die anderen Dateien
ns.SetupClickSheet = SetupClickSheet
ns.ToggleClickSheet = ToggleClickSheet
ns.RefreshClickSheet = RefreshClickSheet
