# vbrp-fivem-link

The in-game `/link <code>` command for Vice Beach Roleplay. It connects the QBCore character a player is on to their Discord account through **Account Manager**. The website is the **Link Portal**: https://link.chnexus.net

## How linking works

Each player has one Discord account, plus at most one linked game character and one linked Steam account.

- **Discord**: linked automatically when they log in to https://link.chnexus.net with Discord.
- **Steam**: linked on the website with Steam sign-in. This resource is not involved.
- **Game character** (this resource):
  1. The player gets a 6-digit code with `/link` in the Discord server, or with "Get link code" on https://link.chnexus.net/account. A code works once and expires after 10 minutes.
  2. In game, on the character they want to link, they type `/link <code>`.
  3. This resource sends the code and that character's `citizenid` to Account Manager. The `citizenid` always comes from QBCore on the server, never from the client.
  4. Account Manager saves the link and sends the player a Discord DM.

## Install

1. Put the folder in `resources/` and add `ensure vbrp-fivem-link` to `server.cfg`.
2. Add the secret to `secrets.cfg` (server only, `set` and not `setr`):
   ```cfg
   set account_manager_secret "the-secret"
   ```
   It must match Account Manager's secret. It is read with `GetConvar` on the server. `config.lua` is a server script only and holds no secret.
3. Restart the server (or the resource).

## What players see

| Result | Message |
|---|---|
| linked | Character linked to your Discord! Check your DMs. |
| `not_found` | That code doesn't exist. Get a new one with /link in Discord or at link.chnexus.net. |
| `expired` | That code has expired. Get a new one. |
| `already_used` | That code has already been used. Get a new one. |
| `citizen_already_linked` | This character is already linked to a different Discord account. Ask staff for help. |
| anything else (400, 401, 403, 500, 503, network) | Linking is unavailable right now, please try again later. (details go to the server console) |

A code is checked locally (6 digits) before anything is sent, and each player can try once every 5 seconds.

## Staff

`/linkinfo <server id>` (qb-core `admin` permission) shows which Discord account a character is linked to.

## Security notes

- The secret lives only in a server convar and in the `X-Account-Manager-Secret` header of server-to-server requests. Nothing here is sent to clients.
- If the secret ever leaks, change it in Account Manager and update `account_manager_secret`.
