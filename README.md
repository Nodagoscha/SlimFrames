# SlimFrames

Minimale Unit Frames fuer World of Warcraft: Player, Pet, Target, Target-of-Target, Focus und Gruppe (ich selbst oben, darunter Mitglied 2-5).

- `/slim` oeffnet die Einstellungen (Skalierung, Breite, Klassenfarben, Klassen-Icon, Spiegeln, Namen, Ziel des Ziels, Schrift, Klammer-Form, Frames verschieben, Testmodus).
- Schriftauswahl: alle Schriften aus LibSharedMedia (falls ein anderes Addon es laedt), sonst die Blizzard-Schriften.
- Balken: immer Klinge - der ganze Frame ist eine Klinge: oberer Balken = obere Schneide, einfarbig hell; Health = Kehle/Blutrinne, oben tiefer Schatten bis unten voll hell; Mana = untere Schneide, einfarbig dunkel; keine Fugen zwischen den Balken. Frames ohne oberen Balken haben oben in der Health eine 5 px breite Schneide, so breit wie der Manabalken unten. Cast- und DoT-Balken nutzen die Klinge mit Kanten und Rinne.
- `/slim test` schaltet den Testmodus um: alle Frames inkl. Gruppe werden mit Beispieldaten gezeigt,
  damit man sie ohne Ziel, Fokus oder Gruppe einstellen kann. Endet automatisch bei Kampfbeginn
  oder beim Schliessen der Einstellungen.
- Player- und Pet-Frame sind nur beim Erholen (Gasthaus, Hauptstadt - dort zeigt der gruene Punkt den Zustand) ausgeblendet, und auch dann nur, solange man nicht im Kampf ist, kein Ziel hat und die jeweilige Einheit volles Leben hat (Fade-out 1 s); bei Mouseover blendet er in 0,3 s ein.
- Jaeger-Pet: runder Punkt mittig auf der rechten Klammer des Pet-Frames (gespiegelt: links) zeigt die Zufriedenheit - rot = ungluecklich (75 % Schaden), gelb = zufrieden (100 %), gruen = gluecklich (125 %). Tooltip beim Drueberfahren; ohne Jaeger-Pet ausgeblendet.
- Gruppenleiter: Krone mittig auf der oberen Kante von Player- und Gruppenframe, auf der Namensseite (gespiegelt rechts); Testmodus zeigt sie am Tank (Gruppe 1).
- PvP-Markierung: Fraktionswappen (Horde/Allianz, bei Frei-fuer-alle das FFA-Wappen) mittig auf der oberen Kante des Player-Frames, gegenueber der Krone, solange man PvP-geflaggt ist; Testmodus zeigt es immer.
- Zielmarkierung (Totenkopf, Kreuz, Stern, ...) am Target-Frame: aussen neben der Klammer, von der Bildschirmmitte weg; Testmodus zeigt den Totenkopf.
- Kampf-Markierung: roter Punkt (wie "ungluecklich" beim Pet) mittig auf der rechten Klammer des Player-Frames, solange man im Kampf ist; Tooltip "Im Kampf". Beim Erholen (Gasthaus, Hauptstadt) ist derselbe Punkt gruen, Tooltip "Erholung"; Kampf hat Vorrang.
- Player-Zauberbalken als Reflex auf den Schneiden: statt eines eigenen Balkens laeuft im 1-px-Rand direkt ueber dem obersten und unter dem untersten Balken ein weisser Lichtpunkt mit dem Cast-Fortschritt mit, mit 60 px Schweif nach links (gespiegelt nach rechts); kanalisierte Zauber laufen rueckwaerts. Target und Focus behalten den gelben Zauberbalken unter dem Frame.
- Schamane: Blitzschlagschild als blauer Balken ohne Icon (laeuft mit der Restdauer ab) im Player-Frame direkt ueber der Health: so dick wie der Manabalken, 1 px Fuge, von der Klammer umschlossen (der Frame wird dafuer etwas hoeher). Ohne Schild bleibt der leere, dunkle Balken stehen; im Testmodus mit Beispielwert.
- Jaeger: derselbe obere Balken zeigt den aktiven Aspekt als vollen Balken: Falke (auch Drachenfalke) blau, Gepard gelb, Affe braun. Andere Aspekte oder keiner: leerer Balken.
- Druide: derselbe obere Balken zeigt Dornen als gruenen Balken, der mit der Restdauer ablaeuft. Ohne Dornen: leerer Balken.
- Druide: Mal der Wildnis an den Gruppenframes - Symbol so gross wie das Klassen-Icon, aussen hinter dem Frame (gegenueber dem Klassen-Icon; gespiegelt davor). Farbig = hat MdW (oder Gabe der Wildnis, egal von welchem Druiden), grau mit Rotstich = fehlt. Funktioniert auch im Kampf; Testmodus: Tank und Jaegerin haben MdW.
- Druide: eigene HoTs am Player- und an den Gruppenframes als schmale, ablaufende Striche ohne Icon, waagrecht ueber dem Frame, genau so breit wie Health/Mana (je 3 px): Nachwachsen gruen direkt auf dem schwarzen Rand (ohne ihn zu ueberdecken), direkt darueber Verjuengung lila; die Gruppenframes liegen dafuer 6 px auseinander (fuer alle Klassen gleich). Der Strich laeuft mit der Restdauer von rechts nach links ab; ohne HoT ist nichts zu sehen. Funktioniert auch im Kampf; Breite gilt nach /reload; Testmodus: Beispielwerte an Player, Tank und Jaegerin.
- Bedrohung (immer an): Balken im Target-Frame direkt ueber der Health, so dick wie der Manabalken und von der Klammer umschlossen (ohne Bedrohung bleibt der leere, dunkle Balken stehen), mit meiner Bedrohung (voll = Aggro), gefaerbt nach Stufe: grau unter dem Tank, gelb ueber dem Tank, orange Aggro knapp, rot sichere Aggro. Nur sichtbar, solange ich auf der Bedrohungsliste stehe.
- My-DoTs: ueber dem Target-Frame je ein Balken mit Symbol und Restzeit fuer jeden eigenen Debuff auf dem Ziel (max. 4, z.B. Schlangenbiss). Nur auf angreifbaren Zielen; auf freundlichen Zielen (auch mir selbst) keine DoT-Balken, damit z.B. Kuerzlich bandagiert nicht erscheint.
- Silberne Klammern: links und rechts an jedem Frame eine silberne Klammer ueber Leben und Ressource. Form waehlbar: Schmal (Standard; gerade Silberleiste mit Fase oben und unten, 1 px hoeher als die Balken) oder Ohne. Elitegegner (Elite, seltene Elite, Weltboss) bekommen goldene statt silberne Klammern, Totenkopf-Gegner (Stufe ??, Weltboss) einen roten Doppelstreifen quer ueber die Mitte beider Klammern (je 12 dick, 6 Abstand, so breit wie die Klammer und mit demselben Verlauf); Testmodus: Trainingsattrappe (beides). DoT- und Cast-Balken sind immer (auch bei Ohne) je Seite 6 px schmaler als der Frame und liegen damit innerhalb der Klammer-Enden (DoT-Balken nach /reload).
- Klassen-Icon (optional): quadratisches Klassen-Icon ohne Rand vor dem Frame (75 % der Frame-Hoehe), nur an den Gruppenframes.
- Spiegeln (optional): Frames auf der rechten Bildschirmhaelfte laufen von rechts nach links (Balken, HP-Text, Klassen-Icon, DoT-Icons). Die DoT-Balken uebernehmen das erst nach /reload.
- Namen (Standard an): Name links im HP-Balken, gespiegelt rechts; Details zeigt der Tooltip beim Drueberfahren.
- Ziel des Ziels (Standard an): abgeschaltet ist der ToT-Frame komplett weg, auch im Test- und Verschiebemodus. Umschalten nur ausserhalb des Kampfs.
- Gruppenframes: ganz oben stehe ich selbst (eigener Frame wie die anderen Mitglieder, mit Klassen-Icon, Krone, MdW und HoTs), sobald ich in einer Gruppe bin; darunter die Mitglieder, 6 px Abstand. Solo ist der Gruppenblock ausgeblendet.
- Die Gruppenframes werden als Block verschoben und haben statt einzelner Klammern eine gemeinsame Klammer um den ganzen Block; sie waechst mit der Gruppengroesse (Enden fest, gerades Mittelstueck gestreckt).
- Beim Ziehen im Verschiebemodus rasten Frames (Gruppe: der ganze Block) an der Bildschirmmitte ein, waagerecht und senkrecht, sobald sie ihr auf 12 Pixel nahe kommen; eine gelbe Hilfslinie zeigt das Einrasten.
- Rechtsklick auf einen Frame im Verschiebemodus: Kontextmenue (horizontal/vertikal zentrieren, Position zuruecksetzen, Klassenfarben, Klassen-Icon, Spiegeln, Namen, Ziel des Ziels, Klammer-Form, Testmodus, Einstellungen, Verschieben beenden; dieselben Optionen wie im Einstellungsfenster).
- Klick-Zauber (`/slim click` blendet die Bar ein/aus): auf Player-, Ziel- und Gruppenframes Zauber, Gegenstaende oder Makros per Klick - je Taste eine Zeile (Links, Rechts, Oben vorn = Bild auf, Oben hinten = Bild ab, Seite vorn = Maustaste 5, Seite hinten = Maustaste 4, Mitte), je Modifier eine Spalte (ohne, Shift, Strg, Alt). Zauber aus Zauberbuch oder Aktionsleiste hineinziehen (genau dieser Rang wird gewirkt), Rechtsklick leert ein Feld, Herausziehen nimmt es auf den Cursor. Bild auf/ab wirken auf einem Frame, solange die Maus darueber ist, und nur, wenn darauf etwas liegt (ins Leere siehe unten). Fest ohne Modifier (Felder ausgegraut): Links = Ziel, Rechts = Menue, Seite hinten (Maustaste 4) = Autolaufen (ins Leere; auf einem Frame tut sie nichts). Zwei Belegungen, oben in der Bar umzuschalten: Freund und Feind (Feind gilt fuer jede angreifbare Einheit, z.B. ein feindliches Ziel; alles andere nutzt Freund). Die Feind-Belegung gibt es zusaetzlich je Form/Haltung (Leiste "Form" in der Bar: "Alle" plus ein Symbol je Form, z.B. Baer/Katze, Kampf-/Verteidigungshaltung, Verstohlenheit): "Alle" gilt in jeder Form ohne eigene Belegung (in der Formansicht blass gezeigt), eine Form-Belegung geht in dieser Form vor; bei Freund ist die Leiste ausgegraut. Makros wirken nur ohne Form-Belegung. Die festen Felder gelten fuer beide. Freie Felder tun nichts. Feind-Belegungen starten immer auch den Autoangriff (`/startattack` vor dem Zauber, wie die Aktionsleiste bei Nahkampffaehigkeiten); Makros laufen unveraendert. Ins Leere (Maus ueber keinem Frame) wirken Mitte, Taste 4/5 und Bild auf/ab nur mit der Feind-Belegung, und nur auf ein feindliches Ziel; Freund-Zauber loesen ins Leere nie aus. Dafuer wird genau die Kombination aus Modifier und Taste fest belegt, auf der eine Feind-Belegung liegt; alle anderen behalten ihre WoW-Belegung (z.B. Bild auf ohne Modifier = Chat blaettern, solange dort nichts liegt). Der Tooltip eines Feind-Felds nennt die WoW-Belegung, die es ins Leere ersetzt. Links/Rechts ins Leere bleiben Kamera und Interaktion. Oben vorn/hinten (Bild auf/ab, von G HUB gesendet): G HUB laesst gehaltene Modifier beim Senden kurz los, die Tastenbelegung (z.B. STRG-BILDAUF) waehlt WoW aber noch richtig; deshalb bindet SlimFrames jede Kombination direkt auf eine eigene Taste, statt den Modifier im Klick abzufragen. Wie ins Leere wird auch ueber einem Frame nur die Kombination abgefangen, auf der etwas liegt. Aendern nur ausserhalb des Kampfs; gespeichert je Charakter in `SlimFramesCharDB`. Ziel des Ziels, Fokus und Pet: Links = Ziel, Rechts = Menue (mit jedem Modifier).
- Spickzettel (`/slim spick` blendet ihn ein/aus): kleines, verschiebbares Fenster mit dem, was belegt ist - je Taste eine Zeile (vorerst nur Oben vorn, Oben hinten und Seite vorn), je Modifier eine Spalte, links Freund, rechts Feind (in der aktuellen Form). Feste Felder stehen als Buchstabe (Z = Ziel, M = Menue, A = Autolaufen), die Spalte des gehaltenen Modifiers leuchtet gelb. Faehigkeiten, fuer die Wut/Mana/Energie nicht reicht (oder die Form nicht passt), sind ausgegraut wie auf der Aktionsleiste. Symbol ueberfahren zeigt den Zauber. Bleibt nach dem Ausloggen sichtbar, Position und Sichtbarkeit je Charakter.
- Heil-Marker (Druide): kurze Striche wie an einem Lineal auf den Schneiden von Player und Gruppe bei Max-Leben minus durchschnittlicher Heilung - steht das Leben links davon, heilt der Zauber ohne Ueberheilung. Oben (von der oberen Kante nach unten, gruen): Nachwachsen mit HoT-Anteil; unten (von der unteren Kante nach oben, hell): Heilende Beruehrung. Gerechnet wird je Zauber mit dem hoechsten Rang, der in den Klick-Zaubern (Freund) liegt: Mittel aus dem Zaubertext plus Bonusheilung x Koeffizient (Heilende Beruehrung Zauberzeit/3,5, Nachwachsen 0,286 + 0,7; Abzug fuer Raenge unter Stufe 20), ohne Talente. Liegt kein Rang auf einer Taste, gibt es keinen Strich. Die Striche haengen nur am Max-Leben, nicht am aktuellen Leben. Ausserdem zeigen die Tooltips von Nachwachsen, Heilende Beruehrung und Verjuengung ueberall (Aktionsleiste, Zauberbuch, Klick-Bar, Spickzettel) eine gruene Zeile "HP/Mana": durchschnittliche Heilung (gleiche Rechnung, Verjuengung mit Koeffizient 0,8) durch die aktuellen Manakosten des Rangs.
- `/slim reset` setzt alle Positionen zurueck.
- Einstellungen werden in `SlimFramesDB` gespeichert, Klick-Zauber je Charakter in `SlimFramesCharDB`.

## Aufbau

Der Code ist nach Themen auf mehrere Dateien verteilt (Ladereihenfolge in `SlimFrames.toc`):

| Datei | Inhalt |
|---|---|
| `Core.lua` | Konstanten, Einstellungen (`DB`), Laufzeit-Zustand, Testdaten, Layout, Farben, Ein-/Ausblenden |
| `Media.lua` | Schriften, Klammer-Formen, Klinge-Texturen |
| `Markers.lua` | Zufriedenheit/Kampf-Punkt, Zielmarkierung, Krone, PvP-Wappen |
| `Party.lua` | gemeinsame Klammer um den Gruppenblock |
| `Bars.lua` | Zauber-Reflex, Leben, Ressource, Bedrohung, Farben, Klassen-Icon |
| `Dots.lua` | Aura-Balken ueber Blizzards AuraContainer (My-DoTs, Klassenleisten), Testbalken |
| `Layout.lua` | Spiegeln, Groesse und Position der Frames |
| `ClassBars.lua` | Klassenleisten: Blitzschlagschild, Jaeger-Aspekt, Dornen |
| `PartyBuffs.lua` | Druide: Mal-der-Wildnis-Markierung an den Gruppenframes |
| `Hots.lua` | Druide: eigene HoTs (Verjuengung, Nachwachsen) als ablaufende Striche an Player und Gruppe |
| `Mover.lua` | Verschiebemodus: Ziehgriff, Einrasten, Zentrieren, Positionen zuruecksetzen |
| `UnitFrame.lua` | Frames bauen und aktualisieren, Test-/Verschiebemodus, Blizzard-Frames ausblenden |
| `ClickCast.lua` | Klick-Zauber (Freund/Feind) auf Player, Ziel und Gruppe, Einrichtungs-Bar (`/slim click`) |
| `ClickSheet.lua` | Spickzettel der Klick-Zauber (`/slim spick`) |
| `HealMark.lua` | Heil-Marker: Lineal-Striche fuer Nachwachsen (oben) und Heilende Beruehrung (unten) auf Player und Gruppe |
| `Config.lua` | Einstellungsfenster und Kontextmenue |
| `Init.lua` | Events und `/slim` |

Regeln:
- Die Dateien teilen sich die Tabelle `ns` (`local ADDON, ns = ...`). Was andere Dateien brauchen, steht am Dateiende als `ns.Name = Name` und wird am Anfang der nutzenden Datei als `local Name = ns.Name` geholt - das geht nur aus Dateien, die vorher geladen werden. Aufrufe in spaeter geladene Dateien laufen zur Laufzeit ueber `ns.Name(...)` (z.B. `ns.Update`, `ns.OpenFrameMenu`, `ns.RefreshClickSheet`, `ns.RefreshHealMark`).
- Werte, die sich zur Laufzeit aendern und in mehreren Dateien gebraucht werden (`unlocked`, `testMode`, ...), stehen in `ns.state` (in jeder Datei `S`), nie als eigene Locals.
- `DB` bleibt immer dieselbe Tabelle; `Init.lua` kopiert die gespeicherten Werte beim Laden hinein.
- Lua erlaubt hoechstens 200 Locals pro Datei. Waechst ein Thema stark, bekommt es eine eigene Datei.

## Installation

Ordner nach `World of Warcraft/<Version>/Interface/AddOns/SlimFrames` kopieren.
