-- SlimFrames: Klassenleiste im Player-Frame (oberer Balken ueber der Health)
--   Schamane: Blitzschlagschild (laeuft ab), Druide: Dornen (laeuft ab),
--   Jaeger: aktiver Aspekt (voller Balken, Farbe je Aspekt).
--   HasClassBar() -> Platz reservieren (CreateUnitFrame), CreateClassBar(f) -> nach dem Login anlegen.
--   Ohne aktive Aura bleibt der leere, dunkle Balken stehen. Blizzards includeSpellIDs greift
--   bei HELPFUL auf mir selbst (unterstuetzbare Einheit).

local ADDON, ns = ...
local MANA_COLOR, PlayerClass, PP_H, TEST = ns.MANA_COLOR, ns.PlayerClass, ns.PP_H, ns.TEST -- Core.lua
local AddTopBarBg = ns.AddTopBarBg -- Media.lua
local CreateAuraBars = ns.CreateAuraBars -- Layout.lua

local LIGHTNING_SHIELD = {
    [192106] = true,                                          -- aktuelle ID
    [324] = true, [325] = true, [905] = true, [945] = true,   -- aeltere Raenge
    [8134] = true, [10431] = true, [10432] = true, [25469] = true,
    [25472] = true, [49280] = true, [49281] = true,
}

local THORNS = {
    [467] = true, [782] = true, [1075] = true, [8914] = true,  -- Raenge
    [9756] = true, [9910] = true, [26992] = true, [53307] = true,
    [305497] = true,                                           -- aktuelle ID (PvP-Talent)
}

-- { Zauber-IDs, Farbe } je Aspekt
local HUNTER_ASPECTS = {
    { -- Falke (inkl. Drachenfalke): blau
        { [13165] = true, [14318] = true, [14319] = true, [14320] = true, [14321] = true,
          [14322] = true, [25296] = true, [27044] = true, [61846] = true, [61847] = true },
        { 0.25, 0.50, 0.95 },
    },
    { { [5118] = true, [186257] = true }, { 0.95, 0.80, 0.15 } }, -- Gepard: gelb
    { { [13163] = true }, { 0.55, 0.36, 0.18 } },                 -- Affe: braun
}

-- spells: Zauber-IDs (eine Gruppe) oder groups: { { IDs, Farbe }, ... } (je Gruppe ein Container)
-- static: Aura ohne Laufzeit -> voller Balken; test: Icon und Wert fuer den Testmodus
local CLASS_BARS = {
    SHAMAN = { spells = LIGHTNING_SHIELD, color = MANA_COLOR, -- gleich wie der Manabalken darunter
               test = { "Interface\\Icons\\Spell_Nature_LightningShield", 0.80 } },
    DRUID  = { spells = THORNS, color = { 0.45, 0.70, 0.20 }, -- dorniges Gruen
               test = { "Interface\\Icons\\Spell_Nature_Thorns", 0.80 } },
    HUNTER = { groups = HUNTER_ASPECTS, static = true, color = HUNTER_ASPECTS[1][2], -- Testmodus: Falke
               test = { "Interface\\Icons\\Spell_Nature_RavenForm", 1 } },
}

local function PlayerClassBar()
    return CLASS_BARS[PlayerClass()]
end

local function HasClassBar()
    return PlayerClassBar() ~= nil
end

local function CreateClassBar(f)
    local def = PlayerClassBar()
    if not def then return end
    f.dotFilter = "HELPFUL|PLAYER"
    f.dotMax = 1
    f.dotNoIcon = true
    f.dotInline = true
    f.dotH = PP_H
    f.dotStatic = def.static
    f.dotColor = def.color
    if def.groups then
        f.dotGroups = {}
        for i, g in ipairs(def.groups) do f.dotGroups[i] = { { includeSpellIDs = g[1] }, g[2] } end
    else
        f.dotCandidates = { includeSpellIDs = def.spells }
    end
    AddTopBarBg(f) -- leerer Balken, solange die Aura nicht aktiv ist
    f:RegisterUnitEvent("UNIT_AURA", "player") -- Aura an/aus -> Container neu befuellen
    TEST.player.dots = { def.test }
    CreateAuraBars(f, 1)
end

-- fuer die anderen Dateien
ns.HasClassBar = HasClassBar
ns.CreateClassBar = CreateClassBar
