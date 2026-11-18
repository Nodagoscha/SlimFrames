-- SlimFrames: minimale Unit Frames fuer WoW: Forever (Midnight-API, secret values)
-- Regel Nr. 1: Health/Power/Cast-Werte NIE verrechnen, nur direkt an StatusBars/FontStrings reichen.

local ADDON = ...
local FLAT = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT

local HP_H, PP_H = 24, 5

local defaults = { scale = 1, width = 220, classColor = true, classIcon = false, mirror = false, threat = true }

local DB
local frames = {}
local unlocked = false
local testMode = false
local pendingApply = false

-- Beispieldaten fuer den Testmodus (eigene Zahlen, daher keine secret values)
local TEST = {
    player       = { hp = 0.85, pp = 0.70, cast = 0.8 },
    target       = { name = "Trainingsattrappe", hp = 0.62, pp = 0.40, reaction = 2, cast = 0.6,
                     threat = 72, threatStatus = 1,
                     dots = { { "Interface\\Icons\\Ability_Hunter_Quickshot", 0.70 },     -- Schlangenbiss
                              { "Interface\\Icons\\Ability_Hunter_SniperShot", 0.35 } } }, -- Mal des Jaegers
    targettarget = { name = "Heiler", class = "PRIEST", hp = 0.93, pp = 0.80 },
    focus        = { name = "Fokus-Gegner", hp = 0.45, pp = 0.25, reaction = 4, cast = 0.3 },
    party1       = { name = "Tank", class = "WARRIOR", hp = 0.74, pp = 0.35, power = "RAGE" },
    party2       = { name = "Magierin", class = "MAGE", hp = 0.55, pp = 0.90 },
    party3       = { name = "Jaegerin", class = "HUNTER", hp = 1.00, pp = 0.60, power = "FOCUS" },
    party4       = { name = "Schurke", class = "ROGUE", hp = 0.31, pp = 0.75, power = "ENERGY" },
}

local ORDER = { "player", "target", "targettarget", "focus", "party1", "party2", "party3", "party4" }
local PARTY_GAP = 4
-- Player-Frame nur im Kampf, mit Ziel oder bei Mouseover sichtbar.
-- Er wird nie wirklich versteckt, nur auf Alpha 0 gesetzt: so bleibt er per Maus
-- erreichbar (Mouseover blendet ein), und Alpha darf man auch im Kampf aendern.
local FADE_IN, FADE_OUT = 0.3, 1 -- Sekunden fuer 0 -> 1 bzw. 1 -> 0
local fader = CreateFrame("Frame")
fader:Hide()
fader:SetScript("OnUpdate", function(self, elapsed)
    local f = self.frame
    local a = f:GetAlpha() + self.step * elapsed
    if (self.step > 0 and a >= self.to) or (self.step < 0 and a <= self.to) then
        f:SetAlpha(self.to)
        self:Hide()
    else
        f:SetAlpha(a)
    end
end)

local function FadeTo(f, to, duration)
    fader:Hide()
    local from = f:GetAlpha()
    if math.abs(from - to) < 0.01 or duration <= 0 then
        f:SetAlpha(to)
        return
    end
    fader.frame, fader.to = f, to
    fader.step = (to > from and 1 or -1) / duration
    fader:Show()
end

-- Leben unter 100 %? Bei secret values wirft der Vergleich -> pcall -> gilt als "nicht verletzt"
local function PlayerHurtRaw()
    if UnitHealth("player") < UnitHealthMax("player") then return true end
    return false
end

local function PlayerHurt()
    local ok, hurt = pcall(PlayerHurtRaw)
    return ok and hurt
end

local function UpdatePlayerVisibility(f, inCombat, instant)
    if not f or unlocked or testMode then return end
    if inCombat or UnitExists("target") or PlayerHurt() then
        FadeTo(f, 1, 0)
    elseif f.hover then
        FadeTo(f, 1, FADE_IN)
    else
        FadeTo(f, 0, instant and 0 or FADE_OUT)
    end
end

-- Normale Sichtbarkeit: Player per Alpha-Logik, alle anderen per Unit Watch
local function WatchVisibility(f, instant)
    if f.unit == "player" then
        if not InCombatLockdown() then f:Show() end
        UpdatePlayerVisibility(f, InCombatLockdown(), instant)
    else
        RegisterUnitWatch(f)
    end
end

local function ForceShow(f)
    if f.unit == "player" then
        fader:Hide(); f:SetAlpha(1)
    else
        UnregisterUnitWatch(f)
    end
    f:Show()
end
local LAYOUT = {
    player       = { w = 1.0, cast = true,  pos = { "CENTER", "CENTER", -260, -170 } },
    target       = { w = 1.0, cast = true,  pos = { "CENTER", "CENTER",  260, -170 } },
    targettarget = { w = 0.55, cast = false, pos = { "CENTER", "CENTER",  260, -225 } },
    -- (target bekommt zusaetzlich die My-DoT-Balken, siehe CreateDots)
    focus        = { w = 0.70, cast = true,  pos = { "CENTER", "CENTER", -260, -225 } },
    -- Gruppe: party1 traegt die Position, party2-4 haengen jeweils darunter
    party1       = { w = 0.80, cast = false, pos = { "TOPLEFT", "TOPLEFT", 40, -220 } },
    party2       = { w = 0.80, cast = false, below = "party1" },
    party3       = { w = 0.80, cast = false, below = "party2" },
    party4       = { w = 0.80, cast = false, below = "party3" },
}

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

local function PowerColorRaw(u)
    local t, token = UnitPowerType(u)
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
    end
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
local THREAT_H = 5
local THREAT_COLORS = {
    [0] = { 0.35, 0.35, 0.35 }, -- auf der Liste, unter dem Tank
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
end

------------------------------------------------------------------------
-- Klassen-Icon links vor dem Frame (nur Spieler)
------------------------------------------------------------------------
-- quadratische Klassen-Icons (Interface\Icons\ClassIcon_*), Rand per TexCoord abgeschnitten
local NO_CLASS_ICON = { player = true, target = true }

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
    -- Player- und Target-Frame bekommen nie ein Klassen-Icon
    local name = not NO_CLASS_ICON[f.unit] and DB.classIcon and class and CLASS_ICON_NAMES[class]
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
local DOT_GROUP = "slimMyDots"
local dotStatus = "nicht gestartet"

local function DotBarOptions()
    local i, d = Enum.StatusBarInterpolation, Enum.StatusBarTimerDirection
    return { interpolation = i and i.Immediate, direction = d and d.RemainingTime }
end

-- Gespiegelt (Icon rechts, Balken laeuft nach rechts ab)? Wird beim Anlegen festgelegt,
-- die Balken gehoeren danach Blizzard -> Aenderung erst nach /reload.
local dotsMirrored = false

-- Wird von Blizzard fuer jeden neuen Balken aufgerufen: Icon links, Balken rechts (gespiegelt umgekehrt)
local function StyleDotButtonRaw(button)
    -- Blizzards Rohlinge haben keine Groesse/Alpha: wie MSUF selbst setzen
    button:SetSize(DB.width * LAYOUT.target.w, DOT_H)
    button:SetAlpha(1)
    local m = dotsMirrored
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(DOT_H, DOT_H)
    icon:SetPoint(m and "RIGHT" or "LEFT")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetAlpha(1)
    icon:Show()
    local bar = CreateFrame("StatusBar", nil, button)
    bar:SetStatusBarTexture(FLAT)
    bar:SetStatusBarColor(0.55, 0.85, 0.3)
    if m then
        bar:SetPoint("TOPRIGHT", icon, "TOPLEFT", -DOT_GAP, 0)
        bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT")
    else
        bar:SetPoint("TOPLEFT", icon, "TOPRIGHT", DOT_GAP, 0)
        bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT")
    end
    bar:SetReverseFill(m)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.65)
    bar:SetMinMaxValues(0, 1); bar:SetValue(0)
    bar:Show()
    -- erst alles selbst einstellen, dann an Blizzard uebergeben
    button:SetIcon(icon)
    button:SetDurationBar(bar, DotBarOptions())
    if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
end

local styleCalls = 0
local function StyleDotButton(button)
    styleCalls = styleCalls + 1
    button.slimStyled = true
    local ok, err = pcall(StyleDotButtonRaw, button)
    if not ok then dotStatus = "Fehler beim Balken-Styling: " .. tostring(err) end
end

local function DotWidth(f)
    return DB.width * LAYOUT[f.unit].w
end

-- Breite folgt der Frame-Breite; Balken stapeln sich nach oben
local function LayoutNativeDots(f)
    local c = f.dotContainer
    if not c then return end
    local w = DotWidth(f)
    c:SetSize(w, DOT_H)
    c:SetAuraGroupLayout(DOT_GROUP, {
        elementWidth = w, elementHeight = DOT_H,
        elementSpacing = DOT_GAP, lineSpacing = DOT_GAP,
    })
    c:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
    local fd = AnchorUtil and AnchorUtil.FlowDirection
    c:SetFlowLayoutGrowthDirection(fd and fd.Right or 1, fd and fd.Up or 1)
    c:SetFlowLayoutMaximumLineSize(w)
end

local function CreateNativeDots(f)
    local addon = "Blizzard_AuraContainer"
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    if isLoaded and not isLoaded(addon) and load then pcall(load, addon) end

    local ok, c = pcall(CreateFrame, "AuraContainer", nil, f, "CustomAuraContainerTemplate")
    if not ok or not c then
        dotStatus = "AuraContainer nicht verfuegbar: " .. tostring(c)
        return
    end
    local okSetup, err = pcall(function()
        c:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, DOT_GAP)
        c:SetUnit("target")
        if c.SetEditModePreviewEnabled then c:SetEditModePreviewEnabled(false) end
        c:SetEnabled(true)
        c:AddAuraGroup(DOT_GROUP, "HARMFUL|PLAYER", {
            maxFrameCount = MAX_DOTS,
            initializeFrame = StyleDotButton,
        })
        f.dotContainer = c
        LayoutNativeDots(f)
        c:Show()
    end)
    if okSetup then
        dotStatus = "aktiv (Blizzard AuraContainer)"
    else
        f.dotContainer = nil
        c:Hide()
        dotStatus = "Fehler beim Einrichten: " .. tostring(err)
    end
end

-- Blizzard soll den Container neu befuellen (Zielwechsel, neue Aura, Frame sichtbar)
local function RefreshNativeDots(f)
    local c = f.dotContainer
    if c and c.UpdateAllAuras then
        local ok, err = pcall(c.UpdateAllAuras, c)
        if not ok then dotStatus = "UpdateAllAuras Fehler: " .. tostring(err) end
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
local function CreateTestDots(f)
    f.dots = {}
    for i = 1, MAX_DOTS do
        local bar = CreateFrame("StatusBar", nil, f)
        bar:SetStatusBarTexture(FLAT)
        bar:SetStatusBarColor(0.55, 0.85, 0.3)
        bar:SetHeight(DOT_H)
        local y = DOT_GAP + (i - 1) * (DOT_H + DOT_GAP)
        bar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", DOT_H + DOT_GAP, y)
        bar:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, y)
        bar.bg = bar:CreateTexture(nil, "BACKGROUND")
        bar.bg:SetAllPoints(); bar.bg:SetColorTexture(0, 0, 0, 0.65)
        bar.icon = bar:CreateTexture(nil, "ARTWORK")
        bar.icon:SetSize(DOT_H, DOT_H)
        bar.icon:SetPoint("RIGHT", bar, "LEFT", -DOT_GAP, 0)
        bar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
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
    if f.cast then f.cast:SetReverseFill(m) end
    f.hpText:ClearAllPoints()
    if m then f.hpText:SetPoint("LEFT", 4, 0) else f.hpText:SetPoint("RIGHT", -4, 0) end
    if f.threat then f.threat:SetReverseFill(m) end
    f.classIcon:ClearAllPoints()
    if m then
        f.classIcon:SetPoint("LEFT", f, "RIGHT", 2, 0)
    else
        f.classIcon:SetPoint("RIGHT", f, "LEFT", -2, 0)
    end
    if f.dots then
        for i, bar in ipairs(f.dots) do
            local y = DOT_GAP + (i - 1) * (DOT_H + DOT_GAP)
            bar:ClearAllPoints()
            bar.icon:ClearAllPoints()
            if m then
                bar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, y)
                bar:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -(DOT_H + DOT_GAP), y)
                bar.icon:SetPoint("LEFT", bar, "RIGHT", DOT_GAP, 0)
            else
                bar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", DOT_H + DOT_GAP, y)
                bar:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, y)
                bar.icon:SetPoint("RIGHT", bar, "LEFT", -DOT_GAP, 0)
            end
            bar:SetReverseFill(m)
        end
    end
end

local function ApplyMirrorAll()
    for _, f in pairs(frames) do ApplyMirror(f) end
end

-- Erst aufrufen, wenn der Target-Frame positioniert ist (Spiegelung haengt von der Position ab)
local function CreateDots(f)
    CreateTestDots(f)
    dotsMirrored = IsMirrored(f)
    CreateNativeDots(f)
    ApplyMirror(f)
end

local function Update(f, event)
    if testMode then UpdateTest(f) return end
    local u = f.unit
    if not UnitExists(u) then
        f.hpText:SetText("")
        f.hp:SetMinMaxValues(0, 1); f.hp:SetValue(0)
        f.pp:SetMinMaxValues(0, 1); f.pp:SetValue(0)
        if f.cast then f.cast:Hide() end
        f.classIcon:Hide()
        if f.threat then f.threat:Hide() end
        if f.dots then for _, bar in ipairs(f.dots) do bar:Hide() end end
        return
    end

    UpdateHealth(f)
    UpdatePower(f)
    UpdateIdentity(f)
    UpdateCast(f)
    UpdateThreat(f)
    -- echte DoTs zeichnet der AuraContainer; Testbalken weg
    if f.dots then for _, bar in ipairs(f.dots) do bar:Hide() end end
    if f.dotContainer then RefreshNativeDots(f) end
end

-- Welche Teile ein Event betrifft; alles andere (Zielwechsel, Gruppe, ...) = volles Update
local EVENT_PART = {
    UNIT_HEALTH = "health", UNIT_MAXHEALTH = "health",
    UNIT_POWER_UPDATE = "power", UNIT_MAXPOWER = "power",
    UNIT_DISPLAYPOWER = "display", UNIT_FACTION = "identity",
    UNIT_AURA = "aura",
    UNIT_THREAT_LIST_UPDATE = "threat", UNIT_THREAT_SITUATION_UPDATE = "threat",
}
for _, ev in ipairs(CAST_EVENTS) do EVENT_PART[ev] = "cast" end

local function OnUnitEvent(f, event)
    if testMode then return end -- Testmodus zeigt feste Beispielwerte
    local part = EVENT_PART[event]
    if not part or not UnitExists(f.unit) then
        Update(f, event)
    elseif part == "health" then
        UpdateHealth(f)
        if f.unit == "player" then UpdatePlayerVisibility(f, InCombatLockdown()) end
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
local function ApplyLayout(f)
    local cfg = LAYOUT[f.unit]
    f:SetScale(DB.scale)
    -- Target hat oben im Frame zusaetzlich den Bedrohungsstreifen
    local extra = f.threat and (THREAT_H + 1) or 0
    f:SetSize(DB.width * cfg.w, HP_H + PP_H + 3 + extra)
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
    f.hp:SetStatusBarTexture(FLAT)
    f.hp:SetPoint("TOPLEFT", 1, -1)
    f.hp:SetPoint("TOPRIGHT", -1, -1)
    f.hp:SetHeight(HP_H)

    f.pp = CreateFrame("StatusBar", nil, f)
    f.pp:SetStatusBarTexture(FLAT)
    f.pp:SetPoint("TOPLEFT", f.hp, "BOTTOMLEFT", 0, -1)
    f.pp:SetPoint("TOPRIGHT", f.hp, "BOTTOMRIGHT", 0, -1)
    f.pp:SetHeight(PP_H)

    -- Klassen-Icon links neben dem Frame, so hoch wie der Frame
    f.classIcon = f:CreateTexture(nil, "ARTWORK")
    f.classIcon:SetSize(HP_H + PP_H + 3, HP_H + PP_H + 3)
    f.classIcon:SetPoint("RIGHT", f, "LEFT", -2, 0)
    f.classIcon:Hide()

    -- Kein Namenstext (dafuer Tooltip); HP-Text ohne Outline, nur mit Schatten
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
    if unit == "player" then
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
        f.cast:SetStatusBarTexture(FLAT)
        f.cast:SetStatusBarColor(0.95, 0.75, 0.2)
        f.cast:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -2)
        f.cast:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -2)
        f.cast:SetHeight(8)
        f.cast.bg = f.cast:CreateTexture(nil, "BACKGROUND")
        f.cast.bg:SetAllPoints()
        f.cast.bg:SetColorTexture(0, 0, 0, 0.65)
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
        -- Bedrohungsstreifen fest im Frame, oben ueber dem HP-Balken (0-100 %, 100 = Aggro).
        -- Der Platz bleibt immer reserviert; ohne Bedrohung sieht man nur den Frame-Hintergrund.
        f.threat = CreateFrame("StatusBar", nil, f)
        f.threat:SetStatusBarTexture(FLAT)
        f.threat:SetMinMaxValues(0, 100)
        f.threat:SetPoint("TOPLEFT", 1, -1)
        f.threat:SetPoint("TOPRIGHT", -1, -1)
        f.threat:SetHeight(THREAT_H)
        f.threat:Hide()
        f.hp:ClearAllPoints()
        f.hp:SetPoint("TOPLEFT", f.threat, "BOTTOMLEFT", 0, -1)
        f.hp:SetPoint("TOPRIGHT", f.threat, "BOTTOMRIGHT", 0, -1)
    end
    if unit == "focus" then f:RegisterEvent("PLAYER_FOCUS_CHANGED") end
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
    f.mover:SetScript("OnDragStart", function() if not InCombatLockdown() then root():StartMoving() end end)
    f.mover:SetScript("OnDragStop", function()
        local r = root()
        r:StopMovingOrSizing()
        local p, _, rp, x, y = r:GetPoint()
        DB.pos = DB.pos or {}
        DB.pos[r.unit] = { p, rp, x, y }
        ApplyMirrorAll()
    end)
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
            if f.dotContainer then f.dotContainer:SetShown(not testMode) end
            Update(f)
        end
    end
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
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PartyFrame", "CompactPartyFrame" }) do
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

-- Schriftauswahl: Knopf + Liste rechts neben dem Panel, jeder Eintrag in seiner eigenen Schrift
local function MakeFontPicker(parent, y)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFont(FONT, 12, "")
    label:SetPoint("TOPLEFT", 14, y)
    label:SetText("Schrift")

    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(192, 20)
    btn:SetPoint("TOPLEFT", 14, y - 18)
    local bbg = btn:CreateTexture(nil, "BACKGROUND")
    bbg:SetAllPoints(); bbg:SetColorTexture(0.15, 0.15, 0.15, 1)
    btn.text = btn:CreateFontString(nil, "OVERLAY")
    btn.text:SetPoint("LEFT", 6, 0); btn.text:SetPoint("RIGHT", -18, 0)
    btn.text:SetJustifyH("LEFT"); btn.text:SetWordWrap(false)
    local arrow = btn:CreateFontString(nil, "OVERLAY")
    arrow:SetFont(FONT, 12, ""); arrow:SetPoint("RIGHT", -6, 0); arrow:SetText("v")

    local function refresh()
        local n = DB.font or "Standard"
        btn.text:SetFont(FontPath(n), 12, "")
        btn.text:SetText(n)
    end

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
        local current = DB.font or "Standard"
        for i = 1, ROWS do
            local r, n = rows[i], names[i + offset]
            if n then
                r.name = n
                r.text:SetFont(FontPath(n), 12, "")
                r.text:SetText(n)
                r.sel:SetShown(n == current)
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
        r:SetHighlightTexture(FLAT)
        r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.1)
        r.text = r:CreateFontString(nil, "OVERLAY")
        r.text:SetPoint("LEFT", 6, 0); r.text:SetPoint("RIGHT", -6, 0)
        r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
        r:SetScript("OnClick", function()
            DB.font = (r.name ~= "Standard") and r.name or nil
            ApplyFonts()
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
        names, offset = FontList(), 0
        list:SetHeight(math.min(#names, ROWS) * ROW_H + 8)
        render()
        list:Show()
    end)

    refresh()
    return btn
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

local function SetThreatOption(v)
    DB.threat = v
    if frames.target then Update(frames.target) end
end

local function BuildPanel()
    panel = CreateFrame("Frame", "SlimFramesConfig", UIParent, "BackdropTemplate")
    panel:SetSize(230, 348)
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
    }
    MakeSlider(panel, "Groesse", -180, 0.6, 1.6, 0.05,
        function() return DB.scale end,
        function(v) DB.scale = v; ApplyAll() end)
    MakeSlider(panel, "Breite", -218, 140, 320, 10,
        function() return DB.width end,
        function(v) DB.width = v; ApplyAll() end)
    MakeFontPicker(panel, -258)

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
    player = "Spieler", target = "Ziel", targettarget = "Ziel des Ziels", focus = "Fokus",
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
        menu:CreateCheckbox("Klassen-Icon",
            function() return DB.classIcon end,
            function() SetClassIconOption(not DB.classIcon); Refresh() end)
        menu:CreateCheckbox("Bedrohung am Ziel",
            function() return DB.threat end,
            function() SetThreatOption(not DB.threat); Refresh() end)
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
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        SlimFramesDB = SlimFramesDB or {}
        DB = SlimFramesDB
        for k, v in pairs(defaults) do if DB[k] == nil then DB[k] = v end end
        DB.pos = DB.pos or {}
        DB.dotLog = nil -- Diagnose von /slim dots nicht dauerhaft mitschleppen
    elseif event == "PLAYER_LOGIN" then
        for _, unit in ipairs(ORDER) do CreateUnitFrame(unit) end
        ApplyAll()
        CreateDots(frames.target)
        HideBlizzard()
        for _, f in pairs(frames) do Update(f) end
        BuildPanel()
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Kampf beginnt: im Handler ist noch kein Lockdown aktiv, also echte Anzeige wiederherstellen
        if unlocked or testMode then
            unlocked, testMode = false, false
            ApplyVisibility()
            if panel then panel.Refresh() end
            print("|cffffd200SlimFrames:|r Kampf - Test-/Verschiebemodus beendet.")
        end
        UpdatePlayerVisibility(frames.player, true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingApply then ApplyAll() end
        HideBlizzard()
        UpdatePlayerVisibility(frames.player, false)
        if frames.target and not testMode then UpdateThreat(frames.target) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        UpdatePlayerVisibility(frames.player, InCombatLockdown())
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
