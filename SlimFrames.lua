-- SlimFrames: minimale Unit Frames fuer WoW: Forever (Midnight-API, secret values)
-- Regel Nr. 1: Health/Power/Cast-Werte NIE verrechnen, nur direkt an StatusBars/FontStrings reichen.

local ADDON = ...
local FLAT = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT

local HP_H, PP_H = 24, 5

local defaults = { scale = 1, width = 220, classColor = true, classIcon = false, mirror = false, threat = true, capStyle = "Klinge", barTexture = "Klinge", names = true, tot = true, microSkin = true }

local DB
local frames = {}
local unlocked = false
local testMode = false
local pendingApply = false

-- Beispieldaten fuer den Testmodus (eigene Zahlen, daher keine secret values)
local TEST = {
    player       = { hp = 0.85, pp = 0.70, cast = 0.8 },
    target       = { name = "Trainingsattrappe", hp = 0.62, pp = 0.40, reaction = 2, cast = 0.6, raidIcon = 8,
                     threat = 72, threatStatus = 1,
                     dots = { { "Interface\\Icons\\Ability_Hunter_Quickshot", 0.70 },     -- Schlangenbiss
                              { "Interface\\Icons\\Ability_Hunter_SniperShot", 0.35 } } }, -- Mal des Jaegers
    targettarget = { name = "Heiler", class = "PRIEST", hp = 0.93, pp = 0.80 },
    pet          = { name = "Begleiter", hp = 0.80, pp = 0.50, power = "FOCUS", happiness = 3 },
    focus        = { name = "Fokus-Gegner", hp = 0.45, pp = 0.25, reaction = 4, cast = 0.3 },
    party1       = { name = "Tank", class = "WARRIOR", hp = 0.74, pp = 0.35, power = "RAGE" },
    party2       = { name = "Magierin", class = "MAGE", hp = 0.55, pp = 0.90 },
    party3       = { name = "Jaegerin", class = "HUNTER", hp = 1.00, pp = 0.60, power = "FOCUS" },
    party4       = { name = "Schurke", class = "ROGUE", hp = 0.31, pp = 0.75, power = "ENERGY" },
}

local ORDER = { "player", "pet", "target", "targettarget", "focus", "party1", "party2", "party3", "party4" }
local PARTY_GAP = 4
-- Player- und Pet-Frame nur im Kampf, mit Ziel, bei Verletzung oder bei Mouseover sichtbar.
-- Sie werden dafuer nie versteckt, nur auf Alpha 0 gesetzt: so bleiben sie per Maus
-- erreichbar (Mouseover blendet ein), und Alpha darf man auch im Kampf aendern.
-- (Der Pet-Frame wird zusaetzlich per Unit Watch versteckt, wenn kein Begleiter da ist.)
local FADE_IN, FADE_OUT = 0.3, 1 -- Sekunden fuer 0 -> 1 bzw. 1 -> 0
local FADING = { player = true, pet = true }

-- Leben bei 100 %? Seit Midnight sind die Lebenswerte (auch die eigenen) oft geheim und
-- lassen sich nicht vergleichen. Loesung wie MSUF: eine Stufenkurve ueber UnitHealthPercent
-- liefert direkt den Alpha-Wert - 1 bei Schaden, bei vollem Leben den gewuenschten Wert.
-- Das Ergebnis darf geheim sein, SetAlpha nimmt es trotzdem an.
local hurtCurves = {}
local function HurtCurve(a)
    local k = math.floor(a * 20 + 0.5) -- 21 Stufen reichen fuer einen weichen Fade
    if hurtCurves[k] == nil then
        local curve = false
        if C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType then
            curve = C_CurveUtil.CreateCurve()
            curve:SetType(Enum.LuaCurveType.Step)
            curve:AddPoint(0, 1)     -- verletzt: sichtbar
            curve:AddPoint(1, k / 20) -- volles Leben: Fade-Wert
        end
        hurtCurves[k] = curve
    end
    return hurtCurves[k]
end

-- Alpha setzen; unter 1 bleibt der Frame trotzdem sichtbar, solange die Einheit verletzt ist.
-- f.fadeAlpha merkt sich den Fade-Wert, denn GetAlpha() kann danach geheim sein.
local function SetFadeAlpha(f, a)
    f.fadeAlpha = a
    local curve = a < 1 and UnitHealthPercent and UnitExists(f.unit) and HurtCurve(a)
    if curve then
        f:SetAlpha(UnitHealthPercent(f.unit, false, curve))
    else
        f:SetAlpha(a)
    end
end

local function FaderOnUpdate(self, elapsed)
    local f = self.frame
    local a = (f.fadeAlpha or 1) + self.step * elapsed
    if (self.step > 0 and a >= self.to) or (self.step < 0 and a <= self.to) then
        SetFadeAlpha(f, self.to)
        self:Hide()
    else
        SetFadeAlpha(f, a)
    end
end

-- Jeder ausblendbare Frame hat seinen eigenen Fader (laeuft nur waehrend eines Fades)
local function StopFade(f)
    if f.fader then f.fader:Hide() end
end

local function FadeTo(f, to, duration)
    StopFade(f)
    local from = f.fadeAlpha or 1
    if math.abs(from - to) < 0.01 or duration <= 0 then
        SetFadeAlpha(f, to) -- auch ohne Aenderung: Lebenszustand neu einrechnen
        return
    end
    local fd = f.fader
    if not fd then
        fd = CreateFrame("Frame")
        fd:Hide()
        fd.frame = f
        fd:SetScript("OnUpdate", FaderOnUpdate)
        f.fader = fd
    end
    fd.to = to
    fd.step = (to > from and 1 or -1) / duration
    fd:Show()
end

-- Gilt fuer Player- und Pet-Frame; "verletzt" (unter 100 % Leben) steckt in SetFadeAlpha
local function UpdatePlayerVisibility(f, inCombat, instant)
    if not f or unlocked or testMode then return end
    if inCombat or UnitExists("target") then
        FadeTo(f, 1, 0)
    elseif f.hover then
        FadeTo(f, 1, FADE_IN)
    else
        FadeTo(f, 0, instant and 0 or FADE_OUT)
    end
end

-- Normale Sichtbarkeit: Player per Alpha-Logik, Pet per Unit Watch + Alpha-Logik,
-- alle anderen per Unit Watch
-- Per Option abgeschaltete Frames (aktuell nur Ziel des Ziels)
local function FrameEnabled(unit)
    return unit ~= "targettarget" or DB.tot ~= false
end

local function HideDisabled(f)
    UnregisterUnitWatch(f)
    f:Hide()
end

local function WatchVisibility(f, instant)
    if not FrameEnabled(f.unit) then return HideDisabled(f) end
    if f.unit == "player" then
        if not InCombatLockdown() then f:Show() end
    else
        RegisterUnitWatch(f)
    end
    if FADING[f.unit] then UpdatePlayerVisibility(f, InCombatLockdown(), instant) end
end

local function ForceShow(f)
    if not FrameEnabled(f.unit) then return HideDisabled(f) end
    if FADING[f.unit] then StopFade(f); SetFadeAlpha(f, 1) end
    if f.unit ~= "player" then UnregisterUnitWatch(f) end
    f:Show()
end
local LAYOUT = {
    player       = { w = 1.0, cast = true,  pos = { "CENTER", "CENTER", -260, -170 } },
    target       = { w = 1.0, cast = true,  pos = { "CENTER", "CENTER",  260, -170 } },
    targettarget = { w = 0.55, cast = false, pos = { "CENTER", "CENTER",  260, -225 } },
    -- (target bekommt zusaetzlich die My-DoT-Balken, siehe CreateDots)
    pet          = { w = 0.55, cast = false, pos = { "CENTER", "CENTER", -260, -225 } },
    focus        = { w = 0.55, cast = true,  pos = { "CENTER", "CENTER", -260, -280 } },
    -- Gruppe: party1 traegt die Position, party2-4 haengen jeweils darunter
    party1       = { w = 0.80, cast = false, pos = { "TOPLEFT", "TOPLEFT", 40, -220 } },
    party2       = { w = 0.80, cast = false, below = "party1" },
    party3       = { w = 0.80, cast = false, below = "party2" },
    party4       = { w = 0.80, cast = false, below = "party3" },
}

-- Frame-Breite auf gerade Pixel runden: bei ungerader Breite liegen die Kanten eines
-- mittig verankerten Frames auf halben Pixeln und der 1-px-Rand verschwindet.
local function FrameWidth(unit)
    return math.floor(DB.width * LAYOUT[unit].w / 2 + 0.5) * 2
end

local CAST_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_STOP", "UNIT_SPELLCAST_EMPOWER_UPDATE",
}

------------------------------------------------------------------------
-- Farben (in pcall, falls ein Wert "secret" ist). Feste Funktionen statt
-- pcall(function() ... end): erzeugt keinen Muell pro Aufruf.
------------------------------------------------------------------------
local function HealthColorRaw(u)
    if DB.classColor and UnitIsPlayer(u) then
        local _, class = UnitClass(u)
        local c = class and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
    else
        local reaction = UnitReaction("player", u)
        if reaction then
            if reaction <= 2 then return 0.8, 0.2, 0.2 end
            if reaction == 4 then return 0.95, 0.8, 0.2 end
        end
    end
    return 0.2, 0.8, 0.25
end

local function HealthColor(u)
    local ok, r, g, b = pcall(HealthColorRaw, u)
    if ok then return r, g, b end
    return 0.2, 0.8, 0.25
end

-- Mana etwas heller als Blizzards reines Blau; der Blitzschlagschild-Balken nutzt dieselbe Farbe
local MANA_COLOR = { 0.20, 0.42, 0.95 }

local function PowerColorRaw(u)
    local t, token = UnitPowerType(u)
    if token == "MANA" or t == 0 then return MANA_COLOR[1], MANA_COLOR[2], MANA_COLOR[3] end
    local c = PowerBarColor and (PowerBarColor[token] or PowerBarColor[t])
    if c then return c.r, c.g, c.b end
    return 0.3, 0.4, 0.9
end

local function PowerColor(u)
    local ok, r, g, b = pcall(PowerColorRaw, u)
    if ok then return r, g, b end
    return 0.3, 0.4, 0.9
end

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

------------------------------------------------------------------------
-- Zufriedenheit des Jaeger-Begleiters (WoW Forever: C_PetInfo.GetPetHappiness).
-- Runder Punkt mittig auf der rechten Klammer des Pet-Frames (gespiegelt: links).
------------------------------------------------------------------------
local HAPPINESS = {
    [1] = { label = "Ungluecklich", dmg = 75,  color = { 0.90, 0.15, 0.12 } },
    [2] = { label = "Zufrieden",    dmg = 100, color = { 0.95, 0.80, 0.15 } },
    [3] = { label = "Gluecklich",   dmg = 125, color = { 0.18, 0.68, 0.24 } },
}
------------------------------------------------------------------------
-- Zielmarkierung (Totenkopf, Kreuz, ...) am Target-Frame. Der Index kann im Kampf
-- geheim sein; SetRaidTargetIconTexture nimmt ihn trotzdem an (wie Blizzard/MSUF).
------------------------------------------------------------------------
local RAID_ICON_SIZE = 18
local RAID_ICON_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"

local function CreateRaidIcon(f)
    local t = f.caps:CreateTexture(nil, "OVERLAY") -- ueber Balken und Klammer
    t:SetSize(RAID_ICON_SIZE, RAID_ICON_SIZE)
    t:SetTexture(RAID_ICON_TEX)
    t:Hide()
    f.raidIcon = t
end

local function ShowRaidIcon(f, index)
    local t = f.raidIcon
    if index == nil then t:Hide() return end
    SetRaidTargetIconTexture(t, index)
    t:Show()
end

local function UpdateRaidIcon(f)
    if not UnitExists(f.unit) then f.raidIcon:Hide() return end
    local index = GetRaidTargetIndex(f.unit)
    if issecretvalue and issecretvalue(index) then
        SetRaidTargetIconTexture(f.raidIcon, index) -- geheimer Index: nicht pruefbar, wie MSUF anzeigen
        f.raidIcon:Show()
        return
    end
    ShowRaidIcon(f, index)
end

local HAPPY_SIZE = 8 -- inkl. 1 px Rand je Seite
local GetPetHappinessAPI = (C_PetInfo and C_PetInfo.GetPetHappiness) or GetPetHappiness

-- 1..3 oder nil (kein Jaeger-Pet, API fehlt, Wert geheim)
local function PetHappiness()
    if not GetPetHappinessAPI or not UnitExists("pet") then return nil end
    local ok, h = pcall(GetPetHappinessAPI)
    if not ok or (issecretvalue and issecretvalue(h)) then return nil end
    h = tonumber(h)
    if not h or not HAPPINESS[h] then return nil end
    if HasPetUI then
        local _, isHunterPet = HasPetUI()
        if isHunterPet == false then return nil end
    end
    return h
end

-- Mitte des Punkts = Mitte der Klammerstange (mid: Abstand von der Frame-Kante nach aussen)
local function PlaceHappiness(f)
    local mid = CapStyle().mid or 0
    -- Ungerade Stangenbreite (Mitte auf halbem Pixel) braucht einen ungeraden Punkt,
    -- sonst landet er auf halben Pixeln und wird um 1 px verschoben gezeichnet
    local size = (mid % 1 ~= 0) and HAPPY_SIZE + 1 or HAPPY_SIZE
    f.happy:SetSize(size, size)
    f.happy:ClearAllPoints()
    if f.mirrored then
        f.happy:SetPoint("CENTER", f, "LEFT", -mid, 0)
    else
        f.happy:SetPoint("CENTER", f, "RIGHT", mid, 0)
    end
end

local function ShowHappiness(f, h)
    local d = h and HAPPINESS[h]
    if not d then f.happy:Hide() return end
    f.happy.tip = { d.label, d.dmg .. " % Schaden", d.color }
    f.happy.gem:SetVertexColor(d.color[1], d.color[2], d.color[3])
    f.happy:Show()
end

-- Status-Markierung am Player-Frame: derselbe Punkt, rot im Kampf ("ungluecklich"),
-- gruen beim Erholen (Gasthaus/Hauptstadt). Kampf hat Vorrang.
local function ShowCombatDot(f, inCombat)
    local c, label
    if inCombat then
        c, label = HAPPINESS[1].color, "Im Kampf"
    elseif IsResting and IsResting() then
        c, label = HAPPINESS[3].color, "Erholung"
    else
        f.happy:Hide() return
    end
    f.happy.tip = { label, nil, c }
    f.happy.gem:SetVertexColor(c[1], c[2], c[3])
    f.happy:Show()
end

local function CreateHappiness(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetSize(HAPPY_SIZE, HAPPY_SIZE)
    p:SetFrameLevel(f:GetFrameLevel() + 7) -- ueber der Klammer
    p.gem = p:CreateTexture(nil, "ARTWORK")
    p.gem:SetPoint("TOPLEFT", 1, -1); p.gem:SetPoint("BOTTOMRIGHT", -1, 1)
    p.gem:SetTexture(MEDIA .. "PunktStein")
    -- Rand: derselbe gewoelbte Stein 1 px groesser dahinter, silbern eingefaerbt
    p.rim = p:CreateTexture(nil, "BORDER")
    p.rim:SetAllPoints(); p.rim:SetTexture(MEDIA .. "PunktStein")
    p.rim:SetVertexColor(0.85, 0.87, 0.92)
    p:EnableMouse(true)
    -- Hover zaehlt fuer das Einblenden des Pet-Frames mit
    p:SetScript("OnEnter", function(self)
        f.hover = true
        UpdatePlayerVisibility(f, InCombatLockdown())
        local tip = self.tip
        if not tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(tip[1], tip[3][1], tip[3][2], tip[3][3])
        if tip[2] then GameTooltip:AddLine(tip[2], 1, 1, 1) end
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function()
        f.hover = false
        UpdatePlayerVisibility(f, InCombatLockdown())
        GameTooltip:Hide()
    end)
    p:Hide()
    f.happy = p
end

------------------------------------------------------------------------
-- Gemeinsame Klammer um den Gruppenblock (party1 .. letztes Mitglied).
-- Jede Seite besteht aus drei Stuecken derselben Textur: oberes Ende, gerades
-- Mittelstueck (wird gestreckt) und unteres Ende. So passt eine Textur fuer
-- 1 bis 4 Mitglieder, ohne dass Knicke/Rauten verzerren.
------------------------------------------------------------------------
local blockCaps

local function CreateBlockCaps()
    local p1 = frames.party1
    if not p1 then return end
    -- Kind von party1: verschwindet mit dem Block, wenn keine Gruppe da ist
    blockCaps = CreateFrame("Frame", nil, p1)
    blockCaps:SetAllPoints(p1)
    blockCaps:SetFrameLevel(p1:GetFrameLevel() + 6)
    for _, side in ipairs({ "L", "R" }) do
        local parts = {}
        for _, part in ipairs({ "top", "mid", "bot" }) do
            parts[part] = blockCaps:CreateTexture(nil, "OVERLAY")
        end
        blockCaps[side] = parts
    end
end

-- Anzahl sichtbarer Gruppenframes (Test- und Verschiebemodus: alle 4)
local function PartyCount()
    if testMode or unlocked then return 4 end
    local n = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
    return math.max(1, math.min(4, n))
end

local blockCapsPending = false

local function LayoutBlockCaps()
    if not blockCaps then return end
    -- im Kampf nichts an Gruppenframes verankern; nach dem Kampf nachholen
    if InCombatLockdown() then blockCapsPending = true return end
    blockCapsPending = false
    local s = CapStyle()
    blockCaps:SetShown(s.tex ~= nil)
    if not s.tex then return end
    local first, last = frames.party1, frames["party" .. PartyCount()]
    -- Hoehe der Enden wie bei einer Einzelklammer (gleiche Skalierung der Textur)
    local capH = first:GetHeight() + 2 * s.over
    local endH = capH * s.slice
    for _, side in ipairs({ "L", "R" }) do
        local p = blockCaps[side]
        local tex = MEDIA .. ((side == "R" and s.texR) or s.tex)
        -- x-Koordinaten der Textur: rechts ohne eigene Textur gespiegelt
        local x1, x2 = 0, 1
        if side == "R" and not s.texR then x1, x2 = 1, 0 end
        for _, part in pairs(p) do
            part:SetTexture(tex)
            part:SetWidth(s.w)
            part:ClearAllPoints()
        end
        p.top:SetTexCoord(x1, x2, 0, s.slice)
        p.mid:SetTexCoord(x1, x2, s.slice, 1 - s.slice)
        p.bot:SetTexCoord(x1, x2, 1 - s.slice, 1)
        p.top:SetHeight(endH)
        p.bot:SetHeight(endH)
        if side == "L" then
            p.top:SetPoint("TOPLEFT", first, "TOPLEFT", -s.out, s.over)
            p.bot:SetPoint("BOTTOMLEFT", last, "BOTTOMLEFT", -s.out, -s.over)
        else
            p.top:SetPoint("TOPRIGHT", first, "TOPRIGHT", s.out, s.over)
            p.bot:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", s.out, -s.over)
        end
        p.mid:SetPoint("TOPLEFT", p.top, "BOTTOMLEFT")
        p.mid:SetPoint("BOTTOMRIGHT", p.bot, "TOPRIGHT")
    end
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

------------------------------------------------------------------------
-- Update
------------------------------------------------------------------------
local function UpdateCastRaw(f, u)
    local dur, dir
    if UnitCastingDuration then dur = UnitCastingDuration(u) end
    if dur then
        dir = Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.ElapsedTime
    elseif UnitChannelDuration then
        dur = UnitChannelDuration(u)
        dir = Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
    end
    if dur and f.cast.SetTimerDuration then
        f.cast:SetTimerDuration(dur, Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate, dir)
        f.cast:Show()
    else
        f.cast:Hide()
    end
end

local function UpdateCast(f)
    if not f.cast then return end
    if not pcall(UpdateCastRaw, f, f.unit) then f.cast:Hide() end
end

local function SetHealthRaw(f, u)
    f.hp:SetMinMaxValues(0, UnitHealthMax(u))
    f.hp:SetValue(UnitHealth(u))
end

local function SetHpTextRaw(f, u)
    f.hpText:SetFormattedText("%.0f%%", UnitHealthPercent(u, true, CurveConstants.ScaleTo100))
end

local function UpdateHealth(f)
    local u = f.unit
    pcall(SetHealthRaw, f, u)
    if not pcall(SetHpTextRaw, f, u) then f.hpText:SetText("") end
end

local function SetPowerRaw(f, u)
    f.pp:SetMinMaxValues(0, UnitPowerMax(u))
    f.pp:SetValue(UnitPower(u))
end

local function UpdatePower(f)
    pcall(SetPowerRaw, f, f.unit)
end

------------------------------------------------------------------------
-- Bedrohung: meine skalierte Bedrohung am Ziel (100 % = ich habe Aggro).
-- Normale Gegner liefern Zahlen, Bosse secret values: die werden nie verglichen,
-- sondern direkt an die StatusBar gereicht (SetValue nimmt secret values).
------------------------------------------------------------------------
-- Der Balken sitzt wie ein DoT im DoT-Stapel (unterste Position, gleiche Groesse/Abstaende).
local THREAT_COLORS = {
    [0] = { 0.65, 0.65, 0.65 }, -- auf der Liste, unter dem Tank (hell genug fuer Kontrast)
    [1] = { 0.85, 0.70, 0.15 }, -- mehr als der Tank, aber keine Aggro
    [2] = { 0.95, 0.45, 0.10 }, -- Aggro, aber jemand anders liegt drueber
    [3] = { 0.80, 0.15, 0.15 }, -- sichere Aggro
}

local function PaintThreat(t, value, status)
    t:SetValue(value)
    local c = (type(status) == "number" and THREAT_COLORS[status]) or THREAT_COLORS[0]
    t:SetStatusBarColor(c[1], c[2], c[3])
    t:Show()
end

local function UpdateThreatRaw(f)
    local t = f.threat
    local _, status, scaled = UnitDetailedThreatSituation("player", "target")
    if issecretvalue and issecretvalue(status) then status = nil end
    if issecretvalue and issecretvalue(scaled) then
        -- secret (Boss): nicht vergleichen, nur weiterreichen
        PaintThreat(t, scaled, status)
        return
    end
    if type(scaled) ~= "number" or scaled <= 0 then t:Hide() return end
    PaintThreat(t, scaled, status)
end

local function UpdateThreat(f)
    local t = f.threat
    if not t then return end
    if not DB.threat or not UnitExists("target") then t:Hide() return end
    if not pcall(UpdateThreatRaw, f) then t:Hide() end
end

local SetClassIcon, UnitClassToken -- weiter unten definiert

-- Farben + Klassen-Icon: aendert sich nur bei Zielwechsel, Fraktion, Ressourcenart
local function UpdateIdentity(f)
    local u = f.unit
    f.hp:SetStatusBarColor(HealthColor(u))
    f.pp:SetStatusBarColor(PowerColor(u))
    SetClassIcon(f, UnitClassToken(u))
    local n = UnitName(u)
    f.name:SetText(n)
    f.name:SetShown(DB.names)
end

------------------------------------------------------------------------
-- Klassen-Icon links vor dem Frame (nur Spieler)
------------------------------------------------------------------------
-- quadratische Klassen-Icons (Interface\Icons\ClassIcon_*), Rand per TexCoord abgeschnitten

local CLASS_ICON_NAMES = {
    WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue",
    PRIEST = "Priest", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock",
    DRUID = "Druid", DEATHKNIGHT = "DeathKnight", MONK = "Monk",
    DEMONHUNTER = "DemonHunter", EVOKER = "Evoker",
}

local function UnitClassTokenRaw(u)
    if not UnitIsPlayer(u) then return nil end
    local _, c = UnitClass(u)
    if issecretvalue and issecretvalue(c) then return nil end
    return c
end

-- Klassen-Token oder nil (NPC, unbekannt oder secret)
function UnitClassToken(u)
    local ok, class = pcall(UnitClassTokenRaw, u)
    return ok and class or nil
end

function SetClassIcon(f, class)
    local tex = f.classIcon
    -- Klassen-Icon nur an den Gruppenframes
    local name = IsPartyUnit(f.unit) and DB.classIcon and class and CLASS_ICON_NAMES[class]
    if not name then tex:Hide() return end
    tex:SetTexture("Interface\\Icons\\ClassIcon_" .. name)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tex:Show()
end

local function TestHealthColor(unit, d)
    local class = d.class
    if unit == "player" then class = select(2, UnitClass("player")) end
    local c = DB.classColor and class and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    if d.reaction and d.reaction <= 2 then return 0.8, 0.2, 0.2 end
    if d.reaction == 4 then return 0.95, 0.8, 0.2 end
    return 0.2, 0.8, 0.25
end

local function UpdateTest(f)
    local d = TEST[f.unit]
    f.hp:SetMinMaxValues(0, 1); f.hp:SetValue(d.hp)
    f.hp:SetStatusBarColor(TestHealthColor(f.unit, d))
    SetClassIcon(f, f.unit == "player" and UnitClassToken("player") or d.class)
    f.name:SetText(f.unit == "player" and UnitName("player") or d.name)
    f.name:SetShown(DB.names)
    if f.happy then
        if f.unit == "player" then ShowCombatDot(f, true) else ShowHappiness(f, d.happiness) end
    end
    if f.raidIcon then ShowRaidIcon(f, d.raidIcon) end
    if f.threat then
        if DB.threat and d.threat then
            PaintThreat(f.threat, d.threat, d.threatStatus)
        else
            f.threat:Hide()
        end
    end
    f.pp:SetMinMaxValues(0, 1); f.pp:SetValue(d.pp)
    local pc = d.power and PowerBarColor and PowerBarColor[d.power]
    if f.unit == "player" then
        f.pp:SetStatusBarColor(PowerColor("player"))
    elseif d.power == "MANA" or (pc and not d.power) then
        f.pp:SetStatusBarColor(MANA_COLOR[1], MANA_COLOR[2], MANA_COLOR[3])
    elseif pc then
        f.pp:SetStatusBarColor(pc.r, pc.g, pc.b)
    else
        f.pp:SetStatusBarColor(0.3, 0.4, 0.9)
    end
    f.hpText:SetFormattedText("%d%%", d.hp * 100)
    if f.cast then
        if d.cast then
            f.cast:SetMinMaxValues(0, 1); f.cast:SetValue(d.cast); f.cast:Show()
        else
            f.cast:Hide()
        end
    end
    if f.dots then
        for i, bar in ipairs(f.dots) do
            local t = d.dots and d.dots[i]
            if t then
                bar.icon:SetTexture(t[1])
                bar:SetMinMaxValues(0, 1); bar:SetValue(t[2])
                bar:Show()
            else
                bar:Hide()
            end
        end
    end
end

------------------------------------------------------------------------
-- My-DoTs: eigene Debuffs auf dem Ziel als Balken (z.B. Schlangenbiss)
-- Die Aura-API ist im Kampf fuer Addons gesperrt ("Auras cannot be accessed
-- when secret while tainted"). Deshalb zeichnet Blizzards AuraContainer
-- (Blizzard_AuraContainer) die Balken: er liest die Auren selbst, wir geben
-- nur Icon-Textur und StatusBar vor. Gleicher Weg wie MSUF.
-- Die Fake-Balken in f.dots gibt es nur fuer den Testmodus.
------------------------------------------------------------------------
local MAX_DOTS, DOT_H, DOT_GAP = 4, 10, 2
-- Nie als DoT anzeigen (zaehlen als "von mir", wenn ich mich selbst anvisiere)
local DOT_EXCLUDE = {
    [15007] = true, -- Wiederbelebungsnachwirkungen
    [11196] = true, -- Kuerzlich bandagiert
}
local DOT_GROUP = "slimMyDots"
local dotStatus = "nicht gestartet"

local function DotBarOptions()
    local i, d = Enum.StatusBarInterpolation, Enum.StatusBarTimerDirection
    return { interpolation = i and i.Immediate, direction = d and d.RemainingTime }
end

-- Gespiegelt (Icon rechts, Balken laeuft nach rechts ab)? Wird beim Anlegen festgelegt (f.dotMirrored),
-- die Balken gehoeren danach Blizzard -> Aenderung erst nach /reload.
local DOT_COLOR = { 0.55, 0.85, 0.3 } -- My-DoTs gruen; andere Leisten setzen f.dotColor

-- Platz fuer Icon + Abstand vor dem Balken (f.dotNoIcon: Balken ohne Icon, z.B. Blitzschlagschild)
local function DotIconW(f)
    return f.dotNoIcon and 0 or (DOT_H + DOT_GAP)
end

-- Balkenhoehe/-breite. f.dotInline: Balken liegt im Frame ueber der Health (wie der Manabalken
-- darunter, gleiche Breite, von der Klammer umschlossen), sonst ueber dem Frame zwischen den Klammer-Enden.
local function DotBarH(f)
    return f.dotH or DOT_H
end

local function DotBarW(f)
    if f.dotInline then return FrameWidth(f.unit) - 2 end
    return FrameWidth(f.unit) - 2 * CapInset() + DotIconW(f)
end

-- Wird von Blizzard fuer jeden neuen Balken aufgerufen: Icon links, Balken rechts (gespiegelt umgekehrt)
local function StyleDotButtonRaw(button, f, col)
    -- Blizzards Rohlinge haben keine Groesse/Alpha: wie MSUF selbst setzen
    button:SetSize(DotBarW(f), DotBarH(f)) -- Balken innerhalb der Klammer-Enden, ggf. Icon davor
    button:SetAlpha(1)
    local m = f.dotMirrored
    local icon = button:CreateTexture(nil, "ARTWORK")
    if f.dotNoIcon then icon:SetSize(1, 1) else icon:SetSize(DOT_H, DOT_H) end
    icon:SetPoint(m and "RIGHT" or "LEFT")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetAlpha(f.dotNoIcon and 0 or 1) -- Blizzard braucht ein Icon, ohne Icon unsichtbar
    icon:Show()
    local bar = CreateFrame("StatusBar", nil, button)
    local role = f.dotInline and "top" or nil -- oberer Balken im Frame = obere Schneide
    bar:SetStatusBarTexture((RolePath(role)))
    col = col or f.dotColor or DOT_COLOR
    bar:SetStatusBarColor(col[1], col[2], col[3])
    if f.dotNoIcon then
        bar:SetAllPoints(button)
    elseif m then
        bar:SetPoint("TOPRIGHT", icon, "TOPLEFT", -DOT_GAP, 0)
        bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT")
    else
        bar:SetPoint("TOPLEFT", icon, "TOPRIGHT", DOT_GAP, 0)
        bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT")
    end
    bar:SetReverseFill(m)
    AddBarBg(bar, role)
    -- f.dotStatic: Aura ohne Laufzeit (z.B. Jaeger-Aspekt) -> voller Balken, solange sie an ist
    bar:SetMinMaxValues(0, 1); bar:SetValue(f.dotStatic and 1 or 0)
    bar:Show()
    -- erst alles selbst einstellen, dann an Blizzard uebergeben
    button:SetIcon(icon)
    if not f.dotStatic then button:SetDurationBar(bar, DotBarOptions()) end
    if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
end

local styleCalls = 0
local function StyleDotButton(button, f, col)
    styleCalls = styleCalls + 1
    button.slimStyled = true
    local ok, err = pcall(StyleDotButtonRaw, button, f, col)
    if not ok then dotStatus = "Fehler beim Balken-Styling: " .. tostring(err) end
end

-- Breite folgt der Frame-Breite; Balken stapeln sich nach oben
local function LayoutContainer(f, c)
    local w, h = DotBarW(f), DotBarH(f) -- ggf. Icon + Abstand + Balken
    c:SetSize(w, h)
    c:SetAuraGroupLayout(DOT_GROUP, {
        elementWidth = w, elementHeight = h,
        elementSpacing = DOT_GAP, lineSpacing = DOT_GAP,
    })
    c:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
    local fd = AnchorUtil and AnchorUtil.FlowDirection
    c:SetFlowLayoutGrowthDirection(fd and fd.Right or 1, fd and fd.Up or 1)
    c:SetFlowLayoutMaximumLineSize(w)
end

local function LayoutNativeDots(f)
    for _, c in ipairs(f.dotContainers or {}) do LayoutContainer(f, c) end
end

-- Ein AuraContainer je Gruppe. f.dotGroups = { { candidates, color }, ... } gibt jeder Gruppe
-- ihre eigene Farbe (z.B. Jaeger-Aspekte); alle liegen an derselben Stelle uebereinander.
-- Ohne f.dotGroups: eine Gruppe aus f.dotFilter/f.dotCandidates/f.dotColor.
local function CreateContainer(f, filter, candidates, max, col)
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, f, "CustomAuraContainerTemplate")
    if not ok or not c then
        dotStatus = "AuraContainer nicht verfuegbar: " .. tostring(c)
        return nil
    end
    local okSetup, err = pcall(function()
        if f.dotInline then
            c:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1) -- im Frame, direkt ueber der Health
        else
            -- ueber dem Frame, Icon aussen
            c:SetPoint("BOTTOMLEFT", f, "TOPLEFT", f.dotMirrored and CapInset() or CapInset() - DotIconW(f), DOT_GAP)
        end
        c:SetUnit(f.unit)
        if c.SetEditModePreviewEnabled then c:SetEditModePreviewEnabled(false) end
        c:SetEnabled(true)
        c:AddAuraGroup(DOT_GROUP, filter, {
            maxFrameCount = max,
            candidateFilters = candidates,
            initializeFrame = function(button) StyleDotButton(button, f, col) end,
        })
        LayoutContainer(f, c)
        c:Show()
    end)
    if not okSetup then
        c:Hide()
        dotStatus = "Fehler beim Einrichten: " .. tostring(err)
        return nil
    end
    return c
end

local function CreateNativeDots(f)
    local addon = "Blizzard_AuraContainer"
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    if isLoaded and not isLoaded(addon) and load then pcall(load, addon) end

    local filter = f.dotFilter or "HARMFUL|PLAYER"
    local groups = f.dotGroups or {
        { f.dotCandidates or { excludeSpellIDs = DOT_EXCLUDE }, f.dotColor or DOT_COLOR },
    }
    f.dotContainers = {}
    for _, g in ipairs(groups) do
        local c = CreateContainer(f, filter, g[1], f.dotMax or MAX_DOTS, g[2])
        if c then f.dotContainers[#f.dotContainers + 1] = c end
    end
    f.dotContainer = f.dotContainers[1] -- fuer Abfragen "gibt es Balken?" und /slim dots
    if f.dotContainer then dotStatus = "aktiv (Blizzard AuraContainer)" end
end

local function TargetHostileRaw()
    if UnitCanAttack("player", "target") then return true end
    return false
end

-- My-DoTs nur auf angreifbaren Zielen. Blizzards excludeSpellIDs greift bei HARMFUL
-- nur auf feindlichen Einheiten; auf mir selbst kaemen sonst z.B. "Kuerzlich
-- bandagiert" und Wiederbelebungsnachwirkungen durch. Alpha statt Hide: geht auch im Kampf.
local function UpdateDotVisibility(f)
    if not f.dotContainers then return end
    local a = 1 -- eigene Buffs (z.B. Blitzschlagschild, Aspekte): immer
    if f.unit == "target" then
        local ok, hostile = pcall(TargetHostileRaw)
        a = (ok and hostile) and 1 or 0
    end
    for _, c in ipairs(f.dotContainers) do c:SetAlpha(a) end
end

-- Blizzard soll die Container neu befuellen (Zielwechsel, neue Aura, Frame sichtbar)
local function RefreshNativeDots(f)
    UpdateDotVisibility(f)
    for _, c in ipairs(f.dotContainers or {}) do
        if c.UpdateAllAuras then
            local ok, err = pcall(c.UpdateAllAuras, c)
            if not ok then dotStatus = "UpdateAllAuras Fehler: " .. tostring(err) end
        end
    end
end

-- /slim dots
local function DebugDots()
    -- Ausgabe in den Chat und nach SlimFramesDB.dotLog (landet beim /reload in WTF\...\SavedVariables)
    DB.dotLog = { date("%Y-%m-%d %H:%M:%S") .. " Kampf=" .. tostring(InCombatLockdown()) }
    local function p(...)
        local parts = { ... }
        local okJ, line = pcall(function()
            for i = 1, #parts do parts[i] = tostring(parts[i]) end
            return table.concat(parts, " ")
        end)
        if not okJ or (issecretvalue and issecretvalue(line)) then line = "(secret, nicht speicherbar)" end
        table.insert(DB.dotLog, line)
        print("|cffffd200SlimFrames:|r", line)
    end
    p("My-DoTs: " .. dotStatus)
    local f = frames.target
    local c = f and f.dotContainer
    if not c then return end
    RefreshNativeDots(f)
    -- alles inkl. Ausgabe in pcall: secret values koennen schon beim Verketten/Drucken werfen
    local function try(label, fn)
        local ok, a, b = pcall(fn)
        local okP = pcall(function()
            p(label .. ": " .. (ok and (tostring(a) .. (b ~= nil and (" " .. tostring(b)) or "")) or ("Fehler " .. tostring(a))))
        end)
        if not okP then p(label .. ": (nicht druckbar, vermutlich secret)") end
    end
    p("Styling-Aufrufe durch Blizzard: " .. styleCalls)
    -- Eigene Debuffs am Ziel mit Zauber-ID (klappt nur ausserhalb des Kampfes)
    for i = 1, 10 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL|PLAYER")
        if not ok then p("Debuffs nicht lesbar (Kampf?)") break end
        if not a then break end
        pcall(function()
            p("Debuff " .. i .. ": " .. tostring(a.name) .. " (ID " .. tostring(a.spellId) .. ")"
                .. (DOT_EXCLUDE[a.spellId] and " - ausgeschlossen" or ""))
        end)
    end
    try("Ziel", function() return UnitExists("target") end)
    try("Container shown/visible", function() return c:IsShown(), c:IsVisible() end)
    try("Container Groesse", function()
        local w, h = c:GetSize()
        return string.format("%.0f x %.0f", w, h)
    end)
    try("Container Unit", function() return c.GetUnit and c:GetUnit() or "(kein GetUnit)" end)
    try("Container Alpha", function() return c:GetEffectiveAlpha() end)
    try("Balken-Anzahl", function()
        return c.GetAuraGroupFrameCount and c:GetAuraGroupFrameCount(DOT_GROUP) or "(kein GetAuraGroupFrameCount)"
    end)
    for i = 1, MAX_DOTS do
        try("Balken " .. i, function()
            local b = c.GetAuraGroupFrame and c:GetAuraGroupFrame(DOT_GROUP, i)
            if not b then return "nil" end
            local s = "styled=" .. tostring(b.slimStyled == true)
                .. " shown=" .. tostring(b:IsShown()) .. " visible=" .. tostring(b:IsVisible())
            local okS, size = pcall(function()
                local w, h = b:GetSize()
                return string.format("%.0fx%.0f", w, h)
            end)
            return s, "size=" .. (okS and size or "?") .. " punkte=" .. tostring(b:GetNumPoints())
        end)
    end
end

-- Testmodus-Balken (eigene Frames mit Beispielwerten), gleiche Position wie die echten
local function CreateTestDots(f, count)
    f.dots = {}
    local col = f.dotColor or { 0.55, 0.85, 0.3 }
    for i = 1, count or MAX_DOTS do
        local bar = CreateFrame("StatusBar", nil, f)
        bar.slimRole = f.dotInline and "top" or nil
        bar:SetStatusBarTexture((RolePath(bar.slimRole)))
        bar:SetStatusBarColor(col[1], col[2], col[3])
        bar:SetHeight(DotBarH(f))
        local y = DOT_GAP + (i - 1) * (DOT_H + DOT_GAP)
        bar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, y)
        bar:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, y)
        bar.bg = AddBarBg(bar, bar.slimRole)
        bar.icon = bar:CreateTexture(nil, "ARTWORK")
        bar.icon:SetSize(DOT_H, DOT_H)
        bar.icon:SetPoint("RIGHT", bar, "LEFT", -DOT_GAP, 0)
        bar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if f.dotNoIcon then bar.icon:SetAlpha(0) end
        bar:Hide()
        f.dots[i] = bar
    end
end

------------------------------------------------------------------------
-- Spiegeln: Frames auf der rechten Bildschirmhaelfte laufen von rechts nach links
-- (Balken fuellen nach links, HP-Text links, Klassen-Icon rechts, DoT-Icons rechts)
------------------------------------------------------------------------
local function OnRightHalf(f)
    local x = f:GetCenter()
    if not x then return false end
    return x * f:GetEffectiveScale() > UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2
end

local function IsMirrored(f)
    return DB.mirror and OnRightHalf(f) or false
end

local function ApplyMirror(f)
    local m = IsMirrored(f)
    f.mirrored = m
    f.hp:SetReverseFill(m)
    f.pp:SetReverseFill(m)
    local inset = CapInset()
    if f.cast then
        f.cast:SetReverseFill(m)
        f.cast:ClearAllPoints()
        f.cast:SetPoint("TOPLEFT", f, "BOTTOMLEFT", inset, -2)
        f.cast:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", -inset, -2)
    end
    -- Texte mittig in der sichtbaren Kehle: hat die Health ihre eigene obere Schneide (Klinge ohne
    -- oberen Balken), liegt die Kehle PP_H/2 tiefer als die Mitte des Health-Balkens
    local ty = f.textY or 0
    f.hpText:ClearAllPoints()
    if m then f.hpText:SetPoint("LEFT", 4, ty) else f.hpText:SetPoint("RIGHT", -4, ty) end
    -- Name auf der anderen Seite als der HP-Text; Platz fuer den HP-Text freihalten
    local gap = f.hpText:IsShown() and 40 or 4
    f.name:ClearAllPoints()
    if m then
        f.name:SetPoint("RIGHT", -4, ty); f.name:SetPoint("LEFT", gap, ty); f.name:SetJustifyH("RIGHT")
    else
        f.name:SetPoint("LEFT", 4, ty); f.name:SetPoint("RIGHT", -gap, ty); f.name:SetJustifyH("LEFT")
    end
    f.classIcon:ClearAllPoints()
    if m then
        f.classIcon:SetPoint("LEFT", f, "RIGHT", 2 + CapOffset(), 0)
    else
        f.classIcon:SetPoint("RIGHT", f, "LEFT", -2 - CapOffset(), 0)
    end
    -- DoT-Stapel ueber dem Frame (die Bedrohung liegt im Frame ueber der Health).
    -- Alle Balken innerhalb der Klammer-Enden, Icon (nur DoTs) aussen davor (gespiegelt: dahinter).
    local function place(bar, slot)
        local y = DOT_GAP + slot * (DOT_H + DOT_GAP)
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", inset, y)
        bar:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -inset, y)
        if bar.icon then
            bar.icon:ClearAllPoints()
            if m then
                bar.icon:SetPoint("LEFT", bar, "RIGHT", DOT_GAP, 0)
            else
                bar.icon:SetPoint("RIGHT", bar, "LEFT", -DOT_GAP, 0)
            end
        end
        bar:SetReverseFill(m)
    end
    if f.threat then f.threat:SetReverseFill(m) end
    if f.happy then PlaceHappiness(f) end
    -- Zielmarkierung aussen neben der Klammer (von der Bildschirmmitte weg)
    if f.raidIcon then
        f.raidIcon:ClearAllPoints()
        if OnRightHalf(f) then
            f.raidIcon:SetPoint("LEFT", f, "RIGHT", CapOffset() + 3, 0)
        else
            f.raidIcon:SetPoint("RIGHT", f, "LEFT", -CapOffset() - 3, 0)
        end
    end
    if f.dots and f.dotInline then
        for _, bar in ipairs(f.dots) do
            bar:ClearAllPoints()
            bar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
            bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
            bar:SetReverseFill(m)
        end
    elseif f.dots then
        for i, bar in ipairs(f.dots) do place(bar, i - 1) end
    end
end

local function ApplyMirrorAll()
    for _, f in pairs(frames) do ApplyMirror(f) end
end

-- Erst aufrufen, wenn der Target-Frame positioniert ist (Spiegelung haengt von der Position ab)
local function CreateDots(f)
    CreateTestDots(f)
    f.dotMirrored = IsMirrored(f)
    CreateNativeDots(f)
    ApplyMirror(f)
end

-- Schamane: Blitzschlagschild als Balken im Player-Frame ueber der Health (wie der Manabalken
-- darunter: gleiche Dicke, 1 px Fuge, von der Klammer umschlossen). Der Platz dafuer (f.topExtra)
-- wird schon in CreateUnitFrame reserviert.
-- Blizzards includeSpellIDs greift bei HELPFUL auf mir selbst (unterstuetzbare Einheit).
local LIGHTNING_SHIELD = {
    [192106] = true,                                          -- aktuelle ID
    [324] = true, [325] = true, [905] = true, [945] = true,   -- aeltere Raenge
    [8134] = true, [10431] = true, [10432] = true, [25469] = true,
    [25472] = true, [49280] = true, [49281] = true,
}
local LIGHTNING_ICON = "Interface\\Icons\\Spell_Nature_LightningShield"

-- Jaeger: oberer Balken zeigt den aktiven Aspekt, Farbe je Aspekt (voller Balken, Aspekte laufen nicht ab)
local HUNTER_ASPECTS = {
    { -- Falke (inkl. Drachenfalke): blau
        { [13165] = true, [14318] = true, [14319] = true, [14320] = true, [14321] = true,
          [14322] = true, [25296] = true, [27044] = true, [61846] = true, [61847] = true },
        { 0.25, 0.50, 0.95 },
    },
    { -- Gepard: gelb
        { [5118] = true, [186257] = true },
        { 0.95, 0.80, 0.15 },
    },
    { -- Affe: braun
        { [13163] = true },
        { 0.55, 0.36, 0.18 },
    },
}
local HAWK_ICON = "Interface\\Icons\\Spell_Nature_RavenForm"

-- Gemeinsamer Aufbau fuer den oberen Balken im Player-Frame (Platz reserviert CreateUnitFrame)
local function CreateTopBar(f, testIcon, testValue)
    f.dotFilter = "HELPFUL|PLAYER"
    f.dotMax = 1
    f.dotNoIcon = true
    f.dotInline = true
    f.dotH = PP_H
    -- leerer Balken-Hintergrund, solange nichts aktiv ist (ueber f.bg, unter den Balken)
    f.shieldBg = f:CreateTexture(nil, "BORDER")
    f.shieldBg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    f.shieldBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    f.shieldBg:SetHeight(PP_H)
    f.shieldBg.slimRole = "top"
    ShadeBarBg(f.shieldBg)
    barBgs[#barBgs + 1] = f.shieldBg
    f:RegisterUnitEvent("UNIT_AURA", "player") -- Aura an/aus -> Container neu befuellen
    TEST.player.dots = { { testIcon, testValue } } -- Testmodus
    CreateTestDots(f, 1)
    f.dotMirrored = IsMirrored(f)
    CreateNativeDots(f)
    ApplyMirror(f)
end

local function CreateShieldBar(f)
    f.dotCandidates = { includeSpellIDs = LIGHTNING_SHIELD }
    f.dotColor = MANA_COLOR -- gleich wie der Manabalken darunter
    CreateTopBar(f, LIGHTNING_ICON, 0.80)
end

local function CreateAspectBar(f)
    f.dotStatic = true
    f.dotGroups = {}
    for i, a in ipairs(HUNTER_ASPECTS) do
        f.dotGroups[i] = { { includeSpellIDs = a[1] }, a[2] }
    end
    f.dotColor = HUNTER_ASPECTS[1][2] -- Testmodus: Falke
    CreateTopBar(f, HAWK_ICON, 1)
end

-- Klassen mit oberem Balken im Player-Frame
local TOP_BAR = { SHAMAN = CreateShieldBar, HUNTER = CreateAspectBar }

local function Update(f, event)
    if testMode then UpdateTest(f) return end
    local u = f.unit
    if not UnitExists(u) then
        f.hpText:SetText("")
        f.hp:SetMinMaxValues(0, 1); f.hp:SetValue(0)
        f.pp:SetMinMaxValues(0, 1); f.pp:SetValue(0)
        if f.cast then f.cast:Hide() end
        f.classIcon:Hide()
        f.name:SetText("")
        if f.threat then f.threat:Hide() end
        if f.dots then for _, bar in ipairs(f.dots) do bar:Hide() end end
        if f.happy then f.happy:Hide() end
        if f.raidIcon then f.raidIcon:Hide() end
        return
    end

    UpdateHealth(f)
    UpdatePower(f)
    UpdateIdentity(f)
    UpdateCast(f)
    UpdateThreat(f)
    if f.happy then
        if f.unit == "player" then ShowCombatDot(f, UnitAffectingCombat("player")) else ShowHappiness(f, PetHappiness()) end
    end
    if f.raidIcon then UpdateRaidIcon(f) end
    -- echte DoTs zeichnet der AuraContainer; Testbalken weg
    if f.dots then for _, bar in ipairs(f.dots) do bar:Hide() end end
    if f.dotContainer then RefreshNativeDots(f) end
end

-- Welche Teile ein Event betrifft; alles andere (Zielwechsel, Gruppe, ...) = volles Update
local EVENT_PART = {
    UNIT_HEALTH = "health", UNIT_MAXHEALTH = "health",
    UNIT_POWER_UPDATE = "power", UNIT_MAXPOWER = "power",
    UNIT_DISPLAYPOWER = "display", UNIT_FACTION = "identity", UNIT_NAME_UPDATE = "identity",
    UNIT_AURA = "aura",
    UNIT_THREAT_LIST_UPDATE = "threat", UNIT_THREAT_SITUATION_UPDATE = "threat",
}
for _, ev in ipairs(CAST_EVENTS) do EVENT_PART[ev] = "cast" end

local function OnUnitEvent(f, event)
    if testMode then return end -- Testmodus zeigt feste Beispielwerte
    local part = EVENT_PART[event]
    if not part or not UnitExists(f.unit) then
        Update(f, event)
        if FADING[f.unit] then UpdatePlayerVisibility(f, InCombatLockdown()) end -- z.B. neuer Begleiter
    elseif part == "health" then
        UpdateHealth(f)
        if FADING[f.unit] then UpdatePlayerVisibility(f, InCombatLockdown()) end
    elseif part == "power" then
        UpdatePower(f)
    elseif part == "display" then
        UpdatePower(f); UpdateIdentity(f)
    elseif part == "identity" then
        UpdateIdentity(f)
    elseif part == "cast" then
        UpdateCast(f)
    elseif part == "threat" then
        UpdateThreat(f)
    elseif part == "aura" then
        -- nur den DoT-Container anstossen, nicht den ganzen Frame neu bauen
        if f.dotContainer then RefreshNativeDots(f) end
    end
end

------------------------------------------------------------------------
-- Frames bauen
------------------------------------------------------------------------
-- Texturen von Health/Mana/oberem Balken nach Rolle (Klinge-Modus); nach einem Wechsel
-- neu einfaerben, weil SetStatusBarTexture die Farbe zuruecksetzt
local function ApplyFrameTextures(f, hasTop)
    local hpRole = hasTop and "hp" or "hpEdge"
    local hpTex, ppTex, topTex = RolePath(hpRole), RolePath("pp"), RolePath("top")
    if f.slimTex == hpTex .. ppTex .. topTex then return end
    f.slimTex = hpTex .. ppTex .. topTex
    f.hp:SetStatusBarTexture(hpTex)
    f.hp.bg.slimRole = hpRole
    ShadeBarBg(f.hp.bg)
    f.pp:SetStatusBarTexture(ppTex)
    if f.threat then f.threat:SetStatusBarTexture(topTex) end
    Update(f)
end

local function ApplyLayout(f)
    local cfg = LAYOUT[f.unit]
    f:SetScale(DB.scale)
    -- Oberer Balken: Schamane/Jaeger immer, Target nur mit Bedrohungs-Option
    if f.threat then f.threatBg:SetShown(DB.threat) end
    local hasTop = f.hasTopBar or (f.threat ~= nil and DB.threat)
    local gap = BarGap()
    f.topExtra = hasTop and (PP_H + gap) or 0
    local top = -1 - f.topExtra
    f.hp:ClearAllPoints()
    f.hp:SetPoint("TOPLEFT", 1, top)
    f.hp:SetPoint("TOPRIGHT", -1, top)
    f.pp:ClearAllPoints()
    f.pp:SetPoint("TOPLEFT", f.hp, "BOTTOMLEFT", 0, -gap)
    f.pp:SetPoint("TOPRIGHT", f.hp, "BOTTOMRIGHT", 0, -gap)
    ApplyFrameTextures(f, hasTop)
    f.textY = (BladeMode() and not hasTop) and -PP_H / 2 or 0 -- Texte in die Mitte der Kehle (ApplyMirror)
    f:SetSize(FrameWidth(f.unit), HP_H + PP_H + 2 + gap + f.topExtra)
    f:ClearAllPoints()
    if cfg.below then
        f:SetPoint("TOPLEFT", frames[cfg.below], "BOTTOMLEFT", 0, -PARTY_GAP)
        return
    end
    local p = DB.pos and DB.pos[f.unit] or cfg.pos
    f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    if f.dotContainer then pcall(LayoutNativeDots, f) end
end

local function ApplyAll()
    if InCombatLockdown() then pendingApply = true return end
    pendingApply = false
    for _, f in pairs(frames) do ApplyLayout(f) end
    ApplyMirrorAll() -- erst wenn alle (auch party1 als Anker) positioniert sind
end

local OpenFrameMenu -- Kontextmenue, definiert nach dem Einstellungsfenster

------------------------------------------------------------------------
-- Ziehen im Verschiebemodus mit Einrasten an der Bildschirmmitte (wie Bartender).
-- Eigenes Ziehen statt StartMoving, damit der Frame schon waehrend der Bewegung einrastet.
-- Gruppenframes rasten mit der Mitte des ganzen Blocks ein.
------------------------------------------------------------------------
local SNAP_DIST = 12 -- Bildschirmpixel (UIParent), ab denen eingerastet wird
local guideV, guideH

local function Guide(vertical)
    local t = UIParent:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(1, 0.82, 0, 0.8)
    if vertical then
        t:SetWidth(1); t:SetPoint("TOP", UIParent, "TOP"); t:SetPoint("BOTTOM", UIParent, "BOTTOM")
    else
        t:SetHeight(1); t:SetPoint("LEFT", UIParent, "LEFT"); t:SetPoint("RIGHT", UIParent, "RIGHT")
    end
    t:Hide()
    return t
end

local function ShowGuides(v, h)
    if not guideV then
        -- eigener Rahmen ueber allem, damit die Linien nicht hinter Frames verschwinden
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetAllPoints(); holder:SetFrameStrata("TOOLTIP")
        guideV = Guide(true); guideV:SetParent(holder)
        guideH = Guide(false); guideH:SetParent(holder)
    end
    guideV:SetShown(v); guideH:SetShown(h)
end

-- Mitte des Blocks (Frame bzw. party1..party4) relativ zur Mitte von root
local function BlockOffset(root)
    local last = root == frames.party1 and frames.party4 or root
    local l, r, t, b = root:GetLeft(), root:GetRight(), root:GetTop(), last:GetBottom()
    local cx, cy = root:GetCenter()
    if not (l and r and t and b and cx and cy) then return 0, 0 end
    return (l + r) / 2 - cx, (t + b) / 2 - cy
end

local function DragUpdate(mover)
    local d = mover.drag
    if not d or InCombatLockdown() then return end
    local root, s = d.root, d.root:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    local nx, ny = mx / s + d.ox, my / s + d.oy
    -- Bildschirmmitte und Einrastabstand in den Koordinaten des Frames
    local us = UIParent:GetEffectiveScale() / s
    local sx, sy = UIParent:GetCenter()
    sx, sy = sx * us, sy * us
    local tol = SNAP_DIST * us
    local snapX = math.abs(nx + d.bx - sx) < tol
    local snapY = math.abs(ny + d.by - sy) < tol
    if snapX then nx = sx - d.bx end
    if snapY then ny = sy - d.by end
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", nx, ny)
    d.x, d.y = nx, ny
    ShowGuides(snapX, snapY)
end

local function DragStart(mover, root)
    if InCombatLockdown() then return end
    local s = root:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    local cx, cy = root:GetCenter()
    if not cx then return end
    local bx, by = BlockOffset(root)
    mover.drag = { root = root, ox = cx - mx / s, oy = cy - my / s, bx = bx, by = by }
    mover:SetScript("OnUpdate", DragUpdate)
end

local function DragStop(mover)
    local d = mover.drag
    mover:SetScript("OnUpdate", nil)
    mover.drag = nil
    ShowGuides(false, false)
    if not (d and d.x) then return end
    DB.pos = DB.pos or {}
    DB.pos[d.root.unit] = { "CENTER", "BOTTOMLEFT", d.x, d.y }
    ApplyMirrorAll()
end

local function CreateUnitFrame(unit)
    local cfg = LAYOUT[unit]
    local f = CreateFrame("Button", "SlimFrames_" .. unit, UIParent, "SecureUnitButtonTemplate")
    f.unit = unit
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("LOW")

    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0, 0, 0, 0.65)

    f.hp = CreateFrame("StatusBar", nil, f)
    -- Schamane/Jaeger: oberer Balken (Blitzschlagschild/Aspekt) ueber der Health
    if unit == "player" then
        local cls = select(2, UnitClass("player"))
        if cls == "SHAMAN" or cls == "HUNTER" then f.hasTopBar = true end
    end
    -- Position, Texturen und Fugen von Health/Mana setzt ApplyLayout
    f.hp:SetHeight(HP_H)
    f.hp.bg = AddBarBg(f.hp, "hpEdge")

    f.pp = CreateFrame("StatusBar", nil, f)
    f.pp:SetHeight(PP_H)
    AddBarBg(f.pp, "pp")

    -- Klassen-Icon links neben dem Frame, 75 % der Frame-Hoehe, vertikal mittig
    f.classIcon = f:CreateTexture(nil, "ARTWORK")
    local iconSize = math.floor((HP_H + PP_H + 3) * 0.75 + 0.5) -- 75 % der Frame-Hoehe
    f.classIcon:SetSize(iconSize, iconSize)
    f.classIcon:SetPoint("RIGHT", f, "LEFT", -2, 0)
    f.classIcon:Hide()

    -- Silberne Klammern: eigener Frame ueber den Balken, faengt keine Maus ab
    f.caps = CreateFrame("Frame", nil, f)
    f.caps:SetAllPoints(f)
    f.caps:SetFrameLevel(f:GetFrameLevel() + 5)
    f.caps.left = f.caps:CreateTexture(nil, "OVERLAY")
    f.caps.right = f.caps:CreateTexture(nil, "OVERLAY")
    ApplyCapStyle(f)
    if unit == "pet" or unit == "player" then CreateHappiness(f) end -- Pet: Zufriedenheit, Player: Kampf
    if unit == "target" then CreateRaidIcon(f) end


    -- Name links im HP-Balken (Option "Namen"); Position setzt ApplyMirror
    f.name = f.hp:CreateFontString(nil, "OVERLAY")
    f.name:SetFont(FontPath(DB.font), 11, "")
    f.name:SetShadowColor(0, 0, 0, 1)
    f.name:SetShadowOffset(1, -1)
    f.name:SetWordWrap(false)
    f.name:SetPoint("LEFT", 4, 0)

    -- HP-Text ohne Outline, nur mit Schatten
    f.hpText = f.hp:CreateFontString(nil, "OVERLAY")
    f.hpText:SetFont(FontPath(DB.font), 11, "")
    f.hpText:SetShadowColor(0, 0, 0, 1)
    f.hpText:SetShadowOffset(1, -1)
    f.hpText:SetPoint("RIGHT", -4, 0)
    if cfg.w < 0.6 then f.hpText:Hide() end

    -- Tooltip beim Drueberfahren (im Testmodus mit den Beispielnamen)
    f:SetScript("OnEnter", function(self)
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        if testMode then
            local d = TEST[self.unit]
            GameTooltip:SetText(self.unit == "player" and UnitName("player") or d.name)
            GameTooltip:AddLine("Testdaten", 0.6, 0.6, 0.6)
        elseif UnitExists(self.unit) then
            GameTooltip:SetUnit(self.unit)
        else
            return
        end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if FADING[unit] then
        f:HookScript("OnEnter", function(self)
            self.hover = true
            UpdatePlayerVisibility(self, InCombatLockdown())
        end)
        f:HookScript("OnLeave", function(self)
            self.hover = false
            UpdatePlayerVisibility(self, InCombatLockdown())
        end)
    end

    if cfg.cast then
        f.cast = CreateFrame("StatusBar", nil, f)
        f.cast:SetStatusBarTexture((BarPath(DB.barTexture)))
        f.cast:SetStatusBarColor(0.95, 0.75, 0.2)
        f.cast:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -2)
        f.cast:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -2)
        f.cast:SetHeight(8)
        f.cast.bg = AddBarBg(f.cast)
        f.cast:Hide()
    end

    -- Events
    local function reg(ev, u)
        pcall(f.RegisterUnitEvent, f, ev, u)
    end
    reg("UNIT_HEALTH", unit)
    reg("UNIT_MAXHEALTH", unit)
    reg("UNIT_POWER_UPDATE", unit)
    reg("UNIT_MAXPOWER", unit)
    reg("UNIT_DISPLAYPOWER", unit)
    reg("UNIT_FACTION", unit)
    reg("UNIT_NAME_UPDATE", unit)
    if unit:find("^party") then
        reg("UNIT_CONNECTION", unit)
        f:RegisterEvent("GROUP_ROSTER_UPDATE")
    end
    if cfg.cast then
        for _, ev in ipairs(CAST_EVENTS) do reg(ev, unit) end
    end
    if unit == "target" then
        f:RegisterEvent("PLAYER_TARGET_CHANGED")
        reg("UNIT_AURA", unit) -- DoT-Balken: CreateDots nach dem ersten Layout (PLAYER_LOGIN)
        reg("UNIT_THREAT_LIST_UPDATE", unit)
        reg("UNIT_THREAT_SITUATION_UPDATE", "player")
        -- Bedrohungsbalken im Frame ueber der Health, wie der Manabalken darunter
        -- (gleiche Dicke, Fuge wie zwischen Health/Mana, von der Klammer umschlossen; 0-100 %, 100 = Aggro).
        -- Hoehe des Frames und Textur setzt ApplyLayout, Fuellrichtung ApplyMirror.
        f.threat = CreateFrame("StatusBar", nil, f)
        f.threat:SetStatusBarTexture((RolePath("top")))
        f.threat:SetMinMaxValues(0, 100)
        f.threat:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f.threat:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
        f.threat:SetHeight(PP_H)
        f.threat:Hide()
        -- leerer Balken, solange keine Bedrohung anliegt (ueber f.bg, unter dem Balken)
        f.threatBg = f:CreateTexture(nil, "BORDER")
        f.threatBg:SetAllPoints(f.threat)
        f.threatBg.slimRole = "top"
        ShadeBarBg(f.threatBg)
        barBgs[#barBgs + 1] = f.threatBg
    end
    if unit == "focus" then f:RegisterEvent("PLAYER_FOCUS_CHANGED") end
    if unit == "target" then f:RegisterEvent("RAID_TARGET_UPDATE") end -- Zielmarkierung gesetzt/entfernt
    if unit == "pet" then reg("UNIT_PET", "player") end -- Begleiter beschworen/gewechselt
    if unit == "pet" then
        -- Zufriedenheit (UNIT_HAPPINESS ohne Unit-Filter); pcall, falls der Client die Events nicht kennt
        pcall(f.RegisterEvent, f, "UNIT_HAPPINESS")
        pcall(f.RegisterEvent, f, "PET_UI_UPDATE")
    end
    if unit == "targettarget" then
        f:RegisterEvent("PLAYER_TARGET_CHANGED")
        reg("UNIT_TARGET", "target")
    end
    f:SetScript("OnEvent", OnUnitEvent)
    if unit == "targettarget" then
        -- Fuer "targettarget" schickt WoW keine Health-/Power-Events: wie Blizzard
        -- 5x pro Sekunde abfragen. OnUpdate laeuft nur, solange der Frame sichtbar ist.
        local elapsed = 0
        f:SetScript("OnUpdate", function(self, dt)
            elapsed = elapsed + dt
            if elapsed < 0.2 then return end
            elapsed = 0
            if not testMode and UnitExists(unit) then
                UpdateHealth(self)
                UpdatePower(self)
            end
        end)
    end
    f:SetScript("OnShow", Update)

    -- Mover (nur sichtbar bei "Frames verschieben")
    f.mover = CreateFrame("Frame", nil, UIParent)
    f.mover:SetAllPoints(f)
    f.mover:SetFrameStrata("DIALOG")
    f.mover:EnableMouse(true)
    f.mover:RegisterForDrag("LeftButton")
    f.mover.tex = f.mover:CreateTexture(nil, "OVERLAY")
    f.mover.tex:SetAllPoints()
    f.mover.tex:SetColorTexture(0.2, 0.5, 1, 0.45)
    f.mover.label = f.mover:CreateFontString(nil, "OVERLAY")
    f.mover.label:SetFont(FONT, 11, "")
    f.mover.label:SetShadowOffset(1, -1)
    f.mover.label:SetPoint("CENTER")
    f.mover.label:SetText(unit)
    -- Gruppenframes werden als Block bewegt: jeder Mover zieht party1
    local function root()
        return unit:find("^party") and frames.party1 or f
    end
    f.mover:SetScript("OnDragStart", function(self) DragStart(self, root()) end)
    f.mover:SetScript("OnDragStop", DragStop)
    -- Rechtsklick im Verschiebemodus: Kontextmenue fuer diesen Frame
    f.mover:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" and OpenFrameMenu then OpenFrameMenu(f) end
    end)
    f.mover:Hide()

    WatchVisibility(f, true)
    frames[unit] = f
    return f
end

-- Frames dauerhaft zeigen, solange verschoben oder getestet wird; sonst wieder per Unit Watch
local function ApplyVisibility()
    local forceShow = unlocked or testMode
    for _, unit in ipairs(ORDER) do
        local f = frames[unit]
        if f then
            f.mover:SetShown(unlocked)
            if forceShow then ForceShow(f) else WatchVisibility(f) end
            -- Testmodus zeigt Fake-DoTs, sonst der echte AuraContainer
            for _, c in ipairs(f.dotContainers or {}) do c:SetShown(not testMode) end
            Update(f)
        end
    end
    LayoutBlockCaps() -- Test-/Verschiebemodus zeigt alle 4 Gruppenframes
end

local function NotInCombat()
    if InCombatLockdown() then
        print("|cffffd200SlimFrames:|r Nicht im Kampf.")
        return false
    end
    return true
end

local function SetUnlocked(flag)
    if not NotInCombat() then return false end
    unlocked = flag
    ApplyVisibility()
    return true
end

local function SetTestMode(flag)
    if not NotInCombat() then return false end
    testMode = flag
    ApplyVisibility()
    return true
end

------------------------------------------------------------------------
-- Blizzard-Frames loswerden
------------------------------------------------------------------------
local hider = CreateFrame("Frame")
hider:Hide()

local function HideBlizzard()
    if InCombatLockdown() then return end
    for _, name in ipairs({ "PlayerFrame", "PetFrame", "TargetFrame", "FocusFrame", "PartyFrame", "CompactPartyFrame",
                            "PlayerCastingBarFrame", "CastingBarFrame", "PetCastingBarFrame" }) do -- + Standard-Zauberbalken
        local b = _G[name]
        if b then
            pcall(b.UnregisterAllEvents, b)
            pcall(b.SetParent, b, hider)
        end
    end
end

------------------------------------------------------------------------
-- Config-Fenster (absichtlich winzig)
------------------------------------------------------------------------
local panel

local function MakeCheck(parent, label, y, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(200, 20)
    b:SetPoint("TOPLEFT", 14, y)
    local box = b:CreateTexture(nil, "ARTWORK")
    box:SetSize(16, 16); box:SetPoint("LEFT"); box:SetColorTexture(0.15, 0.15, 0.15, 1)
    local tick = b:CreateTexture(nil, "OVERLAY")
    tick:SetSize(10, 10); tick:SetPoint("CENTER", box); tick:SetColorTexture(0.2, 0.8, 0.3, 1)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT, 12, "")
    fs:SetPoint("LEFT", box, "RIGHT", 6, 0)
    fs:SetText(label)
    b.Refresh = function() tick:SetShown(get()) end
    b:SetScript("OnClick", function() set(not get()); b.Refresh() end)
    b.Refresh()
    return b
end

local function MakeSlider(parent, label, y, min, max, step, get, set)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT, 12, "")
    fs:SetPoint("TOPLEFT", 14, y)
    local s = CreateFrame("Slider", nil, parent)
    s:SetOrientation("HORIZONTAL")
    s:SetPoint("TOPLEFT", 14, y - 20)
    s:SetSize(192, 12)
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(); track:SetColorTexture(0.15, 0.15, 0.15, 1)
    s:SetThumbTexture(FLAT)
    local th = s:GetThumbTexture()
    th:SetSize(8, 16); th:SetVertexColor(0.85, 0.85, 0.85)
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    local function txt(v)
        fs:SetText(label .. ": " .. (step < 1 and string.format("%.2f", v) or string.format("%d", v)))
    end
    s:SetValue(get()); txt(get())
    s:SetScript("OnValueChanged", function(_, v) txt(v); set(v) end)
    return s
end

-- Neue Balken-Textur auf alle eigenen Balken. SetStatusBarTexture setzt die Farbe
-- zurueck, deshalb danach neu einfaerben. Die echten DoT-Balken gehoeren Blizzard
-- und uebernehmen die Textur erst nach /reload.
local function ApplyBarTexture()
    for _, tex in ipairs(barBgs) do ShadeBarBg(tex) end -- Hintergruende mitnehmen
    local path = BarPath(DB.barTexture)
    for _, f in pairs(frames) do
        -- Health/Mana/Bedrohung (Rollen-Texturen, Fugen, Frame-Hoehe) macht ApplyLayout ueber ApplyAll
        if f.cast then
            f.cast:SetStatusBarTexture(path)
            f.cast:SetStatusBarColor(0.95, 0.75, 0.2)
        end
        if f.dots then
            for _, bar in ipairs(f.dots) do
                bar:SetStatusBarTexture((RolePath(bar.slimRole)))
                local col = f.dotColor or DOT_COLOR
                bar:SetStatusBarColor(col[1], col[2], col[3])
            end
        end
        Update(f)
    end
    ApplyAll()        -- Klinge an/aus: Rollen-Texturen, Fugen und Frame-Hoehen (im Kampf danach)
    LayoutBlockCaps() -- Gruppenklammer folgt der Frame-Hoehe
end

-- Auswahlfeld (Knopf + Liste rechts neben dem Panel) fuer Schriften und Balken-Texturen.
-- opts: label, default (Name fuer "nichts gewaehlt"), list(), get(), set(name),
--       show(fontString, previewTexture, name) zeichnet einen Eintrag als Vorschau.
-- Es ist immer hoechstens eine Auswahlliste offen
local openPickerList

local function MakeMediaPicker(parent, y, opts)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFont(FONT, 12, "")
    label:SetPoint("TOPLEFT", 14, y)
    label:SetText(opts.label)

    local function makePreview(owner)
        local t = owner:CreateTexture(nil, "ARTWORK")
        t:SetPoint("TOPLEFT", 1, -1); t:SetPoint("BOTTOMRIGHT", -1, 1)
        t:Hide()
        return t
    end

    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(192, 20)
    btn:SetPoint("TOPLEFT", 14, y - 18)
    local bbg = btn:CreateTexture(nil, "BACKGROUND")
    bbg:SetAllPoints(); bbg:SetColorTexture(0.15, 0.15, 0.15, 1)
    btn.preview = makePreview(btn)
    btn.text = btn:CreateFontString(nil, "OVERLAY")
    btn.text:SetPoint("LEFT", 6, 0); btn.text:SetPoint("RIGHT", -18, 0)
    btn.text:SetJustifyH("LEFT"); btn.text:SetWordWrap(false)
    local arrow = btn:CreateFontString(nil, "OVERLAY")
    arrow:SetFont(FONT, 12, ""); arrow:SetPoint("RIGHT", -6, 0); arrow:SetText("v")

    local function current() return opts.get() or opts.default end
    local function refresh() opts.show(btn.text, btn.preview, current()) end

    local ROWS, ROW_H = 16, 20
    local list = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    list:SetPoint("TOPLEFT", parent, "TOPRIGHT", 4, 0)
    list:SetWidth(200)
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    list:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
    list:SetBackdropBorderColor(0, 0, 0, 1)
    list:EnableMouseWheel(true)
    list:Hide()

    local names, offset, rows = {}, 0, {}
    local function render()
        local cur = current()
        for i = 1, ROWS do
            local r, n = rows[i], names[i + offset]
            if n then
                r.name = n
                opts.show(r.text, r.preview, n)
                r.sel:SetShown(n == cur)
                r:Show()
            else
                r:Hide()
            end
        end
    end

    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, list)
        r:SetSize(192, ROW_H)
        r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
        r.sel = r:CreateTexture(nil, "BACKGROUND")
        r.sel:SetAllPoints(); r.sel:SetColorTexture(0.2, 0.5, 1, 0.35)
        r.preview = makePreview(r)
        r:SetHighlightTexture(FLAT)
        r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.1)
        r.text = r:CreateFontString(nil, "OVERLAY")
        r.text:SetPoint("LEFT", 6, 0); r.text:SetPoint("RIGHT", -6, 0)
        r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
        r:SetScript("OnClick", function()
            opts.set(r.name)
            refresh()
            list:Hide()
        end)
        rows[i] = r
    end

    list:SetScript("OnMouseWheel", function(_, delta)
        offset = math.max(0, math.min(#names - ROWS, offset - delta))
        render()
    end)
    btn:SetScript("OnClick", function()
        if list:IsShown() then list:Hide() return end
        if openPickerList and openPickerList ~= list then openPickerList:Hide() end
        openPickerList = list
        names, offset = opts.list(), 0
        list:SetHeight(math.min(#names, ROWS) * ROW_H + 8)
        render()
        list:Show()
    end)

    refresh()
    return btn
end

-- Schrift: jeder Eintrag in seiner eigenen Schrift
local function MakeFontPicker(parent, y)
    return MakeMediaPicker(parent, y, {
        label = "Schrift", default = "Standard", list = FontList,
        get = function() return DB.font end,
        set = function(n) DB.font = n; ApplyFonts() end,
        show = function(text, preview, n)
            preview:Hide()
            text:SetFont(FontPath(n), 12, "")
            text:SetText(n)
        end,
    })
end

-- Balken-Textur: jeder Eintrag zeigt die Textur als Vorschau-Balken
local function MakeBarPicker(parent, y)
    return MakeMediaPicker(parent, y, {
        label = "Balken-Textur", default = "Klinge", list = BarList,
        get = function() return BAR_RENAMED[DB.barTexture] or DB.barTexture end,
        set = function(n) DB.barTexture = n; ApplyBarTexture() end,
        show = function(text, preview, n)
            preview:SetTexture(BarPath(n))
            preview:SetVertexColor(0.3, 0.55, 0.85)
            preview:Show()
            text:SetFont(FONT, 12, "OUTLINE")
            text:SetText(n)
        end,
    })
end

-- Optionen, die Einstellungsfenster und Kontextmenue gemeinsam nutzen
local function UpdateAllFrames()
    for _, f in pairs(frames) do Update(f) end
end

local function SetClassColor(v)
    DB.classColor = v
    UpdateAllFrames()
end

local function SetClassIconOption(v)
    DB.classIcon = v
    UpdateAllFrames()
end

local function SetMirror(v)
    DB.mirror = v
    ApplyMirrorAll()
    print("|cffffd200SlimFrames:|r DoT-Balken uebernehmen die Spiegelung nach /reload.")
end

------------------------------------------------------------------------
-- Mikromenue-Skin (Charakter, Talente, ...): jeder Knopf wird eine dunkle abgerundete Kachel
-- mit eigenem flachem Symbol in Silber; Mouseover: gelber Rand, Symbol weiss.
-- Die Knoepfe bleiben Blizzards (bzw. Bartenders) - nur ihre Grafik wird ausgeblendet.
------------------------------------------------------------------------
-- Knopf -> eigenes Symbol (Media\Micro<Name>.tga); unbekannte Knoepfe bekommen einen Punkt
local MICRO_ICONS = {
    CharacterMicroButton = "Charakter", ProfessionMicroButton = "Berufe",
    SpellbookMicroButton = "Buch", PlayerSpellsMicroButton = "Talente", TalentMicroButton = "Talente",
    AchievementMicroButton = "Schild", LegacyMicroButton = "Schild", QuestLogMicroButton = "Quest",
    GuildMicroButton = "Gilde", SocialsMicroButton = "Gilde", LFDMicroButton = "Gruppe", LFGMicroButton = "Gruppe",
    PVPMicroButton = "Schild", CollectionsMicroButton = "Sammlung", EJMicroButton = "Buch",
    HousingMicroButton = "Punkt", WorldMapMicroButton = "Punkt",
    HelpMicroButton = "Hilfe", StoreMicroButton = "Shop", MainMenuMicroButton = "Menue",
}
local MICRO_ORDER = {
    "CharacterMicroButton", "ProfessionMicroButton", "PlayerSpellsMicroButton", "SpellbookMicroButton",
    "TalentMicroButton", "AchievementMicroButton", "LegacyMicroButton", "QuestLogMicroButton",
    "HousingMicroButton", "SocialsMicroButton", "GuildMicroButton", "PVPMicroButton", "LFGMicroButton",
    "LFDMicroButton", "CollectionsMicroButton", "EJMicroButton", "WorldMapMicroButton",
    "HelpMicroButton", "StoreMicroButton", "MainMenuMicroButton",
}
local MICRO_SILVER = { 0.86, 0.87, 0.91 }
local MICRO_TILE   = { 0.10, 0.11, 0.13, 0.95 }
local MICRO_EDGE   = { 0.26, 0.28, 0.32 }
local MICRO_HOVER  = { 0.85, 0.82, 0.40 }
local microHooked, microPending = false, false

local function MicroButtons()
    local list = {}
    for _, n in ipairs(MICRO_ORDER) do
        local b = _G[n]
        if b and b.GetRegions then list[#list + 1] = b end
    end
    return list
end

-- Blizzard-Grafik eines Knopfs (auch Unterelemente: Portrait, Hinweis-Raute, Ping-Balken)
-- unsichtbar bzw. wieder sichtbar machen; unsere eigene Kachel bleibt unberuehrt
local function BlizzardArt(owner, b, alpha)
    for _, r in ipairs({ owner:GetRegions() }) do
        if r.SetAlpha then r:SetAlpha(alpha) end
    end
    for _, c in ipairs({ owner:GetChildren() }) do
        if c ~= b.slimTile then BlizzardArt(c, b, alpha) end
    end
end

local function PaintMicroTile(b)
    local t = b.slimTile
    local hover = b.slimHover and b:IsEnabled() -- eigener Zustand: IsMouseOver ist bei sich ueberlappenden Knoepfen noch wahr
    local edge = hover and MICRO_HOVER or MICRO_EDGE
    t.edge:SetVertexColor(edge[1], edge[2], edge[3])
    if hover then t.icon:SetVertexColor(1, 1, 1)
    else t.icon:SetVertexColor(MICRO_SILVER[1], MICRO_SILVER[2], MICRO_SILVER[3]) end
    t.icon:SetAlpha(b:IsEnabled() and 1 or 0.4) -- gesperrter Knopf (z.B. Gilde ohne Gilde): blass
end

-- Kachel quadratisch und mittig im Knopf (Blizzard-Knoepfe sind hoeher als breit)
local function SizeMicroTile(b)
    local w, h = b:GetSize()
    local s = math.floor(math.min(w, h) - 2 + 0.5)
    if s < 8 then s = 8 end
    b.slimTile:SetSize(s, s)
    b.slimTile.icon:SetSize(math.floor(s * 0.64 + 0.5), math.floor(s * 0.64 + 0.5))
end

local function CreateMicroTile(b, name)
    local t = CreateFrame("Frame", nil, b)
    t:SetPoint("CENTER")
    t:SetFrameLevel(b:GetFrameLevel() + 5)
    t.fill = t:CreateTexture(nil, "BACKGROUND")
    t.fill:SetAllPoints(); t.fill:SetTexture(MEDIA .. "KachelFlaeche")
    t.fill:SetVertexColor(MICRO_TILE[1], MICRO_TILE[2], MICRO_TILE[3], MICRO_TILE[4])
    t.edge = t:CreateTexture(nil, "BORDER")
    t.edge:SetAllPoints(); t.edge:SetTexture(MEDIA .. "KachelRand")
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetPoint("CENTER")
    t.icon:SetTexture(MEDIA .. "Micro" .. (MICRO_ICONS[name] or "Punkt"))
    t:EnableMouse(false) -- Klicks gehen an Blizzards Knopf
    b.slimTile = t
    SizeMicroTile(b)
    b:HookScript("OnSizeChanged", function(self) if self.slimTile then SizeMicroTile(self) end end)
    b:HookScript("OnEnter", function(self) self.slimHover = true; if DB.microSkin ~= false then PaintMicroTile(self) end end)
    b:HookScript("OnLeave", function(self) self.slimHover = false; if DB.microSkin ~= false then PaintMicroTile(self) end end)
end

local function SkinMicroButton(b, on)
    if b.slimTile then b.slimTile:SetShown(on) end
    BlizzardArt(b, b, on and 0 or 1)
    if on and b.slimTile then PaintMicroTile(b) end
end

local function ApplyMicroSkin()
    if InCombatLockdown() then microPending = true return end
    local on = DB.microSkin ~= false
    for _, b in ipairs(MicroButtons()) do
        local name = b:GetName()
        if on and not b.slimTile then CreateMicroTile(b, name) end
        SkinMicroButton(b, on)
        -- Blizzard setzt die Grafik bei Updates neu (z.B. "Neues entdeckt", Portrait): wieder ausblenden
        if not microHooked then
            for _, fn in ipairs({ "SetNormalAtlas", "SetPushedAtlas", "SetDisabledAtlas", "SetHighlightAtlas",
                                  "SetNormalTexture", "SetPushedTexture", "SetEnabled", "Enable", "Disable" }) do
                if b[fn] then
                    hooksecurefunc(b, fn, function(self)
                        if DB.microSkin ~= false and self.slimTile then SkinMicroButton(self, true) end
                    end)
                end
            end
        end
    end
    microHooked = true
end

local function SetMicroSkinOption(v)
    DB.microSkin = v
    ApplyMicroSkin()
end

local function SetCapStyle(name)
    DB.capStyle = name
    for _, f in pairs(frames) do ApplyCapStyle(f) end
    LayoutBlockCaps()
    ApplyMirrorAll()
end

-- Auswahl der Klammer-Form (nur Text, keine Vorschau)
local function MakeCapPicker(parent, y)
    return MakeMediaPicker(parent, y, {
        label = "Klammer-Form", default = "Klinge",
        list = function()
            local l = {}
            for _, s in ipairs(CAP_STYLES) do l[#l + 1] = s.name end
            return l
        end,
        get = function() return DB.capStyle end,
        set = function(n) SetCapStyle(n) end,
        show = function(text, preview, n)
            preview:Hide()
            text:SetFont(FONT, 12, "")
            text:SetText(n)
        end,
    })
end

local function SetNamesOption(v)
    DB.names = v
    UpdateAllFrames()
end

-- Bedrohung ein/aus: der Target-Frame wird dafuer hoeher/niedriger -> nur ausserhalb des Kampfs
local function SetThreatOption(v)
    if not NotInCombat() then return false end
    DB.threat = v
    ApplyAll()
    if frames.target then Update(frames.target) end
    return true
end

-- Ziel des Ziels ein/aus; Sichtbarkeit sicherer Frames nur ausserhalb des Kampfs
local function SetToTOption(v)
    if not NotInCombat() then return false end
    DB.tot = v
    ApplyVisibility()
    return true
end

local function BuildPanel()
    panel = CreateFrame("Frame", "SlimFramesConfig", UIParent, "BackdropTemplate")
    panel:SetSize(230, 508)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:SetMovable(true); panel:EnableMouse(true); panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    panel:SetBackdropColor(0.05, 0.05, 0.05, 0.92)
    panel:SetBackdropBorderColor(0, 0, 0, 1)

    local title = panel:CreateFontString(nil, "OVERLAY")
    title:SetFont(FONT, 13, "OUTLINE")
    title:SetPoint("TOPLEFT", 14, -10)
    title:SetText("SlimFrames")

    local close = CreateFrame("Button", nil, panel)
    close:SetSize(20, 20); close:SetPoint("TOPRIGHT", -6, -6)
    local cx = close:CreateFontString(nil, "OVERLAY")
    cx:SetFont(FONT, 14, "OUTLINE"); cx:SetPoint("CENTER"); cx:SetText("x")
    close:SetScript("OnClick", function() panel:Hide() end)

    panel.checks = {
        MakeCheck(panel, "Frames verschieben", -34,
            function() return unlocked end,
            function(v) SetUnlocked(v) end),
        MakeCheck(panel, "Testmodus (Beispieldaten)", -58,
            function() return testMode end,
            function(v) SetTestMode(v) end),
        MakeCheck(panel, "Klassenfarben", -82,
            function() return DB.classColor end, SetClassColor),
        MakeCheck(panel, "Klassen-Icon", -106,
            function() return DB.classIcon end, SetClassIconOption),
        MakeCheck(panel, "Rechte Frames spiegeln", -130,
            function() return DB.mirror end, SetMirror),
        MakeCheck(panel, "Bedrohung am Ziel", -154,
            function() return DB.threat end, SetThreatOption),
        MakeCheck(panel, "Namen", -178,
            function() return DB.names end, SetNamesOption),
        MakeCheck(panel, "Ziel des Ziels", -202,
            function() return DB.tot ~= false end,
            function(v) SetToTOption(v) end),
        MakeCheck(panel, "Mikromenue-Skin", -226,
            function() return DB.microSkin ~= false end, SetMicroSkinOption),
    }
    MakeSlider(panel, "Groesse", -252, 0.6, 1.6, 0.05,
        function() return DB.scale end,
        function(v) DB.scale = v; ApplyAll() end)
    MakeSlider(panel, "Breite", -290, 140, 320, 10,
        function() return DB.width end,
        function(v) DB.width = v; ApplyAll() end)
    MakeFontPicker(panel, -330)
    MakeBarPicker(panel, -374)
    MakeCapPicker(panel, -418)

    local reset = CreateFrame("Button", nil, panel)
    reset:SetSize(100, 20); reset:SetPoint("BOTTOMLEFT", 14, 10)
    local rbg = reset:CreateTexture(nil, "BACKGROUND")
    rbg:SetAllPoints(); rbg:SetColorTexture(0.2, 0.2, 0.2, 1)
    local rfs = reset:CreateFontString(nil, "OVERLAY")
    rfs:SetFont(FONT, 12, ""); rfs:SetPoint("CENTER"); rfs:SetText("Positionen reset")
    reset:SetScript("OnClick", function() DB.pos = {}; ApplyAll() end)

    panel.Refresh = function() for _, c in ipairs(panel.checks) do c.Refresh() end end
    panel:SetScript("OnHide", function()
        if (unlocked or testMode) and not InCombatLockdown() then
            unlocked, testMode = false, false
            ApplyVisibility()
        end
        panel.Refresh()
    end)
    panel:Hide()
end

------------------------------------------------------------------------
-- Kontextmenue im Verschiebemodus (Rechtsklick auf einen Frame)
------------------------------------------------------------------------
local FRAME_TITLES = {
    player = "Spieler", pet = "Begleiter", target = "Ziel", targettarget = "Ziel des Ziels", focus = "Fokus",
    party1 = "Gruppe", party2 = "Gruppe", party3 = "Gruppe", party4 = "Gruppe",
}

-- Gruppenframes werden als Block behandelt; party1 traegt die Position
local function MoveRoot(f)
    return f.unit:find("^party") and frames.party1 or f
end

-- Frame (bzw. Gruppenblock) horizontal und/oder vertikal auf die Bildschirmmitte setzen
local function CenterFrame(f, horizontal, vertical)
    if InCombatLockdown() then return end
    local root = MoveRoot(f)
    local last = root == frames.party1 and frames.party4 or root
    local left, right = root:GetLeft(), root:GetRight()
    local top, bottom = root:GetTop(), last:GetBottom()
    local rx, ry = root:GetCenter()
    if not (left and right and top and bottom and rx and ry) then return end
    -- Bildschirmmitte in den Koordinaten des Frames (Skalierung beachten)
    local s = UIParent:GetEffectiveScale() / root:GetEffectiveScale()
    local sx, sy = UIParent:GetCenter()
    sx, sy = sx * s, sy * s
    if horizontal then rx = rx + (sx - (left + right) / 2) end
    if vertical then ry = ry + (sy - (top + bottom) / 2) end
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", rx, ry)
    DB.pos[root.unit] = { "CENTER", "BOTTOMLEFT", rx, ry }
    ApplyMirrorAll()
end

local function ResetFramePosition(f)
    if InCombatLockdown() then return end
    DB.pos[MoveRoot(f).unit] = nil
    ApplyAll()
end

-- Menue zeigt immer dieselben Eintraege; was gerade nicht geht, ist ausgegraut
function OpenFrameMenu(f)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local function Refresh() if panel then panel.Refresh() end end
    MenuUtil.CreateContextMenu(f.mover, function(_, menu)
        menu:CreateTitle(FRAME_TITLES[f.unit] or f.unit)
        menu:CreateButton("Horizontal zentrieren", function() CenterFrame(f, true, false) end)
        menu:CreateButton("Vertikal zentrieren", function() CenterFrame(f, false, true) end)
        local reset = menu:CreateButton("Position zuruecksetzen", function() ResetFramePosition(f) end)
        reset:SetEnabled(DB.pos[MoveRoot(f).unit] ~= nil)
        menu:CreateDivider()
        menu:CreateCheckbox("Rechte Frames spiegeln",
            function() return DB.mirror end,
            function() SetMirror(not DB.mirror); Refresh() end)
        menu:CreateCheckbox("Klassenfarben",
            function() return DB.classColor end,
            function() SetClassColor(not DB.classColor); Refresh() end)
        menu:CreateCheckbox("Namen",
            function() return DB.names end,
            function() SetNamesOption(not DB.names); Refresh() end)
        menu:CreateCheckbox("Klassen-Icon",
            function() return DB.classIcon end,
            function() SetClassIconOption(not DB.classIcon); Refresh() end)
        -- Klammer-Form inkl. "Ohne"
        for _, s in ipairs(CAP_STYLES) do
            menu:CreateRadio("Klammer: " .. s.name,
                function() return CapStyle() == s end,
                function() SetCapStyle(s.name); Refresh() end)
        end
        menu:CreateCheckbox("Bedrohung am Ziel",
            function() return DB.threat end,
            function() SetThreatOption(not DB.threat); Refresh() end)
        menu:CreateCheckbox("Ziel des Ziels",
            function() return DB.tot ~= false end,
            function() SetToTOption(DB.tot == false); Refresh() end)
        menu:CreateCheckbox("Mikromenue-Skin",
            function() return DB.microSkin ~= false end,
            function() SetMicroSkinOption(DB.microSkin == false); Refresh() end)
        menu:CreateCheckbox("Testmodus",
            function() return testMode end,
            function() SetTestMode(not testMode); Refresh() end)
        menu:CreateDivider()
        local open = menu:CreateButton("Einstellungen oeffnen", function() panel:Show() end)
        open:SetEnabled(panel ~= nil and not panel:IsShown())
        menu:CreateButton("Verschieben beenden", function() SetUnlocked(false); Refresh() end)
    end)
end

------------------------------------------------------------------------
-- Start
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_UPDATE_RESTING")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        SlimFramesDB = SlimFramesDB or {}
        DB = SlimFramesDB
        for k, v in pairs(defaults) do if DB[k] == nil then DB[k] = v end end
        DB.pos = DB.pos or {}
        DB.dotLog = nil -- Diagnose von /slim dots nicht dauerhaft mitschleppen
        -- alte Ein/Aus-Option der Klammern -> Form "Ohne"
        if DB.caps == false then DB.capStyle = "Ohne" end
        DB.caps = nil
    elseif event == "PLAYER_LOGIN" then
        for _, unit in ipairs(ORDER) do CreateUnitFrame(unit) end
        ApplyAll()
        CreateDots(frames.target)
        local topBar = TOP_BAR[select(2, UnitClass("player"))]
        if topBar then topBar(frames.player) end
        CreateBlockCaps()
        LayoutBlockCaps()
        HideBlizzard()
        for _, f in pairs(frames) do Update(f) end
        BuildPanel()
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Bartender ordnet das Mikromenue erst nach dem Login an: kurz warten
        C_Timer.After(1, ApplyMicroSkin)
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Kampf beginnt: im Handler ist noch kein Lockdown aktiv, also echte Anzeige wiederherstellen
        if unlocked or testMode then
            unlocked, testMode = false, false
            ApplyVisibility()
            if panel then panel.Refresh() end
            print("|cffffd200SlimFrames:|r Kampf - Test-/Verschiebemodus beendet.")
        end
        UpdatePlayerVisibility(frames.player, true); UpdatePlayerVisibility(frames.pet, true)
        if frames.player and not testMode then ShowCombatDot(frames.player, true) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingApply then ApplyAll() end
        HideBlizzard()
        UpdatePlayerVisibility(frames.player, false); UpdatePlayerVisibility(frames.pet, false)
        if frames.player and not testMode then ShowCombatDot(frames.player, false) end
        if frames.target and not testMode then UpdateThreat(frames.target) end
        if blockCapsPending then LayoutBlockCaps() end
        if microPending then microPending = false; ApplyMicroSkin() end
    elseif event == "PLAYER_TARGET_CHANGED" then
        UpdatePlayerVisibility(frames.player, InCombatLockdown()); UpdatePlayerVisibility(frames.pet, InCombatLockdown())
    elseif event == "PLAYER_UPDATE_RESTING" then
        if frames.player and not testMode then ShowCombatDot(frames.player, UnitAffectingCombat("player")) end
    elseif event == "GROUP_ROSTER_UPDATE" then
        LayoutBlockCaps() -- Klammer waechst/schrumpft mit der Gruppengroesse
    end
end)

SLASH_SLIMFRAMES1 = "/slim"
SLASH_SLIMFRAMES2 = "/slimframes"
SlashCmdList["SLIMFRAMES"] = function(msg)
    msg = (msg or ""):lower()
    if msg == "reset" then
        DB.pos = {}; ApplyAll()
    elseif msg == "dots" then
        DebugDots()
    elseif msg == "test" then
        SetTestMode(not testMode)
        if panel then panel.Refresh() end
    elseif panel then
        panel:SetShown(not panel:IsShown())
    end
end
