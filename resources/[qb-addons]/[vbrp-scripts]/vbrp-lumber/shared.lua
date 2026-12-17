-- shared: tree node list generated on a spiral around each site centre (identical on client and server)
Config.Nodes, Config.NodeList, Config.SiteById = {}, {}, {}

for _, site in ipairs(Config.Sites) do
    Config.SiteById[site.id] = site
    site.nodeIds = {}
    for i = 1, Config.TreeCount do
        local angle = i * 2.399963            -- golden angle
        local r = 10.0 + 3.6 * i               -- 13.6 .. ~60 m
        local id = site.id .. ':' .. i
        local node = {
            id = id, site = site.id, index = i,
            coords = vec3(site.center.x + math.cos(angle) * r, site.center.y + math.sin(angle) * r, site.center.z),
        }
        Config.Nodes[id] = node
        Config.NodeList[#Config.NodeList + 1] = node
        site.nodeIds[#site.nodeIds + 1] = id
    end
end
