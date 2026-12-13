-- SlimFrames: eigene Ressource und Combopunkte an der Blizzard-Namensplakette des Ziels
--   Eine schmale Leiste mit der eigenen Ressource (Energie, Mana, Wut ... in der Farbe des
--   Player-Frames) sitzt direkt ueber dem Lebensbalken der Plakette (darunter liegt Blizzards
--   Zauberleiste); darueber mittig die Combopunkte als Kreise (nur Schurke bzw. Druide in Katze,
--   wie ComboPoints.lua). Die Plakette selbst bleibt Blizzards.
--   Die Leiste wird einmal gebaut und wandert beim Zielwechsel an die neue Plakette (Parent =
--   Plakette: blendet und skaliert mit ihr). Verbotene Plaketten (IsForbidden) werden ausgelassen.
--   Werte koennten secret sein: nur an StatusBars gereicht, Aufrufe in pcall. Die Kreise sind
--   StatusBars mit runder Maske und Min/Max i-1..i: gefuellt = ganzer Kreis, sonst leer.
--   Ein/Aus: DB.targetPlate (Config.lua). RefreshTargetPlate() (Config.lua)

local ADDON, ns = ...
local DB, PP_H, PowerColor = ns.DB, ns.PP_H, ns.PowerColor -- Core.lua
local AddBarBg, RolePath = ns.AddBarBg, ns.RolePath -- Media.lua
local COMBO_COLOR, ComboWanted, HasCombo, SetLiveCombo = ns.COMBO_COLOR, ns.ComboWanted, ns.HasCombo, ns.SetLiveCombo -- ComboPoints.lua

local BAR_H = PP_H - 1 -- Hoehe der Ressourcenleiste (die Plakette ist klein)
local COMBO_MAX = 5
local DOT, DOT_GAP = 8, 3 -- Durchmesser und Abstand der Combo-Kreise
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask" -- runde Alpha-Maske

local bar -- die Leiste; bar.pp (Ressource), bar.combo (Combopunkte, nur Schurke/Druide), bar.plate

------------------------------------------------------------------------
-- Bauen
------------------------------------------------------------------------
-- Runde Maske ueber genau die Flaeche von region
local function Round(owner, tex, region)
    local m = owner:CreateMaskTexture()
    m:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(region)
    tex:AddMaskTexture(m)
end

-- Ein Combo-Kreis: schwarzer Rand, dunkles Inneres, rote Fuellung (StatusBar, ganz oder gar nicht)
local function ComboDot(c, i)
    local s = CreateFrame("StatusBar", nil, c)
    s:SetSize(DOT, DOT)
    s:SetPoint("LEFT", c, "LEFT", (i - 1) * (DOT + DOT_GAP), 0)
    local rim = s:CreateTexture(nil, "BACKGROUND", nil, -1)
    rim:SetPoint("TOPLEFT", -1, 1)
    rim:SetPoint("BOTTOMRIGHT", 1, -1)
    rim:SetColorTexture(0, 0, 0, 0.85)
    Round(s, rim, rim)
    local bg = s:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.12, 0.12, 0.12, 0.9)
    Round(s, bg, s)
    s:SetStatusBarTexture(WHITE)
    s:SetStatusBarColor(COMBO_COLOR[1], COMBO_COLOR[2], COMBO_COLOR[3])
    Round(s, s:GetStatusBarTexture(), s)
    s:SetMinMaxValues(i - 1, i) -- wie ComboPoints.lua: alle Kreise bekommen denselben Wert
    s:SetValue(0)
    return s
end

local function Build()
    bar = CreateFrame("Frame", nil, UIParent)
    bar:Hide()
    bar:SetHeight(BAR_H + 2)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.65) -- 1-px-Rand wie an den Frames
    bar.pp = CreateFrame("StatusBar", nil, bar)
    bar.pp:SetStatusBarTexture((RolePath()))
    bar.pp:SetPoint("TOPLEFT", 1, -1)
    bar.pp:SetPoint("BOTTOMRIGHT", -1, 1)
    AddBarBg(bar.pp)
    if not HasCombo() then return end
    local c = CreateFrame("Frame", nil, bar)
    c:SetSize(COMBO_MAX * DOT + (COMBO_MAX - 1) * DOT_GAP, DOT)
    c:SetPoint("BOTTOM", bar, "TOP", 0, 3)
    c.segs = {}
    for i = 1, COMBO_MAX do c.segs[i] = ComboDot(c, i) end
    c:Hide()
    bar.combo = c
end

------------------------------------------------------------------------
-- Werte
------------------------------------------------------------------------
local function RefreshPower()
    local pp = bar.pp
    pp:SetStatusBarColor(PowerColor("player"))
    if not pcall(function()
        pp:SetMinMaxValues(0, UnitPowerMax("player"))
        pp:SetValue(UnitPower("player"))
    end) then pp:SetValue(0) end
end

local function RefreshComboPoints()
    local c = bar.combo
    if not c then return end
    local show = ComboWanted()
    c:SetShown(show)
    if show then SetLiveCombo(c) end
end

------------------------------------------------------------------------
-- An die Plakette des Ziels haengen
------------------------------------------------------------------------
local function TargetPlateFrame()
    if not C_NamePlate or not UnitExists("target") or UnitIsUnit("target", "player") then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target")
    if not ok or not plate then return nil end
    if plate.IsForbidden and plate:IsForbidden() then return nil end
    return plate
end

-- Lebensbalken der Blizzard-Plakette (Classic: UnitFrame.healthBar, Retail: im HealthBarsContainer)
local function HealthBarOf(plate)
    local uf = plate.UnitFrame
    if not uf then return nil end
    return uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar)
end

local function Detach()
    bar:Hide()
    bar:SetParent(UIParent)
    bar:ClearAllPoints()
    bar.plate = nil
end

local function RefreshTargetPlate()
    if not bar then return end
    local plate = DB.targetPlate ~= false and TargetPlateFrame()
    if not plate then Detach() return end
    if plate ~= bar.plate then
        local anchor = HealthBarOf(plate) or plate
        local ok = pcall(function()
            bar:SetParent(plate)
            bar:ClearAllPoints()
            bar:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 1)
            bar:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 1)
        end)
        if not ok then Detach() return end
        bar.plate = plate
        bar:SetFrameLevel(anchor:GetFrameLevel() + 5)
    end
    RefreshPower()
    RefreshComboPoints()
    bar:Show()
end

------------------------------------------------------------------------
-- Events (eigener Frame; pcall: Events, die der Client nicht kennt, auslassen)
------------------------------------------------------------------------
local events = CreateFrame("Frame")
local POWER_EVENTS = { UNIT_POWER_FREQUENT = true, UNIT_MAXPOWER = true, UNIT_DISPLAYPOWER = true }
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED",
                     "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_COMBO_POINTS",
                     "UPDATE_SHAPESHIFT_FORM" }) do
    pcall(events.RegisterEvent, events, e)
end
for _, e in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
    pcall(events.RegisterUnitEvent, events, e, "player")
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then Build() end
    if not bar then return end
    if POWER_EVENTS[event] then
        if bar:IsShown() then RefreshPower() end
    elseif event == "UNIT_POWER_UPDATE" or event == "PLAYER_COMBO_POINTS" then
        if bar:IsShown() then RefreshComboPoints() end
    else
        -- Zielwechsel, Plakette kommt/geht, Formwechsel: neu anhaengen bzw. abnehmen
        RefreshTargetPlate()
    end
end)

-- fuer die anderen Dateien
ns.RefreshTargetPlate = RefreshTargetPlate
