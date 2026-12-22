-- SlimFrames: minimale Unit Frames fuer WoW: Forever (Midnight-API, secret values)
-- Regel Nr. 1: Health/Power/Cast-Werte NIE verrechnen, nur direkt an StatusBars/FontStrings reichen.
--
-- Core: gemeinsame Grundlagen fuer alle Dateien.
--   Konstanten (FLAT, FONT, HP_H, PP_H), DB + defaults, Laufzeit-Zustand ns.state (S),
--   frames[key], PlayerClass, TEST (Beispieldaten), ORDER/LAYOUT/FrameWidth, CAST_EVENTS,
--   Farben (BarColor, HealthColor, PowerColor, PowerTokenColor),
--   Ein-/Ausblenden: UpdatePlayerVisibility (Fade von Player/Pet, auch Spickzettel), FadeTo, WatchVisibility, ForceShow.

local ADDON, ns = ...
local FLAT = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT

local HP_H, PP_H = 24, 5 -- Health- und Manabalken; PP_H ist auch die Dicke des oberen Balkens

local defaults = { scale = 1, width = 220, classColor = true, classIcon = false, mirror = false, capStyle = "Schmal", names = true, tot = true, dispelBoxesAlways = true }

-- Einstellungen. Bleibt immer dieselbe Tabelle (Init.lua kopiert die gespeicherten Werte
-- hinein), damit jede Datei sie als local halten kann.
local DB = {}

-- Zustand, der sich zur Laufzeit aendert und in mehreren Dateien gebraucht wird
-- pendingApply/blockCapsPending: im Kampf verschobenes Layout, nach dem Kampf nachholen
local S = { unlocked = false, testMode = false, pendingApply = false, blockCapsPending = false }
ns.state = S

local frames = {} -- unit -> Frame (CreateUnitFrame)

-- Klassen-Token des eigenen Charakters ("DRUID", "HUNTER", ...)
local function PlayerClass()
    return (select(2, UnitClass("player")))
end

-- Beispieldaten fuer den Testmodus (eigene Zahlen, daher keine secret values)
local TEST = {
    player       = { hp = 0.85, pp = 0.70, cast = 0.8 },
    target       = { name = "Trainingsattrappe", hp = 0.62, pp = 0.40, reaction = 2, cast = 0.6, raidIcon = 8, elite = true, skull = true,
                     threat = 72, threatStatus = 1,
                     dots = { { "Interface\\Icons\\Ability_Hunter_Quickshot", 0.70 },     -- Schlangenbiss
                              { "Interface\\Icons\\Ability_Hunter_SniperShot", 0.35 },   -- Mal des Jaegers
                              { "Interface\\Icons\\Ability_Druid_Lacerate", 0.85, 3 } } }, -- Aufschlitzen, 3 Stapel
    targettarget = { name = "Heiler", class = "PRIEST", hp = 0.93, pp = 0.80 },
    pet          = { name = "Begleiter", hp = 0.80, pp = 0.50, power = "FOCUS", happiness = 3 },
    focus        = { name = "Fokus-Gegner", hp = 0.45, pp = 0.25, reaction = 4, cast = 0.3 },
    party1       = { name = "Tank", class = "WARRIOR", hp = 0.74, pp = 0.35, power = "RAGE", leader = true, motw = true },
    party2       = { name = "Magierin", class = "MAGE", hp = 0.55, pp = 0.90, far = true },
    party3       = { name = "Jaegerin", class = "HUNTER", hp = 1.00, pp = 0.60, power = "FOCUS", motw = true },
    party4       = { name = "Schurke", class = "ROGUE", hp = 0.31, pp = 0.75, power = "ENERGY", dispel = true, offline = true },
}

local ORDER = { "player", "pet", "target", "targettarget", "focus", "party1", "party2", "party3", "party4", "party0" }
local PARTY_GAP = 4 -- Abstand zwischen den Gruppenframes

-- w: Anteil von DB.width; cast: eigener Zauberbalken; pos: Standardposition; below: haengt unter diesem Frame
local LAYOUT = {
    player       = { w = 1.0, cast = true,  pos = { "CENTER", "CENTER", -260, -170 } },
    target       = { w = 1.0, cast = true,  pos = { "CENTER", "CENTER",  260, -170 } }, -- + My-DoTs (CreateAuraBars)
    targettarget = { w = 0.55, cast = false, pos = { "CENTER", "CENTER",  260, -225 } },
    pet          = { w = 0.55, cast = false, pos = { "CENTER", "CENTER", -260, -225 } },
    focus        = { w = 0.55, cast = true,  pos = { "CENTER", "CENTER", -260, -280 } },
    -- Gruppe: party1 traegt die Position, party2-4 haengen jeweils darunter.
    -- party0 = ich selbst (Einheit "player") ueber party1, nur in einer Gruppe sichtbar.
    party0       = { w = 0.80, cast = false, unit = "player", above = "party1" },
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
-- Farben. Live-Werte koennen "secret" sein, deshalb in pcall. Feste Funktionen statt
-- pcall(function() ... end): erzeugt keinen Muell pro Aufruf.
------------------------------------------------------------------------
-- Health: Klassenfarbe (Option), sonst nach Reaktion: feindlich rot, neutral gelb, sonst gruen.
-- Gilt fuer echte Einheiten (HealthColor) und Testdaten (UnitFrame.lua).
local function BarColor(class, reaction)
    local c = DB.classColor and class and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    if reaction and reaction <= 2 then return 0.8, 0.2, 0.2 end
    if reaction == 4 then return 0.95, 0.8, 0.2 end
    return 0.2, 0.8, 0.25
end

local function HealthColorRaw(u)
    local class = UnitIsPlayer(u) and select(2, UnitClass(u)) or nil
    return BarColor(class, UnitReaction("player", u))
end

local function HealthColor(u)
    local ok, r, g, b = pcall(HealthColorRaw, u)
    if ok then return r, g, b end
    return BarColor()
end

-- Mana etwas heller als Blizzards reines Blau; der Blitzschlagschild-Balken nutzt dieselbe Farbe
local MANA_COLOR = { 0.20, 0.42, 0.95 }

-- Ressource nach Token ("MANA", "RAGE", ...) oder Index; unbekannt = Blau
local function PowerTokenColor(token, index)
    if token == "MANA" or index == 0 then return MANA_COLOR[1], MANA_COLOR[2], MANA_COLOR[3] end
    local c = PowerBarColor and (PowerBarColor[token] or (index and PowerBarColor[index]))
    if c then return c.r, c.g, c.b end
    return 0.3, 0.4, 0.9
end

local function PowerColorRaw(u)
    local index, token = UnitPowerType(u)
    return PowerTokenColor(token, index)
end

local function PowerColor(u)
    local ok, r, g, b = pcall(PowerColorRaw, u)
    if ok then return r, g, b end
    return PowerTokenColor()
end

------------------------------------------------------------------------
-- Ein-/Ausblenden
-- Player- und Pet-Frame nur im Kampf, mit Ziel, bei Verletzung oder bei Mouseover sichtbar.
-- Sie werden dafuer nie versteckt, nur auf Alpha 0 gesetzt: so bleiben sie per Maus
-- erreichbar (Mouseover blendet ein), und Alpha darf man auch im Kampf aendern.
-- (Der Pet-Frame wird zusaetzlich per Unit Watch versteckt, wenn kein Begleiter da ist.)
------------------------------------------------------------------------
local FADE_IN, FADE_OUT = 0.3, 1 -- Sekunden fuer 0 -> 1 bzw. 1 -> 0
local FADING = { player = true, pet = true }

-- Leben bei 100 %? Seit Midnight sind die Lebenswerte (auch die eigenen) oft geheim und
-- lassen sich nicht vergleichen. Loesung wie MSUF: eine Stufenkurve ueber UnitHealthPercent
-- liefert direkt den Alpha-Wert - 1 bei Schaden, bei vollem Leben den gewuenschten Wert.
-- Das Ergebnis darf geheim sein, SetAlpha nimmt es trotzdem an.
local hurtCurves = {} -- Stufe (0..20) -> Kurve, false = API fehlt
local function HurtCurve(a)
    local k = math.floor(a * 20 + 0.5) -- 21 Stufen reichen fuer einen weichen Fade
    if hurtCurves[k] == nil then
        local curve = false
        if C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType then
            curve = C_CurveUtil.CreateCurve()
            curve:SetType(Enum.LuaCurveType.Step)
            curve:AddPoint(0, 1)      -- verletzt: sichtbar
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

-- Jeder ausblendbare Frame hat seinen eigenen Fader (f.fader, laeuft nur waehrend eines Fades)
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

-- Player/Pet: ausgeblendet nur beim Erholen (Gasthaus/Hauptstadt, dort zeigt der gruene Punkt
-- den Zustand). Auch dann sichtbar im Kampf, mit Ziel oder bei Mouseover (f.hover);
-- "verletzt" steckt in SetFadeAlpha
local function UpdatePlayerVisibility(f, inCombat, instant)
    if not f or S.unlocked or S.testMode then return end
    local resting = IsResting and IsResting()
    if inCombat or UnitExists("target") or not resting then
        FadeTo(f, 1, 0)
    elseif f.hover then
        FadeTo(f, 1, FADE_IN)
    else
        FadeTo(f, 0, instant and 0 or FADE_OUT)
    end
end

-- Per Option abgeschaltete Frames (aktuell nur Ziel des Ziels)
local function FrameEnabled(unit)
    return unit ~= "targettarget" or DB.tot ~= false
end

local function HideDisabled(f)
    UnregisterUnitWatch(f)
    f:Hide()
end

-- Normale Sichtbarkeit: Player per Alpha-Logik, Pet per Unit Watch + Alpha-Logik, ich in der
-- Gruppe (party0) per State Driver "in Gruppe", alle anderen per Unit Watch.
-- f.key = Name des Frames (LAYOUT, FADING, frames), f.unit = WoW-Einheit (bei party0 "player")
local function WatchVisibility(f, instant)
    if not FrameEnabled(f.key) then return HideDisabled(f) end
    if f.key == "player" then
        if not InCombatLockdown() then f:Show() end
    elseif f.key == "party0" then
        RegisterStateDriver(f, "visibility", "[group] show; hide")
    else
        RegisterUnitWatch(f)
    end
    if FADING[f.key] then UpdatePlayerVisibility(f, InCombatLockdown(), instant) end
end

-- Test-/Verschiebemodus: Frame dauerhaft zeigen
local function ForceShow(f)
    if not FrameEnabled(f.key) then return HideDisabled(f) end
    if FADING[f.key] then StopFade(f); SetFadeAlpha(f, 1) end
    if f.key == "party0" then
        UnregisterStateDriver(f, "visibility")
    elseif f.key ~= "player" then
        UnregisterUnitWatch(f)
    end
    f:Show()
end

-- fuer die anderen Dateien
ns.DB = DB
ns.defaults = defaults
ns.frames = frames
ns.PlayerClass = PlayerClass
ns.ORDER = ORDER
ns.TEST = TEST
ns.FLAT = FLAT
ns.FONT = FONT
ns.HP_H = HP_H
ns.PP_H = PP_H
ns.LAYOUT = LAYOUT
ns.PARTY_GAP = PARTY_GAP
ns.FrameWidth = FrameWidth
ns.CAST_EVENTS = CAST_EVENTS
ns.MANA_COLOR = MANA_COLOR
ns.BarColor = BarColor
ns.HealthColor = HealthColor
ns.PowerColor = PowerColor
ns.PowerTokenColor = PowerTokenColor
ns.FADING = FADING
ns.FadeTo = FadeTo
ns.UpdatePlayerVisibility = UpdatePlayerVisibility
ns.WatchVisibility = WatchVisibility
ns.ForceShow = ForceShow
