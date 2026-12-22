-- SlimFrames: Unit Frames bauen und aktualisieren
--   CreateUnitFrame(unit): sicherer Button mit hp/pp-Balken, Texten, Klammern, Markierungen,
--     Zauberbalken, Bedrohung und Combopunkte (Target), Events und Mover. Lage/Groesse: Layout.lua.
--   Update(f): alles neu (Live-Werte oder Testdaten); OnUnitEvent: nur der betroffene Teil.
--   ApplyVisibility, SetUnlocked, SetTestMode, NotInCombat, HideBlizzard.

local ADDON, ns = ...
local S = ns.state
local BarColor, CAST_EVENTS, DB, FADING, ForceShow, frames, HP_H, LAYOUT, ORDER, PowerColor, PowerTokenColor, PP_H, TEST, UpdatePlayerVisibility, WatchVisibility = ns.BarColor, ns.CAST_EVENTS, ns.DB, ns.FADING, ns.ForceShow, ns.frames, ns.HP_H, ns.LAYOUT, ns.ORDER, ns.PowerColor, ns.PowerTokenColor, ns.PP_H, ns.TEST, ns.UpdatePlayerVisibility, ns.WatchVisibility -- Core.lua
local AddBarBg, AddTopBarBg, ApplyCapStyle, FontPath, RolePath, SetCapMarks = ns.AddBarBg, ns.AddTopBarBg, ns.ApplyCapStyle, ns.FontPath, ns.RolePath, ns.SetCapMarks -- Media.lua
local CreateHappiness, CreateLeaderIcon, CreatePvPIcon, CreateRaidIcon, PetHappiness, ShowCombatDot, ShowHappiness, ShowPvPIcon, ShowRaidIcon, UpdateLeaderIcon, UpdatePvPIcon, UpdateRaidIcon = ns.CreateHappiness, ns.CreateLeaderIcon, ns.CreatePvPIcon, ns.CreateRaidIcon, ns.PetHappiness, ns.ShowCombatDot, ns.ShowHappiness, ns.ShowPvPIcon, ns.ShowRaidIcon, ns.UpdateLeaderIcon, ns.UpdatePvPIcon, ns.UpdateRaidIcon -- Markers.lua
local ShowRangeDot, UpdateRangeDot = ns.ShowRangeDot, ns.UpdateRangeDot -- Markers.lua
local LayoutBlockCaps = ns.LayoutBlockCaps -- Party.lua
local CreateCastGlint, PaintThreat, SetClassIcon, UnitClassToken, UpdateCast, UpdateHealth, UpdateIdentity, UpdatePower, UpdateThreat = ns.CreateCastGlint, ns.PaintThreat, ns.SetClassIcon, ns.UnitClassToken, ns.UpdateCast, ns.UpdateHealth, ns.UpdateIdentity, ns.UpdatePower, ns.UpdateThreat -- Bars.lua
local IsOffline, PaintOffline, SetOffline = ns.IsOffline, ns.PaintOffline, ns.SetOffline -- Bars.lua
local RefreshNativeDots = ns.RefreshNativeDots -- Dots.lua
local HasClassBar = ns.HasClassBar -- ClassBars.lua
local CreateComboBar, RefreshCombo = ns.CreateComboBar, ns.RefreshCombo -- ComboPoints.lua
local RefreshHerbMark, RefreshPartyBuffs = ns.RefreshHerbMark, ns.RefreshPartyBuffs -- PartyBuffs.lua
local RefreshHots = ns.RefreshHots -- Hots.lua
local RefreshDispel = ns.RefreshDispel -- Dispel.lua
local RefreshTargetPlate = ns.RefreshTargetPlate -- TargetPlate.lua
local CreateMover = ns.CreateMover -- Mover.lua

-- Wert (0..1) an einen eigenen Balken
local function SetFraction(bar, v)
    bar:SetMinMaxValues(0, 1); bar:SetValue(v)
end

local function HideTestDots(f)
    if f.dots then for _, bar in ipairs(f.dots) do bar:Hide() end end
end

-- Testmodus: alle Teile mit den Beispieldaten aus TEST (Player: echter Name/Klasse/Fraktion)
local function UpdateTest(f)
    local d, isPlayer = TEST[f.unit], f.unit == "player"
    local class = isPlayer and UnitClassToken("player") or d.class
    SetFraction(f.hp, d.hp)
    f.hp:SetStatusBarColor(BarColor(class, d.reaction))
    f.hpText:SetFormattedText("%d%%", d.hp * 100)
    SetFraction(f.pp, d.pp)
    if isPlayer then
        f.pp:SetStatusBarColor(PowerColor("player"))
    else
        f.pp:SetStatusBarColor(PowerTokenColor(d.power or "MANA"))
    end
    SetClassIcon(f, class)
    SetCapMarks(f, d.elite == true, d.skull == true)
    f.name:SetText(isPlayer and UnitName("player") or d.name)
    f.name:SetShown(DB.names)
    SetOffline(f, d.offline == true)
    if f.offline then PaintOffline(f) end
    if f.happy then
        if isPlayer then ShowCombatDot(f, true)
        elseif f.isMember then ShowRangeDot(f, d.far == true)
        else ShowHappiness(f, d.happiness) end
    end
    if f.raidIcon then ShowRaidIcon(f, d.raidIcon) end
    if f.leader then f.leader:SetShown(d.leader == true) end
    if f.pvp then ShowPvPIcon(f, UnitFactionGroup("player") or "FFA") end
    if f.threat then
        if d.threat then PaintThreat(f.threat, d.threat, d.threatStatus) else f.threat:Hide() end
    end
    if f.cast then
        if d.cast then SetFraction(f.cast, d.cast); f.cast:Show() else f.cast:Hide() end
    end
    if f.combo then RefreshCombo(f) end
    if f.buffs then RefreshPartyBuffs(f) end
    if f.herb then RefreshHerbMark(f) end
    if f.hots then RefreshHots(f) end
    if f.dispel then RefreshDispel(f) end
    if f.dots then
        for i, bar in ipairs(f.dots) do
            local t = d.dots and d.dots[i]
            if t then
                bar.icon:SetTexture(t[1])
                SetFraction(bar, t[2])
                bar.count:SetText(t[3] or "") -- Stapel
                bar:Show()
            else
                bar:Hide()
            end
        end
    end
end

-- Einheit existiert nicht (kein Ziel, kein Begleiter ...): Frame leeren.
-- Optionale Teile, die nicht jeder Frame hat:
local OPTIONAL_PARTS = { "cast", "threat", "happy", "raidIcon", "leader", "pvp", "buffs", "herb", "hots" }

local function ClearFrame(f)
    f.hpText:SetText("")
    SetFraction(f.hp, 0)
    SetFraction(f.pp, 0)
    f.classIcon:Hide()
    SetCapMarks(f, false, false)
    f.name:SetText("")
    for _, key in ipairs(OPTIONAL_PARTS) do
        if f[key] then f[key]:Hide() end
    end
    HideTestDots(f)
end

local function Update(f)
    if S.testMode then UpdateTest(f) return end
    if not UnitExists(f.unit) then ClearFrame(f) return end
    SetOffline(f, IsOffline(f)) -- zuerst: die folgenden Teile richten sich danach
    UpdateHealth(f)
    UpdatePower(f)
    UpdateIdentity(f)
    UpdateCast(f)
    UpdateThreat(f)
    if f.happy then
        if f.unit == "player" then ShowCombatDot(f, UnitAffectingCombat("player"))
        elseif f.isMember then UpdateRangeDot(f)
        else ShowHappiness(f, PetHappiness()) end
    end
    if f.raidIcon then UpdateRaidIcon(f) end
    if f.leader then UpdateLeaderIcon(f) end
    if f.pvp then UpdatePvPIcon(f) end
    if f.combo then RefreshCombo(f) end
    HideTestDots(f) -- echte Aura-Balken zeichnet der AuraContainer
    if f.dotContainer then RefreshNativeDots(f) end
    if f.buffs then RefreshPartyBuffs(f) end
    if f.herb then RefreshHerbMark(f) end
    if f.hots then RefreshHots(f) end
    if f.dispel then RefreshDispel(f) end
end

-- Welche Teile ein Event betrifft; alles andere (Zielwechsel, Gruppe, ...) = volles Update
local EVENT_PART = {
    UNIT_HEALTH = "health", UNIT_MAXHEALTH = "health",
    UNIT_POWER_UPDATE = "power", UNIT_MAXPOWER = "power",
    UNIT_DISPLAYPOWER = "display", UNIT_FACTION = "identity", UNIT_NAME_UPDATE = "identity",
    UNIT_CLASSIFICATION_CHANGED = "identity", UNIT_LEVEL = "identity",
    UNIT_AURA = "aura",
    UNIT_THREAT_LIST_UPDATE = "threat", UNIT_THREAT_SITUATION_UPDATE = "threat",
}
for _, e in ipairs(CAST_EVENTS) do EVENT_PART[e] = "cast" end

local function OnUnitEvent(f, event)
    if S.testMode then return end -- Testmodus zeigt feste Beispielwerte
    local part = EVENT_PART[event]
    if not part or not UnitExists(f.unit) then
        Update(f)
        if FADING[f.key] then UpdatePlayerVisibility(f, InCombatLockdown()) end -- z.B. neuer Begleiter
    elseif part == "health" then
        UpdateHealth(f)
        if FADING[f.key] then UpdatePlayerVisibility(f, InCombatLockdown()) end -- voll/verletzt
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
        if f.dotContainer then RefreshNativeDots(f) end -- nur den Container anstossen
        if f.buffs then RefreshPartyBuffs(f) end
        if f.hots then RefreshHots(f) end
        if f.dispel then RefreshDispel(f) end
    end
end

-- Events je Einheit. Unit-Events: { Event, Einheit } (nil = die eigene Einheit), sonst nur der Name.
-- pcall: Events, die der Client nicht kennt, einfach auslassen.
local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER",
                      "UNIT_DISPLAYPOWER", "UNIT_FACTION", "UNIT_NAME_UPDATE", "UNIT_CLASSIFICATION_CHANGED", "UNIT_LEVEL" }
local EXTRA_EVENTS = {
    target       = { { "UNIT_AURA" }, { "UNIT_THREAT_LIST_UPDATE" }, { "UNIT_THREAT_SITUATION_UPDATE", "player" },
                     "PLAYER_TARGET_CHANGED", "RAID_TARGET_UPDATE" },
    targettarget = { { "UNIT_TARGET", "target" }, "PLAYER_TARGET_CHANGED" },
    focus        = { "PLAYER_FOCUS_CHANGED" },
    -- Begleiter beschworen/gewechselt; Zufriedenheit (UNIT_HAPPINESS ohne Unit-Filter)
    pet          = { { "UNIT_PET", "player" }, "UNIT_HAPPINESS", "PET_UI_UPDATE" },
    party        = { { "UNIT_CONNECTION" }, "GROUP_ROSTER_UPDATE" },
}

local function RegisterEvents(f, cfg)
    local unit = f.unit
    local function reg(e)
        if type(e) == "table" then
            pcall(f.RegisterUnitEvent, f, e[1], e[2] or unit)
        else
            pcall(f.RegisterEvent, f, e)
        end
    end
    for _, e in ipairs(UNIT_EVENTS) do reg({ e }) end
    if cfg.cast then for _, e in ipairs(CAST_EVENTS) do reg({ e }) end end
    for _, e in ipairs(EXTRA_EVENTS[f.key:find("^party") and "party" or f.key] or {}) do reg(e) end
    f:SetScript("OnEvent", OnUnitEvent)
end

-- Schrift mit Schatten, ohne Outline (Position setzt ApplyMirror)
local function CreateText(f)
    local fs = f.hp:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FontPath(DB.font), 11, "")
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
    return fs
end

-- Tooltip (im Testmodus mit den Beispielnamen); Player/Pet blenden bei Mouseover ein
local function OnEnter(self)
    if FADING[self.key] then
        self.hover = true
        UpdatePlayerVisibility(self, InCombatLockdown())
    end
    GameTooltip_SetDefaultAnchor(GameTooltip, self)
    if S.testMode then
        GameTooltip:SetText(self.unit == "player" and UnitName("player") or TEST[self.unit].name)
        GameTooltip:AddLine("Testdaten", 0.6, 0.6, 0.6)
    elseif UnitExists(self.unit) then
        GameTooltip:SetUnit(self.unit)
    else
        return
    end
    GameTooltip:Show()
end

local function OnLeave(self)
    if FADING[self.key] then
        self.hover = false
        UpdatePlayerVisibility(self, InCombatLockdown())
    end
    GameTooltip:Hide()
end

local function CreateUnitFrame(key)
    local unit = key -- Frame-Name; die WoW-Einheit kann abweichen (party0 = "player")
    local cfg = LAYOUT[unit]
    local f = CreateFrame("Button", "SlimFrames_" .. unit, UIParent, "SecureUnitButtonTemplate")
    f.key = key
    f.unit = cfg.unit or key
    f:SetAttribute("unit", f.unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetClampedToScreen(true)
    f:SetFrameStrata("LOW")
    -- Klassenleiste (Schamane/Jaeger/Druide): Platz fuer den oberen Balken, angelegt nach dem Login
    f.hasTopBar = unit == "player" and HasClassBar()

    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0, 0, 0, 0.65)

    -- Health/Mana: Lage und Texturen setzt ApplyLayout
    f.hp = CreateFrame("StatusBar", nil, f)
    f.hp:SetHeight(HP_H)
    f.hp.bg = AddBarBg(f.hp, "hpEdge")
    f.pp = CreateFrame("StatusBar", nil, f)
    f.pp:SetHeight(PP_H)
    AddBarBg(f.pp, "pp")

    -- Klassen-Icon neben dem Frame, 75 % der Frame-Hoehe
    f.classIcon = f:CreateTexture(nil, "ARTWORK")
    local iconSize = math.floor((HP_H + PP_H + 3) * 0.75 + 0.5)
    f.classIcon:SetSize(iconSize, iconSize)
    f.classIcon:Hide()

    -- Klammern und Symbole: eigener Frame ueber den Balken, faengt keine Maus ab
    f.caps = CreateFrame("Frame", nil, f)
    f.caps:SetAllPoints(f)
    f.caps:SetFrameLevel(f:GetFrameLevel() + 5)
    f.caps.left = f.caps:CreateTexture(nil, "OVERLAY")
    f.caps.right = f.caps:CreateTexture(nil, "OVERLAY")
    ApplyCapStyle(f)
    f.isMember = unit:find("^party[1-4]") ~= nil -- Gruppenmitglied (nicht ich: party0)
    -- Pet: Zufriedenheit, Player: Kampf, Mitglied: ausser Reichweite
    if unit == "pet" or unit == "player" or f.isMember then CreateHappiness(f) end
    if unit == "target" then CreateRaidIcon(f) end
    if unit == "player" or unit:find("^party") then CreateLeaderIcon(f) end
    if unit == "player" then CreatePvPIcon(f) end

    f.name = CreateText(f) -- Name (Option "Namen")
    f.name:SetWordWrap(false)
    f.hpText = CreateText(f)
    if cfg.w < 0.6 then f.hpText:Hide() end -- schmale Frames: kein HP-Text

    f:SetScript("OnEnter", OnEnter)
    f:SetScript("OnLeave", OnLeave)

    -- Zauberbalken: Player als Reflex an den Schneiden, sonst gelber Balken unter dem Frame (ApplyMirror)
    if cfg.cast and unit == "player" then
        CreateCastGlint(f)
    elseif cfg.cast then
        f.cast = CreateFrame("StatusBar", nil, f)
        f.cast:SetStatusBarTexture((RolePath()))
        f.cast:SetStatusBarColor(0.95, 0.75, 0.2)
        f.cast:SetHeight(8)
        AddBarBg(f.cast)
        f.cast:Hide()
    end

    -- Bedrohung: oberer Balken im Target-Frame (0-100 %, 100 = Aggro); Textur setzt ApplyLayout
    if unit == "target" then
        f.threat = CreateFrame("StatusBar", nil, f)
        f.threat:SetMinMaxValues(0, 100)
        f.threat:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f.threat:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
        f.threat:SetHeight(PP_H)
        f.threat:Hide()
        AddTopBarBg(f) -- leerer Balken, solange keine Bedrohung anliegt
        CreateComboBar(f) -- Combopunkte unter dem Frame (Schurke/Druide)
    end

    RegisterEvents(f, cfg)
    if unit == "targettarget" then
        -- Fuer "targettarget" schickt WoW keine Health-/Power-Events: wie Blizzard
        -- 5x pro Sekunde abfragen. OnUpdate laeuft nur, solange der Frame sichtbar ist.
        local elapsed = 0
        f:SetScript("OnUpdate", function(self, dt)
            elapsed = elapsed + dt
            if elapsed < 0.2 then return end
            elapsed = 0
            if not S.testMode and UnitExists(unit) then
                UpdateHealth(self)
                UpdatePower(self)
            end
        end)
    end
    if f.isMember then
        -- Reichweite hat kein verlaessliches Event: 2x pro Sekunde abfragen, nur solange sichtbar.
        -- Offline gleich mit pruefen, falls UNIT_CONNECTION ausbleibt.
        local elapsed = 0
        f:SetScript("OnUpdate", function(self, dt)
            elapsed = elapsed + dt
            if elapsed < 0.5 then return end
            elapsed = 0
            if S.testMode then return end
            if IsOffline(self) ~= (self.offline or false) then Update(self) else UpdateRangeDot(self) end
        end)
    end
    f:SetScript("OnShow", Update)

    CreateMover(f)
    WatchVisibility(f, true)
    frames[unit] = f
    return f
end

-- Frames dauerhaft zeigen, solange verschoben oder getestet wird; sonst wieder normal
local function ApplyVisibility()
    local forceShow = S.unlocked or S.testMode
    for _, unit in ipairs(ORDER) do
        local f = frames[unit]
        if f then
            f.mover:SetShown(S.unlocked)
            if forceShow then ForceShow(f) else WatchVisibility(f) end
            -- Testmodus zeigt die Testbalken, sonst der echte AuraContainer
            for _, c in ipairs(f.dotContainers or {}) do c:SetShown(not S.testMode) end
            Update(f)
        end
    end
    LayoutBlockCaps() -- Test-/Verschiebemodus zeigt alle 4 Gruppenframes
    RefreshTargetPlate() -- Testmodus: Ziel-Plakette mit Beispielwerten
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
    S.unlocked = flag
    ApplyVisibility()
    return true
end

local function SetTestMode(flag)
    if not NotInCombat() then return false end
    S.testMode = flag
    ApplyVisibility()
    return true
end

-- Test- und Verschiebemodus beenden (Fenster geschlossen, Kampfbeginn); true, wenn einer aktiv war
local function EndModes()
    if not (S.unlocked or S.testMode) then return false end
    S.unlocked, S.testMode = false, false
    ApplyVisibility()
    return true
end

-- Blizzard-Frames (und Standard-Zauberbalken) loswerden: an einen versteckten Rahmen haengen
local hider = CreateFrame("Frame")
hider:Hide()
local BLIZZARD_FRAMES = { "PlayerFrame", "PetFrame", "TargetFrame", "FocusFrame", "PartyFrame", "CompactPartyFrame",
                          "PlayerCastingBarFrame", "CastingBarFrame", "PetCastingBarFrame" }

local function HideBlizzard()
    if InCombatLockdown() then return end
    for _, name in ipairs(BLIZZARD_FRAMES) do
        local b = _G[name]
        if b then
            pcall(b.UnregisterAllEvents, b)
            pcall(b.SetParent, b, hider)
        end
    end
end

-- fuer die anderen Dateien
ns.Update = Update
ns.CreateUnitFrame = CreateUnitFrame
ns.ApplyVisibility = ApplyVisibility
ns.NotInCombat = NotInCombat
ns.SetUnlocked = SetUnlocked
ns.SetTestMode = SetTestMode
ns.EndModes = EndModes
ns.HideBlizzard = HideBlizzard
