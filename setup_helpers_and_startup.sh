#!/data/data/com.termux/files/usr/bin/env bash
set -e

echo "[1/8] Ensuring working directory is ~/ig-monitor"
cd /data/data/com.termux/files/home/ig-monitor || { echo "ERROR: folder ~/ig-monitor not found. Run this from your bot folder."; exit 1; }

echo "[2/8] Creating logs folder"
mkdir -p logs

echo "[3/8] Writing net-utils.js (fetch with retry + timeout)"
cat > net-utils.js <<'JS'
const { setTimeout: delay } = require('timers/promises');

async function fetchWithRetry(fetchFn, args = [], {
  retries = 4,
  initialDelay = 1000,
  factor = 2,
  timeout = 10000
} = {}) {
  for (let attempt = 1; attempt <= retries; attempt++) {
    const controller = new AbortController();
    const id = setTimeout(() => controller.abort(), timeout);
    try {
      const res = await fetchFn(...args, { signal: controller.signal });
      clearTimeout(id);
      return res;
    } catch (err) {
      clearTimeout(id);
      const lastAttempt = attempt === retries;
      console.warn(`[fetchWithRetry] attempt ${attempt}/${retries} failed:`, err && err.message ? err.message : err);
      if (lastAttempt) throw err;
      const backoff = Math.round(initialDelay * Math.pow(factor, attempt - 1));
      console.log(`[fetchWithRetry] retrying in ${backoff}ms...`);
      await delay(backoff);
    }
  }
}

module.exports = { fetchWithRetry };
JS

echo "[4/8] Writing monitor-utils.js (status storage, follower parsing, embed helper)"
cat > monitor-utils.js <<'JS'
const fs = require('fs').promises;
const path = require('path');
const STATUS_FILE = path.join(__dirname, 'status.json');

async function loadStatuses() {
  try {
    const raw = await fs.readFile(STATUS_FILE, 'utf8');
    return JSON.parse(raw);
  } catch (e) {
    return {};
  }
}

async function saveStatuses(obj) {
  await fs.writeFile(STATUS_FILE, JSON.stringify(obj, null, 2), 'utf8');
}

async function fetchFollowersCount(username) {
  try {
    const res = await fetch(`https://www.instagram.com/${username}/`, {
      headers: {
        'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/100 Safari/537.36',
        Accept: 'text/html'
      },
    });

    if (!res.ok) {
      return null;
    }

    const text = await res.text();
    const m = /"edge_followed_by":\{"count":([0-9]+)\}/.exec(text);
    if (m && m[1]) return parseInt(m[1], 10);

    const m2 = /([\d,\.]+)\s+Followers/.exec(text);
    if (m2 && m2[1]) return parseInt(m2[1].replace(/[,\.\s]/g, ''), 10);

    return null;
  } catch (err) {
    return null;
  }
}

function formatDuration(ms) {
  if (!ms || ms < 1000) return '0s';
  const s = Math.floor(ms / 1000);
  const days = Math.floor(s / 86400);
  const hours = Math.floor((s % 86400) / 3600);
  const minutes = Math.floor((s % 3600) / 60);
  const seconds = s % 60;
  const parts = [];
  if (days) parts.push(`${days}d`);
  if (hours) parts.push(`${hours}h`);
  if (minutes) parts.push(`${minutes}m`);
  if (seconds) parts.push(`${seconds}s`);
  return parts.join(' ');
}

async function handleStatus(username, currentState, sendEmbed) {
  const statuses = await loadStatuses();
  const now = Date.now();
  const prev = statuses[username] || null;

  if (!prev) {
    statuses[username] = {
      lastKnown: currentState,
      lastChange: now,
      lastFollowers: null,
      history: [ { status: currentState, at: now, followers: null } ]
    };
    await saveStatuses(statuses);
    return;
  }

  if (prev.lastKnown === currentState) {
    const followers = await fetchFollowersCount(username);
    prev.lastFollowers = followers;
    prev.history.push({ status: currentState, at: now, followers });
    statuses[username] = prev;
    await saveStatuses(statuses);
    return;
  }

  const prevAt = prev.lastChange || now;
  const durationMs = now - prevAt;
  const durationStr = formatDuration(durationMs);
  const followers = await fetchFollowersCount(username);

  const was = prev.lastKnown;
  const nowState = currentState;
  const title = (nowState === 'unavailable' || nowState === 'banned') ? `⚠️ ${username} appears to be banned/unavailable` : `✅ ${username} is active again`;

  const embed = {
    title,
    fields: [
      { name: 'Username', value: username, inline: true },
      { name: 'Now', value: nowState === 'unavailable' ? 'Unavailable/Banned' : 'Active', inline: true },
      { name: 'Previous state', value: was === 'unavailable' ? 'Unavailable/Banned' : 'Active', inline: true },
      { name: 'Time in previous state', value: durationStr, inline: true },
      { name: 'Followers (now)', value: followers !== null ? String(followers) : 'Unknown', inline: true },
      { name: 'Timestamp', value: new Date(now).toISOString(), inline: false }
    ],
    timestamp: new Date(now).toISOString()
  };

  try {
    await sendEmbed(embed);
  } catch (e) {
    console.error('Failed to send embed:', e);
  }

  prev.lastKnown = currentState;
  prev.lastChange = now;
  prev.lastFollowers = followers;
  prev.history.push({ status: currentState, at: now, followers });
  statuses[username] = prev;
  await saveStatuses(statuses);
}

module.exports = {
  loadStatuses,
  saveStatuses,
  fetchFollowersCount,
  handleStatus,
  formatDuration
};
JS

echo "[5/8] Creating runloop.sh (fallback infinite restart loop)"
cat > runloop.sh <<'SH'
#!/data/data/com.termux/files/usr/bin/bash
cd /data/data/com.termux/files/home/ig-monitor
mkdir -p logs
while true; do
  echo "Starting node at $(date)" >> logs/out.log
  node index.js >> logs/out.log 2>> logs/err.log
  RET=$?
  echo "node exited with code $RET at $(date). Restarting in 5s..." >> logs/out.log
  sleep 5
done
SH
chmod +x runloop.sh

echo "[6/8] Creating Termux:Boot start script at ~/.termux/boot/startbot.sh"
mkdir -p ~/.termux/boot
cat > ~/.termux/boot/startbot.sh <<'SH'
#!/data/data/com.termux/files/usr/bin/bash
termux-wake-lock
cd /data/data/com.termux/files/home/ig-monitor
# prefer pm2 if available
if command -v pm2 >/dev/null 2>&1; then
  pm2 resurrect || pm2 start index.js --name igmonitor --output ./logs/out.log --error ./logs/err.log --restart-delay 2000
  pm2 save
else
  nohup bash runloop.sh >> ./logs/out.log 2>> ./logs/err.log &
fi
SH
chmod +x ~/.termux/boot/startbot.sh

echo "[7/8] Backing up index.js to index.js.bak and prepending global error handlers"
if [ -f index.js ]; then
  cp index.js index.js.bak
  cat > /tmp/bot-header.js <<'HDR'
process.on('unhandledRejection', (reason, p) => {
  console.error('UNHANDLED REJECTION', reason && reason.stack ? reason.stack : reason);
  process.exit(1);
});
process.on('uncaughtException', (err) => {
  console.error('UNCAUGHT EXCEPTION', err && err.stack ? err.stack : err);
  process.exit(1);
});
HDR
  cat /tmp/bot-header.js index.js.bak > index.js
  rm /tmp/bot-header.js
  echo "index.js backed up (index.js.bak) and header prepended."
else
  echo "Warning: index.js not found. Please make sure your main file is named index.js in this folder."
fi

echo "[8/8] Done. Files created: net-utils.js, monitor-utils.js, runloop.sh, ~/.termux/boot/startbot.sh"
echo "Next steps:"
echo " - Edit index.js where you make network requests to use fetchWithRetry (see net-utils.js)."
echo " - Use monitor-utils.js.handleStatus(username, state, sendEmbedFn) to get stored status + follower + duration embeds."
echo " - To run now using runloop: ./runloop.sh &"
echo " - Recommended: install pm2 (npm i -g pm2) and run under pm2: pm2 start index.js --name igmonitor --output ./logs/out.log --error ./logs/err.log --restart-delay 2000 ; pm2 save"
echo " - To acquire wakelock now: termux-wake-lock"
