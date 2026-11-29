-- SlimFrames: Klassenleisten im Player-Frame: Blitzschlagschild, Jaeger-Aspekt, Dornen

local ADDON, ns = ...
local MANA_COLOR, PP_H, TEST = ns.MANA_COLOR, ns.PP_H, ns.TEST -- Core.lua
local barBgs, ShadeBarBg = ns.barBgs, ns.ShadeBarBg -- Media.lua
local CreateNativeDots, CreateTestDots = ns.CreateNativeDots, ns.CreateTestDots -- Dots.lua
local ApplyMirror, IsMirrored = ns.ApplyMirror, ns.IsMirrored -- Layout.lua

-- Klassen mit oberem Balken im Player-Frame. Der Aufbau steckt im do-Block, damit seine Locals
-- nicht gegen Luas Grenze von 200 Locals im Hauptteil zaehlen.
local TOP_BAR = {}
do
-- Schamane: Blitzschlagschild als Balken im Player-Frame ueber der Health (wie der Manabalken
-- darunter: gleiche Dicke, 1 px Fuge, von der Klammer umschlossen). Der Platz dafuer (f.topExtra)
-- wird schon in CreateUnitFrame reserviert.
-- Blizzards includeSpellIDs greift bei HELPFUL auf mir selbst (unterstuetzbare Einheit).
local LIGHTNING_SHIELD = {
    [192106] = true,                                          -- aktuelle ID
    [324] = true, [325] = true, [905] = true, [945] = true,   -- aeltere Raenge
    [8134] = true, [10431] = true, [10432] = true, [25469] = true,
    [25472] = true, [49280] = true, [49281] = true,
}
local LIGHTNING_ICON = "Interface\\Icons\\Spell_Nature_LightningShield"

-- Jaeger: oberer Balken zeigt den aktiven Aspekt, Farbe je Aspekt (voller Balken, Aspekte laufen nicht ab)
local HUNTER_ASPECTS = {
    { -- Falke (inkl. Drachenfalke): blau
        { [13165] = true, [14318] = true, [14319] = true, [14320] = true, [14321] = true,
          [14322] = true, [25296] = true, [27044] = true, [61846] = true, [61847] = true },
        { 0.25, 0.50, 0.95 },
    },
    { -- Gepard: gelb
        { [5118] = true, [186257] = true },
        { 0.95, 0.80, 0.15 },
    },
    { -- Affe: braun
        { [13163] = true },
        { 0.55, 0.36, 0.18 },
    },
}
local HAWK_ICON = "Interface\\Icons\\Spell_Nature_RavenForm"

-- Gemeinsamer Aufbau fuer den oberen Balken im Player-Frame (Platz reserviert CreateUnitFrame)
local function CreateTopBar(f, testIcon, testValue)
    f.dotFilter = "HELPFUL|PLAYER"
    f.dotMax = 1
    f.dotNoIcon = true
    f.dotInline = true
    f.dotH = PP_H
    -- leerer Balken-Hintergrund, solange nichts aktiv ist (ueber f.bg, unter den Balken)
    f.shieldBg = f:CreateTexture(nil, "BORDER")
    f.shieldBg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    f.shieldBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    f.shieldBg:SetHeight(PP_H)
    f.shieldBg.slimRole = "top"
    ShadeBarBg(f.shieldBg)
    barBgs[#barBgs + 1] = f.shieldBg
    f:RegisterUnitEvent("UNIT_AURA", "player") -- Aura an/aus -> Container neu befuellen
    TEST.player.dots = { { testIcon, testValue } } -- Testmodus
    CreateTestDots(f, 1)
    f.dotMirrored = IsMirrored(f)
    CreateNativeDots(f)
    ApplyMirror(f)
end

local function CreateShieldBar(f)
    f.dotCandidates = { includeSpellIDs = LIGHTNING_SHIELD }
    f.dotColor = MANA_COLOR -- gleich wie der Manabalken darunter
    CreateTopBar(f, LIGHTNING_ICON, 0.80)
end

local function CreateAspectBar(f)
    f.dotStatic = true
    f.dotGroups = {}
    for i, a in ipairs(HUNTER_ASPECTS) do
        f.dotGroups[i] = { { includeSpellIDs = a[1] }, a[2] }
    end
    f.dotColor = HUNTER_ASPECTS[1][2] -- Testmodus: Falke
    CreateTopBar(f, HAWK_ICON, 1)
end

-- Druide: Dornen als Balken mit Restlaufzeit (wie der Blitzschlagschild)
local THORNS = {
    [467] = true, [782] = true, [1075] = true, [8914] = true,  -- Raenge
    [9756] = true, [9910] = true, [26992] = true, [53307] = true,
    [305497] = true,                                           -- aktuelle ID (PvP-Talent)
}
local THORNS_ICON = "Interface\\Icons\\Spell_Nature_Thorns"
local THORNS_COLOR = { 0.45, 0.70, 0.20 } -- dorniges Gruen

local function CreateThornsBar(f)
    f.dotCandidates = { includeSpellIDs = THORNS }
    f.dotColor = THORNS_COLOR
    CreateTopBar(f, THORNS_ICON, 0.80)
end

TOP_BAR.SHAMAN = CreateShieldBar
TOP_BAR.HUNTER = CreateAspectBar
TOP_BAR.DRUID = CreateThornsBar

end

-- fuer die anderen Dateien
ns.TOP_BAR = TOP_BAR
