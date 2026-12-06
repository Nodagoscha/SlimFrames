-- SlimFrames: Buff-Markierung an den Gruppenframes (nur fuer Druiden: Mal der Wildnis)
--   Symbol so gross wie das Klassen-Icon, aussen hinter dem Frame (Klassen-Icon davor;
--   Lage setzt PlaceMarkers).
--   Darunter liegt immer das graue, rot getoente MdW-Symbol = "fehlt". Hat das Mitglied MdW
--   (oder Gabe der Wildnis, von irgendeinem Druiden), zeichnet Blizzards AuraContainer das
--   farbige Symbol darueber. So muessen wir die Auren nie selbst lesen (im Kampf gesperrt).
--   CreatePartyBuffs(f), RefreshPartyBuffs(f); Testmodus: TEST[unit].motw

local ADDON, ns = ...
local S = ns.state
local PlayerClass, TEST = ns.PlayerClass, ns.TEST -- Core.lua
local NewHolderContainer, PokeContainer = ns.NewHolderContainer, ns.PokeContainer -- Dots.lua

local MOTW = {
    -- Mal der Wildnis, Raenge 1-9 (Rang 1 = aktuelle ID)
    [1126] = true, [5232] = true, [6756] = true, [5234] = true, [8907] = true,
    [9884] = true, [9885] = true, [26990] = true, [48469] = true,
    -- Gabe der Wildnis, Raenge 1-4
    [21849] = true, [21850] = true, [26991] = true, [48470] = true,
}
local MOTW_ICON = "Interface\\Icons\\Spell_Nature_Regeneration"
local GROUP = "slimPartyBuff"

-- Platzhalter: farbig = vorhanden (nur Testmodus), grau/rot = fehlt
local function PaintPlaceholder(icon, has)
    icon:SetDesaturated(not has)
    if has then icon:SetVertexColor(1, 1, 1) else icon:SetVertexColor(1, 0.35, 0.35) end
end

-- Wird von Blizzard fuer den Aura-Button aufgerufen: nur das Icon, deckt den Platzhalter ab
local function StyleButton(button, size)
    button:SetSize(size, size)
    button:SetAlpha(1)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:Show()
    button:SetIcon(icon)
    if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
end

-- Nur Druiden, nur Gruppenframes. Lage: PlaceMarkers (ueber ApplyMirror) nach dem Anlegen.
local function CreatePartyBuffs(f)
    if PlayerClass() ~= "DRUID" or not f.key:find("^party") then return end
    -- wie das Klassen-Icon: gleiche Groesse, ohne Rand
    local size = f.classIcon:GetWidth()
    local holder = CreateFrame("Frame", nil, f.caps)
    holder:SetSize(size, size)
    holder.icon = holder:CreateTexture(nil, "ARTWORK")
    holder.icon:SetAllPoints()
    holder.icon:SetTexture(MOTW_ICON)
    holder.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    PaintPlaceholder(holder.icon, false)
    -- HELPFUL ohne PLAYER: MdW von jedem Druiden zaehlt; nil, wenn der Client keinen Container kennt
    holder.aura = NewHolderContainer(holder, f.unit, GROUP, "HELPFUL", { includeSpellIDs = MOTW }, size, size,
        function(button) StyleButton(button, size) end)
    f.motw = holder
    f:RegisterUnitEvent("UNIT_AURA", f.unit) -- Buff an/aus -> Container neu befuellen
end

-- Testmodus: Platzhalter nach TEST (Container aus); sonst Container anstossen
local function RefreshPartyBuffs(f)
    local m = f.motw
    if not m then return end
    m:Show() -- ClearFrame versteckt es bei leerem Frame
    if S.testMode then
        if m.aura then m.aura:Hide() end
        PaintPlaceholder(m.icon, TEST[f.unit].motw == true)
        return
    end
    PaintPlaceholder(m.icon, false)
    if m.aura then
        m.aura:Show()
        PokeContainer(m.aura)
    end
end

-- fuer die anderen Dateien
ns.CreatePartyBuffs = CreatePartyBuffs
ns.RefreshPartyBuffs = RefreshPartyBuffs
