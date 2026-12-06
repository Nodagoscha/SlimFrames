-- SlimFrames: Schriften, Klammer-Formen und Klinge-Texturen
--   Schriften: FontList, FontPath, ApplyFonts (LibSharedMedia, falls vorhanden)
--   Klammern:  CAP_STYLES (Ohne/Schmal), CapStyle, CAP_INSET, ApplyCapStyle, SetCapMarks (Elite gold, Totenkopf rot), IsPartyUnit
--   Balken:    RolePath(role) -> Textur, AddBarBg/AddTopBarBg/ShadeBarBg (dunkler Hintergrund)

local ADDON, ns = ...
local DB, frames, PP_H = ns.DB, ns.frames, ns.PP_H -- Core.lua

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"

------------------------------------------------------------------------
-- Schriften (LibSharedMedia, falls ein anderes Addon es mitbringt)
------------------------------------------------------------------------
local BUILTIN_FONTS = {
    { "Friz Quadrata TT", "Fonts\\FRIZQT__.TTF" },
    { "Arial Narrow", "Fonts\\ARIALN.TTF" },
    { "Skurri", "Fonts\\skurri.ttf" },
    { "Morpheus", "Fonts\\MORPHEUS.ttf" },
}

local function LSM()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

local function FontList()
    local list = { "Standard" }
    local lsm = LSM()
    if lsm then
        for _, n in ipairs(lsm:List("font")) do list[#list + 1] = n end
    else
        for _, e in ipairs(BUILTIN_FONTS) do list[#list + 1] = e[1] end
    end
    return list
end

local function FontPath(name)
    if not name or name == "Standard" then return STANDARD_TEXT_FONT end
    local lsm = LSM()
    local p = lsm and lsm:Fetch("font", name, true)
    if p then return p end
    for _, e in ipairs(BUILTIN_FONTS) do
        if e[1] == name then return e[2] end
    end
    return STANDARD_TEXT_FONT
end

local function ApplyFonts()
    local path = FontPath(DB.font)
    for _, f in pairs(frames) do
        f.hpText:SetFont(path, 11, "")
        f.name:SetFont(path, 11, "")
    end
end

------------------------------------------------------------------------
-- Silberne Klammern links/rechts um jeden Frame.
-- tex: linke Textur (rechts per TexCoord gespiegelt), w: Breite, out: wie weit sie nach aussen
-- ragt, over: wie weit ueber/unter den Frame, mid: Mitte der Stange ab Frame-Kante (Status-Punkt),
-- slice: Anteil der Texturhoehe fuer oberes/unteres Ende (Fase); der Teil dazwischen ist gerade
-- und darf beim Gruppenblock gestreckt werden.
------------------------------------------------------------------------
local CAP_STYLES = {
    { name = "Ohne", out = 0, mid = 0 },
    -- schmale gerade Silberleiste direkt an der Frame-Kante, 1 px hoeher als die Balken
    { name = "Schmal", tex = "Schmal", w = 3, out = 3, over = 1, slice = 0.07, mid = 1.5 },
}

-- DoT-, Cast- und Bedrohungsbalken sind je Seite so viel schmaler als der Frame
-- und liegen damit innerhalb der Klammer-Enden (bei jeder Form, auch "Ohne")
local CAP_INSET = 6

local function CapStyle()
    for _, s in ipairs(CAP_STYLES) do
        if s.name == DB.capStyle then return s end
    end
    return CAP_STYLES[2] -- Schmal (Standard; auch fuer gespeicherte, gestrichene Formen)
end

-- Gruppenframes bekommen keine eigenen Klammern, sondern eine gemeinsame um den Block (Party.lua)
local function IsPartyUnit(unit)
    return unit:find("^party") ~= nil
end

-- Klammern platzieren (Textur, Groesse, Position beider Seiten).
-- Nur die Klammer-Texturen ein-/ausblenden, nicht f.caps: daran haengen auch Zielmarkierung,
-- Krone und PvP-Wappen (Markers.lua), die immer sichtbar bleiben muessen.
local function PlaceCaps(f)
    local s = CapStyle()
    local show = s.tex ~= nil and not IsPartyUnit(f.key)
    local l, r = f.caps.left, f.caps.right
    l:SetShown(show); r:SetShown(show)
    if not show then return end
    l:SetTexture(MEDIA .. s.tex)
    r:SetTexture(MEDIA .. s.tex)
    r:SetTexCoord(1, 0, 0, 1) -- gespiegelt
    l:SetWidth(s.w); r:SetWidth(s.w)
    l:ClearAllPoints(); r:ClearAllPoints()
    l:SetPoint("TOPLEFT", f, "TOPLEFT", -s.out, s.over)
    l:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", -s.out, -s.over)
    r:SetPoint("TOPRIGHT", f, "TOPRIGHT", s.out, s.over)
    r:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", s.out, -s.over)
end

-- Kennzeichen auf den Klammern (f.capGold/f.capSkull merken den Zustand fuer ApplyCapStyle):
--   gold:  Elitegegner -> silberne Klammer golden einfaerben
--   skull: Totenkopf-Gegner (Stufe ??) -> roter Doppelstreifen quer ueber die Mitte jeder Klammer
--          in Klammer-Textur und -Breite, rot eingefaerbt (Masse: SKULL_H/SKULL_GAP)
local CAP_GOLD, CAP_PLAIN = { 1.0, 0.78, 0.25 }, { 1, 1, 1 } -- PLAIN: Textur unveraendert (silbern)
local SKULL_RED = { 0.90, 0.08, 0.08 }
local SKULL_H, SKULL_GAP = 12, 6 -- Streifendicke, Luecke (12-6-12)

local function SetCapMarks(f, gold, skull)
    f.capGold, f.capSkull = gold, skull
    local l, r = f.caps.left, f.caps.right
    local c = gold and CAP_GOLD or CAP_PLAIN
    l:SetVertexColor(c[1], c[2], c[3])
    r:SetVertexColor(c[1], c[2], c[3])

    local s = CapStyle()
    skull = skull and s.tex ~= nil and l:IsShown()
    if not f.caps.stripes then
        if not skull then return end
        f.caps.stripes = {}
        for i = 1, 4 do
            local t = f.caps:CreateTexture(nil, "OVERLAY", nil, 1) -- ueber der Klammer
            t:SetVertexColor(SKULL_RED[1], SKULL_RED[2], SKULL_RED[3])
            f.caps.stripes[i] = t
        end
    end
    -- PixelUtil rastet auf echte Bildschirmpixel ein: bei UI-Skalierung < 1 wuerden duenne
    -- Linien sonst verschwimmen oder gar nicht gezeichnet
    local size = PixelUtil and PixelUtil.SetSize or function(t, w, h) t:SetSize(w, h) end
    local point = PixelUtil and PixelUtil.SetPoint or function(t, ...) t:SetPoint(...) end
    local mid = math.floor(f:GetHeight() / 2)
    for i, t in ipairs(f.caps.stripes) do
        t:SetShown(skull)
        if skull then
            -- Streifen 1 ueber, Streifen 2 unter der Mitte, dazwischen SKULL_GAP Luecke.
            -- Gleiche Textur wie die Klammer (gerades Mittelstueck, rechts gespiegelt) -> gleicher
            -- Verlauf, nur rot eingefaerbt; gleiche Breite und Lage wie die Klammer.
            local y = (i % 2 == 1) and -(mid - SKULL_GAP / 2 - SKULL_H) or -(mid + SKULL_GAP / 2)
            t:SetTexture(MEDIA .. s.tex)
            size(t, s.w, SKULL_H)
            t:ClearAllPoints()
            if i <= 2 then
                t:SetTexCoord(0, 1, 0.45, 0.55)
                point(t, "TOPLEFT", f, "TOPLEFT", -s.out, y)
            else
                t:SetTexCoord(1, 0, 0.45, 0.55)
                point(t, "TOPRIGHT", f, "TOPRIGHT", s.out, y)
            end
        end
    end
end

-- Form auf einen Frame anwenden und Kennzeichen (Gold/Totenkopf) neu setzen
local function ApplyCapStyle(f)
    PlaceCaps(f)
    SetCapMarks(f, f.capGold, f.capSkull)
end

------------------------------------------------------------------------
-- Balken: immer "Klinge" - der Frame ist eine Klinge. Oberer Balken
-- (Blitzschlagschild/Aspekt/Dornen/Bedrohung) = obere Schneide (hell), Health = Kehle,
-- Mana = untere Schneide (dunkel); ohne Fugen dazwischen. Die Balkenfarbe wird darueber gelegt.
-- Cast- und DoT-Balken (ohne Rolle) nutzen die Klinge-Textur mit Kanten und Rinne.
------------------------------------------------------------------------
local BLADE = MEDIA .. "Klinge"
local BLADE_TEX = {
    top = MEDIA .. "KlingeOben",
    hp = MEDIA .. "KlingeKehle",
    hpEdge = MEDIA .. "KlingeKehleKante", -- Health ohne oberen Balken: eigene obere Schneide
    pp = MEDIA .. "KlingeUnten",
}

-- Textur fuer einen Balken mit Rolle (top/hp/hpEdge/pp); ohne Rolle die normale Klinge
local function RolePath(role)
    return role and BLADE_TEX[role] or BLADE
end

-- Leerer Teil der Balken: dieselbe Textur wie der Balken (gleiche Schattierung), nur dunkel.
-- tex.slimRole: Rolle des Balkens (siehe RolePath); Layout.lua wechselt hp/hpEdge.
local BAR_BG_COLOR = { 0.13, 0.13, 0.15, 0.95 } -- sehr dunkel, Woelbung nur noch zu ahnen

local function ShadeBarBg(tex)
    tex:SetTexture((RolePath(tex.slimRole)))
    tex:SetVertexColor(BAR_BG_COLOR[1], BAR_BG_COLOR[2], BAR_BG_COLOR[3], BAR_BG_COLOR[4])
end

local function AddBarBg(bar, role)
    local tex = bar:CreateTexture(nil, "BACKGROUND")
    tex:SetAllPoints()
    tex.slimRole = role
    ShadeBarBg(tex)
    return tex
end

-- Leerer oberer Balken im Frame (ueber f.bg, unter dem Balken), sichtbar solange nichts aktiv ist.
-- Gleiche Lage wie der obere Balken: im 1-px-Rand oben, so dick wie der Manabalken.
local function AddTopBarBg(f)
    local tex = f:CreateTexture(nil, "BORDER")
    tex:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    tex:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    tex:SetHeight(PP_H)
    tex.slimRole = "top"
    ShadeBarBg(tex)
    return tex
end

-- fuer die anderen Dateien
ns.MEDIA = MEDIA
ns.FontList = FontList
ns.FontPath = FontPath
ns.ApplyFonts = ApplyFonts
ns.CAP_STYLES = CAP_STYLES
ns.CAP_INSET = CAP_INSET
ns.CapStyle = CapStyle
ns.IsPartyUnit = IsPartyUnit
ns.ApplyCapStyle = ApplyCapStyle
ns.SetCapMarks = SetCapMarks
ns.SKULL_RED = SKULL_RED
ns.SKULL_H = SKULL_H
ns.SKULL_GAP = SKULL_GAP
ns.RolePath = RolePath
ns.ShadeBarBg = ShadeBarBg
ns.AddBarBg = AddBarBg
ns.AddTopBarBg = AddTopBarBg
