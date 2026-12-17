-- Forensics lab ped + menu: analyze a bagged piece of evidence (fingerprint,
-- blood/DNA, or bullet casing) and get back who/what it matches, if anyone.

local forensicsPed = nil

local function openForensicsMenu()
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return
    end

    exports['qb-menu']:openMenu({
        { header = Lang:t('menu.forensics_title'), isMenuHeader = true },
        { header = Lang:t('menu.forensics_analyze'), txt = Lang:t('menu.forensics_analyze_txt'), params = { event = 'qb-policejob:client:analyzeEvidenceItem' } },
        { header = Lang:t('menu.close'), params = { event = 'qb-menu:client:closeMenu' } },
    })
end

RegisterNetEvent('qb-policejob:client:analyzeEvidenceItem', function()
    exports['qb-menu']:closeMenu()
    TriggerServerEvent('qb-policejob:server:requestEvidenceAnalysis')
end)

RegisterNetEvent('qb-policejob:client:evidenceAnalysisResult', function(result)
    if not result then
        QBCore.Functions.Notify(Lang:t('error.no_evidence_bag'), 'error')
        return
    end

    if result.kind == 'unknown' or not result.match then
        QBCore.Functions.Notify(Lang:t('info.no_forensic_match'), 'error')
        return
    end

    local label
    if result.kind == 'fingerprint' then
        label = Lang:t('info.fingerprint_match', { value = result.match.name })
    elseif result.kind == 'dna' then
        label = Lang:t('info.dna_match', { value = result.match.name })
    elseif result.kind == 'ballistics' then
        label = Lang:t('info.ballistics_match', { value = result.match.name })
    end

    QBCore.Functions.Notify(label, 'success', 8000)
end)

CreateThread(function()
    local cfg = Config.Forensics.ped
    RequestModel(cfg.model)
    while not HasModelLoaded(cfg.model) do Wait(10) end
    forensicsPed = CreatePed(4, cfg.model, cfg.coords.x, cfg.coords.y, cfg.coords.z - 1.0, cfg.coords.w, false, true)
    FreezeEntityPosition(forensicsPed, true)
    SetEntityInvincible(forensicsPed, true)
    SetBlockingOfNonTemporaryEvents(forensicsPed, true)

    exports['ox_target']:AddTargetEntity(forensicsPed, {
        options = {
            {
                type = 'client',
                event = 'qb-policejob:client:openForensicsMenu',
                icon = 'fas fa-magnifying-glass',
                label = Lang:t('target.open_forensics'),
                jobType = 'leo',
            },
        },
        distance = Config.Forensics.menuRadius
    })
end)

RegisterNetEvent('qb-policejob:client:openForensicsMenu', function()
    openForensicsMenu()
end)
