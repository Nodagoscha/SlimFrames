-- SlimFrames: eigene Plakette fuer das Ziel, ueber Blizzards Namensplakette gelegt
--   Von oben nach unten: eigene Debuffs als Balken (wie die My-DoTs am Target-Frame), Lebensbalken
--   (auf Blizzards Lebensbalken, etwas hoeher, mit unserer Textur, Name darin), eigene Ressource (Energie,
--   Mana, Wut ... in der Farbe des Player-Frames), Combopunkte als Kreise (nur Schurke bzw. Druide
--   in Katze, wie ComboPoints.lua), ganz unten der Zauberbalken (rutscht hoch ohne Kreise).
--   Blizzards Lebens- und Zauberbalken, Name und Debuff-Icons (BuffFrame) werden unsichtbar
--   (Alpha 0), solange wir an der Plakette haengen; Stufe und Zielmarkierung bleiben Blizzards.
--   Alles wird einmal gebaut und wandert beim Zielwechsel an die neue Plakette (Parent = Plakette:
--   blendet und skaliert mit ihr). Verbotene Plaketten (IsForbidden) werden ausgelassen.
--   Werte koennten secret sein: nur an StatusBars gereicht, Aufrufe in pcall. Die Kreise sind
--   StatusBars mit runder Maske und Min/Max i-1..i: gefuellt = ganzer Kreis, sonst leer.
--   Die Debuff-Balken zeichnet Blizzards AuraContainer (Dots.lua); er wird beim ersten Anhaengen
--   gebaut, weil erst dann die Breite der Plakette bekannt ist (gilt danach bis /reload).
--   Ein/Aus: DB.targetPlate (Config.lua). RefreshTargetPlate() (Config.lua)

local ADDON, ns = ...
local CAST_EVENTS, DB, HealthColor, PP_H, PowerColor = ns.CAST_EVENTS, ns.DB, ns.HealthColor, ns.PP_H, ns.PowerColor -- Core.lua
local AddBarBg, FontPath, RolePath = ns.AddBarBg, ns.FontPath, ns.RolePath -- Media.lua
local UpdateCast = ns.UpdateCast -- Bars.lua
local CreateNativeDots, RefreshNativeDots = ns.CreateNativeDots, ns.RefreshNativeDots -- Dots.lua
local COMBO_COLOR, ComboWanted, HasCombo, SetLiveCombo = ns.COMBO_COLOR, ns.ComboWanted, ns.HasCombo, ns.SetLiveCombo -- ComboPoints.lua

local BAR_H = PP_H - 1 -- Hoehe der Ressourcenleiste (die Plakette ist klein)
local CAST_H = 6
local HP_EXTRA = 6 -- so viel hoeher als Blizzards Lebensbalken (waechst nach oben)
local NAME_SIZE = 9
local CAST_COLOR = { 0.95, 0.75, 0.2 } -- wie der Zauberbalken am Target-Frame
local COMBO_MAX = 5
local DOT, DOT_GAP = 8, 3 -- Durchmesser und Abstand der Combo-Kreise
local DEBUFF_MAX, DEBUFF_H = 4, 6 -- Debuff-Balken: hoechstens 4, Balken und Icon 6 hoch
local DEFAULT_W = 110 -- Breite, falls die Plakette (noch) keine meldet
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask" -- runde Alpha-Maske

-- bar: Rahmen um Leben + Ressource; bar.hp, bar.name, bar.pp, bar.cast, bar.combo (nur Schurke/Druide),
-- bar.debuffs (Halter der Debuff-Balken), bar.plate (aktuelle Plakette), bar.hidden (Blizzard-Teile)
local bar
local castF = { unit = "target" } -- fuer UpdateCast (Bars.lua): .cast, .unit

------------------------------------------------------------------------
-- Bauen
------------------------------------------------------------------------
local function NewBar(parent, role)
    local s = CreateFrame("StatusBar", nil, parent)
    s:SetStatusBarTexture((RolePath(role)))
    AddBarBg(s, role)
    return s
end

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
    bar.hidden = {}
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.65) -- 1-px-Rand und Fuge wie an den Frames
    -- Ressource unten (untere Schneide), Leben darueber bis zum oberen Rand - wie am Target-Frame
    bar.pp = NewBar(bar, "pp")
    bar.pp:SetPoint("BOTTOMLEFT", 1, 1)
    bar.pp:SetPoint("BOTTOMRIGHT", -1, 1)
    bar.pp:SetHeight(BAR_H)
    bar.hp = NewBar(bar, "hpEdge")
    bar.hp:SetPoint("TOPLEFT", 1, -1)
    bar.hp:SetPoint("BOTTOMRIGHT", bar.pp, "TOPRIGHT", 0, 1)
    -- Name im Lebensbalken, links; zu lang wird abgeschnitten
    bar.name = bar.hp:CreateFontString(nil, "OVERLAY")
    bar.name:SetFont(FontPath(DB.font), NAME_SIZE, "OUTLINE")
    bar.name:SetPoint("LEFT", bar.hp, "LEFT", 2, 0)
    bar.name:SetPoint("RIGHT", bar.hp, "RIGHT", -2, 0)
    bar.name:SetJustifyH("LEFT")
    bar.name:SetWordWrap(false)
    -- Zauberbalken ganz unten (Lage: PlaceCast)
    bar.cast = NewBar(bar)
    bar.cast:SetStatusBarColor(CAST_COLOR[1], CAST_COLOR[2], CAST_COLOR[3])
    bar.cast:SetHeight(CAST_H)
    bar.cast:Hide()
    castF.cast = bar.cast
    -- Halter der Debuff-Balken ueber dem Rahmen (Inhalt beim ersten Anhaengen)
    bar.debuffs = CreateFrame("Frame", nil, bar)
    bar.debuffs:SetHeight(1)
    bar.debuffs:SetPoint("BOTTOM", bar, "TOP", 0, 0)
    if not HasCombo() then return end
    -- Combo-Kreise mittig unter dem Rahmen
    local c = CreateFrame("Frame", nil, bar)
    c:SetSize(COMBO_MAX * DOT + (COMBO_MAX - 1) * DOT_GAP, DOT)
    c:SetPoint("TOP", bar, "BOTTOM", 0, -3)
    c.segs = {}
    for i = 1, COMBO_MAX do c.segs[i] = ComboDot(c, i) end
    c:Hide()
    bar.combo = c
end

-- Debuff-Balken bauen, sobald die Breite der Plakette bekannt ist (Icon + Balken = Lebensbalken)
local function BuildDebuffs(w)
    local d = bar.debuffs
    if d.dotContainers then return end
    if not w or w <= 0 then w = DEFAULT_W end
    d:SetWidth(w)
    d.unit, d.dotW, d.dotInset, d.dotMax, d.dotH = "target", w, 0, DEBUFF_MAX, DEBUFF_H
    d.dotMirrored = false
    CreateNativeDots(d)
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

local function RefreshName()
    if not pcall(bar.name.SetText, bar.name, UnitName("target")) then bar.name:SetText("") end
end

local function RefreshHealth()
    local hp = bar.hp
    hp:SetStatusBarColor(HealthColor("target"))
    pcall(function()
        hp:SetMinMaxValues(0, UnitHealthMax("target"))
        hp:SetValue(UnitHealth("target"))
    end)
end

------------------------------------------------------------------------
-- Zauberbalken unter den Combo-Kreisen, ohne Kreise direkt unter dem Rahmen
------------------------------------------------------------------------
local function PlaceCast()
    local c = bar.combo
    local top = c and c:IsShown() and c or bar
    local gap = top == bar and 2 or 3
    bar.cast:ClearAllPoints()
    bar.cast:SetPoint("TOP", top, "BOTTOM", 0, -gap)
    bar.cast:SetPoint("LEFT", bar, "LEFT", 1, 0)
    bar.cast:SetPoint("RIGHT", bar, "RIGHT", -1, 0)
end

local function RefreshComboPoints()
    local c = bar.combo
    if not c then return end
    local show = ComboWanted()
    if show ~= c:IsShown() then
        c:SetShown(show)
        PlaceCast() -- Zauberbalken unter die Kreise bzw. wieder hoch
    end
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

-- Lebens-, Zauberbalken und Debuff-Icons der Blizzard-Plakette (den Namen: UnitFrame.name) (Classic: UnitFrame.healthBar/castBar,
-- Retail: im HealthBarsContainer bzw. CastBarsContainer)
local function HealthBarOf(plate)
    local uf = plate.UnitFrame
    if not uf then return nil end
    return uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar)
end

local function CastBarOf(plate)
    local uf = plate.UnitFrame
    if not uf then return nil end
    return uf.castBar or (uf.CastBarsContainer and uf.CastBarsContainer.castBar)
end

-- Blizzards Debuff-Icons ueber dem Namen (Restzeit, Stapel); unsere Balken ersetzen sie
local function AurasOf(plate)
    local uf = plate.UnitFrame
    if not uf then return nil end
    return uf.BuffFrame or uf.AurasFrame
end

-- Blizzard setzt Alpha selbst wieder hoch (Zauberbalken beim Start, Einblenden): solange der Teil
-- versteckt sein soll, gleich wieder auf 0. slimSetting verhindert, dass der Haken sich selbst ruft.
local function KeepHidden(self)
    if not self.slimHidden or self.slimSetting then return end
    self.slimSetting = true
    pcall(self.SetAlpha, self, 0)
    self.slimSetting = nil
end

-- Blizzard-Teil unsichtbar machen; Haken einmal je Balken (Plaketten werden wiederverwendet)
local function HideBlizzard(region)
    if not region then return end
    region.slimHidden = true
    pcall(region.SetAlpha, region, 0)
    if not region.slimHooked then
        region.slimHooked = true
        pcall(hooksecurefunc, region, "SetAlpha", KeepHidden)
        if region.HookScript then pcall(region.HookScript, region, "OnShow", KeepHidden) end
    end
    bar.hidden[#bar.hidden + 1] = region
end

local function RestoreBlizzard()
    for i, region in ipairs(bar.hidden) do
        region.slimHidden = nil
        pcall(region.SetAlpha, region, 1)
        bar.hidden[i] = nil
    end
end

local function Detach()
    RestoreBlizzard()
    bar:Hide()
    bar:SetParent(UIParent)
    bar:ClearAllPoints()
    bar.plate = nil
end

local function Attach(plate)
    RestoreBlizzard() -- vorige Plakette wieder wie Blizzard sie zeichnet
    local hb = HealthBarOf(plate)
    local anchor = hb or plate
    local ok = pcall(function()
        bar:SetParent(plate)
        bar:ClearAllPoints()
        -- Leben auf Blizzards Lebensbalken (unten buendig, oben HP_EXTRA hoeher), Rand darum,
        -- Ressource darunter
        bar:SetPoint("TOPLEFT", anchor, "TOPLEFT", -1, 1 + HP_EXTRA)
        bar:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 1, -(BAR_H + 2))
    end)
    if not ok then return false end
    bar.plate = plate
    bar:SetFrameLevel(anchor:GetFrameLevel() + 5)
    HideBlizzard(hb)
    HideBlizzard(CastBarOf(plate))
    HideBlizzard(AurasOf(plate))
    HideBlizzard(plate.UnitFrame and plate.UnitFrame.name) -- unser Name steht im Lebensbalken
    BuildDebuffs(hb and hb:GetWidth())
    PlaceCast()
    return true
end

local function RefreshTargetPlate()
    if not bar then return end
    local plate = DB.targetPlate ~= false and TargetPlateFrame()
    if not plate then Detach() return end
    if plate ~= bar.plate and not Attach(plate) then Detach() return end
    RefreshPower()
    RefreshHealth()
    RefreshName()
    RefreshComboPoints()
    UpdateCast(castF)
    RefreshNativeDots(bar.debuffs)
    bar:Show()
end

------------------------------------------------------------------------
-- Events (eigener Frame; pcall: Events, die der Client nicht kennt, auslassen)
------------------------------------------------------------------------
local events = CreateFrame("Frame")
local POWER_EVENTS = { UNIT_POWER_FREQUENT = true, UNIT_MAXPOWER = true, UNIT_DISPLAYPOWER = true }
local HEALTH_EVENTS = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true, UNIT_FACTION = true }
local NAME_EVENT = "UNIT_NAME_UPDATE"
local CAST_EVENT = {}
for _, e in ipairs(CAST_EVENTS) do CAST_EVENT[e] = true end

for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED",
                     "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_COMBO_POINTS",
                     "UPDATE_SHAPESHIFT_FORM" }) do
    pcall(events.RegisterEvent, events, e)
end
for _, e in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
    pcall(events.RegisterUnitEvent, events, e, "player")
end
for e in pairs(HEALTH_EVENTS) do pcall(events.RegisterUnitEvent, events, e, "target") end
for e in pairs(CAST_EVENT) do pcall(events.RegisterUnitEvent, events, e, "target") end
pcall(events.RegisterUnitEvent, events, NAME_EVENT, "target")

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then Build() end
    if not bar then return end
    if POWER_EVENTS[event] then
        if bar:IsShown() then RefreshPower() end
    elseif HEALTH_EVENTS[event] then
        if bar:IsShown() then RefreshHealth() end
    elseif event == NAME_EVENT then
        if bar:IsShown() then RefreshName() end
    elseif CAST_EVENT[event] then
        if bar:IsShown() then UpdateCast(castF) end
    elseif event == "UNIT_POWER_UPDATE" or event == "PLAYER_COMBO_POINTS" then
        if bar:IsShown() then RefreshComboPoints() end
    else
        -- Zielwechsel, Plakette kommt/geht, Formwechsel: neu anhaengen bzw. abnehmen
        RefreshTargetPlate()
    end
end)

-- fuer die anderen Dateien
ns.RefreshTargetPlate = RefreshTargetPlate
