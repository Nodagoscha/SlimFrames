-- SlimFrames: Schriften, Klammer-Formen und Balken-Texturen

local ADDON, ns = ...
local DB, FLAT, frames = ns.DB, ns.FLAT, ns.frames -- Core.lua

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
-- Balken-Texturen
------------------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"

-- Silberne Klammern links/rechts um jeden Frame.
-- Pro Form: Textur, Breite, wie weit sie nach aussen ragt (out) und ueber/unter
-- den Frame (over). Mit texR gibt es eine eigene rechte Textur (Licht bleibt oben
-- links), sonst wird die linke per TexCoord gespiegelt.
local CAP_STYLES = {
    { name = "Ohne", out = 0, inset = 6, mid = 0 },
    -- Stange mit Mittelgrat (faellt nach beiden Seiten ab), oben/unten 45° nach innen
    -- geknickt; out = 4: Innenkante liegt direkt an der Frame-Kante (kein Spalt)
    -- slice: Anteil der Texturhoehe, den oberes/unteres Ende einnehmen (Knick, Bogen,
    -- Raute). Der Teil dazwischen ist gerade und darf beim Gruppenblock gestreckt werden.
    { name = "Klinge", tex = "KlingeL", texR = "KlingeR", w = 10, out = 4, over = 2, inset = 6, slice = 0.22, mid = 1.5 },
    { name = "Eckig", tex = "KlammerEckig", w = 8, out = 4, over = 2, inset = 6, slice = 0.16, mid = 2.5 },
    { name = "Rund", tex = "Klammer", w = 8, out = 4, over = 2, inset = 6, slice = 0.22, mid = 2.5 },
    -- Parierstange mit Rubin-Rauten an den Enden, mittig auf der Frame-Kante
    -- wie bei einem Schwert (passt zur Balken-Textur "Klinge")
    { name = "Parierstange", tex = "Parierstange", w = 10, out = 6, over = 3, inset = 6, slice = 0.30, mid = 1 },
    -- schmale gerade Silberleiste direkt an der Frame-Kante, 1 px hoeher als die Balken;
    -- DoT-, Cast- und Bedrohungsbalken wie bei allen Formen je Seite 6 px schmaler
    { name = "Schmal", tex = "Schmal", w = 3, out = 3, over = 1, inset = 6, slice = 0.07, mid = 1.5 }, -- Fase oben/unten
}

-- Formen, die es nicht mehr gibt -> Nachfolger (gespeicherte Auswahl)
local CAP_RENAMED = { ["Parierstange +2"] = "Parierstange" }

local function CapStyle()
    local name = CAP_RENAMED[DB.capStyle] or DB.capStyle
    for _, s in ipairs(CAP_STYLES) do
        if s.name == name then return s end
    end
    return CAP_STYLES[2] -- Klinge (Standard)
end

-- Klassen-Icons ruecken nach aussen, so weit die Klammer ragt ("Ohne" = 0)
local function CapOffset()
    return CapStyle().out
end

-- So weit greifen die Klammer-Enden auf den Frame; DoT-, Cast- und Bedrohungsbalken
-- werden um diesen Wert je Seite schmaler, damit sie innerhalb der Klammer liegen
local function CapInset()
    return CapStyle().inset or 0
end

-- Gruppenframes bekommen keine eigenen Klammern, sondern eine gemeinsame um den Block
local function IsPartyUnit(unit)
    return unit:find("^party") ~= nil
end

-- Form auf einen Frame anwenden (Textur, Groesse, Position beider Klammern)
local function ApplyCapStyle(f)
    local s = CapStyle()
    f.caps:SetShown(s.tex ~= nil and not IsPartyUnit(f.unit))
    if not s.tex or IsPartyUnit(f.unit) then return end
    local l, r = f.caps.left, f.caps.right
    l:SetTexture(MEDIA .. s.tex)
    if s.texR then
        r:SetTexture(MEDIA .. s.texR)
        r:SetTexCoord(0, 1, 0, 1)
    else
        r:SetTexture(MEDIA .. s.tex)
        r:SetTexCoord(1, 0, 0, 1) -- gespiegelt
    end
    l:SetWidth(s.w); r:SetWidth(s.w)
    l:ClearAllPoints(); r:ClearAllPoints()
    l:SetPoint("TOPLEFT", f, "TOPLEFT", -s.out, s.over)
    l:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", -s.out, -s.over)
    r:SetPoint("TOPRIGHT", f, "TOPRIGHT", s.out, s.over)
    r:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", s.out, -s.over)
end

-- Feste Auswahl. Kante/Kante stark sind eigene Graustufen-Texturen (Media\*.tga),
-- die Balkenfarbe wird darueber gelegt.
local BARS = {
    { "Flach", FLAT },
    { "Kante", MEDIA .. "Kante" },
    { "Kante stark", MEDIA .. "KanteStark" },
    { "Klinge", MEDIA .. "Klinge" }, -- Kanten wie Kante stark, dazwischen konkave Rinne (Standard)
    { "Blizzard", "Interface\\TargetingFrame\\UI-StatusBar" },
}

local function BarList()
    local list = {}
    for _, e in ipairs(BARS) do list[#list + 1] = e[1] end
    return list
end

-- Unbekannte/alte Namen fallen auf "Flach" zurueck
local BAR_RENAMED = { Sword = "Klinge" } -- alte gespeicherte Namen

local function BarPath(name)
    name = BAR_RENAMED[name] or name
    for _, e in ipairs(BARS) do
        if e[1] == name then return e[2] end
    end
    return FLAT
end

-- "Klinge": der Frame ist eine Klinge. Oberer Balken (Blitzschlagschild/Aspekt/Bedrohung) =
-- obere Schneide (hell), Health = Kehle, Mana = untere Schneide (dunkel); ohne Fugen dazwischen.
-- Cast-, DoT- und Gruppenbalken nutzen weiter die normale Klinge-Textur.
local function BladeMode()
    return (BAR_RENAMED[DB.barTexture] or DB.barTexture) == "Klinge"
end

-- Fuge zwischen den Balken eines Frames (Klinge: keine)
local function BarGap()
    return BladeMode() and 0 or 1
end

local BLADE_TEX = {
    top = MEDIA .. "KlingeOben",
    hp = MEDIA .. "KlingeKehle",
    hpEdge = MEDIA .. "KlingeKehleKante", -- Health ohne oberen Balken: eigene obere Schneide
    pp = MEDIA .. "KlingeUnten",
}

-- Textur fuer einen Balken mit Rolle (top/hp/hpEdge/pp); ohne Rolle die gewaehlte Textur
local function RolePath(role)
    if role and BladeMode() then return BLADE_TEX[role] end
    return BarPath(DB.barTexture)
end

-- Leerer Teil der Balken: dieselbe Textur wie der Balken (gleiche Schattierung), nur dunkel.
-- Alle Hintergruende werden gemerkt, damit ein Texturwechsel sie mitnimmt.
local BAR_BG_COLOR = { 0.13, 0.13, 0.15, 0.95 } -- sehr dunkel, Woelbung nur noch zu ahnen
local barBgs = {}

-- tex.slimRole: Rolle des Balkens im Klinge-Modus (siehe RolePath)
local function ShadeBarBg(tex)
    tex:SetTexture((RolePath(tex.slimRole)))
    tex:SetVertexColor(BAR_BG_COLOR[1], BAR_BG_COLOR[2], BAR_BG_COLOR[3], BAR_BG_COLOR[4])
end

local function AddBarBg(bar, role)
    local tex = bar:CreateTexture(nil, "BACKGROUND")
    tex:SetAllPoints()
    tex.slimRole = role
    ShadeBarBg(tex)
    barBgs[#barBgs + 1] = tex
    return tex
end

-- fuer die anderen Dateien
ns.CapStyle = CapStyle
ns.MEDIA = MEDIA
ns.AddBarBg = AddBarBg
ns.CapInset = CapInset
ns.RolePath = RolePath
ns.ApplyCapStyle = ApplyCapStyle
ns.ApplyFonts = ApplyFonts
ns.BAR_RENAMED = BAR_RENAMED
ns.barBgs = barBgs
ns.BarList = BarList
ns.BarPath = BarPath
ns.CAP_STYLES = CAP_STYLES
ns.FontList = FontList
ns.FontPath = FontPath
ns.ShadeBarBg = ShadeBarBg
ns.BarGap = BarGap
ns.BladeMode = BladeMode
ns.CapOffset = CapOffset
ns.IsPartyUnit = IsPartyUnit
