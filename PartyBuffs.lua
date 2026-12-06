-- SlimFrames: Markierungen auf den Klammern, rot = fehlt (wie der Totenkopf-Streifen, Media.lua SetCapMarks)
--   Rechte Klammer, mittig: Mal der Wildnis (oder Gabe der Wildnis, von irgendeinem Druiden);
--     nur Druiden, Player und Gruppe (Gruppe: auf der Block-Klammer, Party.lua)
--   Linke Klammer, nur Player-Frame, jede Klasse:
--     oben  Kraeutersuche (kennen, aber nicht aktiv)
--     unten Satt (Essens-Buff)
--   Buffs: Die Auren duerfen wir im Kampf nicht lesen. Deshalb liegt jeder rote Streifen immer da;
--   ist der Buff da, zeichnet Blizzards AuraContainer darueber ein Stueck der normalen
--   Klammer-Textur und deckt ihn ab.
--   Kraeutersuche ist keine Aura im Kampf-Sinn: wir fragen sie direkt ab (Minimap-Verfolgung,
--   notfalls Buff).
--   Klammer-Form "Ohne": keine Markierung (wie beim Totenkopf).
--   CreatePartyBuffs(f) -> f.buffs, RefreshPartyBuffs(f); Testmodus: TEST[unit].motw / .fed
--   CreateHerbMark(f) -> f.herb, RefreshHerbMark(f); Testmodus: TEST[unit].herbs

local ADDON, ns = ...
local S = ns.state
local PlayerClass, TEST = ns.PlayerClass, ns.TEST -- Core.lua
local CapStyle, MEDIA = ns.CapStyle, ns.MEDIA -- Media.lua
local SKULL_RED, SKULL_H, SKULL_GAP = ns.SKULL_RED, ns.SKULL_H, ns.SKULL_GAP -- Media.lua
local NewHolderContainer, PokeContainer = ns.NewHolderContainer, ns.PokeContainer -- Dots.lua

-- key: auch Feld in TEST[unit] (Testmodus); pos: "top"/"mid"/"bottom"; left: linke Klammer;
-- druid: nur fuer Druiden; player: nur am Player-Frame
local BUFFS = {
    {
        key = "motw", pos = "mid", left = false, druid = true, player = false,
        spells = {
            -- Mal der Wildnis, Raenge 1-9 (Rang 1 = aktuelle ID)
            [1126] = true, [5232] = true, [6756] = true, [5234] = true, [8907] = true,
            [9884] = true, [9885] = true, [26990] = true, [48469] = true,
            -- Gabe der Wildnis, Raenge 1-4
            [21849] = true, [21850] = true, [26991] = true, [48470] = true,
        },
    },
    {
        key = "fed", pos = "bottom", left = true, druid = false, player = true,
        spells = {
            -- "Satt" (Well Fed), alle IDs laut Wowhead (WoW Forever)
            [19705] = true, [19706] = true, [19708] = true, [19709] = true, [19710] = true,
            [19711] = true, [24799] = true, [24870] = true, [25694] = true, [25941] = true,
            [1225778] = true, [1225779] = true, [1225780] = true, [1225782] = true,
            [1243969] = true, [1248406] = true, [1248420] = true, [1248421] = true,
            [1248422] = true, [1248688] = true, [1249519] = true, [1249520] = true,
            [1249521] = true, [1249523] = true, [1249907] = true, [1249926] = true,
            [1249927] = true, [1283082] = true, [1294007] = true, [1302064] = true,
            [1319310] = true,
        },
    },
}

local FIND_HERBS = 2383

-- Mittelstueck der Klammer (gerade; rechts gespiegelt) auf eine Textur legen
local function CapSlice(t, s, left)
    t:SetTexture(MEDIA .. s.tex)
    if left then t:SetTexCoord(0, 1, 0.45, 0.55) else t:SetTexCoord(1, 0, 0.45, 0.55) end
end

-- Wird von Blizzard fuer den Aura-Button aufgerufen: unsichtbares Icon + Klammer-Stueck als Deckel
local function StyleButton(button, w, left)
    button:SetSize(w, SKULL_H)
    button:SetAlpha(1)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(1, 1)
    icon:SetPoint("LEFT")
    icon:SetAlpha(0) -- Blizzard braucht ein Icon, wir zeigen keins
    icon:Show()
    local cover = button:CreateTexture(nil, "OVERLAY")
    cover:SetAllPoints(button)
    CapSlice(cover, CapStyle(), left)
    cover:Show()
    button:SetIcon(icon)
    if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
    if button.SetMouseMotionEnabled then button:SetMouseMotionEnabled(false) end
end

-- Halter auf eine Klammer legen: oben/unten wie die Totenkopf-Streifen, mittig dazwischen
local function PlaceMark(f, holder, s, pos, left)
    local size = PixelUtil and PixelUtil.SetSize or function(t, w, h) t:SetSize(w, h) end
    local point = PixelUtil and PixelUtil.SetPoint or function(t, ...) t:SetPoint(...) end
    local mid = math.floor(f:GetHeight() / 2)
    local y
    if pos == "top" then y = -(mid - SKULL_GAP / 2 - SKULL_H)
    elseif pos == "bottom" then y = -(mid + SKULL_GAP / 2)
    else y = -(mid - SKULL_H / 2) end
    size(holder, s.w, SKULL_H)
    holder:ClearAllPoints()
    if left then
        point(holder, "TOPLEFT", f, "TOPLEFT", -s.out, y)
    else
        point(holder, "TOPRIGHT", f, "TOPRIGHT", s.out, y)
    end
    CapSlice(holder.mark, s, left)
end

-- Roter Streifen in einem eigenen Halter
local function NewMarkHolder(parent)
    local holder = CreateFrame("Frame", nil, parent)
    holder.mark = holder:CreateTexture(nil, "OVERLAY")
    holder.mark:SetAllPoints()
    holder.mark:SetVertexColor(SKULL_RED[1], SKULL_RED[2], SKULL_RED[3])
    return holder
end

-- Ebene ueber der eigenen Klammer (f.caps: +5) und der Block-Klammer der Gruppe (+6)
local function NewMarkRoot(f)
    local root = CreateFrame("Frame", nil, f)
    root:SetAllPoints(f)
    root:SetFrameLevel(f:GetFrameLevel() + 8)
    return root
end

-- Welche Buffs bekommt dieser Frame? (Player und Gruppe; siehe BUFFS)
local function WantsBuff(f, def)
    if def.druid and PlayerClass() ~= "DRUID" then return false end
    if def.player then return f.key == "player" end
    return f.key == "player" or f.key:find("^party") ~= nil
end

local function CreatePartyBuffs(f)
    local s = CapStyle()
    local w = s.w or 3
    local root
    for _, def in ipairs(BUFFS) do
        if WantsBuff(f, def) then
            root = root or NewMarkRoot(f)
            root.holders = root.holders or {}
            local holder = NewMarkHolder(root)
            holder.def = def
            if s.tex then PlaceMark(f, holder, s, def.pos, def.left) end
            -- HELPFUL ohne PLAYER: Buff von jedem zaehlt; nil, wenn der Client keinen Container kennt
            holder.aura = NewHolderContainer(holder, f.unit, "slimBuff_" .. def.key, "HELPFUL",
                { includeSpellIDs = def.spells }, w, SKULL_H, function(button) StyleButton(button, w, def.left) end)
            root.holders[#root.holders + 1] = holder
        end
    end
    if not root then return end
    f.buffs = root
    f:RegisterUnitEvent("UNIT_AURA", f.unit) -- Buff an/aus -> Container neu befuellen
end

-- Testmodus: Streifen nach TEST (Container aus); sonst Container anstossen
local function RefreshPartyBuffs(f)
    local root = f.buffs
    if not root then return end
    local s = CapStyle()
    root:SetShown(s.tex ~= nil) -- ClearFrame versteckt es bei leerem Frame
    if not s.tex then return end
    local t = TEST[f.unit] or {}
    for _, holder in ipairs(root.holders) do
        -- Klammer-Form kann sich geaendert haben; im Kampf nichts an Frames verankern
        if not InCombatLockdown() then PlaceMark(f, holder, s, holder.def.pos, holder.def.left) end
        if S.testMode then
            if holder.aura then holder.aura:Hide() end
            holder.mark:SetShown(t[holder.def.key] ~= true)
        else
            holder.mark:Show()
            if holder.aura then
                holder.aura:Show()
                PokeContainer(holder.aura)
            end
        end
    end
end

------------------------------------------------------------------------
-- Kraeutersuche
------------------------------------------------------------------------
local herbFrames = {} -- Frames mit Markierung (nur Player)

local function KnowsFindHerbs()
    if IsPlayerSpell then return IsPlayerSpell(FIND_HERBS) == true end
    if IsSpellKnown then return IsSpellKnown(FIND_HERBS) == true end
    return false
end

-- Aktiv? Minimap-Verfolgung (neue und alte Form), sonst als Buff (sehr alte Clients)
local function FindHerbsActiveRaw()
    local herbName = GetSpellInfo and GetSpellInfo(FIND_HERBS)
    if not herbName and C_Spell and C_Spell.GetSpellName then herbName = C_Spell.GetSpellName(FIND_HERBS) end
    local mm = C_Minimap
    if mm and mm.GetNumTrackingTypes and mm.GetTrackingInfo then
        for i = 1, mm.GetNumTrackingTypes() do
            local a, b, c, d, e, spellID = mm.GetTrackingInfo(i)
            local name, active, id
            if type(a) == "table" then
                name, active, id = a.name, a.active, a.spellID
            else
                name, active, id = a, c, spellID
            end
            if id == FIND_HERBS or (herbName and name == herbName) then return active == true end
        end
    end
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        return C_UnitAuras.GetPlayerAuraBySpellID(FIND_HERBS) ~= nil
    end
    return false
end

local function FindHerbsActive()
    local ok, active = pcall(FindHerbsActiveRaw)
    if not ok or (issecretvalue and issecretvalue(active)) then return true end -- unklar: nicht mahnen
    return active
end

-- Nur Player-Frame; jede Klasse
local function CreateHerbMark(f)
    if f.key ~= "player" then return end
    local root = NewMarkRoot(f)
    root.holder = NewMarkHolder(root)
    f.herb = root
    herbFrames[#herbFrames + 1] = f
end

-- Nur ein-/ausblenden (Ereignisse); Lage setzt RefreshHerbMark
local function PaintHerbMark(f)
    local missing
    if S.testMode then
        local t = TEST[f.unit] or {}
        missing = t.herbs ~= true
    else
        missing = KnowsFindHerbs() and not FindHerbsActive()
    end
    f.herb.holder.mark:SetShown(missing)
end

local function RefreshHerbMark(f)
    local root = f.herb
    if not root then return end
    local s = CapStyle()
    root:SetShown(s.tex ~= nil) -- ClearFrame versteckt es bei leerem Frame
    if not s.tex then return end
    if not InCombatLockdown() then PlaceMark(f, root.holder, s, "top", true) end
    PaintHerbMark(f)
end

-- Verfolgung, Zauberbuch (Beruf gelernt/verlernt) oder Buff (alte Clients: Verfolgung als Buff)
local herbEvents = CreateFrame("Frame")
for _, e in ipairs({ "MINIMAP_UPDATE_TRACKING", "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB", "SKILL_LINES_CHANGED" }) do
    pcall(herbEvents.RegisterEvent, herbEvents, e)
end
pcall(herbEvents.RegisterUnitEvent, herbEvents, "UNIT_AURA", "player")
herbEvents:SetScript("OnEvent", function()
    for _, f in ipairs(herbFrames) do PaintHerbMark(f) end
end)

-- fuer die anderen Dateien
ns.CreatePartyBuffs = CreatePartyBuffs
ns.RefreshPartyBuffs = RefreshPartyBuffs
ns.CreateHerbMark = CreateHerbMark
ns.RefreshHerbMark = RefreshHerbMark
