--[[
Help blocks that will show in the help page.
Add more blocks as needed.
This is Markdown, so please take that into account when writing the content.
]]

return { {
    ["title"] = "Getting Started",
    ["description"] = "Learn how to use the panel",
    ["content"] = [[
The `luxu_admin` panel is your web-based control center for server moderation, player management, and staff tooling.

Use it to:

- View connected players and open their management page.
- Search online players instantly with <kbd>Ctrl + K</kbd>.
- Manage offline players with the `off:` search operator.
- Review staff tools, punishments, notes, and other server utilities.

Tip: most actions are available directly from the player management view after selecting a player from the search modal or player list.
    ]]
},

    {
        ["title"] = "Quick Search",
        ["description"] = "Searching players is very easy",
        ["content"] = [[
Press <kbd>Ctrl + K</kbd> to open the search bar.

You can search by free text or by using operators.

<p class="font-semibold">Supported operators:</p>

- `off:` Search offline players.
- `nearby:` Search players near you within a radius.
- `job:` Filter players by job name or label.
- `grade:` Combine with `job:` to filter by job grade number or grade name.

<p class="font-semibold">Examples:</p>

- `1` finds the player with server id `1`.
- `john` searches online players by name and other indexed fields.
- `off:john` searches offline players.
- `nearby:50` finds players within a radius of `50`.
- `job:police` finds players with the police job.
- `job:police grade:officer` finds police players with the `officer` grade.
- `job:ems grade:4` finds EMS players with grade `4`.

Use the arrow keys to move through the results and press <kbd>Enter</kbd> to open the highlighted player.
    ]]
    },

    {
        ["title"] = "VBRP: Staff Tools",
        ["description"] = "The server's own admin tools next to this panel",
        ["content"] = [[
**Player buttons added for Vice Beach** (select a player, then look for these in the actions):

- **Saved jobs**: every job the character keeps in the multi-job list, with rank and hours on duty.
- **Job slot +1 / -1**: give or take an extra job slot (max 5 extra). Logged.
- **Career profile**: the character's levels, reputation and Beach Coins.
- **Gang info**: gang rank, gang level and reputation, gang account balance.
- Offline players have **Saved jobs** too.

**Other staff menus**

- `/gangadmin`: gang coordinators manage members, ranks, the gang account, reputation and territories. The Organizational Director can also create, edit and delete gangs.
- `/econadmin`: the economy and store admin panel (Beach Coins, XP, boosters, shop prices).
- `/mechanic` then the **Stations** tab: place service bays, parts counters and stashes for the mechanic shops.
- `/acecheck`: shows which permission groups you have (and why a menu will not open).

**Multi-job commands** (admin permission): `/addmultijob [id] [job] [grade]`, `/removemultijob [id] [job]`, `/viewjobs [id]`, `/setjobslots [id] [0-5]`.
    ]]
    },

    {
        ["title"] = "VBRP: Quick Menu extras",
        ["description"] = "Self-service shortcuts",
        ["content"] = [[
The Quick Menu has a few extras that only affect you:

- **Fix my vehicle**, **Clean my vehicle**, **Flip my vehicle**.
- **Clear waypoint**.

The Statistics page shows live blocks for staff on duty, gang members online, mechanic shop money and jobs done today, Beach Coins in circulation and how many characters use the multi-job list.

The teleport list has every job hub (recycling, sanitation, construction, fishing, parcel depot, truck yard, scrapyard, quarry, sawmill, salvage dock, garden centre) and the main services.
    ]]
    },

}
