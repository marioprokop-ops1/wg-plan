# WG Plan – Entwicklungsstand Phase 1 / 2

**Nicht produktiv ausrollen:** Dieser Zweig enthält eine neue Oberfläche und eine vorbereitete Datenbankmigration. Die bisherige Hauptversion und die produktive Datenbank bleiben unverändert.

## Vorschau
Lokal per HTTP-Server bereitstellen (z. B. `python3 -m http.server 8000`).
`http://localhost:8000/?demo=1` öffnet die Demo ohne Backend-Anfragen; über »Rolle wechseln« kann man beide Ansichten testen. Demo-Daten sind fiktiv und flüchtig.

## Funktionsumfang
- Separate Vermieterrolle ohne WG-Zimmer, keine automatische Vergabe.
- Mieter lesen den gemeinsamen Wochenplan, Bewohnerdaten anderer Mieter nicht.
- Reinigungsaufgaben und Zuständigkeit nach Kalenderwoche, Bezugswoche Montag 28.12.2026.
- Drei Zimmer, eine Aufgabe pro Zimmer. Frei gebliebene Zimmer bleiben unzugeordnet. Die Rotation ist wöchentlich; bei zwei Bewohnern ist die dritte Aufgabe bewusst nicht automatisch doppelt verteilt.
- Vermieter können ab der ausgewählten Woche vier Wochen erzeugen; vorhandene erledigte Aufgaben bleiben unverändert.
- Mieter laden ein Foto in einen privaten Pfad hoch und markieren ausschließlich ihre eigene Aufgabe erledigt. Die Migration überprüft Foto und Zeitstempel serverseitig.
- Vermieter sehen Belegung, Aufgabenstatus, und können Fotos der zugeordneten Bewohner öffnen. Historische Nachweise nach Mieterwechsel brauchen noch eine separate Anzeige.
- Abfallkalender und Dokumente sind als lesende Ansichten vorgesehen, noch keine Termine oder Dokumente importiert.

## Vor der Freigabe
1. SQL in `database/phase1.sql` gegen eine isolierte Kopie der bestehenden Datenbank prüfen. Kein produktiver SQL-Lauf in diesem Entwicklungsstand.
2. Insbesondere RLS mit anonymem Nutzer, aktivem Bewohner A/B, inaktivem/unzugeordnetem Nutzer und bestätigtem Vermieter testen: Fremdänderungen, Fotozugriff und unberechtigte Generatoraufrufe müssen scheitern.
3. Vermieterkonto über Supabase Auth einladen und E-Mail bestätigen. Danach muss ein autorisierter Datenbankadministrator die **bestätigte** Auth-UUID in `public.wg_admins` eintragen. Keine E-Mail/Passwörter oder Server-Schlüssel ins Repository.
4. App-Login und Storage-Integration im Browser Ende-zu-Ende testen. Datenbankänderungen und Hauptbranch erst nach der Prüfung koordiniert freigeben.
5. Regelmäßige automatische Erzeugung (Scheduler), Foto-Fehlerbereinigung, vollständige Belegungsverwaltung und historische Nachweise ergänzen.
6. Supabase-JS-Abhängigkeit vor Produktivfreigabe auf eine geprüfte aktuelle Version festlegen.

## Verifikation
`node rotation.test.mjs`: 105 Wochen (inklusive Zeitumstellung, Jahreswechsel, negative Wochen und 3-Wochen-Zyklus).
`node demo.test.cjs`: Offline-Demo, Rollenwechsel, Zimmerübersicht und Wochennavigation in einem simulierten DOM; keine SDK-Verbindung. Die JavaScript-Syntax wurde geprüft. Die SQL-Migration und echte Supabase-Anmeldung wurden noch nicht ausgeführt oder integriert getestet.
