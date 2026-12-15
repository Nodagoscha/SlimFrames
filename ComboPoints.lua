-- SlimFrames: Combopunkte unter dem Target-Frame (Schurke immer, Druide nur in Katzengestalt)
--   Schmale Leiste (PP_H) direkt unter dem Frame, innerhalb der Klammer-Enden, 5 Segmente;
--   Lage und Spiegelung setzt Layout.lua (PlaceCombo), der Zauberbalken rutscht darunter.
--   Option DB.comboPlate: stattdessen Dreiecke an der Ziel-Plakette (TargetPlate.lua), Leiste aus.
--   Andere Klassen bekommen keine Leiste. Testmodus: 3 von 5 (auch Druide ausserhalb der Katze).
--   Die Punkte koennten secret sein: nichts verrechnet. Jedes Segment ist eine StatusBar mit
--   Min/Max i-1..i, alle bekommen denselben Wert -> gefuellt, sobald Punkt i erreicht ist.
--   CreateComboBar(f) (CreateUnitFrame, nur Target), RefreshCombo(f) (Update);
--   HasCombo, ComboWanted, SetLiveCombo(c), COMBO_COLOR auch fuer die Ziel-Plakette (TargetPlate.lua)

local ADDON, ns = ...
local S = ns.state
local DB, PlayerClass, PP_H, TEST = ns.DB, ns.PlayerClass, ns.PP_H, ns.TEST -- Core.lua
local AddBarBg, RolePath = ns.AddBarBg, ns.RolePath -- Media.lua
local ApplyMirror = ns.ApplyMirror -- Layout.lua

local MAX = 5
local COLOR = { 0.90, 0.20, 0.12 } -- rot wie Blizzards Combopunkte
local CAT_FORM = 1 -- GetShapeshiftFormID() der Katzengestalt

local function HasCombo()
    local class = PlayerClass()
    return class == "ROGUE" or class == "DRUID"
end

-- Gerade zeigen? Druide nur in Katzengestalt (im Testmodus immer)
local function Wanted()
    if PlayerClass() ~= "DRUID" or S.testMode then return true end
    return GetShapeshiftFormID ~= nil and GetShapeshiftFormID() == CAT_FORM
end

-- Wert an alle Segmente (nil/secret: Fehler -> pcall beim Aufrufer)
local function SetPoints(c, n)
    for _, s in ipairs(c.segs) do s:SetValue(n) end
end

local function LivePoints(c)
    if pcall(function() SetPoints(c, GetComboPoints("player", "target")) end) then return end
    if not pcall(function() SetPoints(c, UnitPower("player", Enum.PowerType.ComboPoints)) end) then
        SetPoints(c, 0)
    end
end

local function RefreshCombo(f)
    local c = f.combo
    if not c then return end
    -- Option: Dreiecke an der Ziel-Plakette statt hier (nur solange die Plakette selbst an ist)
    local show = Wanted() and not (DB.comboPlate == true and DB.targetPlate ~= false)
    if show ~= c:IsShown() then
        c:SetShown(show)
        ApplyMirror(f) -- Zauberbalken unter die Leiste bzw. wieder hoch
    end
    if not show then return end
    if S.testMode then SetPoints(c, TEST.target.combo) else LivePoints(c) end
end

local function CreateComboBar(f)
    if not HasCombo() then return end
    local c = CreateFrame("Frame", nil, f)
    c:SetHeight(PP_H + 2)
    c.bg = c:CreateTexture(nil, "BACKGROUND")
    c.bg:SetAllPoints()
    c.bg:SetColorTexture(0, 0, 0, 0.65) -- wie f.bg: 1-px-Rand und Fugen
    c.segs = {}
    for i = 1, MAX do
        local s = CreateFrame("StatusBar", nil, c)
        s:SetHeight(PP_H)
        s:SetStatusBarTexture((RolePath())) -- wie der Zauberbalken des Ziels
        s:SetStatusBarColor(COLOR[1], COLOR[2], COLOR[3])
        s:SetMinMaxValues(i - 1, i)
        s:SetValue(0)
        AddBarBg(s)
        c.segs[i] = s
    end
    c:Hide()
    f.combo = c
    TEST.target.combo = 3
    -- Punkte (UNIT_POWER_UPDATE "COMBO_POINTS", aeltere Clients PLAYER_COMBO_POINTS) und Formwechsel;
    -- Zielwechsel ueber das Update des Target-Frames. pcall: unbekannte Events auslassen
    pcall(c.RegisterUnitEvent, c, "UNIT_POWER_UPDATE", "player")
    pcall(c.RegisterEvent, c, "PLAYER_COMBO_POINTS")
    pcall(c.RegisterEvent, c, "UPDATE_SHAPESHIFT_FORM")
    c:SetScript("OnEvent", function()
        if not S.testMode then RefreshCombo(f) end
    end)
end

-- fuer die anderen Dateien
ns.CreateComboBar = CreateComboBar
ns.RefreshCombo = RefreshCombo
ns.HasCombo = HasCombo -- TargetPlate.lua
ns.ComboWanted = Wanted
ns.SetLiveCombo = LivePoints
ns.COMBO_COLOR = COLOR
