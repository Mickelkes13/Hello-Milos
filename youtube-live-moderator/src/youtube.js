// Alle direkten Aufrufe der YouTube Data API v3 an einer Stelle gebündelt.
const { google } = require('googleapis');

const SCOPES = ['https://www.googleapis.com/auth/youtube.force-ssl'];

function createOAuthClient() {
  return new google.auth.OAuth2(
    process.env.GOOGLE_CLIENT_ID,
    process.env.GOOGLE_CLIENT_SECRET,
    process.env.GOOGLE_REDIRECT_URI
  );
}

function getAuthUrl(oauth2Client) {
  return oauth2Client.generateAuthUrl({
    access_type: 'offline', // damit wir einen refresh_token bekommen
    prompt: 'consent',
    scope: SCOPES,
  });
}

function youtubeClient(oauth2Client) {
  return google.youtube({ version: 'v3', auth: oauth2Client });
}

// Findet die liveChatId zu einer Video-ID (das ist die ID aus der YouTube-URL
// des laufenden Livestreams, z.B. https://www.youtube.com/watch?v=XXXXXXXXXXX).
async function getLiveChatId(oauth2Client, videoId) {
  const youtube = youtubeClient(oauth2Client);
  const res = await youtube.videos.list({
    part: ['liveStreamingDetails'],
    id: [videoId],
  });

  const video = res.data.items && res.data.items[0];
  const liveChatId = video && video.liveStreamingDetails && video.liveStreamingDetails.activeLiveChatId;

  if (!liveChatId) {
    throw new Error('Kein aktiver Live-Chat für diese Video-ID gefunden. Läuft der Stream gerade?');
  }
  return liveChatId;
}

// Holt einen Batch neuer Chat-Nachrichten. pageToken steuert die Pagination
// zwischen Aufrufen (Bootstrap: pageToken = undefined).
async function fetchMessages(oauth2Client, liveChatId, pageToken) {
  const youtube = youtubeClient(oauth2Client);
  const res = await youtube.liveChatMessages.list({
    liveChatId,
    part: ['snippet', 'authorDetails'],
    pageToken,
  });

  return {
    messages: res.data.items || [],
    nextPageToken: res.data.nextPageToken,
    pollingIntervalMillis: res.data.pollingIntervalMillis || 5000,
  };
}

// Löscht eine einzelne Chat-Nachricht (Moderator-Aktion).
async function deleteMessage(oauth2Client, messageId) {
  const youtube = youtubeClient(oauth2Client);
  await youtube.liveChatMessages.delete({ id: messageId });
}

// Sperrt einen Nutzer im Live-Chat.
// banType: 'permanent' oder 'temporary'
// durationSeconds: nur bei 'temporary' nötig (YouTube erlaubt max. 86400 = 24h)
async function banUser(oauth2Client, { liveChatId, channelId, banType, durationSeconds }) {
  const youtube = youtubeClient(oauth2Client);
  const requestBody = {
    snippet: {
      liveChatId,
      type: banType,
      bannedUserDetails: { channelId },
    },
  };

  if (banType === 'temporary') {
    requestBody.snippet.banDurationSeconds = durationSeconds || 300; // Default: 5 Minuten
  }

  await youtube.liveChatBans.insert({
    part: ['snippet'],
    requestBody,
  });
}

module.exports = {
  createOAuthClient,
  getAuthUrl,
  getLiveChatId,
  fetchMessages,
  deleteMessage,
  banUser,
};
