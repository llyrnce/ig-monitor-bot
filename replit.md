# Instagram Monitor Discord Bot

## Overview
A Discord bot that monitors Instagram accounts for ban and unban status changes. Get real-time notifications when an Instagram account gets banned or reactivated.

## Project Structure
```
ig-monitor/
├── index.js           # Main entry point with keep-alive Express server
├── index.js.backup.*  # Backup files containing the original bot logic
├── package.json       # Dependencies and scripts
├── README.md          # Project documentation
└── .env.example       # Example environment configuration
```

## Key Technologies
- **Runtime**: Node.js 20
- **Framework**: Discord.js v14
- **Web Server**: Express (for keep-alive on port 5000)
- **Environment**: dotenv for configuration

## Commands
| Command | Description |
|---------|-------------|
| `!banwatch <username>` | Monitor an Instagram account for bans |
| `!unbanwatch <username>` | Monitor a banned account for reactivation |
| `!banlist` | View all accounts being monitored for bans |
| `!unbanlist` | View all accounts being monitored for unbans |
| `!giveaccess <user_id>` | Grant bot access to a new user |
| `!help` | Display help message |

## Environment Variables Required
- `DISCORD_TOKEN` - Your Discord bot token (required)
- `ALLOWED_USER_IDS` - Comma-separated list of Discord user IDs who can use the bot
- `CHECK_INTERVAL` - Time between checks in milliseconds (default: 90000)

## Running the Bot
```bash
npm start
```

## Deployment
This is a Discord bot with a keep-alive Express server. It should be deployed as an "autoscale" deployment since it only needs to respond to incoming requests and Discord events.
