-- SlimFrames: eigene Plakette fuer das Ziel (Neuanfang)
--   Schritt 1: Kopie von Blizzards Plakette (Client 1.60) mit denselben Atlas-Texturen und Schriften,
--   als Grundlage zum Erweitern: Lebensbalken (UI-HUD-CoolDownManager-Bar) mit Hintergrund und
--   gelbem Auswahlrahmen, Name darueber, Stufe im Kaestchen rechts (bzw. Totenkopf).
--   Schritt 2: meine Ressource (Energie, Mana, Wut ... in der Farbe des Player-Frames) direkt unter
--   dem Lebensbalken, im selben Rahmen: Hintergrund und Auswahlrahmen reichen PP_H tiefer.
--   Der Hintergrund ist dafuer in drei Streifen geteilt (SlicedAtlas): nur die Mitte wird gestreckt,
--   der Innenrand bleibt wie bei Blizzard. Der gelbe Rahmen wird einfach gestreckt (Stretch).
--   Unsere Teile liegen genau auf Blizzards (gleiche Anker), Blizzards Teile werden unsichtbar
--   (Alpha 0), solange wir an der Plakette haengen. Debuff-Icons, Zauberbalken und Raidsymbol
--   bleiben vorerst Blizzards.
--   Nur angreifbare Ziele; verbotene Plaketten (IsForbidden) werden ausgelassen.
--   Werte koennten secret sein: nur an die StatusBar gereicht, Aufrufe in pcall.
--   Ein/Aus: DB.targetPlate, Name und Stufe: DB.targetPlateText (Config.lua).
--   RefreshTargetPlate() (Config.lua, UnitFrame.lua): Plakette auf Stand bringen.

local ADDON, ns = ...
local DB, PowerColor = ns.DB, ns.PowerColor -- Core.lua
local IsSkull = ns.IsSkull -- Bars.lua

-- Blizzards Atlas-Namen und Masse (aus dem Aufbau der Plakette im Client gelesen)
local BAR_ATLAS = "UI-HUD-CoolDownManager-Bar"
local BAR_BG_ATLAS = "UI-HUD-CoolDownManager-Bar-BG"         -- 8 breiter, 9 hoeher als der Balken
local SELECTED_ATLAS = "UI-HUD-CoolDownManager-Selected-yellow" -- 11 breiter, 9 hoeher
local LEVEL_ATLAS = "UI-HUD-Nameplates-LevelIndicator"         -- Kaestchen 22x15
local SKULL_ATLAS = "UI-HUD-Nameplates-LevelIndicator-Skull"   -- 13x13
local LEVEL_FONT = { "Fonts\\FRIZQT__.TTF", 8, "OUTLINE" }
local NAME_FONT = { "Fonts\\FRIZQT__.TTF", 11.2, "OUTLINE" }
local PP_H = 4 -- Hoehe meiner Ressource unter dem Lebensbalken

-- P: unsere Plakette; P.hp, P.pp (meine Ressource), P.art (Ebene des Auswahlrahmens ueber beiden), P.name, P.level (.box, .text, .skull), P.plate, P.hb (Blizzards
-- Lebensbalken), P.hidden (unsichtbar gemachte Blizzard-Teile)
local P

------------------------------------------------------------------------
-- Bauen
------------------------------------------------------------------------
-- Atlas in drei Streifen: obere Haelfte, schmaler Mittelstreifen, untere Haelfte. Beim Verlaengern
-- (Ressource unter dem Leben) wird nur der Mittelstreifen gestreckt, die Raender bleiben so dick
-- wie bei Blizzard (in der Mitte sind die Zeilen alle gleich: Rand | Innenraum | Rand)
local function SlicedAtlas(owner, layer, atlas)
    local parts = {}
    for i = 1, 3 do
        parts[i] = owner:CreateTexture(nil, layer)
        parts[i]:SetAtlas(atlas)
    end
    local l, t, _, b, r = parts[1]:GetTexCoord() -- ULx, ULy, LLx, LLy, URx
    local mid, eps = (t + b) / 2, (b - t) * 0.01
    parts[1]:SetTexCoord(l, r, t, mid)
    parts[2]:SetTexCoord(l, r, mid - eps, mid + eps)
    parts[3]:SetTexCoord(l, r, mid, b)
    return parts
end

-- Streifen legen: ref TOPLEFT + (x1, y1) bis ref BOTTOMRIGHT + (x2, y2), um down nach unten verlaengert
local function PlaceSliced(parts, ref, x1, y1, x2, y2, down)
    for _, t in ipairs(parts) do t:ClearAllPoints() end
    parts[1]:SetPoint("TOPLEFT", ref, "TOPLEFT", x1, y1)
    parts[1]:SetPoint("BOTTOMRIGHT", ref, "RIGHT", x2, 0)
    parts[2]:SetPoint("TOPLEFT", ref, "LEFT", x1, 0)
    parts[2]:SetPoint("BOTTOMRIGHT", ref, "RIGHT", x2, -down)
    parts[3]:SetPoint("TOPLEFT", ref, "LEFT", x1, -down)
    parts[3]:SetPoint("BOTTOMRIGHT", ref, "BOTTOMRIGHT", x2, y2 - down)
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
    -- Hintergrund hinter beiden Balken (an P, liegt unter allen Kind-Rahmen); der Auswahlrahmen auf
    -- eigener Ebene ueber beiden, sonst deckt die Ressource seinen unteren Teil zu
    hp.bg = SlicedAtlas(P, "BACKGROUND", BAR_BG_ATLAS)
    P.art = CreateFrame("Frame", nil, P)
    P.art:SetAllPoints(P)
    -- (der gelbe Rahmen ungeteilt: geteilt sah seine obere Kante falsch aus; gestreckt passt er)
    hp.selected = P.art:CreateTexture(nil, "OVERLAY") -- Ziel ist immer ausgewaehlt
    hp.selected:SetAtlas(SELECTED_ATLAS)
    P.hp = hp
    -- meine Ressource direkt darunter (Lage: Attach)
    local pp = CreateFrame("StatusBar", nil, P)
    if not pcall(pp.SetStatusBarTexture, pp, BAR_ATLAS) then pp:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8") end
    pp:SetPoint("TOPLEFT", hp, "BOTTOMLEFT")
    pp:SetPoint("TOPRIGHT", hp, "BOTTOMRIGHT")
    pp:SetHeight(PP_H)
    P.pp = pp
    P.art:SetFrameLevel(pp:GetFrameLevel() + 2) -- Rahmen ueber Leben und Ressource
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

local function RefreshPower()
    local pp = P.pp
    pp:SetStatusBarColor(PowerColor("player"))
    if not pcall(function()
        pp:SetMinMaxValues(0, UnitPowerMax("player"))
        pp:SetValue(UnitPower("player"))
    end) then pp:SetValue(0) end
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
-- Eine Textur auf Blizzards Gegenstueck legen, gleichmaessig um down nach unten gestreckt;
-- fehlt es, mittig um region (w/h groesser)
local function Stretch(tex, blizzard, region, w, h, down)
    tex:ClearAllPoints()
    if blizzard then
        tex:SetPoint("TOPLEFT", blizzard, "TOPLEFT")
        tex:SetPoint("BOTTOMRIGHT", blizzard, "BOTTOMRIGHT", 0, -down)
    else
        tex:SetPoint("TOPLEFT", region, "TOPLEFT", -w / 2, h / 2)
        tex:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", w / 2, -h / 2 - down)
    end
end

-- Streifen genau auf Blizzards Gegenstueck legen, unten um down laenger (Platz fuer die
-- Ressource); fehlt es, mittig um region (w/h groesser)
local function Overlay(parts, blizzard, region, w, h, down)
    if blizzard then
        PlaceSliced(parts, blizzard, 0, 0, 0, 0, down)
    else
        PlaceSliced(parts, region, -w / 2, h / 2, w / 2, -h / 2, down)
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
        P.art:SetFrameLevel(P.pp:GetFrameLevel() + 2) -- Rahmen ueber Leben und Ressource
        P.hp:ClearAllPoints()
        P.hp:SetAllPoints(hb)
        -- Hintergrund und Auswahlrahmen auf Blizzards (deren Lage ist nicht auslesbar), um die
        -- Ressource darunter verlaengert
        Overlay(P.hp.bg, hb.bgTexture, P.hp, 8, 9, PP_H)
        Stretch(P.hp.selected, hb.selectedBorder, P.hp, 11, 9, PP_H)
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
    RefreshPower()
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
local POWER_EVENTS = { UNIT_POWER_FREQUENT = true, UNIT_POWER_UPDATE = true, UNIT_MAXPOWER = true, UNIT_DISPLAYPOWER = true }
for e in pairs(POWER_EVENTS) do pcall(events.RegisterUnitEvent, events, e, "player") end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        DB.plateDump = nil -- Mitschnitt von Blizzards Plakette (Vorlage) wieder weg
        Build()
    end
    if not P then return end
    if POWER_EVENTS[event] then
        if P.plate then RefreshPower() end
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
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
