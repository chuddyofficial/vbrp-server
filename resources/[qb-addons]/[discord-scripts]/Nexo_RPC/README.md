# MIRP Discord RPC

Standalone FiveM resource that updates Discord Rich Presence with:

- current online player count
- `Join Discord` button
- `Store` button

## Setup

1. Create a Discord application in the Discord developer portal.
2. Upload your large and optional small Rich Presence images there.
3. Edit `config.lua` and replace:
   - `YOUR_DISCORD_APP_ID`
   - `https://discord.gg/YOUR_INVITE`
   - `https://store.example.com`
   - asset keys like `logo`
4. Add `ensure MIRP_RPC` to your `server.cfg`.

## Notes

- Button labels are limited by Discord and are set to `Join Discord` and `Store`.
- The player count is pulled from the server, so it reflects actual connected players.
