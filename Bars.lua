-- SlimFrames: Balken-Inhalte (Live-Werte)
--   Zauber: CreateCastGlint (Player: Reflex an den Schneiden), AnchorCastGlint, UpdateCast
--   UpdateHealth, UpdatePower, UpdateIdentity (Farben, Name, Klassen-Icon, Klammer-Kennzeichen Elite/Totenkopf)
--   Offline (Gruppenmitglied): IsOffline, SetOffline, PaintOffline - grauer Balken, "Offline" statt Prozent
--   Bedrohung: UpdateThreat, PaintThreat
--   Klassen-Icon: UnitClassToken, SetClassIcon (nur Gruppenframes)

local ADDON, ns = ...
local DB, FLAT, HealthColor, PowerColor = ns.DB, ns.FLAT, ns.HealthColor, ns.PowerColor -- Core.lua
local IsPartyUnit, SetCapMarks = ns.IsPartyUnit, ns.SetCapMarks -- Media.lua

------------------------------------------------------------------------
-- Player-Cast als Reflex an den Schneiden: unsichtbarer Timer-Balken ueber allen Balken des
-- Frames; im 1-px-Rand direkt ueber dem obersten und unter dem untersten Balken haengt ein
-- 60-px-Schweif (transparent -> weiss) an der Spitze der Fuellung. Die Spitze folgt der
-- Fuellung nur ueber Anker, es wird nichts verrechnet. Der Clip-Rahmen schneidet den Schweif
-- am Frame-Rand ab (Cast-Beginn). Target/Focus haben einen normalen Balken (UnitFrame.lua).
------------------------------------------------------------------------
local GLINT_LEN = 60

-- m = gespiegelt: Fuellung waechst nach links, Schweif zeigt nach rechts
local function AnchorCastGlint(f, m)
    local fill = f.cast:GetStatusBarTexture()
    local clear, white = CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 1)
    local side = m and "LEFT" or "RIGHT"
    for i, g in ipairs(f.cast.glints) do
        local v = i == 1 and "TOP" or "BOTTOM"
        g:ClearAllPoints()
        g:SetPoint(v .. side, fill, v .. side, 0, i == 1 and 1 or -1) -- 1 px ausserhalb der Balken
        if m then g:SetGradient("HORIZONTAL", white, clear) else g:SetGradient("HORIZONTAL", clear, white) end
    end
end

local function CreateCastGlint(f)
    local clip = CreateFrame("Frame", nil, f)
    clip:SetAllPoints(f) -- ganzer Frame inkl. 1-px-Rand, in dem der Reflex liegt
    clip:SetClipsChildren(true)
    clip:SetFrameLevel(f:GetFrameLevel() + 4) -- ueber den Balken, unter der Klammer (+5)
    f.cast = CreateFrame("StatusBar", nil, clip)
    f.cast:SetPoint("TOPLEFT", 1, -1) -- Fuellung so breit wie die Balken
    f.cast:SetPoint("BOTTOMRIGHT", -1, 1)
    f.cast:SetStatusBarTexture(FLAT)
    f.cast:SetStatusBarColor(1, 1, 1, 0) -- Fuellung selbst unsichtbar, dient nur als Anker
    f.cast.isGlint = true
    f.cast.glints = {}
    for i = 1, 2 do
        local g = f.cast:CreateTexture(nil, "OVERLAY")
        g:SetTexture(FLAT)
        g:SetSize(GLINT_LEN, 1)
        f.cast.glints[i] = g
    end
    AnchorCastGlint(f, false)
    f.cast:Hide()
end

-- Cast laeuft vorwaerts, kanalisierte Zauber rueckwaerts; Dauer-Objekte direkt an die StatusBar
local function UpdateCastRaw(f, u)
    local dirs = Enum.StatusBarTimerDirection
    local dur, dir
    if UnitCastingDuration then dur = UnitCastingDuration(u) end
    if dur then
        dir = dirs and dirs.ElapsedTime
    elseif UnitChannelDuration then
        dur = UnitChannelDuration(u)
        dir = dirs and dirs.RemainingTime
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

------------------------------------------------------------------------
-- Leben und Ressource (Werte koennen secret sein: nur weiterreichen, in pcall)
------------------------------------------------------------------------
local function SetHealthRaw(f, u)
    f.hp:SetMinMaxValues(0, UnitHealthMax(u))
    f.hp:SetValue(UnitHealth(u))
end

local function SetHpTextRaw(f, u)
    f.hpText:SetFormattedText("%.0f%%", UnitHealthPercent(u, true, CurveConstants.ScaleTo100))
end

------------------------------------------------------------------------
-- Offline: Gruppenmitglied ohne Verbindung. f.offline setzt Update (UnitFrame.lua); solange es
-- gilt, malen UpdateHealth/UpdatePower/UpdateIdentity den grauen Zustand statt der Live-Werte.
------------------------------------------------------------------------
local function IsOfflineRaw(u)
    if not UnitExists(u) then return false end
    local connected = UnitIsConnected(u)
    if issecretvalue and issecretvalue(connected) then return false end -- nicht pruefbar: normal zeigen
    return not connected
end

local function IsOffline(f)
    if not f.isMember then return false end
    local ok, off = pcall(IsOfflineRaw, f.unit)
    return ok and off or false
end

-- Zustand merken, Texte und Klassen-Icon ausgrauen bzw. zuruecksetzen
local function SetOffline(f, off)
    f.offline = off
    local c = off and 0.6 or 1
    f.name:SetTextColor(c, c, c)
    f.hpText:SetTextColor(c, c, c)
    f.classIcon:SetDesaturated(off)
    f.classIcon:SetAlpha(off and 0.5 or 1)
end

-- Voller grauer Lebensbalken, leere Ressource (letzte Werte waeren veraltet)
local function PaintOffline(f)
    f.hp:SetMinMaxValues(0, 1); f.hp:SetValue(1)
    f.hp:SetStatusBarColor(0.35, 0.35, 0.35)
    f.pp:SetMinMaxValues(0, 1); f.pp:SetValue(0)
    f.hpText:SetText("Offline")
end

local function UpdateHealth(f)
    if f.offline then PaintOffline(f) return end
    local u = f.unit
    pcall(SetHealthRaw, f, u)
    if not pcall(SetHpTextRaw, f, u) then f.hpText:SetText("") end
end

local function SetPowerRaw(f, u)
    f.pp:SetMinMaxValues(0, UnitPowerMax(u))
    f.pp:SetValue(UnitPower(u))
end

local function UpdatePower(f)
    if f.offline then PaintOffline(f) return end
    pcall(SetPowerRaw, f, f.unit)
end

------------------------------------------------------------------------
-- Bedrohung: meine skalierte Bedrohung am Ziel (100 % = ich habe Aggro), als oberer Balken
-- im Target-Frame. Normale Gegner liefern Zahlen, Bosse secret values: die werden nie
-- verglichen, sondern direkt an die StatusBar gereicht (SetValue nimmt secret values).
------------------------------------------------------------------------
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
        PaintThreat(t, scaled, status) -- secret (Boss): nicht vergleichen, nur weiterreichen
        return
    end
    if type(scaled) ~= "number" or scaled <= 0 then t:Hide() return end
    PaintThreat(t, scaled, status)
end

local function UpdateThreat(f)
    local t = f.threat
    if not t then return end
    if not UnitExists("target") then t:Hide() return end
    if not pcall(UpdateThreatRaw, f) then t:Hide() end
end

------------------------------------------------------------------------
-- Klassen-Icon vor dem Frame (Option, nur Gruppenframes): ClassIcon_*, Rand per TexCoord weg
------------------------------------------------------------------------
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
local function UnitClassToken(u)
    local ok, class = pcall(UnitClassTokenRaw, u)
    return ok and class or nil
end

local function SetClassIcon(f, class)
    local tex = f.classIcon
    local name = IsPartyUnit(f.key) and DB.classIcon and class and CLASS_ICON_NAMES[class]
    if not name then tex:Hide() return end
    tex:SetTexture("Interface\\Icons\\ClassIcon_" .. name)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tex:Show()
end

-- Elitegegner (Elite, seltene Elite, Weltboss) -> goldene Klammern; Wert koennte geheim sein
local ELITE = { elite = true, rareelite = true, worldboss = true }

local function IsEliteRaw(u)
    return ELITE[UnitClassification(u)] == true
end

local function IsElite(u)
    local ok, elite = pcall(IsEliteRaw, u)
    return ok and elite or false
end

-- Totenkopf-Gegner -> roter Doppelstreifen. Wie Blizzards "??": Stufe -1 (auch die effektive
-- Stufe bei Stufenskalierung), angreifbar und 10+ Stufen ueber mir, oder Weltboss.
local function IsSkullRaw(u)
    if UnitClassification(u) == "worldboss" then return true end
    local level = UnitEffectiveLevel and UnitEffectiveLevel(u) or UnitLevel(u)
    if level == -1 or UnitLevel(u) == -1 then return true end
    local mine = UnitEffectiveLevel and UnitEffectiveLevel("player") or UnitLevel("player")
    return UnitCanAttack("player", u) and level >= mine + 10 or false
end

local function IsSkull(u)
    local ok, skull = pcall(IsSkullRaw, u)
    return ok and skull or false
end

-- Farben, Name, Klassen-Icon und Elite-Klammern: aendern sich nur bei Zielwechsel, Fraktion,
-- Ressourcenart oder Einstufung
local function UpdateIdentity(f)
    local u = f.unit
    f.hp:SetStatusBarColor(HealthColor(u))
    f.pp:SetStatusBarColor(PowerColor(u))
    SetClassIcon(f, UnitClassToken(u))
    SetCapMarks(f, IsElite(u), IsSkull(u))
    f.name:SetText(UnitName(u))
    f.name:SetShown(DB.names)
    if f.offline then PaintOffline(f) end -- Grau statt Klassenfarbe
end

-- fuer die anderen Dateien
ns.CreateCastGlint = CreateCastGlint
ns.AnchorCastGlint = AnchorCastGlint
ns.UpdateCast = UpdateCast
ns.IsOffline = IsOffline
ns.SetOffline = SetOffline
ns.PaintOffline = PaintOffline
ns.UpdateHealth = UpdateHealth
ns.UpdatePower = UpdatePower
ns.PaintThreat = PaintThreat
ns.UpdateThreat = UpdateThreat
ns.UnitClassToken = UnitClassToken
ns.SetClassIcon = SetClassIcon
ns.UpdateIdentity = UpdateIdentity
ns.IsElite = IsElite -- TargetPlate.lua
ns.IsSkull = IsSkull
