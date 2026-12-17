-- Forensics lab: resolves a filled_evidence_bag item back to a citizen (DNA /
-- fingerprint match) or a registered firearm owner (ballistics / serial match).

local function findCitizenByFingerprint(fingerprint)
    if not fingerprint then return nil end
    local row = MySQL.single.await(
        "SELECT citizenid, charinfo FROM players WHERE JSON_UNQUOTE(JSON_EXTRACT(metadata, '$.fingerprint')) = ?",
        { fingerprint })
    if not row then return nil end
    local charinfo = json.decode(row.charinfo)
    return { citizenid = row.citizenid, name = charinfo.firstname .. ' ' .. charinfo.lastname }
end

-- Bagged blood evidence stores `dnalabel`, which is the donor's citizenid
-- hex-encoded byte-by-byte (see client/evidence.lua's DnaHash) - decode it
-- back to a real citizenid before looking the profile up.
local function decodeDnaLabel(dnalabel)
    if not dnalabel or #dnalabel % 2 ~= 0 then return nil end
    local ok, decoded = pcall(function()
        return (dnalabel:gsub('..', function(hex) return string.char(tonumber(hex, 16)) end))
    end)
    if not ok then return nil end
    return decoded
end

local function findCitizenByDnaLabel(dnalabel)
    local citizenid = decodeDnaLabel(dnalabel)
    if not citizenid then return nil end
    local row = MySQL.single.await('SELECT citizenid, charinfo FROM players WHERE citizenid = ?', { citizenid })
    if not row then return nil end
    local charinfo = json.decode(row.charinfo)
    return { citizenid = row.citizenid, name = charinfo.firstname .. ' ' .. charinfo.lastname }
end

-- A weapon's serial ("serie") is stamped into its item info when purchased/
-- registered. A player's carried items live on the player itself, not in
-- qb-inventory's `inventories` table (that table only backs non-player
-- containers - stashes/gloveboxes/trunks/drops). So: check online players'
-- live PlayerData.items first, then fall back to the persisted
-- players.inventory JSON column for anyone offline.
local function findWeaponOwnerBySerial(serie)
    if not serie then return nil end
    local serieStr = tostring(serie)

    for _, Player in pairs(QBCore.Functions.GetQBPlayers()) do
        for _, invItem in pairs(Player.PlayerData.items or {}) do
            if invItem and invItem.info and invItem.info.serie and tostring(invItem.info.serie) == serieStr then
                return { citizenid = Player.PlayerData.citizenid, name = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname }
            end
        end
    end

    local rows = MySQL.query.await("SELECT citizenid, charinfo, inventory FROM players WHERE inventory LIKE ?", { '%' .. serieStr .. '%' })
    for _, row in pairs(rows or {}) do
        local ok, items = pcall(json.decode, row.inventory)
        if ok and type(items) == 'table' then
            for _, invItem in pairs(items) do
                if invItem and invItem.info and invItem.info.serie and tostring(invItem.info.serie) == serieStr then
                    local charinfo = json.decode(row.charinfo)
                    return { citizenid = row.citizenid, name = charinfo.firstname .. ' ' .. charinfo.lastname }
                end
            end
        end
    end

    return nil
end

--- Analyzes a filled_evidence_bag item's info payload and returns a result
--- describing what the lab found.
local function analyzeEvidence(evidenceInfo)
    if not evidenceInfo or not evidenceInfo.type then return { kind = 'unknown', match = nil } end

    if evidenceInfo.type == 'fingerprint' then
        return { kind = 'fingerprint', match = findCitizenByFingerprint(evidenceInfo.fingerprint) }
    elseif evidenceInfo.type == 'blood' then
        return { kind = 'dna', match = findCitizenByDnaLabel(evidenceInfo.dnalabel) }
    elseif evidenceInfo.type == 'casing' then
        return { kind = 'ballistics', match = findWeaponOwnerBySerial(evidenceInfo.serie) }
    end

    return { kind = 'unknown', match = nil }
end

-- Officer must be holding at least one filled_evidence_bag; analyzes the
-- first one found and consumes it (the lab "uses up" the sample).
RegisterNetEvent('qb-policejob:server:requestEvidenceAnalysis', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Player.PlayerData.job.type ~= 'leo' then return end

    local slotFound, evidenceInfo = nil, nil
    for slot, item in pairs(Player.PlayerData.items or {}) do
        if item and item.name == 'filled_evidence_bag' then
            slotFound = slot
            evidenceInfo = item.info
            break
        end
    end

    if not evidenceInfo then
        TriggerClientEvent('qb-policejob:client:evidenceAnalysisResult', src, nil)
        return
    end

    local result = analyzeEvidence(evidenceInfo)
    exports['qb-inventory']:RemoveItem(src, 'filled_evidence_bag', 1, slotFound, 'qb-policejob:server:requestEvidenceAnalysis')
    TriggerClientEvent('qb-policejob:client:evidenceAnalysisResult', src, result)
end)

-- Fingerprint Scanner item -------------------------------------------------

QBCore.Functions.CreateUseableItem('fingerprint_scanner', function(source)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then
        TriggerClientEvent('QBCore:Notify', source, Lang:t('error.on_duty_police_only'), 'error')
        return
    end
    TriggerClientEvent('qb-policejob:client:useFingerprintScanner', source)
end)

RegisterNetEvent('qb-policejob:server:completeFingerprintScan', function(targetServerId)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Player.PlayerData.job.type ~= 'leo' then return end

    local Target = QBCore.Functions.GetPlayer(tonumber(targetServerId))
    if not Target then return end

    local fingerprintId = Target.PlayerData.metadata.fingerprint
    if not fingerprintId then return end

    TriggerClientEvent('qb-policejob:client:fingerprintScanResult', src, fingerprintId)
end)
