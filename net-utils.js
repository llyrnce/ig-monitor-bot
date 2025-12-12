const { setTimeout: delay } = require('timers/promises');

async function fetchWithRetry(fetchFn, args = [], {
  retries = 8,
  initialDelay = 1000,
  factor = 2,
  timeout = 30000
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
