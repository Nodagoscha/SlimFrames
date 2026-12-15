-- SlimFrames: eigene Plakette fuer das Ziel (Neuanfang)
--   Schritt 1: Kopie von Blizzards Plakette (Client 1.60) mit denselben Atlas-Texturen und Schriften,
--   als Grundlage zum Erweitern: Lebensbalken (UI-HUD-CoolDownManager-Bar) mit Hintergrund und
--   gelbem Auswahlrahmen, Name darueber, Stufe im Kaestchen rechts (bzw. Totenkopf).
--   Unsere Teile liegen genau auf Blizzards (gleiche Anker), Blizzards Teile werden unsichtbar
--   (Alpha 0), solange wir an der Plakette haengen. Debuff-Icons, Zauberbalken und Raidsymbol
--   bleiben vorerst Blizzards.
--   Nur angreifbare Ziele; verbotene Plaketten (IsForbidden) werden ausgelassen.
--   Werte koennten secret sein: nur an die StatusBar gereicht, Aufrufe in pcall.
--   Ein/Aus: DB.targetPlate, Name und Stufe: DB.targetPlateText (Config.lua).
--   RefreshTargetPlate() (Config.lua, UnitFrame.lua): Plakette auf Stand bringen.

local ADDON, ns = ...
local DB = ns.DB -- Core.lua
local IsSkull = ns.IsSkull -- Bars.lua

-- Blizzards Atlas-Namen und Masse (aus dem Aufbau der Plakette im Client gelesen)
local BAR_ATLAS = "UI-HUD-CoolDownManager-Bar"
local BAR_BG_ATLAS = "UI-HUD-CoolDownManager-Bar-BG"         -- 8 breiter, 9 hoeher als der Balken
local SELECTED_ATLAS = "UI-HUD-CoolDownManager-Selected-yellow" -- 11 breiter, 9 hoeher
local LEVEL_ATLAS = "UI-HUD-Nameplates-LevelIndicator"         -- Kaestchen 22x15
local SKULL_ATLAS = "UI-HUD-Nameplates-LevelIndicator-Skull"   -- 13x13
local LEVEL_FONT = { "Fonts\\FRIZQT__.TTF", 8, "OUTLINE" }
local NAME_FONT = { "Fonts\\FRIZQT__.TTF", 11.2, "OUTLINE" }

-- P: unsere Plakette; P.hp, P.name, P.level (.box, .text, .skull), P.plate, P.hb (Blizzards
-- Lebensbalken), P.hidden (unsichtbar gemachte Blizzard-Teile)
local P

------------------------------------------------------------------------
-- Bauen
------------------------------------------------------------------------
-- Textur mit Atlas, mittig um region, w/h breiter bzw. hoeher als region
local function AtlasAround(owner, layer, atlas, region, w, h)
    local t = owner:CreateTexture(nil, layer)
    t:SetAtlas(atlas)
    t:SetPoint("TOPLEFT", region, "TOPLEFT", -w / 2, h / 2)
    t:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", w / 2, -h / 2)
    return t
end

-- Schrift wie Blizzards (deren Flag SLUG kennen wir nicht sicher: erst mit, sonst ohne)
local function SetFontLike(fs, font)
    if not pcall(fs.SetFont, fs, font[1], font[2], font[3] .. ", SLUG") then
        fs:SetFont(font[1], font[2], font[3])
    end
end

local function Build()
    P = CreateFrame("Frame", nil, UIParent)
    P:Hide()
    P.hidden = {}
    -- Lebensbalken (Lage: Attach, auf Blizzards)
    local hp = CreateFrame("StatusBar", nil, P)
    if not pcall(hp.SetStatusBarTexture, hp, BAR_ATLAS) then hp:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8") end
    hp:SetMinMaxValues(0, 1)
    hp:SetValue(1)
    hp.bg = AtlasAround(hp, "BACKGROUND", BAR_BG_ATLAS, hp, 8, 9)
    hp.selected = AtlasAround(hp, "OVERLAY", SELECTED_ATLAS, hp, 11, 9) -- Ziel ist immer ausgewaehlt
    P.hp = hp
    -- Name ueber dem Balken
    P.name = P:CreateFontString(nil, "OVERLAY")
    SetFontLike(P.name, NAME_FONT)
    P.name:SetJustifyH("CENTER")
    P.name:SetWordWrap(false)
    P.name:SetTextColor(1, 1, 1)
    P.name:SetShadowOffset(0, 0)
    -- Stufe im Kaestchen rechts; Totenkopf statt Zahl
    local lv = CreateFrame("Frame", nil, P)
    lv.box = lv:CreateTexture(nil, "BACKGROUND")
    lv.box:SetAtlas(LEVEL_ATLAS)
    lv.box:SetAllPoints()
    lv.text = lv:CreateFontString(nil, "OVERLAY")
    SetFontLike(lv.text, LEVEL_FONT)
    lv.text:SetPoint("CENTER")
    lv.text:SetShadowOffset(0, 0)
    lv.skull = lv:CreateTexture(nil, "OVERLAY")
    lv.skull:SetAtlas(SKULL_ATLAS)
    lv.skull:SetSize(13, 13)
    lv.skull:SetPoint("CENTER")
    P.level = lv
end

------------------------------------------------------------------------
-- Werte
------------------------------------------------------------------------
local function RefreshHealth()
    local hp = P.hp
    pcall(function()
        hp:SetMinMaxValues(0, UnitHealthMax("target"))
        hp:SetValue(UnitHealth("target"))
    end)
end

-- Farbe wie Blizzard sie setzt (feindlich rot, neutral gelb): von deren Balken uebernommen
local function CopyColor()
    local hb = P.hb
    if hb then pcall(function() P.hp:SetStatusBarColor(hb:GetStatusBarColor()) end) end
end

local function RefreshName()
    if not pcall(P.name.SetText, P.name, UnitName("target")) then P.name:SetText("") end
end

-- Stufe in Blizzards Schwierigkeitsfarbe; Totenkopf bei "??"
local function SetLevelRaw(fs)
    local level = UnitEffectiveLevel and UnitEffectiveLevel("target") or UnitLevel("target")
    fs:SetFormattedText("%d", level)
    local c = GetCreatureDifficultyColor and GetCreatureDifficultyColor(level) or GetQuestDifficultyColor(level)
    fs:SetTextColor(c.r, c.g, c.b)
end

local function RefreshLevel()
    local lv = P.level
    local skull = IsSkull("target")
    lv.skull:SetShown(skull)
    lv.text:SetShown(not skull)
    if not skull and not pcall(SetLevelRaw, lv.text) then lv.text:SetText("") end
end

-- Name und Stufe nur mit Option (DB.targetPlateText)
local function ShowText()
    local on = DB.targetPlateText ~= false
    P.name:SetShown(on)
    P.level:SetShown(on)
end

------------------------------------------------------------------------
-- Blizzard-Teile unsichtbar machen (Alpha 0; Blizzard setzt Alpha selbst wieder hoch -> Haken)
------------------------------------------------------------------------
local function KeepHidden(self)
    if not self.slimHidden or self.slimSetting then return end
    self.slimSetting = true
    pcall(self.SetAlpha, self, 0)
    self.slimSetting = nil
end

local function HideBlizzard(region)
    if not region then return end
    region.slimHidden = true
    pcall(region.SetAlpha, region, 0)
    if not region.slimHooked then
        region.slimHooked = true
        pcall(hooksecurefunc, region, "SetAlpha", KeepHidden)
        if region.HookScript then pcall(region.HookScript, region, "OnShow", KeepHidden) end
    end
    P.hidden[#P.hidden + 1] = region
end

local function RestoreBlizzard()
    for i, region in ipairs(P.hidden) do
        region.slimHidden = nil
        pcall(region.SetAlpha, region, 1)
        P.hidden[i] = nil
    end
end

------------------------------------------------------------------------
-- An die Plakette des Ziels haengen
------------------------------------------------------------------------
-- Textur tex genau auf Blizzards Gegenstueck legen; fehlt es, mittig um region (w/h groesser)
local function Overlay(tex, blizzard, region, w, h)
    tex:ClearAllPoints()
    if blizzard then
        tex:SetAllPoints(blizzard)
    else
        tex:SetPoint("TOPLEFT", region, "TOPLEFT", -w / 2, h / 2)
        tex:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", w / 2, -h / 2)
    end
end

local function CanAttackTarget()
    local ok, can = pcall(function() return UnitCanAttack("player", "target") == true end)
    return ok and can
end

local function TargetPlateFrame()
    if not C_NamePlate or not UnitExists("target") or UnitIsUnit("target", "player") then return nil end
    if not CanAttackTarget() then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target")
    if not ok or not plate or (plate.IsForbidden and plate:IsForbidden()) then return nil end
    local uf = plate.UnitFrame
    if not uf or not uf.HealthBarsContainer or not uf.HealthBarsContainer.healthBar then return nil end
    return plate
end

-- Blizzard faerbt den Balken neu (Reaktion aendert sich): Farbe mitnehmen. Einmal je Balken
local function OnBlizzardColor(self)
    if P and P.hb == self then CopyColor() end
end

local function Detach()
    RestoreBlizzard()
    P:Hide()
    P:SetParent(UIParent)
    P:ClearAllPoints()
    P.plate, P.hb = nil, nil
end

local function Attach(plate)
    RestoreBlizzard() -- vorige Plakette wieder wie Blizzard sie zeichnet
    local uf = plate.UnitFrame
    local hb = uf.HealthBarsContainer.healthBar
    local ok = pcall(function()
        P:SetParent(uf)
        P:ClearAllPoints()
        P:SetAllPoints(uf)
        P:SetFrameLevel(uf:GetFrameLevel() + 60) -- ueber Blizzards Stufe (Level 52)
        P.hp:ClearAllPoints()
        P.hp:SetAllPoints(hb)
        -- Hintergrund und Auswahlrahmen genau auf Blizzards (deren Lage ist nicht auslesbar)
        Overlay(P.hp.bg, hb.bgTexture, P.hp, 8, 9)
        Overlay(P.hp.selected, hb.selectedBorder, P.hp, 11, 9)
        P.name:ClearAllPoints()
        P.name:SetAllPoints(uf.name)
        P.level:ClearAllPoints()
        if uf.PlayerLevelDiffFrame then
            P.level:SetAllPoints(uf.PlayerLevelDiffFrame)
        else
            P.level:SetSize(22, 15)
            P.level:SetPoint("LEFT", hb, "RIGHT", 4, 0)
        end
    end)
    if not ok then return false end
    P.plate, P.hb = plate, hb
    if not hb.slimColorHooked then
        hb.slimColorHooked = true
        pcall(hooksecurefunc, hb, "SetStatusBarColor", OnBlizzardColor)
    end
    HideBlizzard(hb)
    HideBlizzard(uf.name)
    HideBlizzard(uf.PlayerLevelDiffFrame)
    HideBlizzard(uf.LevelFrame)
    return true
end

local function ShowPlate()
    CopyColor()
    RefreshHealth()
    RefreshName()
    RefreshLevel()
    ShowText()
    P:Show()
end

local function RefreshTargetPlate()
    if not P then return end
    local plate = DB.targetPlate ~= false and TargetPlateFrame()
    if not plate then Detach() return end
    if plate ~= P.plate and not Attach(plate) then Detach() return end
    ShowPlate()
end

------------------------------------------------------------------------
-- Events (pcall: Events, die der Client nicht kennt, auslassen)
------------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED",
                     "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }) do
    pcall(events.RegisterEvent, events, e)
end
for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_LEVEL",
                     "UNIT_CLASSIFICATION_CHANGED", "UNIT_FACTION" }) do
    pcall(events.RegisterUnitEvent, events, e, "target")
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        DB.plateDump = nil -- Mitschnitt von Blizzards Plakette (Vorlage) wieder weg
        Build()
    end
    if not P then return end
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if P.plate then RefreshHealth() end
    elseif event == "UNIT_NAME_UPDATE" then
        if P.plate then RefreshName() end
    elseif event == "UNIT_LEVEL" or event == "UNIT_CLASSIFICATION_CHANGED" then
        if P.plate then RefreshLevel() end
    else
        -- Zielwechsel, Plakette kommt/geht, Fraktion (angreifbar geworden): neu anhaengen bzw. abnehmen
        RefreshTargetPlate()
    end
end)

-- fuer die anderen Dateien
ns.RefreshTargetPlate = RefreshTargetPlate
