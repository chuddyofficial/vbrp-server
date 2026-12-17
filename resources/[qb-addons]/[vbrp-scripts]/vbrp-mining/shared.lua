-- shared: builds the node list from Config.Sites (identical on client and server; coordinates only, no state)
Config.Nodes = {}      -- [id] = { id, site, type, coords }
Config.NodeList = {}   -- ordered
Config.SiteById = {}

for _, site in ipairs(Config.Sites) do
    Config.SiteById[site.id] = site
    site.nodeIds = {}
    for i, off in ipairs(site.offsets) do
        local id = site.id .. ':' .. i
        local node = {
            id = id, site = site.id, type = site.dropTable, index = i,
            coords = vec3(site.center.x + off[1], site.center.y + off[2], site.center.z + (off[3] or 0.0)),
        }
        Config.Nodes[id] = node
        Config.NodeList[#Config.NodeList + 1] = node
        site.nodeIds[#site.nodeIds + 1] = id
    end
end

Config.TierOrder = { common = 1, uncommon = 2, rare = 3, legendary = 4 }