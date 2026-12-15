-- SlimFrames: schlichter Stil der Ziel-Plakette (Option DB.plateFlat), genau nach der Skizze
--   Rahmen um alle Balken mit abgeschnittenen Ecken, je 1 Bildschirmpixel: silberner Rand, dunkel, grauer
--   Innenrand, dunkel; darin Leben 122x6 (Farbe wie Blizzard, etwas dunkler, oben 1 hoch heller Glanz) und meine
--   Ressource (Hoehen in TargetPlate.lua, oben 1 hoch Glanz). Stufe im Kaestchen 22x13 rechts daneben (7 Abstand,
--   brauner Rand), Name in 8 mittig 2 ueber dem Rahmen, Combo-Dreiecke direkt darunter.
--   Runde Ecken (Stufenkaestchen): Viertel einer Kreis-Grafik (Media\Kreis.tga), dazwischen Flaechen.
--   BuildFlat(P) legt die Teile an, PlaceFlat(P, hb, below) legt sie um Blizzards Lebensbalken,
--   ShowFlat(P, on) zeigt sie, FlatHealthColor/FlatPowerColor faerben (TargetPlate.lua).

local ADDON, ns = ...
local FLAT = ns.FLAT -- Core.lua

local DISC = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Kreis"
local FRAME_W, FRAME_H = 130, 20
local HP_W, HP_H = 122, 6                 -- Leben: 122 breit, 6 hoch (Skizze: 8)
local LEVEL_W, LEVEL_H, LEVEL_GAP = 22, 13, 7
local NAME_Y = 2                           -- Name ueber dem Rahmen
local SILVER = { 0.78, 0.78, 0.80 }        -- Aussenrand (wie unsere Klammern)
local DARK = { 0.086, 0.086, 0.086 }       -- Flaeche
local RIM = { 0.361, 0.361, 0.361 }        -- grauer Innenrand
local LEVEL_RIM = { 0.353, 0.314, 0.251 }  -- brauner Rand des Stufenkaestchens

-- Rechteck mit runden Ecken (Radius r) aus 7 Texturen; Liste der Teile, Lage: PlaceRound
local function RoundRect(owner, sub, r, col)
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
    New({ 0, 0.5, 0, 0.5 })
    New({ 0.5, 1, 0, 0.5 })
    New({ 0, 0.5, 0.5, 1 })
    New({ 0.5, 1, 0.5, 1 })
    New()
    New()
    New()
    parts.owner, parts.r = owner, r
    return parts
end

-- Teile eines RoundRect mit Abstand inset vom Rand legen (auch spaeter neu, z. B. pixelgenau);
-- radius: anderer Eckenradius als beim Anlegen (optional)
local function PlaceRound(parts, i, radius)
    local owner = parts.owner
    if radius then parts.r = radius end
    local r = parts.r
    for k, t in ipairs(parts) do
        t:ClearAllPoints()
        if k <= 4 then t:SetSize(r, r) end
    end
    parts[1]:SetPoint("TOPLEFT", i, -i)
    parts[2]:SetPoint("TOPRIGHT", -i, -i)
    parts[3]:SetPoint("BOTTOMLEFT", i, i)
    parts[4]:SetPoint("BOTTOMRIGHT", -i, i)
    parts[5]:SetPoint("TOPLEFT", i + r, -i)
    parts[5]:SetPoint("BOTTOMRIGHT", -i - r, i)
    parts[6]:SetPoint("TOPLEFT", i, -i - r)
    parts[6]:SetPoint("BOTTOMRIGHT", owner, "BOTTOMLEFT", i + r, i + r)
    parts[7]:SetPoint("TOPLEFT", owner, "TOPRIGHT", -i - r, -i - r)
    parts[7]:SetPoint("BOTTOMRIGHT", -i, i + r)
end

-- Ring des Rahmens aus nur zwei Flaechen (waagrecht + senkrecht, keine Naehte, die bei der
-- Pixel-Rundung schwarze Striche ergeben); Ecke um chamfer abgeschnitten (abgerundet wirkend)
local function Ring(owner, sub, col)
    local ring = {}
    for i = 1, 2 do
        local t = owner:CreateTexture(nil, "BACKGROUND", nil, sub)
        t:SetColorTexture(col[1], col[2], col[3], 1)
        ring[i] = t
    end
    return ring
end

local function PlaceRing(ring, i, c)
    local h, v = ring[1], ring[2]
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", i + c, -i)
    h:SetPoint("BOTTOMRIGHT", -i - c, i)
    v:ClearAllPoints()
    v:SetPoint("TOPLEFT", i, -i - c)
    v:SetPoint("BOTTOMRIGHT", -i, i + c)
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
    -- Ringe von aussen nach innen, je 1 Bildschirmpixel; Lage in PlaceFlat
    f.rings = {
        Ring(f, -4, SILVER),
        Ring(f, -3, DARK),
        Ring(f, -2, RIM),
        Ring(f, -1, DARK), -- Innenflaeche hinter den Balken
    }
    P.flat = f
    -- Stufenkaestchen: Texturen direkt am Kaestchen (unter dessen Schrift)
    P.level.flatParts = {}
    local rim, inner = RoundRect(P.level, -2, 4, LEVEL_RIM), RoundRect(P.level, -1, 3, DARK)
    PlaceRound(rim, 0)
    PlaceRound(inner, 1)
    AddAll(P.level.flatParts, rim)
    AddAll(P.level.flatParts, inner)
    P.hp.shine = Shine(P.hp, 1)
    P.pp.shine = Shine(P.pp, 1)
    P.me.shine = Shine(P.me, 1)
end

-- Glanz an die (evtl. neue) Fuellungs-Textur haengen
local function AnchorShine(bar)
    local fill = bar:GetStatusBarTexture()
    bar.shine:ClearAllPoints()
    bar.shine:SetPoint("TOPLEFT", fill, "TOPLEFT")
    bar.shine:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
end

-- Alles um Blizzards Lebensbalken legen: Leben mittig auf dessen Mitte
-- below: Hoehe aller Balken unter dem Leben des Ziels. Rahmen pixelgenau: silber, dunkel, grau,
-- dunkel je 1 Bildschirmpixel (Einheiten werden bei der Skalierung sonst 1 oder 2 Pixel breit),
-- Ecken von Silber und Grau um 1 Pixel abgeschnitten
local function PlaceFlat(P, hb, below)
    local f = P.flat
    local px = 1
    pcall(function() px = PixelUtil.GetPixelToUIUnitFactor() / P:GetEffectiveScale() end)
    local inset = 4 * px -- Balken nach den vier Ringen
    f:SetSize(HP_W + 2 * inset, 2 * inset + HP_H + below)
    f:ClearAllPoints()
    f:SetPoint("TOP", hb, "CENTER", 0, inset + HP_H / 2) -- Leben mittig auf Blizzards
    f:SetFrameLevel(P:GetFrameLevel())
    -- silber und grau an den Ecken 1 Pixel abgeschnitten, die dunklen Ringe fuellen die Ecken
    for i, ring in ipairs(f.rings) do PlaceRing(ring, (i - 1) * px, (i % 2 == 1) and px or 0) end
    P.hp:ClearAllPoints()
    P.hp:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
    P.hp:SetPoint("TOPRIGHT", f, "TOPRIGHT", -inset, -inset)
    P.hp:SetHeight(HP_H)
    P.level:ClearAllPoints()
    P.level:SetSize(LEVEL_W, LEVEL_H)
    P.level:SetPoint("LEFT", f, "RIGHT", LEVEL_GAP, 0)
    P.name:ClearAllPoints()
    P.name:SetWidth(FRAME_W)
    P.name:SetPoint("BOTTOM", f, "TOP", 0, NAME_Y)
    AnchorShine(P.hp)
    AnchorShine(P.pp)
    AnchorShine(P.me)
end

local function ShowFlat(P, on)
    P.flat:SetShown(on)
    for _, t in ipairs(P.level.flatParts) do t:SetShown(on) end
    P.hp.shine:SetShown(on)
    P.pp.shine:SetShown(on)
    P.me.shine:SetShown(on)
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

-- mein Leben: Glanz wie bei der Ressource (halb zu Weiss, 70 %)
local function FlatMyHealthColor(P, r, g, b)
    P.me.shine:SetVertexColor(r + (1 - r) * 0.5, g + (1 - g) * 0.5, b + (1 - b) * 0.5, 0.7)
end

-- fuer die anderen Dateien
ns.BuildFlat = BuildFlat
ns.PlaceFlat = PlaceFlat
ns.ShowFlat = ShowFlat
ns.FlatHealthColor = FlatHealthColor
ns.FlatPowerColor = FlatPowerColor
ns.FlatMyHealthColor = FlatMyHealthColor
