-- SlimFrames: eigene HoTs als schmale, ablaufende Balken (nur fuer Druiden, Player + Gruppe)
--   Ohne Icons: je HoT ein waagrechter Strich (3 px) innen im Lebensbalken, so breit wie er, der
--   mit der Restdauer von rechts nach links ablaeuft: Nachwachsen gruen an der Oberkante,
--   Verjuengung lila an der Unterkante (ueber dem Manabalken). Ohne Hintergrund: der
--   abgelaufene Teil zeigt das Leben darunter. Kein HoT = nichts.
--   Wie bei MdW zeichnet Blizzards AuraContainer die Balken (Auren im Kampf gesperrt).
--   Breite steht beim Anlegen fest: nach einer Breitenaenderung /reload.
--   CreateHots(f), RefreshHots(f); Testmodus: Beispielwerte in TEST_HOTS

local ADDON, ns = ...
local S = ns.state
local FLAT, FrameWidth, PlayerClass = ns.FLAT, ns.FrameWidth, ns.PlayerClass -- Core.lua
local DurationOptions, NewHolderContainer, PokeContainer = ns.DurationOptions, ns.NewHolderContainer, ns.PokeContainer -- Dots.lua

local LINE_H = 3 -- Dicke eines Strichs
-- edge: Kante des Lebensbalkens, an der der Strich innen liegt
local HOTS = {
    {
        key = "rejuv", edge = "BOTTOM", color = { 0.80, 0.40, 1.00 },
        -- Verjuengung, alle Raenge
        spells = { [774] = true, [1058] = true, [1430] = true, [2090] = true, [2091] = true,
                   [3627] = true, [8910] = true, [9839] = true, [9840] = true, [9841] = true,
                   [25299] = true, [26981] = true, [26982] = true, [48440] = true, [48441] = true },
    },
    {
        key = "regrowth", edge = "TOP", color = { 0.30, 0.90, 0.30 },
        -- Nachwachsen, alle Raenge
        spells = { [8936] = true, [8938] = true, [8939] = true, [8940] = true, [8941] = true,
                   [9750] = true, [9856] = true, [9857] = true, [9858] = true, [26980] = true,
                   [48442] = true, [48443] = true },
    },
}
-- Beispielwerte fuer den Testmodus (Restdauer 0..1)
local TEST_HOTS = {
    player = { rejuv = 0.6 },
    party1 = { rejuv = 0.8, regrowth = 0.4 },
    party3 = { regrowth = 0.7 },
}

-- Waagrechter Strich: farbige Fuellung von links, ohne Grund (liegt im Lebensbalken)
local function CreateLine(parent, col)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetAllPoints(parent)
    bar:SetStatusBarTexture(FLAT)
    bar:SetStatusBarColor(col[1], col[2], col[3])
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    return bar
end

-- Wird von Blizzard fuer den Aura-Button aufgerufen: unsichtbares Icon + ablaufender Strich
local function StyleButton(button, w, col)
    button:SetSize(w, LINE_H)
    button:SetAlpha(1)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(1, 1)
    icon:SetPoint("LEFT")
    icon:SetAlpha(0) -- Blizzard braucht ein Icon, wir zeigen keins
    icon:Show()
    local bar = CreateLine(button, col)
    bar:SetValue(0)
    bar:Show()
    button:SetIcon(icon)
    button:SetDurationBar(bar, DurationOptions())
    if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
end

-- Nur Druiden, nur Player und Gruppe. Ebene ueber den Balken, unter den Klammern (Krone/PvP-Wappen)
-- und den Heil-Markern (HealMark.lua)
local function CreateHots(f)
    if PlayerClass() ~= "DRUID" or not (f.key == "player" or f.key:find("^party")) then return end
    local w = FrameWidth(f.key) - 2 -- so breit wie Health/Mana (1-px-Rand je Seite)
    local root = CreateFrame("Frame", nil, f)
    root:SetAllPoints(f)
    root:SetFrameLevel(f:GetFrameLevel() + 2)
    for _, def in ipairs(HOTS) do
        local holder = CreateFrame("Frame", nil, root)
        holder:SetHeight(LINE_H)
        holder:SetPoint(def.edge .. "LEFT", f.hp, def.edge .. "LEFT", 0, 0)
        holder:SetPoint(def.edge .. "RIGHT", f.hp, def.edge .. "RIGHT", 0, 0)
        holder.test = CreateLine(holder, def.color)
        holder.test:Hide()
        -- nur meine HoTs (HELPFUL|PLAYER); nil, wenn der Client keinen Container kennt
        holder.aura = NewHolderContainer(holder, f.unit, "slimHot_" .. def.key, "HELPFUL|PLAYER",
            { includeSpellIDs = def.spells }, w, LINE_H, function(button) StyleButton(button, w, def.color) end)
        root[def.key] = holder
    end
    f.hots = root
    f:RegisterUnitEvent("UNIT_AURA", f.unit) -- HoT an/aus -> Container neu befuellen
end

-- Testmodus: eigene Striche nach TEST_HOTS (Container aus); sonst Container anstossen
local function RefreshHots(f)
    local root = f.hots
    if not root then return end
    root:Show() -- ClearFrame versteckt es bei leerem Frame
    local t = TEST_HOTS[f.unit] or {}
    for _, def in ipairs(HOTS) do
        local h = root[def.key]
        if S.testMode then
            if h.aura then h.aura:Hide() end
            local v = t[def.key]
            if v then h.test:SetValue(v); h.test:Show() else h.test:Hide() end
        else
            h.test:Hide()
            if h.aura then
                h.aura:Show()
                PokeContainer(h.aura)
            end
        end
    end
end

-- fuer die anderen Dateien
ns.CreateHots = CreateHots
ns.RefreshHots = RefreshHots
