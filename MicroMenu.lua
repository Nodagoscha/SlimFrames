-- SlimFrames: Mikromenue-Skin

local ADDON, ns = ...
local S = ns.state
local DB = ns.DB -- Core.lua
local MEDIA = ns.MEDIA -- Media.lua

------------------------------------------------------------------------
-- Mikromenue-Skin (Charakter, Talente, ...): jeder Knopf wird eine dunkle abgerundete Kachel
-- mit eigenem flachem Symbol in Silber; Mouseover: gelber Rand, Symbol weiss.
-- Die Knoepfe bleiben Blizzards (bzw. Bartenders) - nur ihre Grafik wird ausgeblendet.
------------------------------------------------------------------------
-- Knopf -> eigenes Symbol (Media\Micro<Name>.tga); unbekannte Knoepfe bekommen einen Punkt
local MICRO_ICONS = {
    CharacterMicroButton = "Charakter", ProfessionMicroButton = "Berufe",
    SpellbookMicroButton = "Buch", PlayerSpellsMicroButton = "Talente", TalentMicroButton = "Talente",
    AchievementMicroButton = "Schild", LegacyMicroButton = "Schild", QuestLogMicroButton = "Quest",
    GuildMicroButton = "Gilde", SocialsMicroButton = "Gilde", LFDMicroButton = "Gruppe", LFGMicroButton = "Gruppe",
    PVPMicroButton = "Schild", CollectionsMicroButton = "Sammlung", EJMicroButton = "Buch",
    HousingMicroButton = "Punkt", WorldMapMicroButton = "Punkt",
    HelpMicroButton = "Hilfe", StoreMicroButton = "Shop", MainMenuMicroButton = "Menue",
}
local MICRO_ORDER = {
    "CharacterMicroButton", "ProfessionMicroButton", "PlayerSpellsMicroButton", "SpellbookMicroButton",
    "TalentMicroButton", "AchievementMicroButton", "LegacyMicroButton", "QuestLogMicroButton",
    "HousingMicroButton", "SocialsMicroButton", "GuildMicroButton", "PVPMicroButton", "LFGMicroButton",
    "LFDMicroButton", "CollectionsMicroButton", "EJMicroButton", "WorldMapMicroButton",
    "HelpMicroButton", "StoreMicroButton", "MainMenuMicroButton",
}
local MICRO = {}
MICRO.SILVER = { 0.86, 0.87, 0.91 }
MICRO.TILE   = { 0.10, 0.11, 0.13, 0.95 }
MICRO.EDGE   = { 0.26, 0.28, 0.32 }
MICRO.HOVER  = { 0.85, 0.82, 0.40 }
local microHooked = false

local function MicroButtons()
    local list = {}
    for _, n in ipairs(MICRO_ORDER) do
        local b = _G[n]
        if b and b.GetRegions then list[#list + 1] = b end
    end
    return list
end

-- Blizzard-Grafik eines Knopfs (auch Unterelemente: Portrait, Hinweis-Raute, Ping-Balken)
-- unsichtbar bzw. wieder sichtbar machen; unsere eigene Kachel bleibt unberuehrt
local function BlizzardArt(owner, b, alpha)
    for _, r in ipairs({ owner:GetRegions() }) do
        if r.SetAlpha then r:SetAlpha(alpha) end
    end
    for _, c in ipairs({ owner:GetChildren() }) do
        if c ~= b.slimTile then BlizzardArt(c, b, alpha) end
    end
end

local function PaintMicroTile(b)
    local t = b.slimTile
    local hover = b.slimHover and b:IsEnabled() -- eigener Zustand: IsMouseOver ist bei sich ueberlappenden Knoepfen noch wahr
    local edge = hover and MICRO.HOVER or MICRO.EDGE
    t.edge:SetVertexColor(edge[1], edge[2], edge[3])
    if hover then t.icon:SetVertexColor(1, 1, 1)
    else t.icon:SetVertexColor(MICRO.SILVER[1], MICRO.SILVER[2], MICRO.SILVER[3]) end
    t.icon:SetAlpha(b:IsEnabled() and 1 or 0.4) -- gesperrter Knopf (z.B. Gilde ohne Gilde): blass
end

-- Kachel quadratisch und mittig im Knopf (Blizzard-Knoepfe sind hoeher als breit)
local function SizeMicroTile(b)
    local w, h = b:GetSize()
    local s = math.floor(math.min(w, h) - 2 + 0.5)
    if s < 8 then s = 8 end
    b.slimTile:SetSize(s, s)
    b.slimTile.icon:SetSize(math.floor(s * 0.64 + 0.5), math.floor(s * 0.64 + 0.5))
end

local function CreateMicroTile(b, name)
    local t = CreateFrame("Frame", nil, b)
    t:SetPoint("CENTER")
    t:SetFrameLevel(b:GetFrameLevel() + 5)
    t.fill = t:CreateTexture(nil, "BACKGROUND")
    t.fill:SetAllPoints(); t.fill:SetTexture(MEDIA .. "KachelFlaeche")
    t.fill:SetVertexColor(MICRO.TILE[1], MICRO.TILE[2], MICRO.TILE[3], MICRO.TILE[4])
    t.edge = t:CreateTexture(nil, "BORDER")
    t.edge:SetAllPoints(); t.edge:SetTexture(MEDIA .. "KachelRand")
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetPoint("CENTER")
    t.icon:SetTexture(MEDIA .. "Micro" .. (MICRO_ICONS[name] or "Punkt"))
    t:EnableMouse(false) -- Klicks gehen an Blizzards Knopf
    b.slimTile = t
    SizeMicroTile(b)
    b:HookScript("OnSizeChanged", function(self) if self.slimTile then SizeMicroTile(self) end end)
    b:HookScript("OnEnter", function(self) self.slimHover = true; if DB.microSkin ~= false then PaintMicroTile(self) end end)
    b:HookScript("OnLeave", function(self) self.slimHover = false; if DB.microSkin ~= false then PaintMicroTile(self) end end)
end

local function SkinMicroButton(b, on)
    if b.slimTile then b.slimTile:SetShown(on) end
    BlizzardArt(b, b, on and 0 or 1)
    if on and b.slimTile then PaintMicroTile(b) end
end

local function ApplyMicroSkin()
    if InCombatLockdown() then S.microPending = true return end
    local on = DB.microSkin ~= false
    for _, b in ipairs(MicroButtons()) do
        local name = b:GetName()
        if on and not b.slimTile then CreateMicroTile(b, name) end
        SkinMicroButton(b, on)
        -- Blizzard setzt die Grafik bei Updates neu (z.B. "Neues entdeckt", Portrait): wieder ausblenden
        if not microHooked then
            for _, fn in ipairs({ "SetNormalAtlas", "SetPushedAtlas", "SetDisabledAtlas", "SetHighlightAtlas",
                                  "SetNormalTexture", "SetPushedTexture", "SetEnabled", "Enable", "Disable" }) do
                if b[fn] then
                    hooksecurefunc(b, fn, function(self)
                        if DB.microSkin ~= false and self.slimTile then SkinMicroButton(self, true) end
                    end)
                end
            end
        end
    end
    microHooked = true
end

local function SetMicroSkinOption(v)
    DB.microSkin = v
    ApplyMicroSkin()
end

-- fuer die anderen Dateien
ns.ApplyMicroSkin = ApplyMicroSkin
ns.SetMicroSkinOption = SetMicroSkinOption
