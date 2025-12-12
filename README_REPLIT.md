Replit deployment helper

1) If your bot logic was in an older index.js, rename/move that file to bot_main.js:
   mv index.js.backup.<timestamp> bot_main.js

2) Ensure DISCORD_TOKEN is set in Replit Secrets after you import this repo.
3) Replit will run: npm start which will start the keep-alive webserver and then load bot_main.js
4) If your bot code exports start() that returns a Promise, wrapper will await it. Otherwise it simply requires your file.

