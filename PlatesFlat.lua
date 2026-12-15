-- SlimFrames: die anderen Feind-Plaketten (nicht das Ziel) im schlichten Stil (Option DB.plateFlat)
--   Wie die Ziel-Plakette in TargetPlateFlat.lua, aber nur Leben des Gegners im Rahmen, Name und
--   Stufe - ohne mein Leben, meine Ressource und ohne Zauber (Blizzards Zauberbalken bleibt aus).
--   Je Plakette ein eigener Aufsatz M (wiederverwendet), Blizzards Teile unsichtbar (Alpha 0).
--   RefreshOtherPlates(targetPlate, attach) ruft TargetPlate.lua: erst nur abnehmen (attach=false),
--   nach der Ziel-Plakette auch anhaengen; die Plakette des Ziels gehoert der Ziel-Plakette.

local ADDON, ns = ...
local DB, FLAT = ns.DB, ns.FLAT -- Core.lua
local IsSkull = ns.IsSkull -- Bars.lua
local FlatFrame, FlatLevelBox, FlatShine = ns.FlatFrame, ns.FlatLevelBox, ns.FlatShine -- TargetPlateFlat.lua
local PlaceFrame, PlaceInFrame, FlatHealthColor = ns.PlaceFrame, ns.PlaceInFrame, ns.FlatHealthColor -- TargetPlateFlat.lua
local CopyLevelColor, WatchLevelColor = ns.CopyLevelColor, ns.WatchLevelColor -- TargetPlateFlat.lua

local GRADIENT = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Verlauf"
local SKULL_ATLAS = "UI-HUD-Nameplates-LevelIndicator-Skull"
local NAME_FONT = { "Fonts\\FRIZQT__.TTF", 10, "OUTLINE" } -- wie die Ziel-Plakette (schlicht)
local LEVEL_FONT = { "Fonts\\FRIZQT__.TTF", 8, "OUTLINE" }

local pool = {}   -- freie Aufsaetze
local byPlate = {} -- Plakette -> Aufsatz

local function SetFontLike(fs, font)
    if not pcall(fs.SetFont, fs, font[1], font[2], font[3] .. ", SLUG") then
        fs:SetFont(font[1], font[2], font[3])
    end
end

local function NewMini()
    local M = CreateFrame("Frame", nil, UIParent)
    M:Hide()
    M.hidden = {}
    M.flat = FlatFrame(M)
    M.flat:Show()
    local hp = CreateFrame("StatusBar", nil, M)
    hp:SetStatusBarTexture(GRADIENT)
    hp:SetMinMaxValues(0, 1)
    hp:SetValue(1)
    hp.shine = FlatShine(hp, 1)
    M.hp = hp
    M.name = M:CreateFontString(nil, "OVERLAY")
    SetFontLike(M.name, NAME_FONT)
    M.name:SetJustifyH("CENTER")
    M.name:SetWordWrap(false)
    M.name:SetTextColor(1, 1, 1)
    M.name:SetShadowOffset(0, 0)
    local lv = CreateFrame("Frame", nil, M)
    FlatLevelBox(lv)
    lv.text = lv:CreateFontString(nil, "OVERLAY")
    SetFontLike(lv.text, LEVEL_FONT)
    lv.text:SetPoint("CENTER")
    lv.text:SetShadowOffset(0, 0)
    lv.skull = lv:CreateTexture(nil, "OVERLAY")
    lv.skull:SetAtlas(SKULL_ATLAS)
    lv.skull:SetSize(13, 13)
    lv.skull:SetPoint("CENTER")
    M.level = lv
    -- gegen Flimmern wie die Ziel-Plakette: eine Ebene, auf Pixel gerundet
    if M.SetFlattensRenderLayers then pcall(M.SetFlattensRenderLayers, M, true) end
    if PixelUtil and PixelUtil.SetRoundLayoutToNearestPixelRecursively then
        pcall(PixelUtil.SetRoundLayoutToNearestPixelRecursively, M, true)
    end
    return M
end

------------------------------------------------------------------------
-- Werte
------------------------------------------------------------------------
local function RefreshHealth(M)
    local hp, u = M.hp, M.unit
    pcall(function()
        hp:SetMinMaxValues(0, UnitHealthMax(u))
        hp:SetValue(UnitHealth(u))
    end)
end

local function CopyColor(M)
    local hb = M.hb
    if hb then pcall(function() FlatHealthColor(M, hb:GetStatusBarColor()) end) end
end

local function RefreshName(M)
    if not pcall(M.name.SetText, M.name, UnitName(M.unit)) then M.name:SetText("") end
end

local function SetLevelRaw(fs, u)
    local level = UnitEffectiveLevel and UnitEffectiveLevel(u) or UnitLevel(u)
    fs:SetFormattedText("%d", level)
    local c = GetCreatureDifficultyColor and GetCreatureDifficultyColor(level) or GetQuestDifficultyColor(level)
    fs:SetTextColor(c.r, c.g, c.b)
end

local function RefreshLevel(M)
    local lv = M.level
    local skull = IsSkull(M.unit)
    lv.skull:SetShown(skull)
    lv.text:SetShown(not skull)
    if not skull and not pcall(SetLevelRaw, lv.text, M.unit) then lv.text:SetText("") end
    if M.plate then CopyLevelColor(lv.text, M.plate.UnitFrame) end -- Blizzards Farbe, wenn vorhanden
end

-- Name und Stufe nur mit Option (wie an der Ziel-Plakette)
local function ShowAll(M)
    local on = DB.targetPlateText ~= false
    M.name:SetShown(on)
    M.level:SetShown(on)
    CopyColor(M)
    RefreshHealth(M)
    RefreshName(M)
    RefreshLevel(M)
    M:Show()
end

------------------------------------------------------------------------
-- Blizzard-Teile unsichtbar (gleicher Schutz wie in TargetPlate.lua: Haken auf SetAlpha/OnShow,
-- wirkt solange region.slimHidden gesetzt ist)
------------------------------------------------------------------------
local function KeepHidden(self)
    if not self.slimHidden or self.slimSetting then return end
    self.slimSetting = true
    pcall(self.SetAlpha, self, 0)
    self.slimSetting = nil
end

local function HideBlizzard(M, region)
    if not region then return end
    region.slimHidden = true
    pcall(region.SetAlpha, region, 0)
    if not region.slimHooked then
        region.slimHooked = true
        pcall(hooksecurefunc, region, "SetAlpha", KeepHidden)
        if region.HookScript then pcall(region.HookScript, region, "OnShow", KeepHidden) end
    end
    M.hidden[#M.hidden + 1] = region
end

local function RestoreBlizzard(M)
    for i, region in ipairs(M.hidden) do
        region.slimHidden = nil
        pcall(region.SetAlpha, region, 1)
        M.hidden[i] = nil
    end
end

-- Blizzard faerbt den Balken neu: Farbe mitnehmen (Haken einmal je Balken)
local function OnBlizzardColor(self)
    local M = self.slimMini
    if M and M.hb == self then CopyColor(M) end
end

------------------------------------------------------------------------
-- An-/Abhaengen
------------------------------------------------------------------------
local function Detach(plate)
    local M = byPlate[plate]
    if not M then return end
    RestoreBlizzard(M)
    if M.hb then M.hb.slimMini = nil end
    M:Hide()
    M:SetParent(UIParent)
    M:ClearAllPoints()
    M.plate, M.hb, M.unit = nil, nil, nil
    byPlate[plate] = nil
    pool[#pool + 1] = M
end

local function Attach(plate, unit)
    local uf = plate.UnitFrame
    local hb = uf.HealthBarsContainer.healthBar
    local M = table.remove(pool) or NewMini()
    local ok = pcall(function()
        M:SetParent(uf)
        M:ClearAllPoints()
        M:SetAllPoints(uf)
        M:SetFrameLevel(uf:GetFrameLevel() + 60) -- ueber Blizzards Stufe
        PlaceInFrame(M, M.flat, PlaceFrame(M.flat, M, hb, 0))
    end)
    if not ok then
        M:Hide()
        M:SetParent(UIParent)
        pool[#pool + 1] = M
        return
    end
    M.plate, M.hb, M.unit = plate, hb, unit
    byPlate[plate] = M
    hb.slimMini = M
    if not hb.slimMiniHooked then
        hb.slimMiniHooked = true
        pcall(hooksecurefunc, hb, "SetStatusBarColor", OnBlizzardColor)
    end
    HideBlizzard(M, hb)
    HideBlizzard(M, uf.name)
    HideBlizzard(M, uf.PlayerLevelDiffFrame)
    HideBlizzard(M, uf.LevelFrame)
    WatchLevelColor(uf, function() if M.plate == plate then RefreshLevel(M) end end)
    HideBlizzard(M, uf.CastBarsContainer and uf.CastBarsContainer.castBar) -- ohne Zauber
    ShowAll(M)
end

-- Soll diese Plakette den schlichten Aufsatz haben? Nur Feinde (angreifbar), nicht das Ziel (auch
-- nicht die noch angehaengte Plakette des vorigen Ziels: die gibt die Ziel-Plakette gerade ab)
local function Wanted(plate, targetPlate)
    if plate == targetPlate or (plate.IsForbidden and plate:IsForbidden()) then return nil end
    local uf = plate.UnitFrame
    if not uf or not uf.HealthBarsContainer or not uf.HealthBarsContainer.healthBar then return nil end
    local unit = plate.namePlateUnitToken or uf.unit
    if not unit then return nil end
    local ok, can = pcall(function()
        return UnitCanAttack("player", unit) == true and not UnitIsUnit(unit, "target")
    end)
    if not ok or not can then return nil end
    return unit
end

local function RefreshOtherPlates(targetPlate, attach)
    local on = DB.plateFlat == true and DB.targetPlate ~= false and C_NamePlate ~= nil
    local plates = {}
    if on then
        local ok, list = pcall(C_NamePlate.GetNamePlates)
        if ok and list then
            for _, plate in ipairs(list) do
                local unit = Wanted(plate, targetPlate)
                if unit then plates[plate] = unit end
            end
        end
    end
    -- abnehmen: nicht mehr gewollt oder andere Einheit auf der (wiederverwendeten) Plakette
    for plate, M in pairs(byPlate) do
        if plates[plate] ~= M.unit then Detach(plate) end
    end
    if not attach then return end
    for plate, unit in pairs(plates) do
        if byPlate[plate] then
            ShowAll(byPlate[plate]) -- Optionen (Name/Stufe) koennen sich geaendert haben
        else
            Attach(plate, unit)
        end
    end
end

------------------------------------------------------------------------
-- Ereignisse: Werte der Plaketten-Einheiten (an-/abhaengen macht RefreshTargetPlate)
------------------------------------------------------------------------
local function ForUnit(unit, fn)
    for _, M in pairs(byPlate) do
        if M.unit == unit then fn(M) end
    end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_LEVEL",
                     "UNIT_CLASSIFICATION_CHANGED" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, unit)
    if not unit or not next(byPlate) or not unit:find("^nameplate") then return end
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        ForUnit(unit, RefreshHealth)
    elseif event == "UNIT_NAME_UPDATE" then
        ForUnit(unit, RefreshName)
    else
        ForUnit(unit, RefreshLevel)
    end
end)

-- fuer die anderen Dateien (TargetPlate.lua ruft es zur Laufzeit)
ns.RefreshOtherPlates = RefreshOtherPlates
