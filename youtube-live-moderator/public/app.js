const authBanner = document.getElementById('authBanner');
const videoIdInput = document.getElementById('videoIdInput');
const startBtn = document.getElementById('startBtn');
const chatSection = document.getElementById('chat');
const messageList = document.getElementById('messageList');

let currentVideoId = null;
let pollTimer = null;
const knownMessageIds = new Set();

// Erlaubt sowohl reine Video-IDs als auch komplette YouTube-URLs im Eingabefeld.
function extractVideoId(raw) {
  const value = raw.trim();
  try {
    const url = new URL(value);
    if (url.hostname.includes('youtu.be')) {
      return url.pathname.replace('/', '');
    }
    if (url.searchParams.get('v')) {
      return url.searchParams.get('v');
    }
  } catch {
    // Kein gültiges URL-Format -> vermutlich schon die reine ID.
  }
  return value;
}

async function checkAuth() {
  const res = await fetch('/api/status');
  const data = await res.json();
  authBanner.classList.toggle('hidden', data.authenticated);
  return data.authenticated;
}

function renderMessage(msg) {
  if (knownMessageIds.has(msg.id)) return;
  knownMessageIds.add(msg.id);

  const li = document.createElement('li');
  li.className = 'msg';
  li.dataset.id = msg.id;

  const author = msg.authorDetails || {};
  const text = (msg.snippet && msg.snippet.displayMessage) || '';
  const time = msg.snippet && msg.snippet.publishedAt
    ? new Date(msg.snippet.publishedAt).toLocaleTimeString('de-DE')
    : '';

  li.innerHTML = `
    <div class="meta">
      <span class="author">${escapeHtml(author.displayName || 'Unbekannt')}</span>
      <span>${time}</span>
    </div>
    <div class="text">${escapeHtml(text)}</div>
    <div class="actions">
      <button class="btn-delete">Löschen</button>
      <button class="btn-timeout">5 Min Timeout</button>
      <button class="btn-ban">Bannen</button>
    </div>
  `;

  li.querySelector('.btn-delete').addEventListener('click', () => moderateDelete(msg.id, li));
  li.querySelector('.btn-timeout').addEventListener('click', () =>
    moderateBan(author.channelId, 'temporary', 300, li)
  );
  li.querySelector('.btn-ban').addEventListener('click', () => {
    if (confirm(`${author.displayName} dauerhaft aus dem Chat sperren?`)) {
      moderateBan(author.channelId, 'permanent', null, li);
    }
  });

  messageList.appendChild(li);
  messageList.scrollTop = messageList.scrollHeight;
}

function escapeHtml(str) {
  const div = document.createElement('div');
  div.textContent = str;
  return div.innerHTML;
}

async function moderateDelete(messageId, li) {
  const res = await fetch('/api/moderate/delete', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ messageId }),
  });
  if (res.ok) {
    li.classList.add('removed');
  } else {
    const data = await res.json();
    alert('Löschen fehlgeschlagen: ' + data.error);
  }
}

async function moderateBan(channelId, banType, durationSeconds, li) {
  if (!channelId) {
    alert('Kein Kanal für diesen Nutzer gefunden.');
    return;
  }
  const res = await fetch('/api/moderate/ban', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ videoId: currentVideoId, channelId, banType, durationSeconds }),
  });
  if (res.ok) {
    li.classList.add('removed');
  } else {
    const data = await res.json();
    alert('Sperren fehlgeschlagen: ' + data.error);
  }
}

async function pollMessages() {
  if (!currentVideoId) return;
  try {
    const res = await fetch(`/api/messages?videoId=${encodeURIComponent(currentVideoId)}`);
    const data = await res.json();
    if (res.ok) {
      data.messages.forEach(renderMessage);
    } else if (data.error === 'not_authenticated') {
      authBanner.classList.remove('hidden');
    }
  } catch (err) {
    console.error('Polling-Fehler:', err);
  }
  pollTimer = setTimeout(pollMessages, 3000);
}

startBtn.addEventListener('click', async () => {
  const authenticated = await checkAuth();
  if (!authenticated) return;

  const videoId = extractVideoId(videoIdInput.value);
  if (!videoId) {
    alert('Bitte Video-ID oder Link eingeben.');
    return;
  }

  currentVideoId = videoId;
  knownMessageIds.clear();
  messageList.innerHTML = '';
  chatSection.classList.remove('hidden');

  if (pollTimer) clearTimeout(pollTimer);
  pollMessages();
});

checkAuth();
