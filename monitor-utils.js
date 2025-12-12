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
