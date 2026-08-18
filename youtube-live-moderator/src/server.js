require('dotenv').config();

const fs = require('fs');
const path = require('path');
const express = require('express');

const {
  createOAuthClient,
  getAuthUrl,
  getLiveChatId,
  fetchMessages,
  deleteMessage,
  banUser,
} = require('./youtube');

const TOKENS_PATH = path.join(__dirname, '..', 'tokens.json');
const app = express();
app.use(express.json());
app.use(express.static(path.join(__dirname, '..', 'public')));

// --- Single-user OAuth: ein Client, der Login auf Server-Ebene hält ---------
// Gedacht für den persönlichen Gebrauch (du moderierst deinen eigenen Kanal),
// nicht als Multi-User-Login. Der Zugriffstoken liegt lokal in tokens.json.
const oauth2Client = createOAuthClient();

function loadTokens() {
  if (fs.existsSync(TOKENS_PATH)) {
    const tokens = JSON.parse(fs.readFileSync(TOKENS_PATH, 'utf8'));
    oauth2Client.setCredentials(tokens);
  }
}

function saveTokens(tokens) {
  const merged = { ...oauth2Client.credentials, ...tokens };
  fs.writeFileSync(TOKENS_PATH, JSON.stringify(merged, null, 2));
  oauth2Client.setCredentials(merged);
}

oauth2Client.on('tokens', (tokens) => saveTokens(tokens));
loadTokens();

function isAuthenticated() {
  return Boolean(oauth2Client.credentials && oauth2Client.credentials.refresh_token);
}

function requireAuth(req, res, next) {
  if (!isAuthenticated()) {
    return res.status(401).json({ error: 'not_authenticated', authUrl: '/auth' });
  }
  next();
}

// --- OAuth-Routen ------------------------------------------------------------
app.get('/auth', (req, res) => {
  res.redirect(getAuthUrl(oauth2Client));
});

app.get('/oauth2callback', async (req, res) => {
  try {
    const { code } = req.query;
    const { tokens } = await oauth2Client.getToken(code);
    saveTokens(tokens);
    res.redirect('/');
  } catch (err) {
    console.error('OAuth callback error:', err.message);
    res.status(500).send('Login fehlgeschlagen: ' + err.message);
  }
});

app.get('/api/status', (req, res) => {
  res.json({ authenticated: isAuthenticated() });
});

// --- Live-Chat-Polling (server-seitig, pro videoId gebündelt) ---------------
// Verhindert, dass jeder Handy-Refresh einen eigenen Google-API-Poller startet
// und so unnötig Quota verbraucht.
const chatRooms = new Map(); // videoId -> { liveChatId, messages, nextPageToken, timer, error }
const MAX_MESSAGES = 200;

async function pollRoom(videoId) {
  const room = chatRooms.get(videoId);
  if (!room) return;

  try {
    const { messages, nextPageToken, pollingIntervalMillis } = await fetchMessages(
      oauth2Client,
      room.liveChatId,
      room.nextPageToken
    );

    if (messages.length) {
      room.messages.push(...messages);
      if (room.messages.length > MAX_MESSAGES) {
        room.messages.splice(0, room.messages.length - MAX_MESSAGES);
      }
    }
    room.nextPageToken = nextPageToken;
    room.error = null;

    room.timer = setTimeout(() => pollRoom(videoId), Math.max(pollingIntervalMillis, 2000));
  } catch (err) {
    console.error(`Polling-Fehler für ${videoId}:`, err.message);
    room.error = err.message;
    // Bei Fehlern (z.B. Stream beendet) etwas langsamer weiterprobieren.
    room.timer = setTimeout(() => pollRoom(videoId), 10000);
  }
}

async function ensureRoom(videoId) {
  if (chatRooms.has(videoId)) return chatRooms.get(videoId);

  const liveChatId = await getLiveChatId(oauth2Client, videoId);
  const room = { liveChatId, messages: [], nextPageToken: undefined, timer: null, error: null };
  chatRooms.set(videoId, room);
  pollRoom(videoId);
  return room;
}

app.get('/api/messages', requireAuth, async (req, res) => {
  const { videoId } = req.query;
  if (!videoId) return res.status(400).json({ error: 'videoId fehlt' });

  try {
    const room = await ensureRoom(videoId);
    res.json({
      liveChatId: room.liveChatId,
      messages: room.messages,
      error: room.error,
    });
  } catch (err) {
    res.status(400).json({ error: err.message });
  }
});

app.post('/api/moderate/delete', requireAuth, async (req, res) => {
  const { messageId } = req.body;
  if (!messageId) return res.status(400).json({ error: 'messageId fehlt' });

  try {
    await deleteMessage(oauth2Client, messageId);
    res.json({ ok: true });
  } catch (err) {
    res.status(400).json({ error: err.message });
  }
});

app.post('/api/moderate/ban', requireAuth, async (req, res) => {
  const { videoId, channelId, banType, durationSeconds } = req.body;
  if (!videoId || !channelId || !banType) {
    return res.status(400).json({ error: 'videoId, channelId und banType sind erforderlich' });
  }

  try {
    const room = await ensureRoom(videoId);
    await banUser(oauth2Client, {
      liveChatId: room.liveChatId,
      channelId,
      banType,
      durationSeconds,
    });
    res.json({ ok: true });
  } catch (err) {
    res.status(400).json({ error: err.message });
  }
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`YouTube Live Moderator läuft auf http://localhost:${PORT}`);
});
