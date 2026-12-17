-- apex_carradio · shared/phone_bridge.lua
-- ═══════════════════════════════════════════════════════════════════════════
--  THE FILE TO EDIT IF YOUR PHONE IS NOT LISTED, OR BEHAVES DIFFERENTLY.
-- ═══════════════════════════════════════════════════════════════════════════
-- The head unit has a complete phone of its own (numbers, contacts, calls with
-- voice, texts). This file is how it plugs into the phone script your server
-- ALREADY runs, so a player keeps one number and one inbox between the phone
-- in their pocket and the screen in the dash. Config.Phone.System picks the
-- adapter ('auto' takes the first one whose resource is running).
--
-- Every adapter is OPTIONAL in every part. Whatever a phone does not expose,
-- the head unit does itself: two head units can always ring and text each
-- other. The console prints which parts are plugged in at start.
--
-- One adapter looks like this (all functions optional):
--
--   PhoneBridges['my-phone'] = {
--       name     = 'my-phone',      -- printed in the console
--       resource = 'my-phone',      -- the resource whose state means "running"
--       server = {
--           number      = function(src, cb) cb(number or nil) end,   -- the player's number
--           srcOf       = function(number) return src or nil end,     -- who holds a number now
--           sendMessage = function(src, fromNumber, toNumber, body) return true end, -- true = the PHONE delivered it
--           call        = function(src, number) return true end,      -- true = the PHONE placed the call
--           saveContact = function(src, name, number) end,
--           init        = function() end,   -- hook the phone's own events: call CPPhoneIncoming(src, from, name, body)
--                                           -- for a text that arrived through the phone, so the unit shows it too
--       },
--       client = {
--           number  = function() return number or nil end,   -- when only the client knows it
--           call    = function(number) return true end,      -- when calling is a client export
--           answer  = function() end,                        -- for a call the phone is running
--           decline = function() end,
--           hangup  = function() end,
--           install = function(mirror) end,   -- hook the phone's client events / state bags and call
--                                             -- mirror({state='ringing'|'dialling'|'active', name=, number=, outgoing=})
--                                             -- or mirror(nil, reason) when it ends — the unit's call card
--                                             -- then follows the phone's call
--       },
--   }
--
-- ⚠ Every call into another resource is wrapped in pcall by the caller, and
-- nothing in `server` runs on the client or the other way round. The export
-- names below are the ones in each phone's public documentation at the time
-- of writing; they are quoted on each adapter so a rename is a one-line fix.

PhoneBridges = PhoneBridges or {}

local function digits(n) return (tostring(n or ''):gsub('%D', '')) end

-- ─── apex_phone (Apex Scripts) ──────────────────────────────────────────────
-- server exports GetNumber(src), GetSourceFromNumber(number),
-- SendMessage(from, to, body); ox_lib callbacks apex_phone:startCall /
-- acceptCall / declineCall / endCall; client events apex_phone:callState,
-- apex_phone:callEnded, apex_phone:messageIn
PhoneBridges['apex_phone'] = {
    name = 'apex_phone', resource = 'apex_phone',
    server = {
        number = function(src, cb)
            local ok, n = pcall(function() return exports['apex_phone']:GetNumber(src) end)
            cb(ok and n or nil)
        end,
        -- VBRP: apex_phone's README documents GetSourceByNumber; try both names so either build works
        srcOf = function(number)
            local ok, s = pcall(function() return exports['apex_phone']:GetSourceFromNumber(number) end)
            if ok and s then return s end
            ok, s = pcall(function() return exports['apex_phone']:GetSourceByNumber(number) end)
            return ok and s or nil
        end,
        sendMessage = function(src, from, to, body) return exports['apex_phone']:SendMessage(from, to, body) == true end,
        -- calls are placed from the client (ox_lib callback), and the phone's
        -- own screens ring the other side
        call = function(src, number) TriggerClientEvent('apex_carradio:phone:bridgeCall', src, number) return true end,
    },
    -- ⚠ these go through ox_lib's callbacks, so `lib` has to exist in THIS
    -- resource: fxmanifest loads '@ox_lib/init.lua' on the client for that
    -- (apex_phone needs ox_lib anyway, so it is always there when this is)
    client = {
        call = function(number)
            if not lib then error('ox_lib is not loaded in apex_carradio (fxmanifest: @ox_lib/init.lua)') end
            local r = lib.callback.await('apex_phone:startCall', false, number, false)
            return type(r) == 'table' and r.ok == true
        end,
        answer  = function(id) lib.callback.await('apex_phone:acceptCall', false, id) end,
        decline = function(id) lib.callback.await('apex_phone:declineCall', false, id) end,
        hangup  = function(id) lib.callback.await('apex_phone:endCall', false, id) end,
        install = function(mirror)
            RegisterNetEvent('apex_phone:callState', function(p)
                if type(p) ~= 'table' then return end
                mirror({ id = p.id, state = p.state == 'active' and 'active' or (p.state == 'ringing' and 'ringing' or 'dialling'),
                         name = p.name, number = p.number, outgoing = p.outgoing == true })
            end)
            RegisterNetEvent('apex_phone:callEnded', function(p) mirror(nil, type(p) == 'table' and p.reason or 'ended') end)
            RegisterNetEvent('apex_phone:messageIn', function(row)
                if type(row) == 'table' then TriggerServerEvent('apex_carradio:phone:mirrorText', row.sender, nil, row.body) end
            end)
        end,
    },
}

-- ─── lb-phone ───────────────────────────────────────────────────────────────
-- docs.lbscripts.com · server GetEquippedPhoneNumber(src), GetSourceFromNumber(n),
-- SendMessage(from, to, message), CreateCall({source, phoneNumber}, callee),
-- EndCall(src); event lb-phone:messages:messageSent; player state bags
-- onCallWith / callAnswered
PhoneBridges['lb-phone'] = {
    name = 'lb-phone', resource = 'lb-phone',
    server = {
        number = function(src, cb)
            local ok, n = pcall(function() return exports['lb-phone']:GetEquippedPhoneNumber(src) end)
            cb(ok and n or nil)
        end,
        srcOf = function(number) return exports['lb-phone']:GetSourceFromNumber(number) end,
        sendMessage = function(src, from, to, body)
            local r = exports['lb-phone']:SendMessage(from, to, body)
            return r ~= nil and r ~= false
        end,
        call = function(src, number)
            local from = exports['lb-phone']:GetEquippedPhoneNumber(src)
            if not from then return false end
            local id = exports['lb-phone']:CreateCall({ source = src, phoneNumber = from }, number)
            return id ~= nil and id ~= false
        end,
        hangup = function(src) exports['lb-phone']:EndCall(src) end,
        init = function()
            AddEventHandler('lb-phone:messages:messageSent', function(m)
                if type(m) ~= 'table' then return end
                local to = exports['lb-phone']:GetSourceFromNumber(m.recipient)
                if to and CPPhoneIncoming then CPPhoneIncoming(to, m.sender, nil, m.message) end
            end)
        end,
    },
    client = {
        number = function() return exports['lb-phone']:GetEquippedPhoneNumber() end,
        hangup = function() TriggerServerEvent('apex_carradio:phone:bridgeHangup') end,
        install = function(mirror)
            -- the call lives in the phone; the unit only follows it
            AddStateBagChangeHandler('onCallWith', nil, function(bag, _, value)
                if bag ~= ('player:' .. GetPlayerServerId(PlayerId())) then return end
                if value then mirror({ state = 'active', name = 'Call', number = '' }) else mirror(nil, 'ended') end
            end)
        end,
    },
}

-- ─── qs-smartphone (Quasar; the current docs use one resource name) ────────
-- quasar-store.com/docs · server GetCurrentPhoneNumber(src), endCallBySource(src),
-- SendNewMessageFromApp(src, appName, text); client call(number, 'audio');
-- client events phone:incomingCall(callData), phone:callState(session)
local function qsBridge(res)
    return {
        name = res, resource = res,
        server = {
            number = function(src, cb)
                local ok, n = pcall(function() return exports[res]:GetCurrentPhoneNumber(src) end)
                cb(ok and n or nil)
            end,
            sendMessage = function(src, from, to, body)
                for _, id in ipairs(GetPlayers()) do
                    local ok, n = pcall(function() return exports[res]:GetCurrentPhoneNumber(tonumber(id)) end)
                    if ok and n and digits(n) == digits(to) then
                        exports[res]:SendNewMessageFromApp(tonumber(id), 'Car Radio', body)
                        return true
                    end
                end
                return false
            end,
            call = function(src, number) TriggerClientEvent('apex_carradio:phone:bridgeCall', src, number) return true end,
            hangup = function(src) exports[res]:endCallBySource(src) end,
        },
        client = {
            call = function(number)
                local r = exports[res]:call(number, 'audio')
                return type(r) == 'table' and r.success == true
            end,
            hangup = function() TriggerServerEvent('apex_carradio:phone:bridgeHangup') end,
            install = function(mirror)
                AddEventHandler('phone:incomingCall', function(d)
                    mirror({ state = 'ringing', name = type(d) == 'table' and d.callerNumber or 'Call', number = type(d) == 'table' and d.callerNumber or '', outgoing = false })
                end)
                AddEventHandler('phone:callState', function(s)
                    local phase = type(s) == 'table' and tostring(s.phase or '') or ''
                    if phase == 'ended' or phase == 'idle' then mirror(nil, 'ended')
                    elseif phase == 'connected' or phase == 'active' then mirror({ state = 'active', name = 'Call', number = '' })
                    end
                end)
            end,
        },
    }
end
PhoneBridges['qs-smartphone'] = qsBridge('qs-smartphone')
PhoneBridges['qs-smartphone-pro'] = qsBridge('qs-smartphone-pro')

-- ─── qb-phone (qbcore-framework) ────────────────────────────────────────────
-- no public exports: the number is PlayerData.charinfo.phone, qb-core finds a
-- player by phone, and the phone's own client→server events carry the call
PhoneBridges['qb-phone'] = {
    name = 'qb-phone', resource = 'qb-phone',
    server = {
        number = function(src, cb)
            local ok, n = pcall(function()
                local p = exports['qb-core']:GetCoreObject().Functions.GetPlayer(src)
                return p and p.PlayerData and p.PlayerData.charinfo and p.PlayerData.charinfo.phone
            end)
            cb(ok and n and tostring(n) or nil)
        end,
        srcOf = function(number)
            local p = exports['qb-core']:GetCoreObject().Functions.GetPlayerByPhone(number)
            return p and p.PlayerData and p.PlayerData.source or nil
        end,
        call = function(src, number) TriggerClientEvent('apex_carradio:phone:bridgeCall', src, number) return true end,
    },
    client = (function()
        -- the number on the other end, kept so hang up / answer can name it
        -- (qb-phone's events carry the other side's number, not a call id)
        local other = nil
        return {
            call = function(number)
                local pd = exports['qb-core']:GetCoreObject().Functions.GetPlayerData()
                local mine = digits(pd and pd.charinfo and pd.charinfo.phone)
                local theirs = digits(number)
                if mine == '' or theirs == '' then return false end
                local callId = math.ceil((tonumber(mine) + tonumber(theirs)) / 100)
                other = number
                TriggerServerEvent('qb-phone:server:CallContact', { number = number }, callId, false)
                TriggerServerEvent('qb-phone:server:SetCallState', true)
                return true
            end,
            answer = function()
                if not other then return end
                TriggerServerEvent('qb-phone:server:AnswerCall', { TargetData = { number = other } })
                TriggerServerEvent('qb-phone:server:SetCallState', true)
            end,
            decline = function()
                if not other then return end
                TriggerServerEvent('qb-phone:server:CancelCall', { TargetData = { number = other } })
                TriggerServerEvent('qb-phone:server:SetCallState', false)
            end,
            hangup = function()
                if not other then return end
                TriggerServerEvent('qb-phone:server:CancelCall', { TargetData = { number = other } })
                TriggerServerEvent('qb-phone:server:SetCallState', false)
            end,
            install = function(mirror)
                RegisterNetEvent('qb-phone:client:GetCalled', function(caller, _, anon)
                    other = tostring(caller or '')
                    mirror({ state = 'ringing', name = anon and 'Private number' or tostring(caller), number = other, outgoing = false })
                end)
                RegisterNetEvent('qb-phone:client:AnswerCall', function() mirror({ state = 'active', name = other or 'Call', number = other or '' }) end)
                RegisterNetEvent('qb-phone:client:CancelCall', function() other = nil mirror(nil, 'ended') end)
            end,
        }
    end)(),
}

-- ─── npwd (Project Error) ───────────────────────────────────────────────────
-- projecterror.dev · server getPlayerData({source}) → {phoneNumber},
-- emitMessage({senderNumber, targetNumber, message}); client getPhoneNumber(),
-- startPhoneCall(number), endCall(), isInCall()
PhoneBridges['npwd'] = {
    name = 'npwd', resource = 'npwd',
    server = {
        number = function(src, cb)
            local ok, d = pcall(function() return exports.npwd:getPlayerData({ source = src }) end)
            cb(ok and type(d) == 'table' and d.phoneNumber or nil)
        end,
        sendMessage = function(src, from, to, body)
            exports.npwd:emitMessage({ senderNumber = from, targetNumber = to, message = body })
            return true
        end,
        call = function(src, number) TriggerClientEvent('apex_carradio:phone:bridgeCall', src, number) return true end,
    },
    client = {
        number = function() return exports.npwd:getPhoneNumber() end,
        call = function(number) exports.npwd:startPhoneCall(number) return true end,
        hangup = function() exports.npwd:endCall() end,
    },
}

-- ─── gksphone v2 ────────────────────────────────────────────────────────────
-- docs.gkshop.org · server GetPhoneBySource(src), GetSourceByPhone(n),
-- SendMessage(from, to, message), CreateCall(src, {number}), EndCall(src);
-- event gksphone:messages:messageSent; client PhoneNumber(), EndCall()
PhoneBridges['gksphone'] = {
    name = 'gksphone', resource = 'gksphone',
    server = {
        number = function(src, cb)
            local ok, n = pcall(function() return exports['gksphone']:GetPhoneBySource(src) end)
            cb(ok and n or nil)
        end,
        srcOf = function(number) return exports['gksphone']:GetSourceByPhone(number) end,
        sendMessage = function(src, from, to, body)
            local r = exports['gksphone']:SendMessage(from, to, body)
            return type(r) == 'table' and r.status == true
        end,
        call = function(src, number) return exports['gksphone']:CreateCall(src, { number = number }) == true end,
        hangup = function(src) exports['gksphone']:EndCall(src) end,
        init = function()
            AddEventHandler('gksphone:messages:messageSent', function(m)
                if type(m) == 'table' and m.receiverSource and CPPhoneIncoming then
                    CPPhoneIncoming(m.receiverSource, m.senderNumber, nil, type(m.message) == 'string' and m.message or '')
                end
            end)
        end,
    },
    client = {
        number = function() return exports['gksphone']:PhoneNumber() end,
        hangup = function() exports['gksphone']:EndCall() end,
    },
}

-- ─── roadphone / roadphone pro ──────────────────────────────────────────────
-- docs.roadshop.org · server getPlayerFromPhone(n), sendMessage(from, to, msg);
-- client getPhoneNumber(), startCall(n), acceptCall(), declineCall(), endCall();
-- client events roadphone:client:incomingcall, acceptIncomingCall, endCall,
-- roadphone:receiveMessage
PhoneBridges['roadphone'] = {
    name = 'roadphone', resource = 'roadphone',
    server = {
        number = function(src, cb)
            local ok, n = pcall(function()
                return exports['roadphone'].GetPhoneNumberBySource and exports['roadphone']:GetPhoneNumberBySource(src) or nil
            end)
            if ok and n then cb(n) return end
            TriggerClientEvent('apex_carradio:phone:bridgeNumber', src)   -- the original build only knows it client-side
            cb(nil)
        end,
        srcOf = function(number) return exports['roadphone']:getPlayerFromPhone(number) end,
        sendMessage = function(src, from, to, body) return exports['roadphone']:sendMessage(from, to, body) == true end,
        call = function(src, number) TriggerClientEvent('apex_carradio:phone:bridgeCall', src, number) return true end,
    },
    client = {
        number = function() return exports['roadphone']:getPhoneNumber() end,
        call = function(number) exports['roadphone']:startCall(number, false) return true end,
        answer = function() exports['roadphone']:acceptCall() end,
        decline = function() exports['roadphone']:declineCall() end,
        hangup = function() exports['roadphone']:endCall() end,
        install = function(mirror)
            RegisterNetEvent('roadphone:client:incomingcall', function(number, anon)
                mirror({ state = 'ringing', name = anon and 'Private number' or tostring(number), number = tostring(number or ''), outgoing = false })
            end)
            RegisterNetEvent('roadphone:client:acceptIncomingCall', function() mirror({ state = 'active', name = 'Call', number = '' }) end)
            RegisterNetEvent('roadphone:client:endCall', function() mirror(nil, 'ended') end)
            RegisterNetEvent('roadphone:receiveMessage', function(message, isOwner, from)
                if tonumber(isOwner) ~= 1 then TriggerServerEvent('apex_carradio:phone:mirrorText', from, nil, message) end
            end)
        end,
    },
}

-- ─── yseries (TeamsGG) ──────────────────────────────────────────────────────
-- teamsgg.dev · server GetPhoneNumberBySourceId(src), GetPlayerSourceIdByPhoneNumber(n),
-- SendMessageTo(from, to, message), CallContact(target, targetSrc, caller, callerSrc),
-- EndCall(callId); event yseries:server:messages:sent; client CreateCall(n),
-- CancelCall(); player state bags inCall / callStatus
PhoneBridges['yseries'] = {
    name = 'yseries', resource = 'yseries',
    server = {
        number = function(src, cb)
            local ok, n = pcall(function() return exports.yseries:GetPhoneNumberBySourceId(src) end)
            cb(ok and n and tostring(n) or nil)
        end,
        srcOf = function(number) return exports.yseries:GetPlayerSourceIdByPhoneNumber(number) end,
        sendMessage = function(src, from, to, body) return exports.yseries:SendMessageTo(from, to, body) ~= nil end,
        call = function(src, number)
            local from = exports.yseries:GetPhoneNumberBySourceId(src)
            if not from then return false end
            local target = exports.yseries:GetPlayerSourceIdByPhoneNumber(number)
            return exports.yseries:CallContact(number, target, tostring(from), src) ~= nil
        end,
        init = function()
            RegisterNetEvent('yseries:server:messages:sent', function(m)
                if type(m) == 'table' and m.targetSource and CPPhoneIncoming then
                    CPPhoneIncoming(m.targetSource, m.sender, nil, type(m.content) == 'string' and m.content or '')
                end
            end)
        end,
    },
    client = {
        hangup = function() exports.yseries:CancelCall() end,
        install = function(mirror)
            AddStateBagChangeHandler('callStatus', nil, function(bag, _, v)
                if bag ~= ('player:' .. GetPlayerServerId(PlayerId())) then return end
                if type(v) ~= 'table' then mirror(nil, 'ended') return end
                local outgoing = v.callType == 'outgoing'
                mirror({ state = v.answered and 'active' or (outgoing and 'dialling' or 'ringing'),
                         name = tostring(outgoing and v.targetNumber or v.callerNumber or 'Call'),
                         number = tostring(outgoing and v.targetNumber or v.callerNumber or ''), outgoing = outgoing })
            end)
        end,
    },
}

-- ─── high-phone (High Scripts) ──────────────────────────────────────────────
-- docs.high-scripts.com · server getPlayerPhoneNumber(id), getPlayerByPhone(n),
-- sendMessage({sender, recipient, content, attachments}), endCall(id);
-- client startCall(number), endCall(); state bags phone:number, phone:call:active
PhoneBridges['high-phone'] = {
    name = 'high-phone', resource = 'high-phone',
    server = {
        number = function(src, cb)
            local ok, n = pcall(function() return exports['high-phone']:getPlayerPhoneNumber(src) end)
            cb(ok and n or nil)
        end,
        srcOf = function(number)
            local p = exports['high-phone']:getPlayerByPhone(number)
            if type(p) ~= 'table' then return nil end
            return p.source or p.id or (p.PlayerData and p.PlayerData.source) or nil
        end,
        sendMessage = function(src, from, to, body)
            exports['high-phone']:sendMessage({ sender = from, recipient = to, content = body, attachments = {} })
            return true
        end,
        call = function(src, number) TriggerClientEvent('apex_carradio:phone:bridgeCall', src, number) return true end,
        hangup = function(src) exports['high-phone']:endCall(src) end,
    },
    client = {
        number = function() return LocalPlayer.state['phone:number'] end,
        call = function(number) exports['high-phone']:startCall(number, false) return true end,
        hangup = function() exports['high-phone']:endCall() end,
        install = function(mirror)
            AddStateBagChangeHandler('phone:call:active', nil, function(bag, _, v)
                if bag ~= ('player:' .. GetPlayerServerId(PlayerId())) then return end
                if v then mirror({ state = 'active', name = 'Call', number = '' }) else mirror(nil, 'ended') end
            end)
        end,
    },
}

-- ─── okokPhone ──────────────────────────────────────────────────────────────
-- Its export page is not publicly readable, so nothing is wired: with
-- okokPhone the head unit keeps its own numbers and engine. Fill the two
-- tables in from your copy of the documentation to share the number.
PhoneBridges['okokphone'] = {
    name = 'okokPhone (no adapter: built-in engine)', resource = 'okokPhone',
    server = {}, client = {},
}
