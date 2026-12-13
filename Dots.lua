-- SlimFrames: Aura-Balken ueber Blizzards AuraContainer
--   My-DoTs ueber dem Target-Frame (CreateAuraBars in Layout.lua) und die Klassenleisten im
--   Player-Frame (ClassBars.lua) nutzen denselben Weg. Steuerung ueber Felder am Frame:
--     f.dotFilter     Aura-Filter (Standard "HARMFUL|PLAYER")
--     f.dotCandidates candidateFilters (Standard: DOT_EXCLUDE ausschliessen)
--     f.dotGroups     { { candidates, color, h=, noIcon=, max=, y= }, ... } - ein Container je Gruppe
--                     (Jaeger-Aspekte; Feenfeuer auf der Ziel-Plakette). h/noIcon/max ersetzen fuer diese
--                     Gruppe dotH/dotNoIcon/dotMax, y hebt sie an (sonst liegen alle uebereinander)
--     f.dotColor/f.dotMax/f.dotH (Hoehe von Balken und Icon), f.dotGap (Abstand), f.dotInline (im Frame ueber der Health), f.dotNoIcon,
--     f.dotStatic (Aura ohne Laufzeit: voller Balken), f.dotMirrored (beim Anlegen festgelegt),
--     f.dotW (Breite Icon + Balken statt Frame-Breite), f.dotInset (Einrueckung statt CAP_INSET;
--     beides fuer die Ziel-Plakette, TargetPlate.lua)
--   Stapel (Aufschlitzen, Ruestung zerreissen, Blitzschlagschild ...): Zahl im Balken neben dem Icon;
--   Blizzard schreibt sie (SetApplicationCount), die Anzahl selbst lesen wir nie (secret).
--   CreateNativeDots, LayoutNativeDots, RefreshNativeDots; Testmodus: CreateTestDots, PlaceTestDots
--   Gemeinsam fuer alle AuraContainer: NewAuraContainer, NewHolderContainer (ein Element im Halter,
--   PartyBuffs.lua/Hots.lua), PokeContainer, DurationOptions

local ADDON, ns = ...
local FrameWidth = ns.FrameWidth -- Core.lua
local DB = ns.DB -- Core.lua
local AddBarBg, CAP_INSET, RolePath, FontPath = ns.AddBarBg, ns.CAP_INSET, ns.RolePath, ns.FontPath -- Media.lua

------------------------------------------------------------------------
-- Die Aura-API ist im Kampf fuer Addons gesperrt ("Auras cannot be accessed when secret
-- while tainted"). Deshalb zeichnet Blizzards AuraContainer (Blizzard_AuraContainer) die
-- Balken: er liest die Auren selbst, wir geben nur Icon-Textur und StatusBar vor (wie MSUF).
-- Die Balken gehoeren danach Blizzard: Spiegeln/Breite greifen erst nach /reload.
------------------------------------------------------------------------
local MAX_DOTS, DOT_H, DOT_GAP = 4, 10, 2
-- Nie als DoT anzeigen (zaehlen als "von mir", wenn ich mich selbst anvisiere)
local DOT_EXCLUDE = {
    [15007] = true, -- Wiederbelebungsnachwirkungen
    [11196] = true, -- Kuerzlich bandagiert
}
local DOT_GROUP = "slimMyDots"
local DOT_COLOR = { 0.55, 0.85, 0.3 } -- My-DoTs gruen

-- Ablaufender Balken (Restdauer) fuer button:SetDurationBar; auch Hots.lua
local function DurationOptions()
    local i, d = Enum.StatusBarInterpolation, Enum.StatusBarTimerDirection
    return { interpolation = i and i.Immediate, direction = d and d.RemainingTime }
end

------------------------------------------------------------------------
-- Gemeinsamer Aufbau aller AuraContainer (hier, PartyBuffs.lua, Hots.lua)
------------------------------------------------------------------------
-- Blizzard_AuraContainer laden (Voraussetzung fuer CreateFrame("AuraContainer"))
local function EnsureAuraContainer()
    local addon = "Blizzard_AuraContainer"
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    if isLoaded and not isLoaded(addon) and load then pcall(load, addon) end
end

-- Container mit einer Aura-Gruppe. o: parent, unit, group, filter, max, candidates,
-- init(button) (Blizzard ruft es fuer jeden neuen Button), place(c) (Lage), layout(c) (Groesse, Fluss).
-- nil, wenn der Client ihn nicht kennt oder das Einrichten scheitert
local function NewAuraContainer(o)
    EnsureAuraContainer()
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, o.parent, "CustomAuraContainerTemplate")
    if not ok or not c then return nil end
    local okSetup = pcall(function()
        o.place(c)
        c:SetUnit(o.unit)
        if c.SetEditModePreviewEnabled then c:SetEditModePreviewEnabled(false) end
        c:SetEnabled(true)
        c:AddAuraGroup(o.group, o.filter, {
            maxFrameCount = o.max,
            candidateFilters = o.candidates,
            initializeFrame = function(button) pcall(o.init, button) end,
        })
        o.layout(c)
        c:Show()
    end)
    if not okSetup then c:Hide() return nil end
    return c
end

-- Ein einzelnes Element (w x h), das seinen Halter fuellt (Buff-Markierung, HoT-Strich)
local function NewHolderContainer(holder, unit, group, filter, candidates, w, h, init)
    return NewAuraContainer({
        parent = holder, unit = unit, group = group, filter = filter, max = 1,
        candidates = candidates, init = init,
        place = function(c) c:SetAllPoints(holder) end,
        layout = function(c)
            c:SetAuraGroupLayout(group, { elementWidth = w, elementHeight = h, elementSpacing = 0, lineSpacing = 0 })
            c:SetFlowLayoutAnchorPoint("TOPLEFT")
            local fd = AnchorUtil and AnchorUtil.FlowDirection
            c:SetFlowLayoutGrowthDirection(fd and fd.Right or 1, fd and fd.Down or 1)
            c:SetFlowLayoutMaximumLineSize(w)
        end,
    })
end

-- Blizzard soll den Container neu befuellen (Aura an/aus, Zielwechsel)
local function PokeContainer(c)
    if c.UpdateAllAuras then pcall(c.UpdateAllAuras, c) end
end

-- Stapel-Zahl im Balken, am Ende beim Icon (gespiegelt rechts); auch die Testbalken
local function AddCountText(bar, m)
    local fs = bar:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FontPath(DB.font), 9, "OUTLINE")
    fs:SetPoint(m and "RIGHT" or "LEFT", bar, m and "RIGHT" or "LEFT", m and -1 or 1, 0)
    fs:SetJustifyH(m and "RIGHT" or "LEFT")
    return fs
end

-- Abstand zwischen Icon und Balken und zwischen den Balken (f.dotGap, sonst DOT_GAP)
local function Gap(f) return f.dotGap or DOT_GAP end

-- Platz fuer Icon + Abstand vor dem Balken
local function DotIconW(f)
    return f.dotNoIcon and 0 or ((f.dotH or DOT_H) + Gap(f))
end

-- Inline: so breit wie die Balken im Frame; sonst Icon + Balken zusammen zwischen den Klammer-Enden
-- (links und rechts gleich weit eingerueckt)
local function DotBarW(f)
    if f.dotW then return f.dotW end
    if f.dotInline then return FrameWidth(f.unit) - 2 end
    return FrameWidth(f.unit) - 2 * CAP_INSET
end

-- Wird von Blizzard fuer jeden neuen Balken aufgerufen: Icon links, Balken rechts (gespiegelt umgekehrt)
local function StyleDotButtonRaw(button, f, col)
    -- Blizzards Rohlinge haben keine Groesse/Alpha: wie MSUF selbst setzen
    button:SetSize(DotBarW(f), f.dotH or DOT_H)
    button:SetAlpha(1)
    local m = f.dotMirrored
    local icon = button:CreateTexture(nil, "ARTWORK")
    if f.dotNoIcon then icon:SetSize(1, 1) else icon:SetSize(f.dotH or DOT_H, f.dotH or DOT_H) end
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
        bar:SetPoint("TOPRIGHT", icon, "TOPLEFT", -Gap(f), 0)
        bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT")
    else
        bar:SetPoint("TOPLEFT", icon, "TOPRIGHT", Gap(f), 0)
        bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT")
    end
    bar:SetReverseFill(m == true) -- nil (nie gesetzt) waere ein Fehler und braeche den Rest ab
    AddBarBg(bar, role)
    bar:SetMinMaxValues(0, 1); bar:SetValue(f.dotStatic and 1 or 0)
    bar:Show()
    -- erst alles selbst einstellen, dann an Blizzard uebergeben
    button:SetIcon(icon)
    if not f.dotStatic then button:SetDurationBar(bar, DurationOptions()) end
    -- leere Optionen, kein Formatierer: der liefe im Client auf einer secret Zahl
    if button.SetApplicationCount then pcall(button.SetApplicationCount, button, AddCountText(bar, m), {}) end
    if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
end

-- Breite folgt der Frame-Breite; Balken stapeln sich nach oben
local function LayoutContainer(f, c)
    local w, h = DotBarW(f), f.dotH or DOT_H
    c:SetSize(w, h)
    c:SetAuraGroupLayout(DOT_GROUP, {
        elementWidth = w, elementHeight = h,
        elementSpacing = Gap(f), lineSpacing = Gap(f),
    })
    c:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
    local fd = AnchorUtil and AnchorUtil.FlowDirection
    c:SetFlowLayoutGrowthDirection(fd and fd.Right or 1, fd and fd.Up or 1)
    c:SetFlowLayoutMaximumLineSize(w)
end

local function LayoutNativeDots(f)
    for _, c in ipairs(f.dotContainers or {}) do LayoutContainer(c.slimCfg or f, c) end
end

-- Ein Container der Aura-Balken; nil, wenn der Client ihn nicht kennt oder das Einrichten scheitert.
-- f: Frame (Eltern, Einheit), o: Einstellungen der Gruppe (liest alles Uebrige aus f)
local function CreateContainer(f, o, filter, candidates, max, col)
    local c = NewAuraContainer({
        parent = f, unit = f.unit, group = DOT_GROUP, filter = filter, max = max, candidates = candidates,
        init = function(button) StyleDotButtonRaw(button, o, col) end,
        place = function(c)
            if o.dotInline then
                c:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1) -- im Frame, direkt ueber der Health
            else
                -- ueber dem Frame, Icon aussen am Balken, beides innerhalb der Klammer-Enden
                c:SetPoint("BOTTOMLEFT", f, "TOPLEFT", o.dotInset or CAP_INSET, Gap(o) + (o.dotY or 0))
            end
        end,
        layout = function(c) LayoutContainer(o, c) end,
    })
    if c then c.slimCfg = o end
    return c
end

-- Container anlegen (je Gruppe einer, alle an derselben Stelle uebereinander)
local function CreateNativeDots(f)
    local filter = f.dotFilter or "HARMFUL|PLAYER"
    local groups = f.dotGroups or {
        { f.dotCandidates or { excludeSpellIDs = DOT_EXCLUDE }, f.dotColor or DOT_COLOR },
    }
    f.dotContainers = {}
    for _, g in ipairs(groups) do
        -- Einstellungen dieser Gruppe; was sie nicht nennt, kommt vom Frame
        local o = setmetatable({ dotH = g.h, dotNoIcon = g.noIcon, dotY = g.y }, { __index = f })
        local c = CreateContainer(f, o, filter, g[1], g.max or f.dotMax or MAX_DOTS, g[2])
        if c then f.dotContainers[#f.dotContainers + 1] = c end
    end
    f.dotContainer = f.dotContainers[1] -- nil = keine Aura-Balken an diesem Frame
end

-- Blizzard soll die Container neu befuellen (Zielwechsel, neue Aura, Frame sichtbar).
-- My-DoTs nur auf angreifbaren Zielen: Blizzards excludeSpellIDs greift bei HARMFUL nur auf
-- feindlichen Einheiten, auf mir selbst kaemen sonst z.B. "Kuerzlich bandagiert" durch.
-- Alpha statt Hide: geht auch im Kampf. Eigene Buffs (Klassenleisten) immer sichtbar.
local function RefreshNativeDots(f)
    if not f.dotContainers then return end
    local a = 1
    if f.unit == "target" then
        local ok, hostile = pcall(UnitCanAttack, "player", "target")
        a = (ok and hostile) and 1 or 0
    end
    for _, c in ipairs(f.dotContainers) do
        c:SetAlpha(a)
        PokeContainer(c)
    end
end

------------------------------------------------------------------------
-- Testmodus: eigene Balken f.dots mit Beispielwerten (UpdateTest), Lage wie die echten
------------------------------------------------------------------------
local function CreateTestDots(f, count)
    f.dots = {}
    local col = f.dotColor or DOT_COLOR
    for i = 1, count or MAX_DOTS do
        local bar = CreateFrame("StatusBar", nil, f)
        bar.slimRole = f.dotInline and "top" or nil
        bar:SetStatusBarTexture((RolePath(bar.slimRole)))
        bar:SetStatusBarColor(col[1], col[2], col[3])
        bar:SetHeight(f.dotH or DOT_H)
        AddBarBg(bar, bar.slimRole)
        bar.icon = bar:CreateTexture(nil, "ARTWORK")
        bar.icon:SetSize(f.dotH or DOT_H, f.dotH or DOT_H)
        bar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if f.dotNoIcon then bar.icon:SetAlpha(0) end
        bar.count = AddCountText(bar, false) -- Lage setzt PlaceTestDots
        bar:Hide()
        f.dots[i] = bar
    end
end

-- Lage der Testbalken (aufgerufen von ApplyMirror, m = gespiegelt).
-- Inline: im Frame ueber der Health. Sonst gestapelt ueber dem Frame innerhalb der
-- Klammer-Enden, Icon aussen davor (gespiegelt: dahinter).
local function PlaceTestDots(f, m)
    for i, bar in ipairs(f.dots) do
        bar:ClearAllPoints()
        bar.icon:ClearAllPoints()
        if f.dotInline then
            bar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
            bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
        else
            -- wie die echten Balken: Icon + Balken zwischen den Klammer-Enden
            local y = Gap(f) + (i - 1) * ((f.dotH or DOT_H) + Gap(f))
            local iw = DotIconW(f)
            bar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", CAP_INSET + (m and 0 or iw), y)
            bar:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -CAP_INSET - (m and iw or 0), y)
        end
        if m then
            bar.icon:SetPoint("LEFT", bar, "RIGHT", Gap(f), 0)
        else
            bar.icon:SetPoint("RIGHT", bar, "LEFT", -Gap(f), 0)
        end
        bar.count:ClearAllPoints()
        bar.count:SetPoint(m and "RIGHT" or "LEFT", bar, m and "RIGHT" or "LEFT", m and -1 or 1, 0)
        bar:SetReverseFill(m)
    end
end

-- fuer die anderen Dateien
ns.DurationOptions = DurationOptions
ns.NewHolderContainer = NewHolderContainer
ns.PokeContainer = PokeContainer
ns.CreateNativeDots = CreateNativeDots
ns.LayoutNativeDots = LayoutNativeDots
ns.RefreshNativeDots = RefreshNativeDots
ns.CreateTestDots = CreateTestDots
ns.PlaceTestDots = PlaceTestDots
ns.DOT_EXCLUDE = DOT_EXCLUDE -- TargetPlate.lua
ns.DOT_COLOR = DOT_COLOR
