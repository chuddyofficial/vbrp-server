# vbrp-pawnshop

QBCore pawn shop for Vice Beach Roleplay.

Dependencies:
- qb-core
- qb-target

Install:
1. Put `vbrp-pawnshop` in resources.
2. Add `ensure vbrp-pawnshop` to server.cfg.
3. Edit Config.Items in config.lua to use the exact item names from vbrp-scavenge.
4. Optional: set Config.Logging.webhook.

Security:
Prices are never accepted from the client. The server validates the configured item, live inventory quantity, configured price, removes the live inventory item, and then pays cash.

vbrp-scavenge integration is inventory-based, so no hard dependency is required.
