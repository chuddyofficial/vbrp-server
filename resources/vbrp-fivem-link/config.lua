Config = {}

-- Loaded on the SERVER only (see fxmanifest.lua). Never move this file to shared_scripts or client_scripts.

-- Account Manager's API. The Link Portal website is https://link.chnexus.net
Config.ApiUrl = 'https://api.chnexus.net'

-- The Account Manager API secret. It must match Account Manager's secret exactly.
-- This file is loaded on the SERVER only (fxmanifest.lua), so the secret is never sent to a player. Keep it that way.
Config.ApiSecret = 'ed4cb0852f9a7e66ba4472b70fb29dc8be72d70f5e9474f9ed11ac20ce6e53fc'

-- Optional fallback: if ApiSecret above is empty, the server reads this convar instead (set account_manager_secret "..." in secrets.cfg).
Config.SecretConvar = 'account_manager_secret'

-- How long to wait for the API before telling the player it is taking too long (milliseconds).
Config.RequestTimeoutMs = 15000

-- One /link attempt per player every this many milliseconds (stops guessing codes).
Config.AttemptCooldownMs = 5000

-- Staff permission (qb-core) for /linkinfo.
Config.StaffPermission = 'admin'

-- Where players get a code.
Config.PortalUrl = 'https://link.chnexus.net'
