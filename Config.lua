-- SlimFrames: Einstellungsfenster (/slim) und Kontextmenue (Rechtsklick im Verschiebemodus)
--   OPTIONS: Ein/Aus-Optionen, die Fenster und Menue gemeinsam zeigen (gleiche Eintraege, gleiche Reihenfolge);
--   optional enabled(): false = ausgegraut (nie verstecken)
--   Bausteine: MakeCheck, MakeSlider, MakeMediaPicker (Schrift, Klammer-Form)
--   BuildPanel, RefreshPanel, TogglePanel, OpenFrameMenu

local ADDON, ns = ...
local S = ns.state
local DB, FLAT, FONT, frames = ns.DB, ns.FLAT, ns.FONT, ns.frames -- Core.lua
local ApplyCapStyle, ApplyFonts, CAP_STYLES, CapStyle, FontList, FontPath = ns.ApplyCapStyle, ns.ApplyFonts, ns.CAP_STYLES, ns.CapStyle, ns.FontList, ns.FontPath -- Media.lua
local LayoutBlockCaps = ns.LayoutBlockCaps -- Party.lua
local ApplyAll, ApplyMirrorAll = ns.ApplyAll, ns.ApplyMirrorAll -- Layout.lua
local CenterFrame, MoveRoot, ResetAllPositions, ResetFramePosition = ns.CenterFrame, ns.MoveRoot, ns.ResetAllPositions, ns.ResetFramePosition -- Mover.lua
local ApplyVisibility, EndModes, NotInCombat, SetTestMode, SetUnlocked, Update = ns.ApplyVisibility, ns.EndModes, ns.NotInCombat, ns.SetTestMode, ns.SetUnlocked, ns.Update -- UnitFrame.lua
local RefreshTargetPlate = ns.RefreshTargetPlate -- TargetPlate.lua
local GetDispelScale, HasDispel, SetDispelScale = ns.GetDispelScale, ns.HasDispel, ns.SetDispelScale -- Dispel.lua
local GetDispelGap, SetDispelGap = ns.GetDispelGap, ns.SetDispelGap -- Dispel.lua
local HasCombo = ns.HasCombo -- ComboPoints.lua
local GetClickSheetScale, IsClickSheetLocked, IsClickSheetShown = ns.GetClickSheetScale, ns.IsClickSheetLocked, ns.IsClickSheetShown -- ClickSheet.lua
local SetClickSheetLocked, SetClickSheetScale, SetClickSheetShown = ns.SetClickSheetLocked, ns.SetClickSheetScale, ns.SetClickSheetShown -- ClickSheet.lua
local GetClickSheetCdFrom, SetClickSheetCdFrom = ns.GetClickSheetCdFrom, ns.SetClickSheetCdFrom -- ClickSheet.lua
local GetClickSheetGap, SetClickSheetGap = ns.GetClickSheetGap, ns.SetClickSheetGap -- ClickSheet.lua
local IsMinimapShown, SetMinimapShown = ns.IsMinimapShown, ns.SetMinimapShown -- Minimap.lua

local panel

------------------------------------------------------------------------
-- Optionen
------------------------------------------------------------------------
local function UpdateAllFrames()
    for _, f in pairs(frames) do Update(f) end
end

-- Option, die nur neu zeichnen muss
local function RedrawOption(label, key)
    return { label = label, get = function() return DB[key] end, set = function(v) DB[key] = v; UpdateAllFrames() end }
end

local OPTIONS = {
    RedrawOption("Klassenfarben", "classColor"),
    RedrawOption("Klassen-Icon", "classIcon"),
    { label = "Rechte Frames spiegeln", get = function() return DB.mirror end, set = function(v)
        DB.mirror = v
        ApplyMirrorAll()
        print("|cffffd200SlimFrames:|r DoT-Balken uebernehmen die Spiegelung nach /reload.")
    end },
    RedrawOption("Namen", "names"),
    -- Sichtbarkeit sicherer Frames nur ausserhalb des Kampfs
    { label = "Ziel des Ziels", get = function() return DB.tot ~= false end, set = function(v)
        if not NotInCombat() then return end
        DB.tot = v
        ApplyVisibility()
    end },
    -- Eigene Plakette fuer das Ziel (TargetPlate.lua)
    { label = "Eigene Ziel-Plakette", get = function() return DB.targetPlate ~= false end,
      set = function(v) DB.targetPlate = v; RefreshTargetPlate(); UpdateAllFrames(); ns.RefreshPanel() end }, -- Combo-Leiste, Eintraege grau/aktiv
    { label = "Ziel-Plakette: Name und Stufe", get = function() return DB.targetPlateText ~= false end,
      set = function(v) DB.targetPlateText = v; RefreshTargetPlate() end,
      enabled = function() return DB.targetPlate ~= false end },
    -- schlichter Stil nach der Skizze statt Blizzards Grafiken, Ziel und andere Feinde (TargetPlateFlat.lua, PlatesFlat.lua)
    { label = "Plaketten: schlichter Stil", get = function() return DB.plateFlat == true end,
      set = function(v) DB.plateFlat = v; RefreshTargetPlate() end,
      enabled = function() return DB.targetPlate ~= false end },
    -- Combopunkte als Dreiecke an der Plakette statt als Leiste am Target-Frame (nur Schurke/Druide)
    { label = "Combopunkte an der Ziel-Plakette", get = function() return DB.comboPlate == true end,
      set = function(v) DB.comboPlate = v; RefreshTargetPlate(); UpdateAllFrames() end,
      enabled = function() return DB.targetPlate ~= false and HasCombo() end },
    -- Spickzettel der Klick-Zauber (je Charakter, ClickSheet.lua)
    { label = "Spickzettel Freund", get = function() return IsClickSheetShown(0) end,
      set = function(v) SetClickSheetShown(0, v) end },
    { label = "Spickzettel Feind", get = function() return IsClickSheetShown(1) end,
      set = function(v) SetClickSheetShown(1, v) end },
    { label = "Spickzettel fixieren", get = IsClickSheetLocked, set = SetClickSheetLocked },
    -- Entfluchen (Dispel.lua): Felder neben den Frames immer zeigen oder nur beim Aufleuchten
    { label = "Entfluchen-Felder immer", get = function() return DB.dispelBoxesAlways ~= false end,
      set = function(v) DB.dispelBoxesAlways = v; UpdateAllFrames() end, enabled = HasDispel },
    { label = "Minimap-Symbol", get = IsMinimapShown, set = SetMinimapShown },
}

local function SetCapStyle(name)
    DB.capStyle = name
    for _, f in pairs(frames) do ApplyCapStyle(f) end
    LayoutBlockCaps()
    ApplyMirrorAll()
end

------------------------------------------------------------------------
-- Bausteine des Fensters
------------------------------------------------------------------------
local function MakeCheck(parent, label, y, get, set, enabled)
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
    b.Refresh = function()
        local on = not enabled or enabled()
        tick:SetShown(get())
        fs:SetTextColor(on and 1 or 0.5, on and 1 or 0.5, on and 1 or 0.5)
        b:SetEnabled(on) -- ausgegraut: Klick tut nichts
    end
    b:SetScript("OnClick", function() set(not get()); b.Refresh() end)
    b.Refresh()
    return b
end

local function MakeSlider(parent, label, y, min, max, step, get, set, enabled)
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
    -- enabled() = false: ausgegraut und nicht bedienbar (nie verstecken)
    if enabled and not enabled() then
        s:EnableMouse(false)
        s:SetAlpha(0.4)
        fs:SetTextColor(0.5, 0.5, 0.5)
    end
    return s
end

-- Auswahlfeld (Knopf + Liste rechts neben dem Panel). Es ist immer hoechstens eine Liste offen.
-- opts: label, default (Name fuer "nichts gewaehlt"), list(), get(), set(name), font(name) -> Schrift des Eintrags
local openPickerList

local function MakeMediaPicker(parent, y, opts)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFont(FONT, 12, "")
    label:SetPoint("TOPLEFT", 14, y)
    label:SetText(opts.label)

    local function show(text, name)
        text:SetFont(opts.font and opts.font(name) or FONT, 12, "")
        text:SetText(name)
    end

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

    local function current() return opts.get() or opts.default end
    local function refresh() show(btn.text, current()) end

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
                show(r.text, n)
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

local function CapStyleNames()
    local l = {}
    for _, s in ipairs(CAP_STYLES) do l[#l + 1] = s.name end
    return l
end

------------------------------------------------------------------------
-- Einstellungsfenster (absichtlich winzig)
------------------------------------------------------------------------
local function BuildPanel()
    panel = CreateFrame("Frame", "SlimFramesConfig", UIParent, "BackdropTemplate")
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

    -- Ein/Aus: zuerst die Modi, dann OPTIONS; je Zeile 22 px
    local y = -34
    panel.checks = {}
    local function check(label, get, set, enabled)
        panel.checks[#panel.checks + 1] = MakeCheck(panel, label, y, get, set, enabled)
        y = y - 22
    end
    check("Frames verschieben", function() return S.unlocked end, SetUnlocked)
    check("Testmodus (Beispieldaten)", function() return S.testMode end, SetTestMode)
    for _, o in ipairs(OPTIONS) do check(o.label, o.get, o.set, o.enabled) end

    y = y - 2
    MakeSlider(panel, "Groesse", y, 0.6, 1.6, 0.05,
        function() return DB.scale end,
        function(v) DB.scale = v; ApplyAll() end)
    MakeSlider(panel, "Breite", y - 38, 140, 320, 10,
        function() return DB.width end,
        function(v) DB.width = v; ApplyAll() end)
    MakeSlider(panel, "Spickzettel-Icons", y - 76, 0.1, 2, 0.05, GetClickSheetScale, SetClickSheetScale)
    MakeSlider(panel, "Spickzettel-Zahlen ab", y - 114, 0.1, 2, 0.05, GetClickSheetCdFrom, SetClickSheetCdFrom)
    MakeSlider(panel, "Spickzettel-Abstand", y - 152, -1, 5, 1, GetClickSheetGap, SetClickSheetGap)
    MakeSlider(panel, "Entfluchen-Icons", y - 190, 0.1, 2, 0.05, GetDispelScale, SetDispelScale, HasDispel)
    MakeSlider(panel, "Entfluchen-Abstand", y - 228, -1, 5, 1, GetDispelGap, SetDispelGap, HasDispel)
    y = y - 190 -- Platz fuer die Spickzettel- und Entfluchen-Regler
    MakeMediaPicker(panel, y - 78, {
        label = "Schrift", default = "Standard", list = FontList, font = FontPath, -- jeder Eintrag in seiner Schrift
        get = function() return DB.font end,
        set = function(n) DB.font = n; ApplyFonts() end,
    })
    MakeMediaPicker(panel, y - 122, {
        label = "Klammer-Form", default = "Schmal", list = CapStyleNames,
        get = function() return CapStyle().name end,
        set = SetCapStyle,
    })
    panel:SetSize(230, -(y - 122) + 90) -- Platz fuer das letzte Auswahlfeld und den Reset-Knopf

    local reset = CreateFrame("Button", nil, panel)
    reset:SetSize(100, 20); reset:SetPoint("BOTTOMLEFT", 14, 10)
    local rbg = reset:CreateTexture(nil, "BACKGROUND")
    rbg:SetAllPoints(); rbg:SetColorTexture(0.2, 0.2, 0.2, 1)
    local rfs = reset:CreateFontString(nil, "OVERLAY")
    rfs:SetFont(FONT, 12, ""); rfs:SetPoint("CENTER"); rfs:SetText("Positionen reset")
    reset:SetScript("OnClick", ResetAllPositions)

    panel.Refresh = function() for _, c in ipairs(panel.checks) do c.Refresh() end end
    -- Schliessen beendet Test- und Verschiebemodus
    panel:SetScript("OnHide", function()
        if not InCombatLockdown() then EndModes() end
        panel.Refresh()
    end)
    panel:Hide()
end

local function RefreshPanel()
    if panel then panel.Refresh() end
end

local function TogglePanel()
    if panel then panel:SetShown(not panel:IsShown()) end
end

------------------------------------------------------------------------
-- Kontextmenue im Verschiebemodus. Zeigt immer dieselben Eintraege; was gerade nicht geht,
-- ist ausgegraut.
------------------------------------------------------------------------
local FRAME_TITLES = {
    player = "Spieler", pet = "Begleiter", target = "Ziel", targettarget = "Ziel des Ziels", focus = "Fokus",
    party0 = "Gruppe (ich)", party1 = "Gruppe", party2 = "Gruppe", party3 = "Gruppe", party4 = "Gruppe",
}

local function OpenFrameMenu(f)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(f.mover, function(_, menu)
        menu:CreateTitle(FRAME_TITLES[f.key] or f.key)
        menu:CreateButton("Horizontal zentrieren", function() CenterFrame(f, true, false) end)
        menu:CreateButton("Vertikal zentrieren", function() CenterFrame(f, false, true) end)
        local reset = menu:CreateButton("Position zuruecksetzen", function() ResetFramePosition(f) end)
        reset:SetEnabled(DB.pos[MoveRoot(f).key] ~= nil)
        menu:CreateDivider()
        for _, o in ipairs(OPTIONS) do
            local c = menu:CreateCheckbox(o.label, o.get, function() o.set(not o.get()); RefreshPanel() end)
            if o.enabled then c:SetEnabled(o.enabled()) end
        end
        for _, s in ipairs(CAP_STYLES) do
            menu:CreateRadio("Klammer: " .. s.name,
                function() return CapStyle() == s end,
                function() SetCapStyle(s.name); RefreshPanel() end)
        end
        menu:CreateCheckbox("Testmodus",
            function() return S.testMode end,
            function() SetTestMode(not S.testMode); RefreshPanel() end)
        menu:CreateDivider()
        local open = menu:CreateButton("Einstellungen oeffnen", function() panel:Show() end)
        open:SetEnabled(panel ~= nil and not panel:IsShown())
        menu:CreateButton("Verschieben beenden", function() SetUnlocked(false); RefreshPanel() end)
    end)
end

-- fuer die anderen Dateien
ns.BuildPanel = BuildPanel
ns.RefreshPanel = RefreshPanel
ns.TogglePanel = TogglePanel
ns.OpenFrameMenu = OpenFrameMenu
