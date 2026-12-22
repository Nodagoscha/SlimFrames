-- SlimFrames: Entfluchen (Gift, Fluch, Magie, Krankheit - je nachdem, was die Klasse kann)
--   Felder: rechts neben Player und Gruppe je Entfluchen-Zauber der Klasse ein quadratisches Feld
--   (Frame-Hoehe; Druide: Fluch, Gift). Liegt auf der Einheit ein Debuff, den genau dieses Feld
--   entfernt, leuchtet es in der Farbe der Art mit dem Debuff-Icon auf; Linksklick wirkt den Zauber
--   auf diese Einheit (sicherer Button, Attribute nur ausserhalb des Kampfs).
--   Erkennen: Blizzards AuraContainer je Feld, Filter "HARMFUL|RAID" (= von mir bannbar) plus
--   candidateFilters.includeDispelTypes (nur die Arten des Felds, wie KDecurse). Die Auren selbst
--   duerfen wir im Kampf nicht lesen; Blizzard zeichnet das Aufleuchten.
--   Option "Entfluchen-Felder immer" (DB.dispelBoxesAlways): an = dunkel mit Zauber-Icon sichtbar,
--   aus = nur sichtbar, solange sie leuchten (klickbar bleiben sie immer).
--   Immer dieselben Felder: noch nicht gelernte Zauber = Feld ausgegraut, ohne Wirkung.
--   Gespiegelter Frame (Klassen-Icon rechts): Felder links.
--   Groesse: Frame-Hoehe x Faktor (DB.dispelScale, Regler "Entfluchen-Icons" wie am Spickzettel; BoxSize).
--   Aendern nur ausserhalb des Kampfs (sichere Buttons): SetDispelScale -> ResizeBoxes. Das Leuchten
--   haengt am Feld (bzw. an der Icon-Flaeche des Masque-Skins) und waechst darum mit.
--   Abstand zwischen den Feldern: Regler "Entfluchen-Abstand" -1 .. 5 px (DB.dispelGap; Standard 2, mit Masque 4).
--   CreateDispel(f) -> f.dispel (Liste der Felder), RefreshDispel(f), HasDispel(), GetDispelScale/SetDispelScale,
--   GetDispelGap/SetDispelGap;
--   Testmodus: TEST[unit].dispel (erstes Feld leuchtet)
--   Masque (optional): Gruppe "SlimFrames > Entfluchen-Felder" zeichnet den Rahmen statt des duennen
--   farbigen Rands; das Leuchten (Farbe + Debuff-Icon) fuellt dann nur die Icon-Flaeche des Skins,
--   der Skin-Rahmen bleibt darum sichtbar. Option "immer" aus: Skin-Rahmen unsichtbar (wie der Rand).

local ADDON, ns = ...
local S = ns.state
local DB, PlayerClass, TEST = ns.DB, ns.PlayerClass, ns.TEST -- Core.lua
local CapStyle = ns.CapStyle -- Media.lua
local NewHolderContainer, PokeContainer = ns.NewHolderContainer, ns.PokeContainer -- Dots.lua

-- Farben der Arten (heller als Blizzards DebuffTypeColor, damit sie neben den Balken auffallen)
local TYPE_COLOR = {
    Curse   = { 0.75, 0.30, 1.00 },
    Poison  = { 0.20, 0.85, 0.20 },
    Magic   = { 0.25, 0.60, 1.00 },
    Disease = { 0.80, 0.55, 0.15 },
}

-- Je Klasse ein Feld je Entfluchen-Zauber, in dieser Reihenfolge. ids: Alternativen, der erste
-- bekannte gewinnt (Vergiftung aufheben vor Vergiftung heilen); Name ohne Rang = hoechster Rang.
-- types: Arten, bei denen das Feld aufleuchtet; color: Farbe des Felds
local SLOTS = {
    DRUID   = { { ids = { 2782 },       types = { Curse = true },  color = "Curse" },   -- Fluch aufheben
                { ids = { 2893, 8946 }, types = { Poison = true }, color = "Poison" } }, -- Vergiftung aufheben / heilen
    PRIEST  = { { ids = { 527 },        types = { Magic = true },  color = "Magic" },   -- Magiebannung
                { ids = { 552, 528 },   types = { Disease = true }, color = "Disease" } }, -- Krankheit aufheben / heilen
    PALADIN = { { ids = { 4987, 1152 }, types = { Magic = true, Poison = true, Disease = true }, color = "Magic" } }, -- Reinigung des Glaubens / Laeutern
    SHAMAN  = { { ids = { 51886, 526 }, types = { Poison = true, Curse = true }, color = "Poison" }, -- Geistreinigung (WotLK) / Vergiftung heilen
                { ids = { 2870 },       types = { Disease = true }, color = "Disease" } }, -- Krankheit heilen
    MAGE    = { { ids = { 475 },        types = { Curse = true },  color = "Curse" } },  -- Geringen Fluch aufheben
}

local FILTER = "HARMFUL|RAID"
local GAP = 2     -- Standard-Abstand zwischen den Feldern (mit Masque groesser, siehe unten; Regler: DB.dispelGap)
local OUT = 4     -- Abstand von der Klammer
local TEST_ICON = "Interface\\Icons\\Spell_Shadow_CurseOfTounges"

-- Masque (optional), Skin waehlt man in /masque
local LibStub = _G.LibStub
local MSQ = LibStub and LibStub("Masque", true)
local msqGroup = MSQ and MSQ:Group(ADDON, "Entfluchen-Felder")
if msqGroup then GAP = 4 end -- Skin-Rahmen ragen oft ueber das Feld hinaus: sonst ueberlappen sie

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id))
end

local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    return GetSpellTexture and GetSpellTexture(id)
end

-- Namen aller gelernten Zauber im Zauberbuch (ohne "FutureSpell")
local function BookNames()
    local names = {}
    local function add(id)
        local n = type(id) == "number" and SpellName(id)
        if n then names[n] = true end
    end
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local bank = Enum.SpellBookSpellBank.Player
        local SPELL = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
        for t = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local line = C_SpellBook.GetSpellBookSkillLineInfo(t)
            if line then
                for i = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                    local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    if info and (not SPELL or info.itemType == SPELL) then add(info.spellID) end
                end
            end
        end
    elseif GetNumSpellTabs then
        for t = 1, GetNumSpellTabs() do
            local _, _, offset, num = GetSpellTabInfo(t)
            for i = offset + 1, offset + num do
                local kind, id = GetSpellBookItemInfo(i, BOOKTYPE_SPELL or "spell")
                if kind == "SPELL" then add(id) end
            end
        end
    end
    return names
end

-- Gelernt? Erst die genaue ID, dann der Name im eigenen Zauberbuch (anderer Rang).
-- Nicht ueber GetSpellInfo(Name): das liefert im neuen Client auch ungelernte Zauber.
local function Known(id, book)
    if IsPlayerSpell then
        local ok, v = pcall(IsPlayerSpell, id)
        if ok and v then return true end
    end
    if IsSpellKnown then
        local ok, v = pcall(IsSpellKnown, id)
        if ok and v then return true end
    end
    local name = SpellName(id)
    return name ~= nil and book[name] == true
end

-- Bekannter Zauber eines Felds (ID) oder nil
local function SlotSpell(slot, book)
    book = book or BookNames()
    for _, id in ipairs(slot.ids) do
        if Known(id, book) then return id end
    end
end

------------------------------------------------------------------------
-- Felder
------------------------------------------------------------------------
local boxFrames = {} -- Frames mit Feldern (Zauber neu setzen nach dem Lernen)
local pending       -- Zauber im Kampf gelernt: nach dem Kampf setzen

-- Rahmen (1 px) aus vier Streifen
local function AddEdges(parent, layer, col, a)
    local edges = {}
    local function edge(p1, p2, w, h)
        local t = parent:CreateTexture(nil, layer)
        t:SetColorTexture(col[1], col[2], col[3], a)
        t:SetPoint(p1); t:SetPoint(p2)
        if w then t:SetWidth(w) else t:SetHeight(h) end
        edges[#edges + 1] = t
    end
    edge("TOPLEFT", "TOPRIGHT", nil, 1)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
    edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
    return edges
end

-- Leuchtendes Feld: volle Farbe, Debuff-Icon mit 2 px Rand. Fuer Blizzards Aura-Button und den
-- Testmodus; gibt die Icon-Textur zurueck. area: Flaeche (mit Masque die Icon-Flaeche des Skins), sonst parent
local function BuildLit(parent, col, area)
    local fill = parent:CreateTexture(nil, "ARTWORK", nil, 1)
    fill:SetAllPoints(area or parent)
    fill:SetColorTexture(col[1], col[2], col[3], 1)
    local icon = parent:CreateTexture(nil, "ARTWORK", nil, 2)
    icon:SetPoint("TOPLEFT", fill, 2, -2)
    icon:SetPoint("BOTTOMRIGHT", fill, -2, 2)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return icon
end

-- Masque-Rahmen eines Felds sichtbar/unsichtbar (Option "immer")
local function MsqShown(box, on)
    if not msqGroup then return end
    for _, get in ipairs({ "GetNormal", "GetBackdrop", "GetGloss", "GetShadow" }) do
        local r = MSQ[get] and MSQ[get](MSQ, box)
        if r then r:SetAlpha(on and 1 or 0) end
    end
end

-- Wird von Blizzard fuer den Aura-Button aufgerufen
local function StyleButton(button, box, col, area)
    button:SetSize(box:GetWidth(), box:GetHeight())
    button:SetAlpha(1)
    local icon = BuildLit(button, col, area)
    icon:Show()
    button:SetIcon(icon)
    -- Klicks und Tooltip gehoeren dem sicheren Feld darunter
    if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
    if button.SetMouseMotionEnabled then button:SetMouseMotionEnabled(false) end
end

-- Zauber-Tooltip beim Ueberfahren (nicht gelernt: Name grau)
local function BoxEnter(box)
    GameTooltip:SetOwner(box, "ANCHOR_RIGHT")
    local id = SlotSpell(box.slot)
    if id then
        GameTooltip:SetSpellByID(id)
    else
        GameTooltip:SetText(SpellName(box.slot.ids[#box.slot.ids]) or "?", 0.5, 0.5, 0.5)
        GameTooltip:AddLine("Noch nicht gelernt", 0.5, 0.5, 0.5)
    end
    GameTooltip:Show()
end

local function NewBox(f, slot, index, size)
    local col = TYPE_COLOR[slot.color]
    local box = CreateFrame("Button", nil, f, "SecureActionButtonTemplate")
    box:SetSize(size, size)
    box:SetFrameLevel(f:GetFrameLevel() + 3)
    box:SetAttribute("useOnKeyDown", false) -- sonst verwirft der Button das Loslassen (CVar ActionButtonUseKeyDown)
    box:RegisterForClicks("AnyUp")
    box:SetAttribute("unit", f.unit)
    box.slot, box.index = slot, index
    -- dunkler Grund mit Zauber-Icon (Option "immer") und duennem Rand in der Farbe der Art
    box.bg = box:CreateTexture(nil, "BACKGROUND")
    box.bg:SetAllPoints(box)
    box.bg:SetColorTexture(0, 0, 0, 0.65)
    box.icon = box:CreateTexture(nil, "BORDER")
    box.icon:SetPoint("TOPLEFT", 2, -2)
    box.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    box.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    box.icon:SetDesaturated(true)
    box.edges = AddEdges(box, "BORDER", col, 0.6)
    -- Testmodus: eigenes Leuchten
    box.test = CreateFrame("Frame", nil, box)
    box.test:SetAllPoints(box)
    -- Leuchten am Feld (mit Masque nur auf der Icon-Flaeche des Skins): waechst mit der Feldgroesse
    local area = msqGroup and box.icon or box
    BuildLit(box.test, col, area):SetTexture(TEST_ICON)
    box.test:Hide()
    -- Blizzard laesst das Feld aufleuchten; nil, wenn der Client keinen Container kennt
    box.aura = NewHolderContainer(box, f.unit, "slimDispel" .. index, FILTER,
        { includeDispelTypes = slot.types }, size, size, function(button) StyleButton(button, box, col, area) end)
    if box.aura then
        box.aura:SetFrameLevel(box:GetFrameLevel() + 2)
        if box.aura.EnableMouse then pcall(box.aura.EnableMouse, box.aura, false) end
    end
    box:SetScript("OnEnter", BoxEnter)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Masque legt Icon-Flaeche und Rahmen nach dem Skin fest; der duenne farbige Rand entfaellt dann
    if msqGroup then msqGroup:AddButton(box, { Icon = box.icon }) end
    return box
end

-- Zauber der Felder setzen (nur ausserhalb des Kampfs): bekannt = Linksklick wirkt ihn auf die Einheit
local function ApplySpells(f)
    local book = BookNames()
    for _, box in ipairs(f.dispel) do
        local id = SlotSpell(box.slot, book)
        local name = id and SpellName(id)
        box:SetAttribute("*type1", name and "spell" or nil)
        box:SetAttribute("*spell1", name)
        box.known = name ~= nil
        box.icon:SetTexture(SpellIcon(id or box.slot.ids[#box.slot.ids]))
    end
end

-- Abstand zwischen den Feldern in px (Regler "Entfluchen-Abstand", -1 .. 5; negativ = Rahmen ueberlappen)
local function GetDispelGap() return DB.dispelGap or GAP end

-- Lage: rechts neben dem Frame hinter der Klammer, gespiegelt links (nur ausserhalb des Kampfs)
local function PlaceBoxes(f)
    local out = (CapStyle().out or 0) + OUT
    for i, box in ipairs(f.dispel) do
        local x = out + (i - 1) * (box:GetWidth() + GetDispelGap())
        box:ClearAllPoints()
        if f.mirrored then
            box:SetPoint("RIGHT", f, "LEFT", -x, 0)
        else
            box:SetPoint("LEFT", f, "RIGHT", x, 0)
        end
    end
end

-- Feldgroesse: Frame-Hoehe x Faktor (Regler "Entfluchen-Icons")
local function GetDispelScale() return DB.dispelScale or 1 end
local function BoxSize(f)
    return math.max(1, math.floor(f:GetHeight() * GetDispelScale() + 0.5))
end

-- Neue Groesse fuer alle Felder eines Frames (nur ausserhalb des Kampfs): Feld, Blizzards
-- Container-Raster, Lage; Masque richtet sich danach neu aus
local function ResizeBoxes(f)
    local size = BoxSize(f)
    for i, box in ipairs(f.dispel) do
        box:SetSize(size, size)
        local c = box.aura
        if c and c.SetAuraGroupLayout then
            pcall(c.SetAuraGroupLayout, c, "slimDispel" .. i,
                { elementWidth = size, elementHeight = size, elementSpacing = 0, lineSpacing = 0 })
            if c.SetFlowLayoutMaximumLineSize then pcall(c.SetFlowLayoutMaximumLineSize, c, size) end
            PokeContainer(c)
        end
    end
    PlaceBoxes(f)
end

-- Nur Klassen mit Entfluchen, nur Player und Gruppe
local function CreateDispel(f)
    local slots = SLOTS[PlayerClass()]
    if not slots or not (f.key == "player" or f.key:find("^party")) then return end
    if InCombatLockdown() then return end -- sichere Buttons nur ausserhalb des Kampfs anlegen
    local size = BoxSize(f)
    f.dispel = {}
    for i, slot in ipairs(slots) do f.dispel[i] = NewBox(f, slot, i, size) end
    ApplySpells(f)
    PlaceBoxes(f)
    boxFrames[#boxFrames + 1] = f
    f:RegisterUnitEvent("UNIT_AURA", f.unit) -- Debuff an/aus -> Container neu befuellen
end

-- Grund sichtbar (Option "immer") und Leuchten: Testmodus nach TEST (Container aus), sonst Container anstossen
local function RefreshDispel(f)
    if not f.dispel then return end
    if not InCombatLockdown() then PlaceBoxes(f) end -- Klammer-Form/Spiegeln koennen sich geaendert haben
    local always = DB.dispelBoxesAlways ~= false
    local t = TEST[f.unit] or {}
    for i, box in ipairs(f.dispel) do
        box.bg:SetShown(always)
        box.icon:SetShown(always)
        box.icon:SetAlpha(box.known and 0.5 or 0.15) -- nicht gelernt: ausgegraut
        for _, e in ipairs(box.edges) do e:SetShown(always and not msqGroup) end
        MsqShown(box, always)
        if S.testMode then
            if box.aura then box.aura:Hide() end
            box.test:SetShown(i == 1 and t.dispel == true)
        else
            box.test:Hide()
            if box.aura then
                box.aura:Show()
                PokeContainer(box.aura)
            end
        end
    end
end

-- Neuer Zauber gelernt: Felder neu belegen (im Kampf: danach)
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "LEARNED_SPELL_IN_TAB")
pcall(ev.RegisterEvent, ev, "SPELLS_CHANGED") -- neuer Client; auch nach dem Login
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and not pending then return end
    if InCombatLockdown() then pending = true return end
    pending = false
    for _, f in ipairs(boxFrames) do
        ApplySpells(f)
        RefreshDispel(f)
    end
end)

-- neuer Skin in /masque macht den Rahmen wieder sichtbar: danach Option "immer" erneut anwenden
if msqGroup then
    msqGroup:RegisterCallback(function()
        C_Timer.After(0, function() for _, f in ipairs(boxFrames) do RefreshDispel(f) end end)
    end)
end

-- Regler "Entfluchen-Icons" (Config.lua): Faktor 0.1 .. 2; im Kampf gesperrt (ohne Meldung je Schritt)
local function SetDispelScale(v)
    if InCombatLockdown() then return end
    DB.dispelScale = v ~= 1 and v or nil
    for _, f in ipairs(boxFrames) do ResizeBoxes(f) end
    if msqGroup then msqGroup:ReSkin() end
    for _, f in ipairs(boxFrames) do RefreshDispel(f) end -- Masque-Rahmen nach Option "immer"
end

local function SetDispelGap(v)
    if InCombatLockdown() then return end
    DB.dispelGap = v ~= GAP and v or nil
    for _, f in ipairs(boxFrames) do PlaceBoxes(f) end
end

-- Hat meine Klasse Entfluchen-Zauber? (Optionen sonst ausgegraut)
local function HasDispel() return SLOTS[PlayerClass()] ~= nil end

-- fuer die anderen Dateien
ns.HasDispel = HasDispel
ns.CreateDispel = CreateDispel
ns.RefreshDispel = RefreshDispel
ns.GetDispelScale = GetDispelScale
ns.SetDispelScale = SetDispelScale
ns.GetDispelGap = GetDispelGap
ns.SetDispelGap = SetDispelGap
