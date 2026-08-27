local QBCore = exports['jd-core']:GetCoreObject()
local Core = {}
local ox_inventory = exports.ox_inventory

function Core.ReplaceString(text, search, replacement)
    return string.gsub(text, search, replacement)
end

function Core.RegisterCallback(name, callback)
    QBCore.Functions.CreateCallback(name, callback)
end

function Core.HaveItem(source, itemName)
    return ox_inventory:GetItemCount(source, itemName) or 0
end

function Core.GiveMoney(source, account, amount)
    local player = QBCore.Functions.GetPlayer(tonumber(source))
    if not player then return false end
    return player.Functions.AddMoney(account, tonumber(amount), 'jd-carstealing') ~= false
end

function Core.PlayersWithJob(jobName)
    local count = 0
    for _, source in pairs(QBCore.Functions.GetPlayers()) do
        local player = QBCore.Functions.GetPlayer(source)
        if player and player.PlayerData.job and player.PlayerData.job.name == jobName then
            count = count + 1
        end
    end
    return count
end

function Core.Notification(source, message, kind)
    TriggerClientEvent('QBCore:Notify', source, message, kind or 'success')
end

local missions = {}
local cooldowns = {}
local reservedSpawns = {}
local requestLimits = {}
local databaseReady = false
local scannerItem = Config.Item.Name or 'weapon_digiscanner'
local translations = json.decode(LoadResourceFile(GetCurrentResourceName(), ('locales/%s.json'):format(Config.Lang)) or '{}') or {}

local function translate(key)
    return translations[key] or key
end

local function debugLog(message, data)
    if Config.Debug then
        print(('[jd-carstealing:debug] %s %s'):format(message, data and json.encode(data) or ''))
    end
end

local function now()
    return GetGameTimer()
end

local function unixMs()
    return os.time() * 1000
end

local function audit(src, action, details)
    local identifier = src and GetPlayerIdentifierByType(src, 'license') or nil
    local payload = json.encode(details or {})
    print(('[jd-carstealing] %s | %s | %s'):format(action, identifier or 'system', payload))
    if Config.Security.AuditLogs and databaseReady then
        MySQL.insert('INSERT INTO jd_carstealing_audit (identifier, source, action, details) VALUES (?, ?, ?, ?)', {
            identifier, src or 0, action, payload
        })
    end
    if Config.Logs and Config.Logs.Webhook and Config.Logs.Webhook ~= '' then
        PerformHttpRequest(Config.Logs.Webhook, function() end, 'POST', json.encode({
            username = Config.Logs.Username or 'JD Car Stealing',
            embeds = {{
                title = action,
                description = ('Player: `%s`\nSource: `%s`\n```json\n%s\n```'):format(identifier or 'system', src or 0, payload),
                color = Config.Logs.Color or 15158332,
                footer = { text = os.date('!%Y-%m-%d %H:%M:%S UTC') }
            }}
        }), { ['Content-Type'] = 'application/json' })
    end
end

local function rateLimited(src, action, interval)
    local key = ('%s:%s'):format(src, action)
    local current = now()
    if requestLimits[key] and current - requestLimits[key] < interval then return true end
    requestLimits[key] = current
    return false
end

local function playerKey(src)
    return GetPlayerIdentifierByType(src, 'license') or ('source:%s'):format(src)
end

local function saveCooldown(identifier, expiresAt)
    if not Config.Security.PersistCooldowns then return end
    MySQL.update('INSERT INTO jd_carstealing_cooldowns (identifier, expires_at) VALUES (?, ?) ON DUPLICATE KEY UPDATE expires_at = VALUES(expires_at)', {
        identifier, expiresAt
    })
end

local function saveMission(src, mission)
    if not Config.Security.PersistMissions or not mission then return end
    MySQL.update([[
        INSERT INTO jd_carstealing_missions
            (identifier, token, model_name, spawn_index, delivery_index, state, bucket, created_at, expires_at, respawns)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE token = VALUES(token), model_name = VALUES(model_name),
            spawn_index = VALUES(spawn_index), delivery_index = VALUES(delivery_index), state = VALUES(state),
            bucket = VALUES(bucket), created_at = VALUES(created_at), expires_at = VALUES(expires_at), respawns = VALUES(respawns)
    ]], {
        mission.identifier, mission.token, mission.modelName, mission.spawnIndex, mission.deliveryIndex,
        mission.state, mission.bucket, mission.createdAt, mission.expiresAt, mission.respawns or 0
    })
end

local function deleteSavedMission(identifier)
    if Config.Security.PersistMissions and identifier then
        MySQL.update('DELETE FROM jd_carstealing_missions WHERE identifier = ?', { identifier })
    end
end

local function indexedValues(data)
    local values = {}
    local keys = {}
    for key in pairs(data or {}) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tonumber(a) < tonumber(b) end)
    for _, key in ipairs(keys) do values[#values + 1] = data[key] end
    return values
end

local spawnLocations = indexedValues(Config.Stealing_Cars.CarLocalisations)
local deliveryLocations = indexedValues(Config.Stealing_Cars.CarDeposit)

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS jd_carstealing_missions (
            identifier VARCHAR(80) PRIMARY KEY,
            token VARCHAR(96) NOT NULL,
            model_name VARCHAR(64) NOT NULL,
            spawn_index INT NOT NULL,
            delivery_index INT NOT NULL,
            state VARCHAR(32) NOT NULL,
            bucket INT NOT NULL DEFAULT 0,
            created_at BIGINT NOT NULL,
            expires_at BIGINT NOT NULL,
            respawns INT NOT NULL DEFAULT 0,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS jd_carstealing_cooldowns (
            identifier VARCHAR(80) PRIMARY KEY,
            expires_at BIGINT NOT NULL,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS jd_carstealing_audit (
            id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
            identifier VARCHAR(80) NULL,
            source INT NOT NULL DEFAULT 0,
            action VARCHAR(64) NOT NULL,
            details LONGTEXT NULL,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            INDEX idx_identifier (identifier),
            INDEX idx_action (action)
        )
    ]])
    MySQL.update.await('DELETE FROM jd_carstealing_missions WHERE expires_at <= ?', { unixMs() })
    MySQL.update.await('DELETE FROM jd_carstealing_cooldowns WHERE expires_at <= ?', { unixMs() })
    databaseReady = true
    audit(nil, 'resource_started', { spawns = #spawnLocations, deliveries = #deliveryLocations })
end)

local function randomToken(src)
    return ('%x%x%x'):format(math.random(0x100000, 0xffffff), src, os.time())
end

local function entityFromMission(mission)
    if not mission or not mission.vehicle or mission.vehicle == 0 then return nil end
    if not DoesEntityExist(mission.vehicle) then return nil end
    return mission.vehicle
end

local function deleteMissionVehicle(mission)
    local vehicle = entityFromMission(mission)
    if vehicle then DeleteEntity(vehicle) end
end

local function clearMission(src, reason, deleteVehicle)
    local mission = missions[src]
    if not mission then return end
    missions[src] = nil
    reservedSpawns[mission.spawnIndex] = nil
    deleteSavedMission(mission.identifier)
    if mission.tempScanner then
        pcall(function()
            ox_inventory:RemoveItem(src, scannerItem, 1, mission.scannerMetadata)
        end)
        mission.tempScanner = false
    end
    if deleteVehicle ~= false then deleteMissionVehicle(mission) end
    TriggerClientEvent('jd-carstealing:missionEnded', src, reason)
    audit(src, 'mission_ended', { reason = reason, model = mission.modelName, netId = mission.netId })
end

local function getFreeSpawn()
    local candidates = {}
    for index = 1, #spawnLocations do
        if not reservedSpawns[index] then
            local clear = true
            local spawnCoords = spawnLocations[index].veh_location.xyz
            for _, vehicle in ipairs(GetAllVehicles()) do
                if DoesEntityExist(vehicle) and #(GetEntityCoords(vehicle) - spawnCoords) < Config.Security.SpawnClearRadius then
                    clear = false
                    break
                end
            end
            if clear then candidates[#candidates + 1] = index end
        end
    end
    if #candidates == 0 then return nil end
    return candidates[math.random(#candidates)]
end

local function createMissionVehicle(modelName, coords, bucket)
    local model = joaat(modelName)
    if model == 0 then return nil end
    for attempt = 1, 3 do
        local vehicle
        if type(CreateVehicleServerSetter) == 'function' then
            vehicle = CreateVehicleServerSetter(model, 'automobile', coords.x, coords.y, coords.z, coords.w)
        end
        if not vehicle or vehicle == 0 then
            vehicle = CreateVehicle(model, coords.x, coords.y, coords.z, coords.w, true, true)
        end
        local deadline = now() + 5000
        while vehicle and vehicle ~= 0 and not DoesEntityExist(vehicle) and now() < deadline do Wait(0) end
        if vehicle and vehicle ~= 0 and DoesEntityExist(vehicle) then
            if bucket ~= nil then SetEntityRoutingBucket(vehicle, bucket) end
            local netId = NetworkGetNetworkIdFromEntity(vehicle)
            local netDeadline = now() + 3000
            while netId == 0 and now() < netDeadline do Wait(0) netId = NetworkGetNetworkIdFromEntity(vehicle) end
            local healthy = netId ~= 0
                and GetEntityModel(vehicle) == model
                and #(GetEntityCoords(vehicle) - coords.xyz) <= 15.0
                and (bucket == nil or GetEntityRoutingBucket(vehicle) == bucket)
            if healthy then
                SetEntityOrphanMode(vehicle, 2)
                SetVehicleDoorsLocked(vehicle, 2)
                Entity(vehicle).state:set('jdCarStealing', true, true)
                debugLog('vehicle healthy', { attempt = attempt, netId = netId, bucket = bucket })
                return vehicle
            end
            DeleteEntity(vehicle)
        end
        debugLog('vehicle spawn retry', { attempt = attempt, model = modelName })
        Wait(250)
    end
    return nil
end

local function playerPedAndCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    return ped, GetEntityCoords(ped)
end

local function findScanner(src, preferredSlot)
    if preferredSlot then
        local item = ox_inventory:GetSlot(src, tonumber(preferredSlot))
        if item and item.name == scannerItem then return item end
    end
    local slots = ox_inventory:Search(src, 'slots', scannerItem) or {}
    for _, item in pairs(slots) do
        if item and item.name == scannerItem then return item end
    end
end

local function removeMissionScanner(src, mission)
    if not (Config.Item.UseItem and Config.Item.DeleteItem) then return true end
    local item = findScanner(src, mission.scannerSlot)
    if not item then return false end
    local removed = ox_inventory:RemoveItem(src, scannerItem, 1, item.metadata, item.slot)
    if not removed then return false end
    return true, { metadata = item.metadata, slot = item.slot }
end

local function restoreScanner(src, removed)
    if removed then ox_inventory:AddItem(src, scannerItem, 1, removed.metadata, removed.slot) end
end

local function validMission(src, token)
    local mission = missions[src]
    if not mission or mission.token ~= token or mission.claiming then return nil end
    if unixMs() >= mission.expiresAt then
        clearMission(src, 'expired')
        return nil
    end
    return mission
end

local function missionPayload(mission, restored)
    local location = spawnLocations[mission.spawnIndex]
    return {
        ok = true,
        restored = restored == true,
        token = mission.token,
        netId = mission.netId,
        model = mission.modelName,
        scanner = mission.scanner,
        vehicleCoords = location.veh_location,
        state = mission.state,
        expiresAt = mission.expiresAt
    }
end

local function respawnMissionVehicle(src, mission)
    if (mission.respawns or 0) >= Config.Security.MaximumRespawns then return false end
    local location = spawnLocations[mission.spawnIndex]
    if not location then return false end
    local oldNetId = mission.netId
    local vehicle = createMissionVehicle(mission.modelName, location.veh_location, mission.bucket)
    if not vehicle then return false end
    if mission.state ~= 'searching' and mission.state ~= 'hacking' then SetVehicleDoorsLocked(vehicle, 1) end
    mission.vehicle = vehicle
    mission.netId = NetworkGetNetworkIdFromEntity(vehicle)
    local deadline = now() + 3000
    while mission.netId == 0 and now() < deadline do
        Wait(0)
        mission.netId = NetworkGetNetworkIdFromEntity(vehicle)
    end
    mission.respawns = (mission.respawns or 0) + 1
    saveMission(src, mission)
    if mission.state ~= 'searching' and mission.state ~= 'hacking' then
        if oldNetId then TriggerClientEvent('jd-carstealing:PDTracker', -1, oldNetId, false) end
        TriggerClientEvent('jd-carstealing:PDTracker', -1, mission.netId, true)
    end
    TriggerClientEvent('jd-carstealing:missionVehicleReplaced', src, mission.netId, location.veh_location)
    audit(src, 'vehicle_respawned', { netId = mission.netId, attempt = mission.respawns })
    return mission.netId ~= 0
end

Core.RegisterCallback('jd-carstealing:restoreMission', function(src, cb)
    if not databaseReady then return cb({ ok = false, reason = 'not_ready' }) end
    if missions[src] then return cb(missionPayload(missions[src], true)) end
    if not Config.Security.PersistMissions then return cb({ ok = false }) end
    local identifier = playerKey(src)
    if Config.Item.UseItem and Core.HaveItem(src, scannerItem) < 1 then
        deleteSavedMission(identifier)
        return cb({ ok = false, reason = 'item' })
    end
    local row = MySQL.single.await('SELECT * FROM jd_carstealing_missions WHERE identifier = ?', { identifier })
    if not row or tonumber(row.expires_at) <= unixMs() then
        deleteSavedMission(identifier)
        return cb({ ok = false })
    end

    local spawnIndex = tonumber(row.spawn_index)
    local location = spawnLocations[spawnIndex]
    if not location or reservedSpawns[spawnIndex] then return cb({ ok = false }) end
    local scannerLocations = indexedValues(location.scanner_local)
    if #scannerLocations == 0 then return cb({ ok = false }) end

    reservedSpawns[spawnIndex] = src
    local mission = {
        identifier = identifier,
        token = row.token,
        modelName = row.model_name,
        model = joaat(row.model_name),
        spawnIndex = spawnIndex,
        deliveryIndex = tonumber(row.delivery_index),
        state = (row.state == 'searching' or row.state == 'hacking') and 'searching' or 'delivering',
        bucket = GetPlayerRoutingBucket(src),
        createdAt = tonumber(row.created_at),
        expiresAt = tonumber(row.expires_at),
        respawns = tonumber(row.respawns) or 0,
        scanner = scannerLocations[1]
    }
    if Config.Item.UseItem then
        local scanner = findScanner(src)
        mission.scannerSlot = scanner and scanner.slot or nil
    end
    if not Config.Item.UseItem then
        mission.tempScanner = true
        mission.scannerMetadata = { jdCarStealingToken = mission.token, durability = 100 }
    end
    missions[src] = mission
    if not respawnMissionVehicle(src, mission) then
        missions[src] = nil
        reservedSpawns[spawnIndex] = nil
        deleteSavedMission(identifier)
        return cb({ ok = false })
    end
    audit(src, 'mission_restored', { state = mission.state, netId = mission.netId })
    cb(missionPayload(mission, true))
    if mission.state == 'delivering' then
        SetTimeout(1000, function()
            if missions[src] == mission then
                TriggerClientEvent('jd-carstealing:deliveryReady', src, {
                    token = mission.token,
                    coords = deliveryLocations[mission.deliveryIndex],
                    netId = mission.netId
                })
            end
        end)
    end
end)

Core.RegisterCallback('jd-carstealing:startMission', function(src, cb)
    if not databaseReady then return cb({ ok = false, reason = 'unavailable' }) end
    if rateLimited(src, 'start', 1500) then return cb({ ok = false, reason = 'wait' }) end
    if missions[src] then return cb({ ok = false, reason = 'active' }) end
    if Config.Item.UseItem and Core.HaveItem(src, scannerItem) < 1 then
        audit(src, 'mission_rejected', { reason = 'missing_scanner', item = scannerItem })
        return cb({ ok = false, reason = 'item' })
    end
    local cooldownKey = playerKey(src)
    local cooldownExpires = cooldowns[cooldownKey]
    if Config.Security.PersistCooldowns then
        cooldownExpires = MySQL.scalar.await('SELECT expires_at FROM jd_carstealing_cooldowns WHERE identifier = ?', { cooldownKey }) or cooldownExpires
    end
    if cooldownExpires and tonumber(cooldownExpires) > unixMs() then return cb({ ok = false, reason = 'cooldown' }) end
    if Core.PlayersWithJob(Config.PoliceJob) < Config.PoliceJobs then return cb({ ok = false, reason = 'police' }) end

    local spawnIndex = getFreeSpawn()
    if not spawnIndex or #deliveryLocations == 0 or #Config.Stealing_Cars.VehList == 0 then
        return cb({ ok = false, reason = 'unavailable' })
    end

    reservedSpawns[spawnIndex] = src
    local location = spawnLocations[spawnIndex]
    local modelName = Config.Stealing_Cars.VehList[math.random(#Config.Stealing_Cars.VehList)]
    local bucket = GetPlayerRoutingBucket(src)
    local vehicle = createMissionVehicle(modelName, location.veh_location, bucket)
    if not vehicle then
        reservedSpawns[spawnIndex] = nil
        return cb({ ok = false, reason = 'spawn' })
    end

    local scannerLocations = indexedValues(location.scanner_local)
    if #scannerLocations == 0 then
        reservedSpawns[spawnIndex] = nil
        DeleteEntity(vehicle)
        return cb({ ok = false, reason = 'unavailable' })
    end
    local scanner = scannerLocations[math.random(#scannerLocations)]
    local deliveryIndex = math.random(#deliveryLocations)
    local token = randomToken(src)
    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    local netDeadline = now() + 3000
    while netId == 0 and now() < netDeadline do
        Wait(0)
        netId = NetworkGetNetworkIdFromEntity(vehicle)
    end
    if netId == 0 then
        reservedSpawns[spawnIndex] = nil
        DeleteEntity(vehicle)
        return cb({ ok = false, reason = 'spawn' })
    end
    local mission = {
        token = token,
        vehicle = vehicle,
        netId = netId,
        model = joaat(modelName),
        modelName = modelName,
        spawnIndex = spawnIndex,
        scanner = scanner,
        deliveryIndex = deliveryIndex,
        createdAt = unixMs(),
        expiresAt = unixMs() + Config.Security.MissionTimeout,
        state = 'searching',
        identifier = cooldownKey,
        bucket = bucket,
        respawns = 0
    }
    if Config.Item.UseItem then
        local scannerInventoryItem = findScanner(src)
        mission.scannerSlot = scannerInventoryItem and scannerInventoryItem.slot or nil
    end
    missions[src] = mission

    if not Config.Item.UseItem then
        mission.scannerMetadata = { jdCarStealingToken = token, durability = 100 }
        local added = ox_inventory:AddItem(src, scannerItem, 1, mission.scannerMetadata)
        if not added then
            clearMission(src, 'inventory')
            return cb({ ok = false, reason = 'item' })
        end
        mission.tempScanner = true
    end

    cb({
        ok = true,
        token = token,
        netId = mission.netId,
        model = modelName,
        scanner = scanner,
        vehicleCoords = location.veh_location,
        expiresAt = mission.expiresAt
    })
    saveMission(src, mission)
    audit(src, 'mission_started', { model = modelName, spawn = spawnIndex, delivery = deliveryIndex, netId = netId, bucket = mission.bucket })

    SetTimeout(Config.Security.MissionTimeout, function()
        if missions[src] == mission then clearMission(src, 'expired') end
    end)
end)

Core.RegisterCallback('jd-carstealing:beginHack', function(src, cb, token)
    if rateLimited(src, 'hackStart', 1000) then return cb({ ok = false }) end
    local mission = validMission(src, token)
    if not mission or mission.state ~= 'searching' then return cb({ ok = false }) end
    local _, coords = playerPedAndCoords(src)
    if not coords or #(coords - mission.scanner) > Config.Security.ScannerDistance then return cb({ ok = false }) end
    mission.hackStartedAt = now()
    mission.hackSession = randomToken(src)
    mission.hackExpiresAt = now() + Config.Security.HackSessionTimeout
    mission.state = 'hacking'
    saveMission(src, mission)
    audit(src, 'hack_started', { netId = mission.netId })
    cb({ ok = true, session = mission.hackSession })
end)

Core.RegisterCallback('jd-carstealing:finishHack', function(src, cb, token, session, success)
    if rateLimited(src, 'finishHack', 1000) then return cb({ ok = false }) end
    local mission = validMission(src, token)
    if not mission or mission.state ~= 'hacking' or not mission.hackStartedAt
        or mission.hackSession ~= session then
        return cb({ ok = false })
    end
    if now() > (mission.hackExpiresAt or 0) then
        clearMission(src, 'failed')
        return cb({ ok = false, failed = true })
    end
    if success == true and now() - mission.hackStartedAt < Config.Security.MinimumHackTime then
        audit(src, 'hack_rejected', { reason = 'too_fast' })
        return cb({ ok = false })
    end
    mission.hackSession = nil
    mission.hackExpiresAt = nil

    if success ~= true then
        clearMission(src, 'failed')
        return cb({ ok = false, failed = true })
    end

    local vehicle = entityFromMission(mission)
    if not vehicle or GetEntityModel(vehicle) ~= mission.model then
        clearMission(src, 'vehicle_missing')
        return cb({ ok = false })
    end

    SetVehicleDoorsLocked(vehicle, 1)
    mission.state = 'delivery_wait'
    mission.deliveryAt = now() + Config.Wait.Found + Config.Wait.WhenPlayerCanGoSell
    TriggerClientEvent('jd-carstealing:PDTracker', -1, mission.netId, true)
    TriggerClientEvent('jd-carstealing:dispatch', src, mission.netId)
    saveMission(src, mission)
    audit(src, 'hack_completed', { netId = mission.netId })

    SetTimeout(Config.Wait.Found + Config.Wait.WhenPlayerCanGoSell, function()
        if missions[src] ~= mission or mission.state ~= 'delivery_wait' then return end
        local vehicle = entityFromMission(mission)
        if not vehicle or GetEntityModel(vehicle) ~= mission.model then
            clearMission(src, 'vehicle_missing')
            return
        end
        mission.state = 'delivering'
        saveMission(src, mission)
        local delivery = deliveryLocations[mission.deliveryIndex]
        TriggerClientEvent('jd-carstealing:deliveryReady', src, {
            token = mission.token,
            coords = delivery,
            netId = mission.netId
        })
    end)

    cb({ ok = true })
end)

Core.RegisterCallback('jd-carstealing:deliver', function(src, cb, token, netId)
    if rateLimited(src, 'deliver', 1200) then return cb({ ok = false, reason = 'wait' }) end
    local mission = validMission(src, token)
    if not mission or mission.state ~= 'delivering' or mission.netId ~= tonumber(netId) then
        audit(src, 'delivery_rejected', { reason = 'mission', netId = netId })
        return cb({ ok = false, reason = 'mission' })
    end

    local vehicle = entityFromMission(mission)
    local ped, playerCoords = playerPedAndCoords(src)
    if not vehicle or GetEntityModel(vehicle) ~= mission.model then
        clearMission(src, 'vehicle_missing')
        return cb({ ok = false, reason = 'vehicle' })
    end
    if GetPedInVehicleSeat(vehicle, -1) ~= ped then
        audit(src, 'delivery_rejected', { reason = 'driver' })
        return cb({ ok = false, reason = 'driver' })
    end
    if GetPlayerRoutingBucket(src) ~= mission.bucket or GetEntityRoutingBucket(vehicle) ~= mission.bucket then
        audit(src, 'delivery_rejected', { reason = 'bucket' })
        return cb({ ok = false, reason = 'bucket' })
    end

    local delivery = deliveryLocations[mission.deliveryIndex]
    if #(playerCoords - delivery.xyz) > Config.Security.DeliveryDistance or #(GetEntityCoords(vehicle) - delivery.xyz) > Config.Security.DeliveryDistance then
        audit(src, 'delivery_rejected', { reason = 'distance' })
        return cb({ ok = false, reason = 'distance' })
    end

    local reward = math.random(Config.Payment.min, Config.Payment.max)
    local dirtyAmount = math.floor(reward * Config.Security.MarkedMoneyPercent / 100)
    local cleanAmount = reward - dirtyAmount

    if dirtyAmount > 0 and not ox_inventory:CanCarryItem(src, 'markedmoney', dirtyAmount) then
        return cb({ ok = false, reason = 'inventory' })
    end

    mission.claiming = true
    local scannerRemoved, removedScanner = removeMissionScanner(src, mission)
    if not scannerRemoved then
        mission.claiming = false
        audit(src, 'delivery_rejected', { reason = 'scanner_delete', slot = mission.scannerSlot })
        return cb({ ok = false, reason = 'scanner_delete' })
    end
    if dirtyAmount > 0 then
        local added = ox_inventory:AddItem(src, 'markedmoney', dirtyAmount)
        if not added then
            restoreScanner(src, removedScanner)
            mission.claiming = false
            return cb({ ok = false, reason = 'inventory' })
        end
    end

    local paid = Core.GiveMoney(src, Config.Payment.type, cleanAmount)
    if paid == false then
        if dirtyAmount > 0 then ox_inventory:RemoveItem(src, 'markedmoney', dirtyAmount) end
        restoreScanner(src, removedScanner)
        mission.claiming = false
        return cb({ ok = false, reason = 'payment' })
    end

    Core.Notification(src, Core.ReplaceString(translate('RewardInfo'), '{REWARD}', reward), 'success')
    if GetResourceState('jd-reputationsystem') == 'started' then
        exports['jd-reputationsystem']:AddCrimeReputation(src, GetCurrentResourceName())
    end

    local cooldownKey = playerKey(src)
    local cooldownExpires = unixMs() + math.random(Config.Wait.CooldownMin, Config.Wait.CooldownMax)
    cooldowns[cooldownKey] = cooldownExpires
    saveCooldown(cooldownKey, cooldownExpires)
    audit(src, 'reward_paid', { reward = reward, clean = cleanAmount, marked = dirtyAmount })
    TriggerClientEvent('jd-carstealing:PDTracker', -1, mission.netId, false)
    clearMission(src, 'completed')
    cb({ ok = true, reward = reward })
end)

RegisterNetEvent('jd-carstealing:cancelMission', function(token)
    local src = source
    local mission = validMission(src, token)
    if mission then clearMission(src, 'cancelled') end
end)

RegisterNetEvent('jd-carstealing:removeDurability', function(token, slot)
    local src = source
    if not Config.Item.UseItem then return end
    if rateLimited(src, 'durability', 2000) then return end
    local mission = validMission(src, token)
    if not mission or (mission.state ~= 'delivery_wait' and mission.state ~= 'delivering') then return end
    local item = ox_inventory:GetSlot(src, tonumber(slot))
    if not item or item.name ~= scannerItem then return end
    mission.scannerSlot = item.slot
    if Config.Item.DeleteItem then return end
    local durability = tonumber(item.metadata and item.metadata.durability) or 100
    local updated = durability - Config.Security.DurabilityLoss
    if updated <= 0 then ox_inventory:RemoveItem(src, item.name, 1, nil, item.slot)
    else ox_inventory:SetDurability(src, item.slot, updated) end
end)

local function isAdmin(src)
    if src == 0 then return true end
    if IsPlayerAceAllowed(src, Config.Admin.AcePermission) then return true end
    return QBCore.Functions.HasPermission and QBCore.Functions.HasPermission(src, 'admin') or false
end

RegisterCommand(Config.Admin.ResetCommand, function(src, args)
    if not isAdmin(src) then return end
    local targetArg = args[1]
    local resetCooldown = args[2] == 'cooldown' or targetArg == 'cooldown'
    local targets = {}
    if targetArg == 'all' then
        for playerSource in pairs(missions) do targets[#targets + 1] = playerSource end
        MySQL.update('DELETE FROM jd_carstealing_missions')
        if resetCooldown then MySQL.update('DELETE FROM jd_carstealing_cooldowns') end
    else
        local target = tonumber(targetArg) or src
        if target > 0 then targets[1] = target end
    end
    for _, target in ipairs(targets) do
        local identifier = playerKey(target)
        clearMission(target, 'admin_reset')
        if resetCooldown then
            cooldowns[identifier] = nil
            MySQL.update('DELETE FROM jd_carstealing_cooldowns WHERE identifier = ?', { identifier })
        end
    end
    audit(src, 'admin_reset', { target = targetArg or src, cooldown = resetCooldown })
end, false)

RegisterCommand(Config.Admin.StatusCommand, function(src)
    if not isAdmin(src) then return end
    local lines = {}
    for playerSource, mission in pairs(missions) do
        lines[#lines + 1] = ('ID %s | %s | net %s | %s | bucket %s | respawn %s'):format(
            playerSource, mission.modelName, mission.netId or 0, mission.state, mission.bucket, mission.respawns or 0
        )
    end
    local message = #lines > 0 and table.concat(lines, '\n') or 'Няма активни car stealing мисии.'
    if src == 0 then print(message) else Core.Notification(src, message, 'primary') end
end, false)

CreateThread(function()
    Wait(5000)
    while true do
        Wait(Config.Security.MonitorInterval)
        local sources = {}
        for src in pairs(missions) do sources[#sources + 1] = src end
        for _, src in ipairs(sources) do
            local mission = missions[src]
            if mission then
                local ped, coords = playerPedAndCoords(src)
                if not ped then
                    clearMission(src, 'player_missing')
                elseif Config.Security.CancelOnDeath and IsEntityDead(ped) then
                    clearMission(src, 'dead')
                else
                    local player = Player(src)
                    local state = player and player.state
                    local cuffed = false
                    if state then
                        for _, stateName in ipairs(Config.CuffStates or {}) do
                            if state[stateName] then cuffed = true break end
                        end
                    end
                    if Config.Security.CancelOnCuffed and cuffed then
                        clearMission(src, 'cuffed')
                    elseif GetPlayerRoutingBucket(src) ~= mission.bucket then
                        clearMission(src, 'bucket')
                    else
                        local vehicle = entityFromMission(mission)
                        if not vehicle then
                            if not respawnMissionVehicle(src, mission) then clearMission(src, 'vehicle_missing') end
                        else
                            if GetEntityRoutingBucket(vehicle) ~= mission.bucket then SetEntityRoutingBucket(vehicle, mission.bucket) end
                            local reference = mission.state == 'delivering'
                                and deliveryLocations[mission.deliveryIndex].xyz
                                or spawnLocations[mission.spawnIndex].veh_location.xyz
                            local maximum = mission.state == 'delivering'
                                and Config.Security.MaximumDeliveryDistance
                                or Config.Security.MaximumSearchDistance
                            if #(coords - reference) > maximum then clearMission(src, 'too_far') end
                        end
                    end
                end
            end
        end
    end
end)

CreateThread(function()
    Wait(1000)
    local errors = {}
    if #spawnLocations == 0 then errors[#errors + 1] = 'липсват spawn локации' end
    if #deliveryLocations == 0 then errors[#errors + 1] = 'липсват delivery локации' end
    if #Config.Stealing_Cars.VehList == 0 then errors[#errors + 1] = 'липсват модели' end
    if Config.Payment.min < 0 or Config.Payment.max < Config.Payment.min then errors[#errors + 1] = 'невалидни награди' end
    if Config.Security.MarkedMoneyPercent < 0 or Config.Security.MarkedMoneyPercent > 100 then errors[#errors + 1] = 'невалиден marked money процент' end
    local items = ox_inventory:Items()
    if type(scannerItem) ~= 'string' or scannerItem == '' then errors[#errors + 1] = 'Config.Item.Name е невалидно' end
    if not items[scannerItem] then errors[#errors + 1] = ('липсва item %s'):format(scannerItem) end
    if Config.Security.MarkedMoneyPercent > 0 and not items.markedmoney then errors[#errors + 1] = 'липсва item markedmoney' end
    for index, location in ipairs(spawnLocations) do
        if not location.veh_location or not location.scanner_local then errors[#errors + 1] = ('невалидна spawn локация %s'):format(index) end
    end
    if #errors > 0 then
        for _, message in ipairs(errors) do print('^1[jd-carstealing] CONFIG ERROR:^7 ' .. message) end
    else
        print(('^2[jd-carstealing]^7 Конфигурацията е валидна: %s spawn, %s delivery, %s модела.'):format(
            #spawnLocations, #deliveryLocations, #Config.Stealing_Cars.VehList
        ))
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    clearMission(src, 'disconnected')
    for key in pairs(requestLimits) do
        if key:match('^' .. src .. ':') then requestLimits[key] = nil end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    for _, mission in pairs(missions) do deleteMissionVehicle(mission) end
end)
