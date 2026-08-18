# YouTube Live Moderator

Ein schlankes Web-Dashboard, um den Live-Chat deines eigenen YouTube-Livestreams
zu verfolgen und direkt vom Handy-Browser aus zu moderieren: Kommentare löschen,
Nutzer per Timeout stummschalten oder dauerhaft sperren.

> Gedacht für den persönlichen Gebrauch als Kanal-Owner/Moderator, nicht als
> Multi-User-Tool. Der Server hält einen einzigen eingeloggten Google-Account.

## Was es tut

- Zeigt den Live-Chat eines laufenden Streams in einer mobil-optimierten Liste an
- Pro Nachricht: **Löschen**, **5-Min-Timeout**, **Dauerhaft sperren**
- Läuft server-seitig gegen die YouTube Data API v3 (kein Browser-Plugin nötig)

## Voraussetzungen

- Node.js ≥ 18
- Ein Google-Cloud-Projekt mit aktivierter **YouTube Data API v3**
- OAuth-Client-Zugangsdaten (Typ „Web application“)

## Einrichtung

### 1. Google Cloud Projekt & OAuth-Zugangsdaten

1. In der [Google Cloud Console](https://console.cloud.google.com/) ein Projekt
   anlegen (oder ein bestehendes nutzen).
2. Unter **APIs & Services → Library** die **YouTube Data API v3** aktivieren.
3. Unter **APIs & Services → Credentials → Create Credentials → OAuth client ID**
   einen Client vom Typ **Web application** anlegen.
4. Als **Authorized redirect URI** eintragen:
   `http://localhost:3000/oauth2callback`
   (bzw. die passende URL, falls du später auf einem Server/Domain hostest).
5. Client-ID und Client-Secret notieren.

Falls dein Google-Account/Projekt noch im "Testing"-Status der OAuth-Zustimmung
ist, musst du deinen eigenen Google-Account unter **OAuth consent screen →
Test users** hinzufügen, sonst schlägt der Login fehl.

### 2. Projekt konfigurieren

```bash
cd youtube-live-moderator
npm install
cp .env.example .env
```

Dann `.env` öffnen und ausfüllen:

```
GOOGLE_CLIENT_ID=...
GOOGLE_CLIENT_SECRET=...
GOOGLE_REDIRECT_URI=http://localhost:3000/oauth2callback
PORT=3000
```

### 3. Starten

```bash
npm start
```

Dann im Browser (auch vom Handy aus möglich, siehe unten) öffnen:
`http://localhost:3000`

Beim ersten Aufruf auf **„Mit YouTube einloggen“** klicken und mit dem
Google-Account einloggen, dem der zu moderierende Kanal gehört (oder der
Moderatorrechte auf dem Kanal hat). Der Token wird danach lokal in
`tokens.json` gespeichert (liegt in `.gitignore`, wird nie committed).

### 4. Vom Handy aus nutzen

Der Server muss laufen (lokal, auf einem Raspberry Pi, oder später in der
Cloud deployed) und von deinem Handy aus erreichbar sein:

- **Im selben WLAN:** Serveradresse per lokaler IP aufrufen, z.B.
  `http://192.168.1.23:3000` (IP des Rechners, auf dem der Server läuft,
  ermitteln z.B. mit `ipconfig`/`ifconfig`).
- **Von unterwegs:** Der Server muss öffentlich erreichbar sein, z.B. über
  ein Cloud-Deployment (Fly.io, Railway, Render, eigener VPS, …) oder einen
  Tunnel-Dienst wie `ngrok` für Tests. Bei öffentlichem Hosting unbedingt
  `GOOGLE_REDIRECT_URI` und die Redirect-URI in der Google Cloud Console auf
  die echte HTTPS-Domain anpassen.

### 5. Video-ID des Livestreams

Im Dashboard die Video-ID oder den kompletten Link deines laufenden Streams
eingeben, z.B. `https://www.youtube.com/watch?v=XXXXXXXXXXX` → die ID ist
`XXXXXXXXXXX`.

## Sicherheitshinweise

- `tokens.json` und `.env` enthalten sensible Zugangsdaten – niemals ins Git
  committen (beide stehen in `.gitignore`).
- Das Dashboard hat selbst **keinen Login-Schutz** (kein Passwort für die
  Web-Oberfläche). Wenn du es öffentlich hostest, unbedingt zusätzlich
  absichern (z.B. Basic-Auth vor den Server schalten, oder nur im eigenen
  VPN/WLAN erreichbar machen) – sonst könnte theoretisch jeder mit der URL
  in deinem Namen moderieren.

## Bonus: YouTube-Bordmittel zur automatischen Moderation

Ergänzend zu diesem Dashboard lohnt es sich, YouTubes eingebaute
Automod-Funktionen zu nutzen – die laufen ganz ohne eigenen Server, auch
direkt in der YouTube-App auf dem Handy:

1. In der YouTube-App zu deinem Kanal → **Einstellungen → Community** (oder
   auf Desktop: YouTube Studio → **Einstellungen → Community**).
2. **Blockierte Wörter**: Liste von Begriffen hinterlegen, die automatisch
   herausgefiltert werden.
3. **Nachrichten zur Prüfung zurückhalten**: potenziell unangemessene
   Kommentare werden vor Veröffentlichung zur manuellen Freigabe zurückgehalten.
4. **Live-Chat-Modus** beim Start eines Streams: Optionen wie „Nur Mitglieder“,
   „Langsamer Modus“ (Cooldown zwischen Nachrichten pro Nutzer) oder
   „Nur verifizierte Nutzer“ helfen, Spam-Wellen von vornherein zu bremsen.
5. Zusätzliche **Moderator:innen** über die YouTube-App direkt aus dem
   Live-Chat heraus ernennen (Drei-Punkte-Menü bei einem Nutzer → „Als
   Moderator hinzufügen“) – die können dann direkt in der App löschen/bannen,
   ganz ohne dieses Tool.

Diese Bordmittel und das Dashboard hier ergänzen sich gut: Automod filtert
Grobes vorab raus, das Dashboard gibt dir schnellen manuellen Zugriff bei
allem, was durchrutscht.
