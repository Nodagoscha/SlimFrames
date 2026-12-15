-- SlimFrames: schlichter Stil der Ziel-Plakette (Option DB.plateFlat), genau nach der Skizze
--   Rahmen 130x20 mit runden Ecken: gelber Rand (Radius 4), dunkle Flaeche, grauer Innenrand,
--   darin Leben 122x8 (Farbe wie Blizzard, etwas dunkler, oben 2 hoch heller Glanz) und meine
--   Ressource 4 hoch (oben 1 hoch Glanz). Stufe im Kaestchen 22x13 rechts daneben (7 Abstand,
--   brauner Rand), Name in 8 mittig 2 ueber dem Rahmen, Combo-Dreiecke direkt darunter.
--   Runde Ecken: Viertel einer Kreis-Grafik (Media\Kreis.tga) in den Ecken, dazwischen Flaechen.
--   BuildFlat(P) legt die Teile an, PlaceFlat(P, hb) legt sie um Blizzards Lebensbalken,
--   ShowFlat(P, on) zeigt sie, FlatHealthColor/FlatPowerColor faerben (TargetPlate.lua).

local ADDON, ns = ...
local FLAT = ns.FLAT -- Core.lua

local DISC = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Kreis"
local FRAME_W, FRAME_H = 130, 20
local HP_INSET, HP_H = 4, 8               -- Leben: 4 vom Rahmen, 122 breit, 8 hoch
local LEVEL_W, LEVEL_H, LEVEL_GAP, LEVEL_Y = 22, 13, 7, 3
local NAME_Y = 2                           -- Name ueber dem Rahmen
local YELLOW = { 0.949, 0.882, 0.290 }     -- gelber Auswahlrand
local DARK = { 0.086, 0.086, 0.086 }       -- Flaeche
local RIM = { 0.361, 0.361, 0.361 }        -- grauer Innenrand
local LEVEL_RIM = { 0.353, 0.314, 0.251 }  -- brauner Rand des Stufenkaestchens

-- Rechteck mit runden Ecken (Radius r, inset vom Rand von owner) aus 7 Texturen; Liste der Teile
local function RoundRect(owner, sub, r, inset, col)
    local parts = {}
    local function New(coords)
        local t = owner:CreateTexture(nil, "BACKGROUND", nil, sub)
        if coords then
            t:SetTexture(DISC)
            t:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
            t:SetSize(r, r)
        else
            t:SetTexture(FLAT)
        end
        t:SetVertexColor(col[1], col[2], col[3], 1)
        parts[#parts + 1] = t
        return t
    end
    local i = inset
    New({ 0, 0.5, 0, 0.5 }):SetPoint("TOPLEFT", i, -i)
    New({ 0.5, 1, 0, 0.5 }):SetPoint("TOPRIGHT", -i, -i)
    New({ 0, 0.5, 0.5, 1 }):SetPoint("BOTTOMLEFT", i, i)
    New({ 0.5, 1, 0.5, 1 }):SetPoint("BOTTOMRIGHT", -i, i)
    local mid = New()
    mid:SetPoint("TOPLEFT", i + r, -i)
    mid:SetPoint("BOTTOMRIGHT", -i - r, i)
    local left = New()
    left:SetPoint("TOPLEFT", i, -i - r)
    left:SetPoint("BOTTOMRIGHT", owner, "BOTTOMLEFT", i + r, i + r)
    local right = New()
    right:SetPoint("TOPLEFT", owner, "TOPRIGHT", -i - r, -i - r)
    right:SetPoint("BOTTOMRIGHT", -i, i + r)
    return parts
end

local function AddAll(list, parts)
    for _, t in ipairs(parts) do list[#list + 1] = t end
end

-- heller Glanz oben auf der Fuellung eines Balkens (folgt der Fuellung)
local function Shine(bar, h)
    local t = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    t:SetTexture(FLAT)
    t:SetHeight(h)
    return t
end

local function BuildFlat(P)
    local f = CreateFrame("Frame", nil, P)
    f:SetSize(FRAME_W, FRAME_H)
    f:Hide()
    RoundRect(f, -4, 4, 0, YELLOW)
    RoundRect(f, -3, 3, 1, DARK)
    RoundRect(f, -2, 3, 2, RIM)
    RoundRect(f, -1, 2, 3, DARK)
    P.flat = f
    -- Stufenkaestchen: Texturen direkt am Kaestchen (unter dessen Schrift)
    P.level.flatParts = {}
    AddAll(P.level.flatParts, RoundRect(P.level, -2, 4, 0, LEVEL_RIM))
    AddAll(P.level.flatParts, RoundRect(P.level, -1, 3, 1, DARK))
    P.hp.shine = Shine(P.hp, 2)
    P.pp.shine = Shine(P.pp, 1)
end

-- Glanz an die (evtl. neue) Fuellungs-Textur haengen
local function AnchorShine(bar)
    local fill = bar:GetStatusBarTexture()
    bar.shine:ClearAllPoints()
    bar.shine:SetPoint("TOPLEFT", fill, "TOPLEFT")
    bar.shine:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
end

-- Alles um Blizzards Lebensbalken legen: Leben mittig auf dessen Mitte
local function PlaceFlat(P, hb)
    local f = P.flat
    f:ClearAllPoints()
    f:SetPoint("CENTER", hb, "CENTER", 0, -(FRAME_H / 2 - HP_INSET - HP_H / 2))
    f:SetFrameLevel(P:GetFrameLevel())
    P.hp:ClearAllPoints()
    P.hp:SetPoint("TOPLEFT", f, "TOPLEFT", HP_INSET, -HP_INSET)
    P.hp:SetPoint("TOPRIGHT", f, "TOPRIGHT", -HP_INSET, -HP_INSET)
    P.hp:SetHeight(HP_H)
    P.level:ClearAllPoints()
    P.level:SetSize(LEVEL_W, LEVEL_H)
    P.level:SetPoint("TOPLEFT", f, "TOPRIGHT", LEVEL_GAP, -LEVEL_Y)
    P.name:ClearAllPoints()
    P.name:SetWidth(FRAME_W)
    P.name:SetPoint("BOTTOM", f, "TOP", 0, NAME_Y)
    AnchorShine(P.hp)
    AnchorShine(P.pp)
end

local function ShowFlat(P, on)
    P.flat:SetShown(on)
    for _, t in ipairs(P.level.flatParts) do t:SetShown(on) end
    P.hp.shine:SetShown(on)
    P.pp.shine:SetShown(on)
end

-- Leben: Blizzards Farbe etwas dunkler (rot -> #c41414), Glanz heller (#e04a4a, 60 %)
local function FlatHealthColor(P, r, g, b)
    P.hp:SetStatusBarColor(r * 0.77, g * 0.77, b * 0.77)
    P.hp.shine:SetVertexColor(0.29 + 0.59 * r, 0.29 + 0.59 * g, 0.29 + 0.59 * b, 0.6)
end

-- Ressource: Farbe wie der Player-Frame, Glanz halb zu Weiss (70 %)
local function FlatPowerColor(P, r, g, b)
    P.pp.shine:SetVertexColor(r + (1 - r) * 0.5, g + (1 - g) * 0.5, b + (1 - b) * 0.5, 0.7)
end

-- fuer die anderen Dateien
ns.BuildFlat = BuildFlat
ns.PlaceFlat = PlaceFlat
ns.ShowFlat = ShowFlat
ns.FlatHealthColor = FlatHealthColor
ns.FlatPowerColor = FlatPowerColor
