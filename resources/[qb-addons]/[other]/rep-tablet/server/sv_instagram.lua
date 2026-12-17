-- Pulse: the tablet's social feed.
Core = Core or exports['qb-core']:GetCoreObject()

CreateThread(function()
    exports.oxmysql:execute([[
        CREATE TABLE IF NOT EXISTS `rep_tablet_posts` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `citizenid` VARCHAR(50) NOT NULL,
            `author` VARCHAR(100) NOT NULL,
            `image` VARCHAR(255) NULL,
            `caption` TEXT NOT NULL,
            `likes` INT NOT NULL DEFAULT 0,
            `liked_by` LONGTEXT NULL,
            `created_at` BIGINT NOT NULL,
            PRIMARY KEY (`id`)
        )
    ]])
end)

local function toPostList(rows, citizenid)
    local posts = {}
    for _, row in ipairs(rows or {}) do
        local likedBy = {}
        if row.liked_by and row.liked_by ~= '' then
            local ok, decoded = pcall(json.decode, row.liked_by)
            if ok and decoded then likedBy = decoded end
        end
        local likedByMe = false
        for _, cid in ipairs(likedBy) do
            if cid == citizenid then likedByMe = true break end
        end
        posts[#posts + 1] = {
            id = row.id,
            author = row.author,
            image = row.image,
            caption = row.caption,
            likes = row.likes,
            likedByMe = likedByMe,
            mine = row.citizenid == citizenid,
            createdAt = row.created_at,
        }
    end
    return posts
end

local function fetchFeed(citizenid)
    local rows = exports.oxmysql:executeSync('SELECT * FROM rep_tablet_posts ORDER BY id DESC LIMIT ?', { (Config.Feed and Config.Feed.feedSize) or 50 })
    return toPostList(rows, citizenid)
end

--- only https links to the configured image hosts are kept (anything else is dropped, never stored)
local function cleanImage(url)
    if type(url) ~= 'string' then return nil end
    url = url:gsub('^%s+', ''):gsub('%s+$', '')
    if url == '' or #url > 255 then return nil end
    local host = url:match('^https://([^/%?#]+)')
    if not host then return nil end
    host = host:lower()
    for _, allowed in ipairs((Config.Feed and Config.Feed.imageHosts) or {}) do
        if host == allowed then return url end
    end
    return nil
end

Core.Functions.CreateCallback('rep-tablet:callback:getInstaFeed', function(source, cb)
    local Player = Core.Functions.GetPlayer(source)
    if not Player then return cb({}) end
    cb(fetchFeed(Player.PlayerData.citizenid))
end)

local lastPost = {}

Core.Functions.CreateCallback('rep-tablet:callback:createInstaPost', function(source, cb, data)
    local Player = Core.Functions.GetPlayer(source)
    if not Player then return cb({}) end
    local cid = Player.PlayerData.citizenid
    if type(data) ~= 'table' then return cb(fetchFeed(cid)) end
    local nowMs = GetGameTimer()
    if lastPost[source] and (nowMs - lastPost[source]) < ((Config.Feed and Config.Feed.postCooldownMs) or 5000) then
        return cb(fetchFeed(cid))
    end
    local caption = tostring(data.caption or ''):gsub('[%c]', ' '):sub(1, (Config.Feed and Config.Feed.maxCaption) or 280)
    local image = cleanImage(data.image)
    if caption:gsub('%s', '') == '' and not image then return cb(fetchFeed(cid)) end
    lastPost[source] = nowMs
    local author = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname
    exports.oxmysql:insert('INSERT INTO rep_tablet_posts (citizenid, author, image, caption, created_at) VALUES (?, ?, ?, ?, ?)', {
        cid, author, image, caption, os.time() * 1000
    })
    cb(fetchFeed(cid))
end)

Core.Functions.CreateCallback('rep-tablet:callback:toggleInstaLike', function(source, cb, postId)
    local Player = Core.Functions.GetPlayer(source)
    postId = tonumber(postId)
    if not Player or not postId then return cb({}) end
    local citizenid = Player.PlayerData.citizenid
    local rows = exports.oxmysql:executeSync('SELECT liked_by FROM rep_tablet_posts WHERE id = ?', { postId })
    local row = rows and rows[1]
    if row then
        local likedBy = {}
        if row.liked_by and row.liked_by ~= '' then
            local ok, decoded = pcall(json.decode, row.liked_by)
            if ok and decoded then likedBy = decoded end
        end
        local alreadyLiked, likedIndex = false, nil
        for i, cid in ipairs(likedBy) do
            if cid == citizenid then alreadyLiked = true likedIndex = i break end
        end
        if alreadyLiked then table.remove(likedBy, likedIndex) else likedBy[#likedBy + 1] = citizenid end
        exports.oxmysql:update('UPDATE rep_tablet_posts SET likes = ?, liked_by = ? WHERE id = ?', { #likedBy, json.encode(likedBy), postId })
    end
    cb(fetchFeed(citizenid))
end)

-- you can delete your own posts; staff with the qb 'admin' permission can delete any
Core.Functions.CreateCallback('rep-tablet:callback:deleteInstaPost', function(source, cb, postId)
    local Player = Core.Functions.GetPlayer(source)
    postId = tonumber(postId)
    if not Player or not postId then return cb({}) end
    local cid = Player.PlayerData.citizenid
    local okA, isAdmin = pcall(Core.Functions.HasPermission, source, 'admin')
    if okA and isAdmin then
        exports.oxmysql:executeSync('DELETE FROM rep_tablet_posts WHERE id = ?', { postId })
    else
        exports.oxmysql:executeSync('DELETE FROM rep_tablet_posts WHERE id = ? AND citizenid = ?', { postId, cid })
    end
    cb(fetchFeed(cid))
end)

AddEventHandler('playerDropped', function() lastPost[source] = nil end)
