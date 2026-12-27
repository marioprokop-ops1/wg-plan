# WG Plan – Entwicklungsstand Phase 1 / 2 / 3 / 4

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
- Vermieter sehen Belegung und Aufgabenstatus und können den tatsächlich hinterlegten Fotonachweis je Aufgabe öffnen und freigeben oder mit Begründung zur Nachreinigung zurückgeben. Die Prüfung speichert unveränderliche Verlaufsdaten samt tidigare Foto; bei Korrektur ist ein neuer Nachweis erforderlich. Historische Nachweise sind anhand der Aufgabenwoche und des gespeicherten Fotopfads auffindbar.
- Abfallkalender: 88 Termine aus dem gespeicherten Standardkalender (36 Bio, 26 Rest, 13 Papier, 13 Gelb), Monatsauswahl, Vorabendhinweis, rotierende Zuständigkeiten und optionaler Restmüll. Nur nach Adressabgleich importieren; Dokumente: geschützter PDF-/Bild-Upload (UI-Grenze 15 MB), Titel und Kategorie bearbeiten, archivieren oder erneut sichtbar machen. Aktive Mieter lesen ausschließlich sichtbare Dokumente. Bereits ausgestellte signierte Links bleiben bis zu 60 Sekunden gültig.

- Schadensmeldungen: Bewohner melden privat einen Schaden, Ort/Kategorie/Dringlichkeit und optionale Fotos. Vermieter sieht alle Meldungen, verwaltet Status und Rückmeldung; ein Verlauf wird serverseitig geschrieben. Ein eigener privater Storage-Bucket akzeptiert JPEG/PNG/WebP bis 8 MiB je Datei; pro UI-Upload maximal drei. Berichte bleiben auch bei Foto-Uploadfehler gespeichert.
- Automatische In-App-Hinweise: beim Anlegen für jedes bestätigte Vermieterkonto, bei Status- oder Rückmeldungsänderung für das aktive verknüpfte Bewohnerkonto. Hinweise sind pro Konto getrennt; die geöffnete App prüft sie alle 30 Sekunden. Keine E-Mail-/Push-Zustellung außerhalb der App. Ohne eingerichtetes Vermieterkonto kann kein Hinweis an dieses Konto zugestellt werden; vorhandene Berichte bleiben im Dashboard sichtbar.

## Vor der Freigabe
1. SQL in `database/phase1.sql` danach `database/phase2-waste.sql` `database/phase3-admin.sql` und `database/phase4-damage.sql` gegen eine isolierte Kopie der bestehenden Datenbank prüfen. Kein produktiver SQL-Lauf in diesem Entwicklungsstand.
2. Insbesondere RLS mit anonymem Nutzer, aktivem Bewohner A/B, inaktivem/unzugeordnetem Nutzer und bestätigtem Vermieter testen: Fremdänderungen, Fotozugriff und unberechtigte Generatoraufrufe müssen scheitern.
3. Vermieterkonto über Supabase Auth einladen und E-Mail bestätigen. Danach muss ein autorisierter Datenbankadministrator die **bestätigte** Auth-UUID in `public.wg_admins` eintragen. Keine E-Mail/Passwörter oder Server-Schlüssel ins Repository.
4. App-Login und Storage-Integration im Browser Ende-zu-Ende testen. Datenbankänderungen und Hauptbranch erst nach der Prüfung koordiniert freigeben.
5. Regelmäßige automatische Erzeugung (Scheduler), serverseitige Storage-Dateityp/-größenlimits für alte Foto-/Dokument-Buckets, Bereinigung verwaister Uploads und ggf. E-Mail-/Push-Kanal ergänzen. Bewohnerprofile können angelegt, verschoben und deaktiviert werden; neue Profile bleiben inaktiv, bis das Auth-Konto separat durch einen autorisierten Admin verknüpft wird. Deaktivierung und Zimmerwechsel geben nur aktuelle/zukünftige offene Aufgaben frei. Kein Konto wird gelöscht.
6. Supabase-JS-Abhängigkeit vor Produktivfreigabe auf eine geprüfte aktuelle Version festlegen.

## Verifikation
`node rotation.test.mjs`: 105 Wochen (inklusive Zeitumstellung, Jahreswechsel, negative Wochen und 3-Wochen-Zyklus).
`node demo.test.cjs`: Offline-Demo, Rollenwechsel, Nachreinigung/Freigabe, Dokumentarchiv, Zimmerübersicht, Wochennavigation, Schadensmeldungen und Hinweise in einem simulierten DOM; keine SDK-Verbindung. Die JavaScript-Syntax wurde geprüft. Alle vier SQL-Migrationen wurden in einer lokalen PostgreSQL-WASM-Instanz mit synthetischen Testkonten und nachgebildeten Supabase-Auth/Storage-Tabellen erfolgreich ausgeführt. `npm ci` und `npm run test:db` wiederholen den Test. Produktive Supabase-Anmeldung, Storage-HTTP-API und Deployment wurden nicht getestet. Der Supabase-Tarif erlaubt keine isolierte Cloud-Testbranch. `node waste-calendar.test.mjs`: 88 Daten, Dubletten und Rotation geprüft.

## Smartphone-Installation (PWA)
Manifest, Standalone-Anzeige, PNG-Icons und Apple-Touch-Icon sind vorbereitet. Die App benötigt HTTPS (oder localhost). In Safari für iOS über Teilen → Zum Home-Bildschirm → Als Web-App öffnen; in Chrome für Android über das Browser-Menü oder „App installieren“. File-/Demo-Modus registriert keinen Service Worker. Der Service Worker speichert ausschließlich die Offline-Hinweisseite, Manifest und öffentliche Icons im CacheStorage, niemals HTML mit App-Inhalten, API-Antworten, Dokumente, Fotos, Zugangsdaten oder Schreibvorgänge. Bei Verbindungsverlust wird die Live-Oberfläche verborgen; Wiederaufnahme durch erneutes Laden. Die normale Supabase-Session kann wie zuvor im Browserspeicher bestehen bleiben. Bereits gestartete Netzwerkoperationen können abgeschlossen worden sein; beim Wiederverbinden den Status prüfen. Die In-App-Hinweise sind weiterhin kein Push. Nach HTTPS-Testbereitstellung auf realen iOS-/Android-Geräten Installation, Aktualisierungen, Online/Offline-Wechsel, Login und Rollen testen. Kein Deployment und keine Datenbankänderung in dieser Phase.
`node pwa.test.cjs` prüft Manifest, Icon-Abmessungen, Service-Worker-Fallback und Cache-Grenzen mit simulierten Browser-APIs.
