-- SlimFrames: Unit Frames bauen und aktualisieren, Test-/Verschiebemodus, Blizzard-Frames ausblenden

local ADDON, ns = ...
local S = ns.state
local CAST_EVENTS, DB, FADING, FONT, ForceShow, frames, HP_H, LAYOUT, MANA_COLOR, ORDER, PowerColor, PP_H, TEST, UpdatePlayerVisibility, WatchVisibility = ns.CAST_EVENTS, ns.DB, ns.FADING, ns.FONT, ns.ForceShow, ns.frames, ns.HP_H, ns.LAYOUT, ns.MANA_COLOR, ns.ORDER, ns.PowerColor, ns.PP_H, ns.TEST, ns.UpdatePlayerVisibility, ns.WatchVisibility -- Core.lua
local AddBarBg, ApplyCapStyle, barBgs, BarPath, FontPath, RolePath, ShadeBarBg = ns.AddBarBg, ns.ApplyCapStyle, ns.barBgs, ns.BarPath, ns.FontPath, ns.RolePath, ns.ShadeBarBg -- Media.lua
local CreateHappiness, CreateLeaderIcon, CreateRaidIcon, PetHappiness, PvP, ShowCombatDot, ShowHappiness, ShowRaidIcon, UpdateLeaderIcon, UpdateRaidIcon = ns.CreateHappiness, ns.CreateLeaderIcon, ns.CreateRaidIcon, ns.PetHappiness, ns.PvP, ns.ShowCombatDot, ns.ShowHappiness, ns.ShowRaidIcon, ns.UpdateLeaderIcon, ns.UpdateRaidIcon -- Markers.lua
local LayoutBlockCaps = ns.LayoutBlockCaps -- Party.lua
local CreateCastGlint, PaintThreat, SetClassIcon, UnitClassToken, UpdateCast, UpdateHealth, UpdateIdentity, UpdatePower, UpdateThreat = ns.CreateCastGlint, ns.PaintThreat, ns.SetClassIcon, ns.UnitClassToken, ns.UpdateCast, ns.UpdateHealth, ns.UpdateIdentity, ns.UpdatePower, ns.UpdateThreat -- Bars.lua
local RefreshNativeDots = ns.RefreshNativeDots -- Dots.lua
local TOP_BAR = ns.TOP_BAR -- ClassBars.lua
local DragStart, DragStop = ns.DragStart, ns.DragStop -- Mover.lua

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
    if f.leader then f.leader:SetShown(d.leader == true) end
    if f.pvp then PvP.Show(f, UnitFactionGroup("player") or "FFA") end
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

local function Update(f, event)
    if S.testMode then UpdateTest(f) return end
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
        if f.leader then f.leader:Hide() end
        if f.pvp then f.pvp:Hide() end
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
    if f.leader then UpdateLeaderIcon(f) end
    if f.pvp then PvP.Update(f) end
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
    if S.testMode then return end -- Testmodus zeigt feste Beispielwerte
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
    -- Schamane/Jaeger/Druide: oberer Balken (Blitzschlagschild/Aspekt/Dornen) ueber der Health
    if unit == "player" and TOP_BAR[select(2, UnitClass("player"))] then
        f.hasTopBar = true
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
    if unit == "player" or unit:find("^party") then CreateLeaderIcon(f) end
    if unit == "player" then PvP.Create(f) end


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
        if S.testMode then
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

    if cfg.cast and unit == "player" then
        CreateCastGlint(f)
    elseif cfg.cast then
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
            if not S.testMode and UnitExists(unit) then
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
        if button == "RightButton" and ns.OpenFrameMenu then ns.OpenFrameMenu(f) end
    end)
    f.mover:Hide()

    WatchVisibility(f, true)
    frames[unit] = f
    return f
end

-- Frames dauerhaft zeigen, solange verschoben oder getestet wird; sonst wieder per Unit Watch
local function ApplyVisibility()
    local forceShow = S.unlocked or S.testMode
    for _, unit in ipairs(ORDER) do
        local f = frames[unit]
        if f then
            f.mover:SetShown(S.unlocked)
            if forceShow then ForceShow(f) else WatchVisibility(f) end
            -- Testmodus zeigt Fake-DoTs, sonst der echte AuraContainer
            for _, c in ipairs(f.dotContainers or {}) do c:SetShown(not S.testMode) end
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

-- fuer die anderen Dateien
ns.ApplyVisibility = ApplyVisibility
ns.CreateUnitFrame = CreateUnitFrame
ns.HideBlizzard = HideBlizzard
ns.SetTestMode = SetTestMode
ns.Update = Update
ns.NotInCombat = NotInCombat
ns.SetUnlocked = SetUnlocked
