-- SlimFrames: Einstellungsfenster und Kontextmenue

local ADDON, ns = ...
local S = ns.state
local DB, FLAT, FONT, frames = ns.DB, ns.FLAT, ns.FONT, ns.frames -- Core.lua
local ApplyCapStyle, ApplyFonts, BAR_RENAMED, barBgs, BarList, BarPath, CAP_STYLES, CapStyle, FontList, FontPath, RolePath, ShadeBarBg = ns.ApplyCapStyle, ns.ApplyFonts, ns.BAR_RENAMED, ns.barBgs, ns.BarList, ns.BarPath, ns.CAP_STYLES, ns.CapStyle, ns.FontList, ns.FontPath, ns.RolePath, ns.ShadeBarBg -- Media.lua
local LayoutBlockCaps = ns.LayoutBlockCaps -- Party.lua
local DOT_COLOR = ns.DOT_COLOR -- Dots.lua
local ApplyAll, ApplyMirrorAll = ns.ApplyAll, ns.ApplyMirrorAll -- Layout.lua
local ApplyVisibility, NotInCombat, SetTestMode, SetUnlocked, Update = ns.ApplyVisibility, ns.NotInCombat, ns.SetTestMode, ns.SetUnlocked, ns.Update -- UnitFrame.lua
local SetMicroSkinOption = ns.SetMicroSkinOption -- MicroMenu.lua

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
        if f.cast and not f.cast.isGlint then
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
    ns.panel = panel -- fuer Init.lua (Kampfbeginn, /slim)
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
            function() return S.unlocked end,
            function(v) SetUnlocked(v) end),
        MakeCheck(panel, "Testmodus (Beispieldaten)", -58,
            function() return S.testMode end,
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
        if (S.unlocked or S.testMode) and not InCombatLockdown() then
            S.unlocked, S.testMode = false, false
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
local function OpenFrameMenu(f)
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
            function() return S.testMode end,
            function() SetTestMode(not S.testMode); Refresh() end)
        menu:CreateDivider()
        local open = menu:CreateButton("Einstellungen oeffnen", function() panel:Show() end)
        open:SetEnabled(panel ~= nil and not panel:IsShown())
        menu:CreateButton("Verschieben beenden", function() SetUnlocked(false); Refresh() end)
    end)
end

-- fuer die anderen Dateien
ns.BuildPanel = BuildPanel
ns.OpenFrameMenu = OpenFrameMenu
