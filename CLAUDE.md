# SlimFrames – Hinweise fuer Claude

WoW-Addon (WoW: Forever, Midnight-API mit secret values). Antworten auf Deutsch, Code-Kommentare
auf Deutsch ohne Umlaute (ae/oe/ue). Kein Lua auf dem Rechner: Fehler zeigen sich erst im Spiel
(`/reload`, Log: `../../../Logs/FrameXML.log`).

## Aufbau
Ladereihenfolge in `SlimFrames.toc`; jede Datei beginnt mit einem Kopfkommentar, der ihren Inhalt
nennt - den lesen, statt die ganze Datei. Tabelle der Dateien: README.md, Abschnitt "Aufbau".

- Gemeinsame Tabelle `ns`: Exporte am Dateiende (`ns.X = X`), Importe am Dateianfang
  (`local X = ns.X`, nur aus frueher geladenen Dateien). Aufrufe in spaeter geladene Dateien
  zur Laufzeit ueber `ns.X(...)` (aktuell `ns.Update` in Layout, `ns.TogglePanel` und `ns.RefreshPanel` in Minimap, `ns.OpenFrameMenu` in Mover, `ns.RefreshClickSheet` und `ns.RefreshHealMark` in ClickCast, `ns.RefreshOtherPlates` in TargetPlate).
- Laufzeit-Zustand fuer mehrere Dateien in `ns.state` (`S.unlocked`, `S.testMode`, `S.pendingApply`,
  `S.blockCapsPending`). `DB` ist immer dieselbe Tabelle (Init.lua kopiert SavedVariables hinein).
- Frame-Felder: `f.key` (Frame-Name: LAYOUT, FADING, frames, DB.pos), `f.unit` (WoW-Einheit; bei
  `party0` = ich in der Gruppe ist das "player"), `f.hp`, `f.pp`, `f.hpText`, `f.name`, `f.classIcon`, `f.caps` (Klammern + Symbole),
  optional `f.cast`, `f.threat`, `f.happy`, `f.raidIcon`, `f.leader`, `f.pvp`, `f.dots` (Testbalken),
  `f.dotContainers` (Blizzard AuraContainer), `f.buffs` (MdW/Satt), `f.herb` (Kraeutersuche),
  `f.hots`, `f.dispel` (Liste der Entfluchen-Felder, sichere Buttons), `f.combo` (Combopunkte, Target), `f.mover`.

## Regeln
- Health/Power/Cast-Werte nie verrechnen oder vergleichen (secret values), nur an StatusBars reichen;
  API-Aufrufe mit moeglichen secret values in `pcall`.
- Hoechstens 200 Locals pro Datei (Lua-Grenze). Waechst ein Thema stark: eigene Datei.
- Menues zeigen immer dieselben Eintraege; nicht nutzbare Eintraege ausgrauen, nie verstecken.
  Fenster und Kontextmenue teilen sich `OPTIONS` in Config.lua.
- Nach Aenderungen an Importen/Exporten: Namen pruefen (jeder benutzte Export ist importiert, jeder
  Import existiert in einer frueher geladenen Datei).
