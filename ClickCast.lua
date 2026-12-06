-- SlimFrames: eigenes Klick-Casting auf Player, Ziel und Gruppe (party0-4)
--   Zwei Belegungen: Freund und Feind (angreifbare Einheit; Blizzards "harmbutton" lenkt
--   jede Taste dann auf die Feind-Attribute um, auch im Kampf). Feind zusaetzlich je
--   Form/Haltung (Baer, Katze, Kampfhaltung, Verstohlenheit ...): Makrotext mit [form:n].
--   Bindungen je Charakter (SlimFramesCharDB): Modifier (ohne/Shift/Strg/Alt) x Taste
--   (Links, Rechts, Oben vorn/hinten = Bild auf/ab, Seite vorn/hinten = Maustaste 5/4, Mitte).
--   Bild auf/ab auf einem Frame: Override-Bindings beim Ueberfahren (Secure-Wrapper, auch im Kampf).
--   Einrichten: Bar (/slim click) mit Umschalter Freund/Feind, Zeile je Taste, Spalte je Modifier;
--   Zauber, Gegenstaende, Makros hineinziehen, Rechtsklick entfernt, Herausziehen nimmt auf den Cursor.
--   Fest ohne Modifier (Felder ausgegraut): Links = Ziel, Rechts = Menue, Seite hinten = Autolaufen.
--   Feind-Belegungen starten immer den Autoangriff (/startattack vor dem Zauber, AttackMacro).
--   Ins Leere (ApplyVoid): Mitte, Seite vorn/hinten, Bild auf/ab wirken auch ohne Frame unter der
--   Maus - nur die Feind-Belegung aufs feindliche Ziel; Freund-Zauber nie.
--   Aenderungen nur ausserhalb des Kampfs (Attribute sicherer Frames).
--   SetupClickCast() nach dem Bauen der Frames, ToggleClickBar() (/slim click),
--   ToggleClickDebug() (/slim clickdebug); Spickzettel in ClickSheet.lua (nutzt die Click*-Exporte)
--
-- Inhalt (Abschnitte mit "----" markiert):
--   Tabellen    CLICK_FRAMES, MODS (Spalten), KEYS (Zeilen), Datei-Locals (CDB, header, bar, void ...)
--   Daten       SlotId, RESERVED/IsReserved, SpellSubtext/SetSpellTooltip, Cursor <-> Bindung (CursorBinding, PickupBinding)
--   Secure      EnterSnippet/WrapFrames (Hover-Bindung Bild auf/ab), Attributnamen (Suffix, AttrNames),
--               SetSlot, Feind je Form (Token, HarmSet, FormOverrides, AnyHarm, AttackMacro, HarmSlot), ApplySet
--   Ins Leere   VoidAction (Makrotext, nur Feind), ApplyVoid; danach ApplyBindings (alles anwenden, Kampf -> pending)
--   Bar         Cur/Inherited (gezeigte Belegung), Refresh*, SetClickBinding/DropCursor/VoidHint (auch
--               Spickzettel), SetBinding, Slots (Drop, Tooltip), BuildBar
--   Diagnose    /slim clickdebug: PreClick-Hook und Ereignisse im Chat
--   Start       Ereignisse (Formen, Kampfende), SetupClickCast (DB anlegen/umziehen)
--
-- Attributnamen (Beispiel Strg):
--   Maustaste    ctrl-type1 / Feind ctrl-type-harm1 (Modifier im Klick)
--   Bild auf     *type-ctrlPageUp / Feind *type-harmctrlPageUp (Modifier steckt in der Taste,
--                weil G HUB ihn beim Senden loslaesst; Bindung STRG-BILDAUF -> Taste "ctrlPageUp")
--   ins Leere    Maustaste: ctrl-type-Void5; Bild auf: *type-ctrlVoidPageUp (Button SlimFrames_VoidCast)

local ADDON, ns = ...
local FLAT, FONT, frames = ns.FLAT, ns.FONT, ns.frames -- Core.lua
local NotInCombat = ns.NotInCombat -- UnitFrame.lua

local CLICK_FRAMES = { "player", "target", "party0", "party1", "party2", "party3", "party4" }
-- prefix: Secure-Attribute; key: Vorsatz der WoW-Tastenbelegung; name: Vorsatz der eigenen Taste fuer Bild auf/ab (ctrlPageUp)
local MODS = {
    { prefix = "",       key = "",       name = "",      label = "ohne" },
    { prefix = "shift-", key = "SHIFT-", name = "shift", label = "Shift" },
    { prefix = "ctrl-",  key = "CTRL-",  name = "ctrl",  label = "Strg" },
    { prefix = "alt-",   key = "ALT-",   name = "alt",   label = "Alt" },
}
-- suffix: Endung der Secure-Attribute (type1, type-PageUp ...); bind: Taste fuer Override-Bindings
-- beim Ueberfahren eines Frames; void: Taste, die auch ins Leere wirkt (siehe ApplyVoid)
-- Reihenfolge = Zeilen in der Bar. Namen nach der Lage an der Maus (G502): "Oben" = die beiden
-- Tasten links neben der linken Maustaste (in G HUB auf Bild auf/ab gelegt), "Seite" = Daumentasten
local KEYS = {
    { key = "1", suffix = "1", label = "Links" },
    { key = "2", suffix = "2", label = "Rechts" },
    { key = "PageUp",   suffix = "-PageUp",   label = "Oben vorn", bind = "PAGEUP",   void = "PAGEUP" },
    { key = "PageDown", suffix = "-PageDown", label = "Oben hinten", bind = "PAGEDOWN", void = "PAGEDOWN" },
    { key = "5", suffix = "5", label = "Seite vorn", void = "BUTTON5" },
    { key = "4", suffix = "4", label = "Seite hinten", void = "BUTTON4" },
    { key = "3", suffix = "3", label = "Mitte",   void = "BUTTON3" },
}
local KINDS = { "spell", "item", "macro", "macrotext" } -- Attribute, die eine Bindung setzen kann
local SLOT, GAP, LABEL_W = 32, 4, 44 -- LABEL_W: Einzug der Formen-Leiste
local ROW_W, BAR_W = 76, 320           -- Breite der Tastennamen links, Breite der Bar

local CDB      -- SlimFramesCharDB: { bind = { [prefix .. key] = {kind, id, name} },
               --   forms = { [0] = Feind-Grundbelegung, [n] = Feind in Form n }, pos }
local header   -- SecureHandler fuer die Enter/Leave-Wrapper
local bar      -- Einrichtungs-Bar
local pending  -- Anwenden im Kampf verschoben
local void     -- unsichtbarer Secure-Button fuer Klicks ins Leere
local numForms = 0 -- Formen/Haltungen des Charakters (Druide, Krieger, Schurke: Verstohlenheit ...)

------------------------------------------------------------------------
-- Daten
------------------------------------------------------------------------
local function SlotId(mod, k) return mod.prefix .. k.key end

-- Fest belegt ohne Modifier (nicht belegbar): Links = Ziel, Rechts = Menue, Taste 4 = Autolaufen
local RESERVED = { ["1"] = "Ziel waehlen", ["2"] = "Menue", ["4"] = "Autolaufen" }
local function IsReserved(mod, k)
    return mod.prefix == "" and RESERVED[k.key] ~= nil
end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id))
end

-- Rang ("Rang 3") oder nil
local function SpellSubtext(id)
    local sub = C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id)
        or GetSpellSubtext and GetSpellSubtext(id)
    return type(sub) == "string" and sub ~= "" and sub or nil
end

-- Zauber-Tooltip mit Rang oben rechts (SetSpellByID zeigt ihn nicht, nur das Zauberbuch)
local function SetSpellTooltip(id)
    GameTooltip:SetSpellByID(id)
    local sub = SpellSubtext(id)
    local right = _G.GameTooltipTextRight1
    if sub and right then
        right:SetText(sub)
        right:SetTextColor(0.5, 0.5, 0.5)
        right:Show()
        GameTooltip:Show() -- Breite neu berechnen
    end
end

local function BindingIcon(b)
    if not b then return nil end
    if b.kind == "spell" then
        return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(b.id) or (GetSpellTexture and GetSpellTexture(b.id))
    elseif b.kind == "item" then
        return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(b.id) or (GetItemIcon and GetItemIcon(b.id))
    elseif b.kind == "macro" then
        local _, icon = GetMacroInfo(b.name)
        return icon
    end
end

-- Was gerade am Cursor haengt, als Bindung (nil = nichts Brauchbares)
local function CursorBinding()
    local kind, a, _, d = GetCursorInfo()
    if kind == "spell" and type(d) == "number" then
        return { kind = "spell", id = d, name = SpellName(d) }
    elseif kind == "item" and a then
        return { kind = "item", id = a }
    elseif kind == "macro" and a then
        local name = GetMacroInfo(a)
        if name then return { kind = "macro", name = name } end
    end
end

local function PickupBinding(b)
    if b.kind == "spell" then
        if C_Spell and C_Spell.PickupSpell then C_Spell.PickupSpell(b.id) elseif PickupSpell then PickupSpell(b.id) end
    elseif b.kind == "item" then
        if C_Item and C_Item.PickupItem then C_Item.PickupItem(b.id) elseif PickupItem then PickupItem(b.id) end
    elseif b.kind == "macro" then
        PickupMacro(b.name)
    end
end

------------------------------------------------------------------------
-- Secure-Attribute auf den Frames
------------------------------------------------------------------------
-- Bild auf/ab kommen von G HUB (Maustasten G7/G8): G HUB laesst gehaltene Modifier beim Senden
-- kurz los, im Klick ist also kein Modifier mehr gedrueckt. Die Tastenbelegung (STRG-BILDAUF)
-- waehlt WoW aber noch richtig. Darum jede Kombination direkt auf eine eigene Taste binden
-- ("ctrlPageUp"); die Attribute dazu tragen "*" als Vorsatz (unabhaengig vom Modifier im Klick).

-- Beim Betreten Bild auf/ab auf den Frame legen (je Modifier eine eigene Taste, nur belegte
-- Kombinationen: Attribut "slim-ctrlPageUp", gesetzt in ApplyBindings), beim Verlassen loesen
local function EnterSnippet()
    local lines = { "local name = self:GetName()" }
    for _, k in ipairs(KEYS) do
        if k.bind then
            for _, m in ipairs(MODS) do
                lines[#lines + 1] = ('if self:GetAttribute("slim-%s%s") then self:SetBindingClick(true, "%s%s", name, "%s%s") end')
                    :format(m.name, k.key, m.key, k.bind, m.name, k.key)
            end
        end
    end
    return table.concat(lines, "\n")
end

local function WrapFrames()
    if header then return end
    header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    local enter = EnterSnippet()
    for _, key in ipairs(CLICK_FRAMES) do
        local f = frames[key]
        SecureHandlerWrapScript(f, "OnEnter", header, enter)
        SecureHandlerWrapScript(f, "OnLeave", header, "self:ClearBindings()")
        SecureHandlerWrapScript(f, "OnHide", header, "self:ClearBindings()")
    end
end

-- Endung der Attribute: Freund wie die Taste (type1, type-PageUp), Feind ueber die von
-- "harmbutton" umgelenkte Taste (type-harm1, type-harmPageUp)
local function Suffix(k, harm)
    return harm and ("-harm" .. k.key) or k.suffix
end

-- Vorsatz und Endung der Attribute eines Felds; Bild auf/ab: "*" + eigene Taste je Modifier
-- (*type-ctrlPageUp, Feind *type-harmctrlPageUp), siehe EnterSnippet
local function AttrNames(mod, k, harm)
    if k.bind then return "*", "-" .. (harm and "harm" or "") .. mod.name .. k.key end
    return mod.prefix, Suffix(k, harm)
end

local function SetSlot(f, mod, k, b, harm)
    local s, suf = AttrNames(mod, k, harm)
    for _, kind in ipairs(KINDS) do f:SetAttribute(s .. kind .. suf, nil) end
    if not b then
        f:SetAttribute(s .. "type" .. suf, nil)
        return
    end
    if b.kind == "macrotext" then -- erzeugter Makrotext (Feind je Form)
        f:SetAttribute(s .. "type" .. suf, "macro")
        f:SetAttribute(s .. "macrotext" .. suf, b.text)
        return
    end
    f:SetAttribute(s .. "type" .. suf, b.kind)
    f:SetAttribute(s .. b.kind .. suf, b.kind == "macro" and b.name or b.kind == "item" and ("item:" .. b.id) or b.id)
end

-- Name fuer /use: Zauber mit Rang, Gegenstand als item:ID (Makros gehen nicht)
local function Token(b)
    if b.kind == "item" then return "item:" .. b.id end
    local name = SpellName(b.id) or b.name
    if not name then return nil end
    local sub = SpellSubtext(b.id)
    if sub then name = name .. "(" .. sub .. ")" end -- genau dieser Rang
    return name
end

-- Feind-Belegung einer Form (0 = Grundbelegung fuer alle Formen)
local function HarmSet(form)
    local t = CDB.forms[form]
    if not t then t = {}; CDB.forms[form] = t end
    return t
end

-- Eigene Feind-Belegungen einzelner Formen fuer ein Feld: { {form, token}, ... }
local function FormOverrides(id)
    local list = {}
    for i = 1, numForms do
        local b = CDB.forms[i] and CDB.forms[i][id]
        local t = b and b.kind ~= "macro" and Token(b)
        if t then list[#list + 1] = { i, t } end
    end
    return list
end

local function AnyHarm(id)
    for i = 0, numForms do
        if CDB.forms[i] and CDB.forms[i][id] then return true end
    end
    return false
end

-- Feind-Makrotext: erst Autoangriff, dann der Zauber (wie die Aktionsleiste bei Nahkampf).
-- list = { {Bedingung, Token}, ... }; /startattack mit denselben Bedingungen, damit eine Form
-- ohne Belegung auch keinen Angriff startet. nil = nichts belegt
local function AttackMacro(list)
    if #list == 0 then return nil end
    local conds, parts = {}, {}
    for i, e in ipairs(list) do
        conds[i] = "[" .. e[1] .. "]"
        parts[i] = "[" .. e[1] .. "] " .. e[2]
    end
    return "/startattack " .. table.concat(conds, "; ") .. "\n/use " .. table.concat(parts, "; ")
end

-- Feind-Feld auf dem Frame: immer Makrotext mit /startattack; eigene Form-Belegungen ueber
-- [form:n], Formen ohne eigene Belegung (und "keine Form") fallen auf die Grundbelegung zurueck.
-- Makros laufen unveraendert (nur ohne Form-Belegung, kein Autoangriff)
local function HarmSlot(id)
    local def = CDB.forms[0][id]
    local ov = FormOverrides(id)
    if #ov == 0 and def and def.kind == "macro" then return def end
    local list = {}
    for _, o in ipairs(ov) do list[#list + 1] = { "@mouseover,harm,nodead,form:" .. o[1], o[2] } end
    local t = def and def.kind ~= "macro" and Token(def)
    if t then list[#list + 1] = { "@mouseover,harm,nodead", t } end
    local text = AttackMacro(list)
    return text and { kind = "macrotext", text = text }
end

-- Eine Belegung (Freund oder Feind) auf einen Frame legen
local function ApplySet(f, set, harm)
    for _, mod in ipairs(MODS) do
        for _, k in ipairs(KEYS) do
            if IsReserved(mod, k) then
                SetSlot(f, mod, k, nil, harm)
                -- Taste 4 bleibt frei: auf dem Frame passiert nichts, ins Leere laeuft WoWs Autolaufen
                f:SetAttribute("type" .. Suffix(k, harm), k.key == "1" and "target" or k.key == "2" and "togglemenu" or nil)
            else
                local id = SlotId(mod, k)
                local b -- nicht "harm and ... or set[id]": leeres Feind-Feld ergaebe set[id] mit set = nil
                if harm then b = HarmSlot(id) else b = set[id] end
                SetSlot(f, mod, k, b, harm)
            end
        end
    end
end

------------------------------------------------------------------------
-- Ins Leere (Maus ueber keinem Frame): Mitte, Seite vorn/hinten, Bild auf/ab loesen nur die
-- Feind-Belegung aus - auf ein feindliches Ziel, mit Autoangriff (AttackMacro). Freund-Zauber
-- wirken ins Leere nie (kein Ziel oder freundliches Ziel = nichts). Feind je Form wie auf den
-- Frames ([form:n], sonst Grundbelegung).
-- Nur Kombinationen (Modifier + Taste) mit Feind-Belegung werden belegt. Ueber einem Frame gewinnt
-- dessen eigene Bindung (Mausklick geht an den Frame, Bild auf/ab ueber die Hover-Bindung mit Vorrang).
------------------------------------------------------------------------
-- Attribut ("macro" = Makroname, "macrotext") und Wert fuer eine Taste ins Leere; nil = nichts
local function VoidAction(harm, ov)
    if #ov == 0 and harm and harm.kind == "macro" then return "macro", harm.name end -- Makro zielt selbst
    local list = {}
    for _, o in ipairs(ov) do list[#list + 1] = { "@target,harm,nodead,form:" .. o[1], o[2] } end
    local h = harm and harm.kind ~= "macro" and Token(harm)
    if h then list[#list + 1] = { "@target,harm,nodead", h } end
    local text = AttackMacro(list)
    if text then return "macrotext", text end
end

local function ApplyVoid()
    if not void then
        void = CreateFrame("Button", "SlimFrames_VoidCast", UIParent, "SecureActionButtonTemplate")
        void:SetAttribute("useOnKeyDown", false) -- wie die Frames: beim Loslassen
        void:RegisterForClicks("AnyUp")
    end
    ClearOverrideBindings(void)
    for _, k in ipairs(KEYS) do
        if k.void then
            for _, mod in ipairs(MODS) do
                -- Bild auf/ab: "*" + eigene Taste je Modifier (ctrlVoidPageUp), sonst Modifier im Klick
                local pre, suf = mod.prefix, "-Void" .. k.key
                if k.bind then pre, suf = "*", "-" .. mod.name .. "Void" .. k.key end
                local id = SlotId(mod, k)
                local attr, value
                if not IsReserved(mod, k) then -- Taste 4 ohne Modifier bleibt Autolaufen
                    attr, value = VoidAction(CDB.forms[0][id], FormOverrides(id))
                end
                void:SetAttribute(pre .. "type" .. suf, attr and "macro" or nil)
                void:SetAttribute(pre .. "macro" .. suf, attr == "macro" and value or nil)
                void:SetAttribute(pre .. "macrotext" .. suf, attr == "macrotext" and value or nil)
                -- nur genau diese Kombination belegen; freie behalten ihre WoW-Belegung
                if attr then
                    SetOverrideBindingClick(void, false, mod.key .. k.void, "SlimFrames_VoidCast",
                        (k.bind and mod.name or "") .. "Void" .. k.key)
                end
            end
        end
    end
end

-- Alle Bindungen auf alle Klick-Frames legen (nur ausserhalb des Kampfs)
local function ApplyBindings()
    if InCombatLockdown() then pending = true return end
    pending = false
    WrapFrames()
    for _, key in ipairs(CLICK_FRAMES) do
        local f = frames[key]
        -- Standard aus CreateUnitFrame (Ziel/Menue mit jedem Modifier) gilt hier nicht
        f:SetAttribute("*type1", nil)
        f:SetAttribute("*type2", nil)
        -- Angreifbare Einheit: Blizzard lenkt jede Taste auf ihre Feind-Belegung um
        for _, k in ipairs(KEYS) do
            if k.bind then -- eigene Tasten je Modifier (ctrlPageUp -> harmctrlPageUp)
                for _, mod in ipairs(MODS) do
                    f:SetAttribute("*harmbutton-" .. mod.name .. k.key, "harm" .. mod.name .. k.key)
                end
            else
                f:SetAttribute("*harmbutton" .. k.suffix, "harm" .. k.key)
            end
        end
        ApplySet(f, CDB.bind, false)
        ApplySet(f, nil, true)
        -- Bild auf/ab beim Ueberfahren nur in Kombinationen abfangen, auf denen etwas liegt
        -- (Freund oder Feind); freie behalten ihre WoW-Belegung (z.B. Chat blaettern)
        for _, k in ipairs(KEYS) do
            if k.bind then
                for _, mod in ipairs(MODS) do
                    local id = SlotId(mod, k)
                    f:SetAttribute("slim-" .. mod.name .. k.key, (CDB.bind[id] ~= nil or AnyHarm(id)) or nil)
                end
            end
        end
    end
    ApplyVoid()
end

------------------------------------------------------------------------
-- Bar zum Einrichten
------------------------------------------------------------------------
-- Belegung, die die Bar gerade zeigt (Freund, Feind-Grundbelegung oder Feind in einer Form)
local function Cur()
    return bar.harm and HarmSet(bar.form) or CDB.bind
end

-- In einer Form ohne eigene Belegung: geerbte Grundbelegung (blass gezeigt)
local function Inherited(id)
    if bar.harm and bar.form > 0 and not Cur()[id] then return CDB.forms[0][id] end
end

local function RefreshSlot(slot)
    local b = Cur()[slot.id]
    local inh = Inherited(slot.id)
    local icon = BindingIcon(b or inh)
    slot.icon:SetTexture(icon or nil)
    slot.icon:SetShown(icon ~= nil)
    local off = IsReserved(slot.mod, slot.k)
    slot.icon:SetDesaturated(off or inh ~= nil)
    slot.icon:SetAlpha(inh and 0.45 or 1)
    slot:SetAlpha(off and 0.35 or 1)
end

-- Formen-Leiste: "Alle" + ein Symbol je Form; nur fuer Feind nutzbar (bei Freund ausgegraut)
local function FormInfo(i)
    local icon, _, _, spellID = GetShapeshiftFormInfo(i)
    return icon, type(spellID) == "number" and SpellName(spellID) or ("Form " .. i)
end

local function RefreshForms()
    if bar.form > numForms then bar.form = 0 end
    for i, btn in pairs(bar.forms) do
        local exists = i <= numForms
        btn:SetShown(exists) -- nur Formen, die der Charakter hat
        if exists then
            if i > 0 then btn.icon:SetTexture((FormInfo(i))) end
            local sel = bar.harm and i == bar.form
            btn.bg:SetColorTexture(sel and 1 or 0, sel and 0.82 or 0, 0, 1)
            btn:SetAlpha(bar.harm and 1 or 0.35)
        end
    end
end

local function RefreshBar()
    if not bar then return end
    for _, slot in ipairs(bar.slots) do RefreshSlot(slot) end
    RefreshForms()
    for _, tab in ipairs(bar.tabs) do
        local on = tab.harm == bar.harm
        tab.bg:SetColorTexture(on and 0.25 or 0.1, on and 0.25 or 0.1, on and 0.28 or 0.12, 1)
        tab.text:SetTextColor(unpack(on and tab.color or { 0.6, 0.6, 0.6 }))
    end
end

-- Belegung eines Felds setzen/leeren (b = nil); harm: Feind in form (0 = alle Formen).
-- Gemeinsam fuer Bar und Spickzettel; im Kampf gesperrt
local function SetClickBinding(harm, form, id, b)
    if not NotInCombat() then return false end
    if harm then HarmSet(form)[id] = b else CDB.bind[id] = b end
    ApplyBindings()
    RefreshBar()
    ns.RefreshClickSheet() -- ClickSheet.lua (spaeter geladen)
    ns.RefreshHealMark() -- HealMark.lua (Rang von Heilende Beruehrung)
    return true
end

local function SetBinding(slot, b)
    return SetClickBinding(bar.harm, bar.form, slot.id, b)
end

-- Was am Cursor haengt auf ein Feld legen; die alte eigene Belegung (old) kommt auf den
-- Cursor (Tauschen wie auf der Aktionsleiste). Gemeinsam fuer Bar und Spickzettel
local function DropCursor(harm, form, id, old)
    local b = CursorBinding()
    if not b then
        if GetCursorInfo() then print("|cffffd200SlimFrames:|r Nur Zauber, Gegenstaende und Makros.") end
        return
    end
    if SetClickBinding(harm, form, id, b) then
        ClearCursor()
        if old then PickupBinding(old) end
    end
end

-- Tooltip-Zeile: welche normale WoW-Belegung eine Feind-Belegung ins Leere ersetzt (nil = keine)
local function VoidHint(mod, k, id)
    if not k.void or IsReserved(mod, k) then return nil end
    local action = GetBindingAction(mod.key .. k.void)
    if not action or action == "" then return nil end
    local name = _G["BINDING_NAME_" .. action] or action
    return (AnyHarm(id) and "Ersetzt ins Leere: " or "Ersetzt nach dem Belegen ins Leere: ") .. name
end

local function DropOnSlot(slot)
    if IsReserved(slot.mod, slot.k) then return end
    DropCursor(bar.harm, bar.form, slot.id, Cur()[slot.id])
end

local function SlotOnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local b = Cur()[self.id] or Inherited(self.id)
    if b and b.kind == "spell" then SetSpellTooltip(b.id)
    elseif b and b.kind == "item" then GameTooltip:SetItemByID(b.id)
    elseif b then GameTooltip:SetText(b.name) GameTooltip:AddLine("Makro", 1, 1, 1)
    else GameTooltip:SetText(self.mod.label .. " + " .. self.k.label) end
    GameTooltip:AddLine(not bar.harm and "Freund" or bar.form == 0 and "Feind, alle Formen"
        or ("Feind in " .. select(2, FormInfo(bar.form))), 0.6, 0.6, 0.6)
    -- ins Leere ersetzt eine Feind-Belegung die normale WoW-Belegung der Kombination (Freund nie)
    local void = bar.harm and VoidHint(self.mod, self.k, self.id)
    if void then GameTooltip:AddLine(void, 1, 0.82, 0) end
    if Inherited(self.id) then GameTooltip:AddLine("Geerbt aus \"Alle\" - hineinziehen belegt nur diese Form", 0.6, 0.6, 0.6) end
    if IsReserved(self.mod, self.k) then
        GameTooltip:AddLine("Fest: " .. RESERVED[self.k.key], 1, 0.3, 0.3)
    else
        GameTooltip:AddLine("Hineinziehen = belegen, Rechtsklick = leeren", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

local function CreateSlot(parent, mod, k, x, y)
    local slot = CreateFrame("Button", nil, parent)
    slot:SetSize(SLOT, SLOT)
    slot:SetPoint("TOPLEFT", x, y)
    slot.mod, slot.k, slot.id = mod, k, SlotId(mod, k)
    local bg = slot:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.8)
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetPoint("TOPLEFT", 1, -1); slot.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    slot:SetHighlightTexture(FLAT)
    slot:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.15)
    slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    slot:RegisterForDrag("LeftButton")
    slot:SetScript("OnReceiveDrag", DropOnSlot)
    slot:SetScript("OnClick", function(self, button)
        if GetCursorInfo() then DropOnSlot(self)
        elseif button == "RightButton" and not IsReserved(self.mod, self.k) then SetBinding(self, nil) end
    end)
    slot:SetScript("OnDragStart", function(self)
        local b = Cur()[self.id]
        if not b or IsReserved(self.mod, self.k) then return end
        if SetBinding(self, nil) then PickupBinding(b) end
    end)
    slot:SetScript("OnEnter", SlotOnEnter)
    slot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return slot
end

local function Label(parent, text, size)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT, size or 10, "")
    fs:SetText(text)
    return fs
end

local function BuildBar()
    local w = BAR_W
    local h = 76 + #KEYS * (SLOT + GAP) + 40
    bar = CreateFrame("Frame", "SlimFrames_ClickBar", UIParent, "BackdropTemplate")
    bar:SetSize(w, h)
    bar:SetFrameStrata("DIALOG")
    bar:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    bar:SetBackdropColor(0.05, 0.05, 0.07, 0.92)
    bar:SetBackdropBorderColor(0, 0, 0, 1)
    bar:SetMovable(true); bar:EnableMouse(true); bar:SetClampedToScreen(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", bar.StartMoving)
    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        CDB.pos = { p, rp, x, y }
    end)
    local pos = CDB.pos
    if pos then bar:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else bar:SetPoint("CENTER", 0, 120) end
    tinsert(UISpecialFrames, "SlimFrames_ClickBar") -- Escape schliesst

    local title = Label(bar, "Klick-Zauber", 12)
    title:SetPoint("TOPLEFT", 8, -8)
    local close = CreateFrame("Button", nil, bar, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    -- Umschalter Freund/Feind: beide Belegungen gelten gleichzeitig, die Bar zeigt eine davon
    bar.harm = false
    bar.tabs = {}
    for i, def in ipairs({ { harm = false, label = "Freund", color = { 0.4, 1, 0.4 } },
                           { harm = true,  label = "Feind",  color = { 1, 0.35, 0.35 } } }) do
        local tab = CreateFrame("Button", nil, bar)
        tab:SetSize(56, 18)
        tab:SetPoint("TOPLEFT", 104 + (i - 1) * 60, -6)
        tab.harm, tab.color = def.harm, def.color
        tab.bg = tab:CreateTexture(nil, "BACKGROUND")
        tab.bg:SetAllPoints()
        tab.text = Label(tab, def.label, 11)
        tab.text:SetPoint("CENTER")
        tab:SetScript("OnClick", function(self)
            bar.harm = self.harm
            RefreshBar()
        end)
        bar.tabs[i] = tab
    end

    -- Formen: Feind-Belegung je Form; "Alle" gilt in jeder Form ohne eigene Belegung
    bar.form = 0
    bar.forms = {}
    local formLabel = Label(bar, "Form", 11)
    formLabel:SetPoint("TOPLEFT", 8, -34)
    for i = 0, 9 do
        local btn = CreateFrame("Button", nil, bar)
        btn:SetSize(i == 0 and 36 or 22, 22)
        btn:SetPoint("TOPLEFT", LABEL_W + (i == 0 and 0 or 40 + (i - 1) * 26), -30)
        btn.bg = btn:CreateTexture(nil, "BACKGROUND")
        btn.bg:SetAllPoints()
        if i == 0 then
            local inner = btn:CreateTexture(nil, "BORDER")
            inner:SetPoint("TOPLEFT", 1, -1); inner:SetPoint("BOTTOMRIGHT", -1, 1)
            inner:SetColorTexture(0.12, 0.12, 0.14, 1)
            local t = Label(btn, "Alle", 11)
            t:SetPoint("CENTER")
        else
            btn.icon = btn:CreateTexture(nil, "ARTWORK")
            btn.icon:SetPoint("TOPLEFT", 1, -1); btn.icon:SetPoint("BOTTOMRIGHT", -1, 1)
            btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        btn:SetScript("OnClick", function()
            if not bar.harm then return end
            bar.form = i
            RefreshBar()
        end)
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(i == 0 and "Alle Formen" or select(2, FormInfo(i)))
            GameTooltip:AddLine(bar.harm and (i == 0 and "Grundbelegung, gilt in jeder Form ohne eigene Belegung"
                or "Eigene Feind-Belegung in dieser Form") or "Nur fuer die Feind-Belegung", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        bar.forms[i] = btn
    end

    -- Raster: Zeilen = Tasten, Spalten = Modifier; als Block mittig
    bar.slots = {}
    local x0 = math.floor((w - ROW_W - #MODS * (SLOT + GAP) + GAP) / 2)
    for c, mod in ipairs(MODS) do
        local fs = Label(bar, mod.label, 11)
        fs:SetPoint("BOTTOM", bar, "TOPLEFT", x0 + ROW_W + (c - 1) * (SLOT + GAP) + SLOT / 2, -68)
    end
    for r, k in ipairs(KEYS) do
        local y = -72 - (r - 1) * (SLOT + GAP)
        local fs = Label(bar, k.label, 11)
        fs:SetPoint("LEFT", bar, "TOPLEFT", x0, y - SLOT / 2)
        for c, mod in ipairs(MODS) do
            bar.slots[#bar.slots + 1] = CreateSlot(bar, mod, k, x0 + ROW_W + (c - 1) * (SLOT + GAP), y)
        end
    end

    local hint = Label(bar, "Fest ohne Modifier: Links = Ziel, Rechts = Menue, Seite hinten = Autolaufen", 10)
    hint:SetPoint("BOTTOMLEFT", 8, 8)
    hint:SetWidth(w - 16)
    hint:SetJustifyH("LEFT")
    hint:SetTextColor(0.6, 0.6, 0.6)

    bar:SetScript("OnShow", RefreshBar)
    bar:Hide()
end

local function ToggleClickBar()
    if not bar then return end
    bar:SetShown(not bar:IsShown())
end

------------------------------------------------------------------------
-- Diagnose
------------------------------------------------------------------------
-- /slim clickdebug: bei jedem Klick auf Klick-Frames und ins Leere im Chat zeigen,
-- welche Taste mit welchem Modifier ankommt und was Blizzard daraus aufloest
local debugOn, debugHooked = false, false
local debugEv = CreateFrame("Frame")
local function Dbg(text) print("|cffffd200SlimFrames:|r " .. text) end

local function DebugClick(self, button, down)
    if not debugOn then return end
    local suffix = SecureButton_GetButtonSuffix and SecureButton_GetButtonSuffix(button) or "?"
    local mods = (IsShiftKeyDown() and "Shift " or "") .. (IsControlKeyDown() and "Strg " or "") .. (IsAltKeyDown() and "Alt " or "")
    local raw = {}
    for _, m in ipairs(MODS) do -- Maustasten: je Modifier; Bild auf/ab: Taste traegt den Modifier (ctrlPageUp)
        local t = self:GetAttribute(m.prefix .. "type" .. suffix)
        if t then raw[#raw + 1] = (m.prefix == "" and "ohne" or m.prefix) .. "=" .. t end
    end
    local star = self:GetAttribute("*type" .. suffix)
    if star then raw[#raw + 1] = "*=" .. star end
    Dbg(("Klick %s %s %s | gedrueckt: %s| belegt: %s"):format(self:GetName() or "?", tostring(button),
        down and "runter" or "hoch", mods ~= "" and mods or "nichts ",
        #raw > 0 and table.concat(raw, " ") or "-"))
end

debugEv:SetScript("OnEvent", function(_, event, a, b, c)
    if event == "MODIFIER_STATE_CHANGED" then
        Dbg(("Modifier %s %s"):format(tostring(a), b == 1 and "gedrueckt" or "losgelassen"))
    else -- UNIT_SPELLCAST_START/SUCCEEDED: unit, castGUID, spellID (pcall: evtl. secret)
        local ok, name = pcall(SpellName, c)
        Dbg((event == "UNIT_SPELLCAST_START" and "Zauber beginnt: " or "Zauber gewirkt: ") .. tostring(ok and name or c))
    end
end)

local function ToggleClickDebug()
    debugOn = not debugOn
    if debugOn and not debugHooked then
        debugHooked = true
        for _, key in ipairs(CLICK_FRAMES) do frames[key]:HookScript("PreClick", DebugClick) end
        if void then void:HookScript("PreClick", DebugClick) end
    end
    if debugOn then
        debugEv:RegisterEvent("MODIFIER_STATE_CHANGED")
        debugEv:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
        debugEv:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    else
        debugEv:UnregisterAllEvents()
    end
    Dbg("Klick-Diagnose " .. (debugOn and "an." or "aus."))
end

------------------------------------------------------------------------
-- Start
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
    if event == "UPDATE_SHAPESHIFT_FORMS" then
        local n = GetNumShapeshiftForms() or 0
        if n ~= numForms then -- neue Form gelernt
            numForms = n
            ApplyBindings()
        end
    end
    if event == "PLAYER_REGEN_ENABLED" and pending then ApplyBindings() end
    if bar and bar:IsShown() then RefreshBar() end -- Icons von Makros/Gegenstaenden nachladen
end)

local function SetupClickCast()
    SlimFramesCharDB = SlimFramesCharDB or {}
    CDB = SlimFramesCharDB
    CDB.bind = CDB.bind or {} -- Freund (und alles, was weder Freund noch Feind ist)
    -- Feind (angreifbare Einheit): [0] = alle Formen, [n] = Form n; alte Feind-Tabelle uebernehmen
    CDB.forms = CDB.forms or { [0] = CDB.harm or {} }
    CDB.forms[0] = CDB.forms[0] or {}
    CDB.harm = nil
    CDB.normal = nil -- alter Schalter "Normale Klicks" (jetzt immer fest)
    numForms = GetNumShapeshiftForms() or 0
    BuildBar()
    ApplyBindings()
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:RegisterEvent("UPDATE_MACROS")
    ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    ev:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
end

local function ClickDB() return CDB end -- erst nach SetupClickCast gesetzt

-- fuer die anderen Dateien
ns.ClickMods = MODS
ns.ClickKeys = KEYS
ns.ClickSlotId = SlotId
ns.ClickIsReserved = IsReserved
ns.ClickReserved = RESERVED
ns.ClickBindingIcon = BindingIcon
ns.ClickSpellName = SpellName
ns.ClickSetSpellTooltip = SetSpellTooltip
ns.SetClickBinding = SetClickBinding
ns.ClickDropCursor = DropCursor
ns.ClickPickupBinding = PickupBinding
ns.ClickVoidHint = VoidHint
ns.ClickDB = ClickDB
ns.SetupClickCast = SetupClickCast
ns.ToggleClickBar = ToggleClickBar
ns.ToggleClickDebug = ToggleClickDebug
