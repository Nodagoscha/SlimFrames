-- SlimFrames: Balken-Inhalte: Zauber-Reflex, Leben, Ressource, Bedrohung, Farben und Klassen-Icon

local ADDON, ns = ...
local DB, FLAT, HealthColor, PowerColor = ns.DB, ns.FLAT, ns.HealthColor, ns.PowerColor -- Core.lua
local IsPartyUnit = ns.IsPartyUnit -- Media.lua

------------------------------------------------------------------------
-- Player-Cast als Reflex an den Schneiden: unsichtbarer Timer-Balken ueber allen Balken des
-- Frames; im 1-px-Rand direkt ueber dem obersten und unter dem untersten Balken haengt ein 60-px-Schweif (transparent -> weiss) an der Spitze
-- der Fuellung. Die Spitze folgt der Fuellung nur ueber Anker, es wird nichts verrechnet.
-- Der Clip-Rahmen schneidet den Schweif am Frame-Rand ab (Cast-Beginn).
------------------------------------------------------------------------
local GLINT_LEN = 60

local function AnchorCastGlint(f, m)
    local fill = f.cast:GetStatusBarTexture()
    local clear, white = CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 1)
    local side = m and "LEFT" or "RIGHT" -- gespiegelt waechst die Fuellung nach links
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

-- fuer die anderen Dateien
ns.UpdateThreat = UpdateThreat
ns.AnchorCastGlint = AnchorCastGlint
ns.CreateCastGlint = CreateCastGlint
ns.PaintThreat = PaintThreat
ns.SetClassIcon = SetClassIcon
ns.UnitClassToken = UnitClassToken
ns.UpdateCast = UpdateCast
ns.UpdateHealth = UpdateHealth
ns.UpdateIdentity = UpdateIdentity
ns.UpdatePower = UpdatePower
