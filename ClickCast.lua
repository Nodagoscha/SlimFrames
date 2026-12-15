-- SlimFrames: eigenes Klick-Casting auf Player, Ziel und Gruppe (party0-4)
--   Zwei Belegungen: Freund und Feind (angreifbare Einheit; Blizzards "harmbutton" lenkt
--   jede Taste dann auf die Feind-Attribute um, auch im Kampf). Feind zusaetzlich je
--   Form/Haltung (Baer, Katze, Kampfhaltung, Verstohlenheit ...): Makrotext mit [form:n], die
--   Normalgestalt mit [noform]. Keine Vererbung: in einer Form gilt nur, was dort belegt ist.
--   Reise-, Wasser- und Fluggestalt haben keine eigene Belegung: dort gilt die Normalgestalt (HarmForm).
--   Bindungen je Charakter (SlimFramesCharDB): Modifier (ohne/Shift/Strg/Alt) x Taste
--   (Links, Rechts, Oben vorn/hinten = Bild auf/ab, Seite vorn/hinten = Maustaste 5/4, Mitte).
--   Bild auf/ab auf einem Frame: Override-Bindings beim Ueberfahren (Secure-Wrapper, auch im Kampf).
--   Einrichten im Spickzettel (ClickSheet.lua, /slim spick): Zauber, Gegenstaende, Makros hineinziehen,
--   Rechtsklick entfernt, Herausziehen nimmt auf den Cursor.
--   Fest ohne Modifier (Felder ausgegraut): Links = Ziel, Rechts = Menue, Seite hinten = Autolaufen.
--   Autoangriff nur bei Nahkampffaehigkeiten (/startattack nach dem Zauber, MeleeSpell; wie die
--   Aktionsleiste, auch ohne genug Wut), sonst nur der Zauber (HarmMacro).
--   Ins Leere (ApplyVoid): Mitte, Seite vorn/hinten, Bild auf/ab wirken auch ohne Frame unter der
--   Maus - nur die Feind-Belegung aufs feindliche Ziel; Freund-Zauber nie.
--   Loest ein Klick ins Leere nichts aus: rote Meldung mit Grund (VoidFeedback).
--   Feind-Zauber ohne Reichweite (Wutanfall, Tigerfuror ...) wirken auch ohne Gegner/Ziel (SelfSpell).
--   Kein Selbstzauber: Einheit ausser Reichweite = nichts passiert (autoSelfCast waehrend des Klicks aus,
--   Freund-Zauber als Makrotext mit /stopspelltarget gegen den Zauber am Mauszeiger, FriendSlot).
--   Aenderungen nur ausserhalb des Kampfs (Attribute sicherer Frames).
--   SetupClickCast() nach dem Bauen der Frames,
--   ToggleClickDebug() (/slim clickdebug); Spickzettel in ClickSheet.lua (nutzt die Click*-Exporte)
--
-- Inhalt (Abschnitte mit "----" markiert):
--   Tabellen    CLICK_FRAMES, MODS (Spalten), KEYS (Zeilen), Datei-Locals (CDB, header, void ...)
--   Daten       SlotId, RESERVED/IsReserved, SpellSubtext/SetSpellTooltip, Cursor <-> Bindung (CursorBinding, PickupBinding)
--   Secure      EnterSnippet/WrapFrames (Hover-Bindung Bild auf/ab), Attributnamen (Suffix, AttrNames),
--               SetSlot, Feind je Form (Token, HarmSet, SelfSpell, IsCastForm/HarmForm, FormOverrides, AnyHarm, MeleeSpell, Entry, HarmMacro, NoForm, HarmList, HarmSlot), ApplySet
--   Ins Leere   VoidAction (Makrotext, nur Feind), VoidFeedback (Meldung ohne Treffer), ApplyVoid; danach ApplyBindings (alles anwenden, Kampf -> pending)
--   Spickzettel SheetAction (was ein Klick aufs Feld wirkt; vor ApplyBindings)
--   Belegen     SetClickBinding, DropCursor (fuer den Spickzettel)
--   Diagnose    /slim clickdebug: PreClick-Hook (DebugResolve: Form, Feind-Umlenkung, was das Makro waehlt),
--               Fehlermeldungen, Formwechsel und Zauber im Chat
--   Start       Ereignisse (Formen, Kampfende), SetupClickCast (DB anlegen/umziehen)
--
-- Attributnamen (Beispiel Strg):
--   Maustaste    ctrl-type1 / Feind ctrl-type-harm1 (Modifier im Klick)
--   Bild auf     *type-ctrlPageUp / Feind *type-harmctrlPageUp (Modifier steckt in der Taste,
--                weil G HUB ihn beim Senden loslaesst; Bindung STRG-BILDAUF -> Taste "ctrlPageUp")
--   ins Leere    jede Taste: *type-ctrlVoid5, *type-ctrlVoidPageUp (Modifier in der Taste wie bei Bild auf;
--                Button SlimFrames_VoidCast, Bindung STRG-BUTTON5 -> Taste "ctrlVoid5")

local ADDON, ns = ...
local frames = ns.frames -- Core.lua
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
-- Reihenfolge = Zeilen im Spickzettel. Namen nach der Lage an der Maus (G502): "Oben" = die beiden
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

local CDB      -- SlimFramesCharDB: { bind = { [prefix .. key] = {kind, id, name} },
               --   forms = { [0] = Feind in Normalgestalt, [n] = Feind in Form n }, Spickzettel: sheet* }
local header   -- SecureHandler fuer die Enter/Leave-Wrapper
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

-- Kein Selbstzauber beim Klick auf einen Frame: ist die Einheit ausser Reichweite (oder sonst
-- ungueltig), wuerde WoW mit "Automatisch selbst zaubern" (CVar autoSelfCast) den Zauber auf mich
-- lenken. Nur fuer die Dauer des Klicks abschalten, danach den alten Wert zurueck (Aktionsleisten
-- behalten ihr Verhalten). Bild auf/ab laufen ueber SetBindingClick und damit ebenfalls hier durch.
-- Ohne Selbstzauber haengt WoW den Zauber bei ungueltiger Einheit an den Mauszeiger (Zielauswahl);
-- das bricht /stopspelltarget im Freund-Makrotext ab (FriendSlot; SpellStopTargeting ist geschuetzt).
local savedSelfCast
local function NoSelfCastPre()
    local ok, v = pcall(GetCVar, "autoSelfCast")
    if ok and v and v ~= "0" then
        savedSelfCast = v
        pcall(SetCVar, "autoSelfCast", "0")
    end
end
local function NoSelfCastPost()
    if savedSelfCast then
        pcall(SetCVar, "autoSelfCast", savedSelfCast)
        savedSelfCast = nil
    end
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
        f:HookScript("PreClick", NoSelfCastPre)
        f:HookScript("PostClick", NoSelfCastPost)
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

-- Feind-Belegung einer Form (0 = Normalgestalt)
local function HarmSet(form)
    local t = CDB.forms[form]
    if not t then t = {}; CDB.forms[form] = t end
    return t
end

-- Zauber ohne Reichweite (Wutanfall, Demoralisierendes Gebruell, Tigerfuror ...) brauchen kein Ziel: sie wirken
-- auch ohne Gegner unter der Maus bzw. ohne feindliches Ziel
local function SelfSpell(b)
    if b.kind ~= "spell" then return false end
    local ok, has
    if C_Spell and C_Spell.SpellHasRange then ok, has = pcall(C_Spell.SpellHasRange, b.id)
    elseif SpellHasRange then ok, has = pcall(SpellHasRange, SpellName(b.id) or "") end
    return ok and (has == false or has == 0) -- nil (unbekannt) = wie bisher mit Ziel
end

-- Formen ohne eigene Feind-Belegung: Reise-, Wasser- und Fluggestalt gelten als Normalgestalt
-- (Spickzettel zeigt dort die Normalgestalt, NoForm schliesst sie ein)
local CAST_FORMS = { [783] = true, [1066] = true, [33943] = true, [40120] = true }
local function IsCastForm(i)
    local _, _, _, spellID = GetShapeshiftFormInfo(i)
    return spellID ~= nil and CAST_FORMS[spellID] == true
end

-- Form, deren Feind-Belegung gerade gilt (0 = Normalgestalt, auch in Reise-/Wassergestalt)
local function HarmForm()
    local form = GetShapeshiftForm() or 0
    if form > 0 and IsCastForm(form) then return 0 end
    return form
end

-- Eigene Feind-Belegungen einzelner Formen fuer ein Feld: { {form, Belegung, token}, ... }
local function FormOverrides(id)
    local list = {}
    for i = 1, numForms do
        local b = not IsCastForm(i) and CDB.forms[i] and CDB.forms[i][id]
        local t = b and b.kind ~= "macro" and Token(b)
        if t then list[#list + 1] = { i, b, t } end
    end
    return list
end

local function AnyHarm(id)
    for i = 0, numForms do
        if (i == 0 or not IsCastForm(i)) and CDB.forms[i] and CDB.forms[i][id] then return true end
    end
    return false
end

-- Nahkampffaehigkeit (Zermalmen, Klaue, Heldenhafter Stoss ...): Reichweite hoechstens 5 m.
-- Die Aktionsleiste startet bei ihnen den Autoangriff schon beim Druecken, auch ohne genug Wut;
-- ein Makro mit /use nicht -> dafuer /startattack (HarmMacro). Fernkampf (Gezielter Schuss,
-- Mal des Jaegers, Zorn ...) und Zauber ohne Reichweite nie.
local function MeleeSpell(b)
    if b.kind ~= "spell" or SelfSpell(b) then return false end
    local ok, maxRange
    if C_Spell and C_Spell.GetSpellInfo then
        ok, maxRange = pcall(function() return C_Spell.GetSpellInfo(b.id).maxRange end)
    elseif GetSpellInfo then
        ok, maxRange = pcall(function() return (select(6, GetSpellInfo(b.id))) end)
    end
    return ok and type(maxRange) == "number" and maxRange <= 5
end

-- Eintrag fuer HarmMacro: unit = "@mouseover"/"@target", form = "form:n", "noform" oder "".
-- use: /use-Teil mit Bedingung (feindliche Einheit + Form; Zauber ohne Reichweite nur die Form,
-- SelfSpell); attack: Bedingung fuer /startattack, nur bei Nahkampffaehigkeiten (MeleeSpell)
local function Entry(unit, form, b, t)
    local foe = unit .. ",harm,nodead" .. (form ~= "" and ("," .. form) or "")
    return { use = "[" .. (SelfSpell(b) and form or foe) .. "] " .. t,
             attack = MeleeSpell(b) and ("[" .. foe .. "]") or nil }
end

-- Feind-Makrotext: /use, danach /startattack fuer die Nahkampffaehigkeiten (je Eintrag mit seiner
-- Form, damit eine andere Form keinen Angriff startet). list = { Entry, ... }; nil = nichts belegt
local function HarmMacro(list)
    if #list == 0 then return nil end
    local uses, attacks = {}, {}
    for i, e in ipairs(list) do
        uses[i] = e.use
        if e.attack then attacks[#attacks + 1] = e.attack end
    end
    local text = "/use " .. table.concat(uses, "; ")
    if #attacks > 0 then text = text .. "\n/startattack " .. table.concat(attacks, "; ") end
    return text
end

-- Bedingung fuer die Normalgestalt: noform, sobald der Charakter Formen hat (keine Vererbung
-- in die Formen); ohne Formen gilt sie immer (""). Reise-/Wassergestalt zaehlen zur Normalgestalt:
-- noform:1/3 = in keiner der Formen mit eigener Belegung
local function NoForm()
    local own = {}
    for i = 1, numForms do
        if not IsCastForm(i) then own[#own + 1] = i end
    end
    if #own == 0 then return "" end
    if #own == numForms then return "noform" end
    return "noform:" .. table.concat(own, "/")
end

-- Liste fuer HarmMacro aus Form-Belegungen (ov) und Normalgestalt (def)
local function HarmList(unit, ov, def)
    local list = {}
    for _, o in ipairs(ov) do list[#list + 1] = Entry(unit, "form:" .. o[1], o[2], o[3]) end
    local t = def and def.kind ~= "macro" and Token(def)
    if t then list[#list + 1] = Entry(unit, NoForm(), def, t) end
    return list
end

-- Feind-Feld auf dem Frame: immer Makrotext; Form-Belegungen ueber [form:n],
-- die Normalgestalt ueber [noform]. Eine Form ohne eigene Belegung tut nichts.
-- Ausnahme Makros: laufen unveraendert (nur ohne Form-Belegung) und lassen sich
-- nicht auf eine Form beschraenken - ein Makro in der Normalgestalt wirkt deshalb in jeder Form
local function HarmSlot(id)
    local def = CDB.forms[0][id]
    local ov = FormOverrides(id)
    if #ov == 0 and def and def.kind == "macro" then return def end
    local text = HarmMacro(HarmList("@mouseover", ov, def))
    return text and { kind = "macrotext", text = text }
end

-- Freund-Feld auf dem Frame: Zauber und Gegenstaende als Makrotext auf die Einheit unter der Maus,
-- danach /stopspelltarget - ist sie ausser Reichweite, haengt der Zauber sonst am Mauszeiger
-- (Selbstzauber ist beim Klick aus, siehe NoSelfCastPre). Makros laufen unveraendert.
local function FriendSlot(b)
    if not b or b.kind == "macro" then return b end
    local t = Token(b)
    if not t then return b end
    return { kind = "macrotext", text = "/use [@mouseover] " .. t .. "\n/stopspelltarget" }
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
                if harm then b = HarmSlot(id) else b = FriendSlot(set[id]) end
                SetSlot(f, mod, k, b, harm)
            end
        end
    end
end

------------------------------------------------------------------------
-- Ins Leere (Maus ueber keinem Frame): Mitte, Seite vorn/hinten, Bild auf/ab loesen nur die
-- Feind-Belegung aus - auf ein feindliches Ziel (HarmMacro). Freund-Zauber
-- wirken ins Leere nie (kein Ziel oder freundliches Ziel = nichts). Feind je Form wie auf den
-- Frames ([form:n], Normalgestalt [noform]).
-- Nur Kombinationen (Modifier + Taste) mit Feind-Belegung werden belegt. Ueber einem Frame gewinnt
-- dessen eigene Bindung (Mausklick geht an den Frame, Bild auf/ab ueber die Hover-Bindung mit Vorrang).
------------------------------------------------------------------------
-- Attribut ("macro" = Makroname, "macrotext") und Wert fuer eine Taste ins Leere; nil = nichts
local function VoidAction(harm, ov)
    if #ov == 0 and harm and harm.kind == "macro" then return "macro", harm.name end -- Makro zielt selbst
    local text = HarmMacro(HarmList("@target", ov, harm))
    if text then return "macrotext", text end
end

-- Rueckmeldung, wenn ein Klick ins Leere nichts ausloest (/use waehlt nichts): rote Meldung wie
-- Blizzards Fehler, mit Grund. Makros (Name) zielen selbst -> keine Meldung. PostClick, nicht sicher
-- noetig; alles in pcall (Einheiten-Abfragen koennten secret values liefern)
local function VoidFeedback(self, button)
    pcall(function()
        if SecureButton_GetModifiedAttribute(self, "type", button) ~= "macro" then return end
        local mt = SecureButton_GetModifiedAttribute(self, "macrotext", button)
        local rest = mt and mt:match("^/use%s+([^\n]*)")
        if not rest or SecureCmdOptionParse(rest) ~= nil then return end
        local why = "In dieser Form nicht belegt"
        if not UnitExists("target") then why = "Kein Ziel"
        elseif UnitIsDeadOrGhost("target") then why = "Ziel ist tot"
        elseif not UnitCanAttack("player", "target") then why = "Kein feindliches Ziel" end
        UIErrorsFrame:AddMessage(why, 1, 0.1, 0.1, 1)
    end)
end

local function ApplyVoid()
    if not void then
        void = CreateFrame("Button", "SlimFrames_VoidCast", UIParent, "SecureActionButtonTemplate")
        void:SetAttribute("useOnKeyDown", false) -- wie die Frames: beim Loslassen
        void:RegisterForClicks("AnyUp")
        void:HookScript("PostClick", VoidFeedback)
    end
    ClearOverrideBindings(void)
    for _, k in ipairs(KEYS) do
        if k.void then
            for _, mod in ipairs(MODS) do
                -- "*" + eigene Taste je Modifier (ctrlVoid5, ctrlVoidPageUp): der Modifier steckt in der
                -- Tastenbelegung, die WoW waehlt; beim Klick selbst ist er oft schon weg (G HUB)
                local btn = mod.name .. "Void" .. k.key
                local pre, suf = "*", "-" .. btn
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
                    SetOverrideBindingClick(void, false, mod.key .. k.void, "SlimFrames_VoidCast", btn)
                end
            end
        end
    end
end

-- Klick auf ein Feld im Spickzettel (ClickSheet.lua): was der Feld-Button ausloest -> Attribut
-- ("macro" = Makroname, "macrotext"), Wert; nil = nichts. Feind wie ins Leere (feindliches Ziel,
-- je Form ueber [form:n]/[noform], wirkt also auch nach Formwechsel im Kampf); Freund wie die
-- Aktionsleiste (/use ohne Einheit: freundliches Ziel, sonst Selbstzauber nach WoW-Einstellung)
local function SheetAction(harm, id)
    if harm then return VoidAction(CDB.forms[0][id], FormOverrides(id)) end
    local b = CDB.bind[id]
    if not b then return nil end
    if b.kind == "macro" then return "macro", b.name end
    local t = Token(b)
    if t then return "macrotext", "/use " .. t end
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
-- Belegen (fuer den Spickzettel, ClickSheet.lua)
------------------------------------------------------------------------
-- Belegung eines Felds setzen/leeren (b = nil); harm: Feind in form (0 = Normalgestalt).
-- Im Kampf gesperrt
local function SetClickBinding(harm, form, id, b)
    if not NotInCombat() then return false end
    if harm then HarmSet(form)[id] = b else CDB.bind[id] = b end
    ApplyBindings()
    ns.RefreshClickSheet() -- ClickSheet.lua (spaeter geladen)
    ns.RefreshHealMark() -- HealMark.lua (Rang von Heilende Beruehrung)
    return true
end

-- Was am Cursor haengt auf ein Feld legen; die alte eigene Belegung (old) kommt auf den
-- Cursor (Tauschen wie auf der Aktionsleiste)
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

------------------------------------------------------------------------
-- Diagnose
------------------------------------------------------------------------
-- /slim clickdebug: bei jedem Klick auf Klick-Frames und ins Leere im Chat zeigen,
-- welche Taste mit welchem Modifier ankommt und was Blizzard daraus aufloest
local debugOn, debugHooked = false, false
local debugEv = CreateFrame("Frame")
local function Dbg(text) print("|cffffd200SlimFrames:|r " .. text) end

-- Wie Blizzards SecureActionButton aufloesen: Feind-Umlenkung (harmbutton), Typ, und bei Makrotext
-- je /use-Zeile, was die Bedingungen gerade waehlen (SecureCmdOptionParse) -> eine Zeile Text
local function DebugResolve(self, button)
    local unit = SecureButton_GetModifiedUnit(self, button)
    local b = button
    if unit and UnitCanAttack("player", unit) then
        b = SecureButton_GetModifiedAttribute(self, "harmbutton", button) or button
    end
    local t = SecureButton_GetModifiedAttribute(self, "type", b)
    local out = ("Form %d | Taste %s | Typ %s"):format(GetShapeshiftForm() or 0, tostring(b), tostring(t))
    if t == "macro" then
        local mt = SecureButton_GetModifiedAttribute(self, "macrotext", b)
        for line in (mt or ""):gmatch("[^\n]+") do
            local cmd, rest = line:match("^(/%S+)%s*(.*)$")
            if cmd == "/use" or cmd == "/startattack" then
                local action, target = SecureCmdOptionParse(rest)
                out = out .. (" | %s -> %s%s"):format(cmd, action == nil and "nichts" or (action == "" and "ja" or action),
                    target and (" @" .. target) or "")
            end
        end
    end
    return out
end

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
    local ok, text = pcall(DebugResolve, self, button)
    Dbg(ok and text or ("Aufloesen fehlgeschlagen: " .. tostring(text)))
end

debugEv:SetScript("OnEvent", function(_, event, a, b, c)
    if event == "MODIFIER_STATE_CHANGED" then
        Dbg(("Modifier %s %s"):format(tostring(a), b == 1 and "gedrueckt" or "losgelassen"))
    elseif event == "UI_ERROR_MESSAGE" then -- a = Typ, b = Text (z. B. "Noch nicht bereit")
        Dbg("|cffff4040Fehler:|r " .. tostring(b or a))
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        Dbg(("Form -> %d%s"):format(GetShapeshiftForm() or 0, InCombatLockdown() and " (im Kampf)" or ""))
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
        debugEv:RegisterEvent("UI_ERROR_MESSAGE")
        debugEv:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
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
end)

local function SetupClickCast()
    SlimFramesCharDB = SlimFramesCharDB or {}
    CDB = SlimFramesCharDB
    CDB.bind = CDB.bind or {} -- Freund (und alles, was weder Freund noch Feind ist)
    -- Feind (angreifbare Einheit): [0] = Normalgestalt, [n] = Form n; alte Feind-Tabelle uebernehmen
    CDB.forms = CDB.forms or { [0] = CDB.harm or {} }
    CDB.forms[0] = CDB.forms[0] or {}
    CDB.harm = nil
    CDB.normal = nil -- alter Schalter "Normale Klicks" (jetzt immer fest)
    CDB.pos = nil -- Position der alten Einrichtungs-Bar (entfernt)
    numForms = GetNumShapeshiftForms() or 0
    ApplyBindings()
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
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
ns.ClickSpellSubtext = SpellSubtext
ns.SetClickBinding = SetClickBinding
ns.ClickDropCursor = DropCursor
ns.ClickPickupBinding = PickupBinding
ns.ClickDB = ClickDB
ns.ClickHarmForm = HarmForm
ns.ClickSheetAction = SheetAction
ns.ClickVoidFeedback = VoidFeedback
ns.SetupClickCast = SetupClickCast
ns.ToggleClickDebug = ToggleClickDebug
