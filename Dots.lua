-- SlimFrames: My-DoTs ueber Blizzards AuraContainer (plus Testbalken und /slim dots)

local ADDON, ns = ...
local DB, frames, FrameWidth = ns.DB, ns.frames, ns.FrameWidth -- Core.lua
local AddBarBg, CapInset, RolePath = ns.AddBarBg, ns.CapInset, ns.RolePath -- Media.lua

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

-- fuer die anderen Dateien
ns.DebugDots = DebugDots
ns.DOT_COLOR = DOT_COLOR
ns.CreateNativeDots = CreateNativeDots
ns.CreateTestDots = CreateTestDots
ns.DOT_GAP = DOT_GAP
ns.DOT_H = DOT_H
ns.LayoutNativeDots = LayoutNativeDots
ns.RefreshNativeDots = RefreshNativeDots
