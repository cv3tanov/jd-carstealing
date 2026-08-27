local QBCore = exports['jd-core']:GetCoreObject()
local Core = {}
local translations = json.decode(LoadResourceFile(GetCurrentResourceName(), ('locales/%s.json'):format(Config.Lang)) or '{}') or {}
local ox_target = exports.ox_target
local ox_inventory = exports.ox_inventory

function Core.TriggerCallback(name, callback, ...)
    QBCore.Functions.TriggerCallback(name, callback, ...)
end

function Core.GetJob()
    local playerData = QBCore.Functions.GetPlayerData()
    return playerData.job and playerData.job.name
end

function Core.Notification(message, kind)
    QBCore.Functions.Notify(message, kind or 'success')
end

local mission
local contactPed
local deliveryBlip
local policeBlips = {}
local deliveryZone

local function language(key)
    return translations[key] or key
end

local function task(description, title)
    if GetResourceState('jd-task') == 'started' then
        exports['jd-task']:Show(description, title or language('TakeMission'))
    else
        Core.Notification(description, 'inform')
    end
end

local function hideTask()
    if GetResourceState('jd-task') == 'started' then exports['jd-task']:Hide() end
end

local function removeBlipSafe(blip)
    if blip and DoesBlipExist(blip) then RemoveBlip(blip) end
end

local function removeEntitySafe(entity)
    if entity and DoesEntityExist(entity) then
        ox_target:removeLocalEntity(entity)
        DeleteEntity(entity)
    end
end

local function cleanup()
    TriggerEvent('jd-carstealing:rmblip')
    removeBlipSafe(deliveryBlip)
    if deliveryZone then ox_target:removeZone(deliveryZone) end
    deliveryBlip = nil
    deliveryZone = nil
    mission = nil
    hideTask()
end

local function loadModel(model, timeout)
    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelInCdimage(hash) or not IsModelValid(hash) then return nil end
    RequestModel(hash)
    local deadline = GetGameTimer() + (timeout or 10000)
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(50) end
    return HasModelLoaded(hash) and hash or nil
end

local function loadAnim(dict)
    RequestAnimDict(dict)
    local deadline = GetGameTimer() + 10000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < deadline do Wait(50) end
    return HasAnimDictLoaded(dict)
end

local function configurePed(ped)
    SetAmbientVoiceName(ped, 'AMMUCITY')
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityInvincible(ped, true)
    if loadAnim(Config.Stealing_Cars.Ped.Animation.dict) then
        TaskPlayAnim(ped, Config.Stealing_Cars.Ped.Animation.dict, Config.Stealing_Cars.Ped.Animation.lib, 1.0, -1.0, -1, 1, 0.0, false, false, false)
    end
end

local function awaitVehicle(netId, timeout)
    local deadline = GetGameTimer() + (timeout or 15000)
    while GetGameTimer() < deadline do
        if NetworkDoesEntityExistWithNetworkId(netId) then
            local vehicle = NetToVeh(netId)
            if vehicle ~= 0 and DoesEntityExist(vehicle) then return vehicle end
        end
        Wait(100)
    end
end

local function giveVehicleKeys(vehicle)
    if not vehicle or vehicle == 0 then return end
    local plate = GetVehicleNumberPlateText(vehicle)
    local system = Config.VehicleKeys.System or 'auto'
    if system == 'none' then return end
    if system == 'auto' then
        if GetResourceState('qbx_vehiclekeys') == 'started' then system = 'qbx_vehiclekeys'
        elseif GetResourceState('qb-vehiclekeys') == 'started' then system = 'qb-vehiclekeys'
        elseif GetResourceState('Renewed-Vehiclekeys') == 'started' then system = 'renewed'
        elseif GetResourceState('vehiclekeys') == 'started' then system = 'vehiclekeys'
        elseif GetResourceState('jd-vehiclekeys') == 'started' then system = 'jd-vehiclekeys'
        else return end
    end
    pcall(function()
        if system == 'vehiclekeys' then exports.vehiclekeys:AddKey(plate)
        elseif system == 'jd-vehiclekeys' then exports['jd-vehiclekeys']:SetVehicleKey(plate, true)
        elseif system == 'qb-vehiclekeys' then TriggerEvent('vehiclekeys:client:SetOwner', plate)
        elseif system == 'qbx_vehiclekeys' then exports.qbx_vehiclekeys:GiveKeys(vehicle)
        elseif system == 'renewed' then exports['Renewed-Vehiclekeys']:addKey(plate)
        elseif system == 'custom' then
            if Config.VehicleKeys.CustomEvent ~= '' then TriggerEvent(Config.VehicleKeys.CustomEvent, vehicle, plate) end
            local resource, exportName = (Config.VehicleKeys.CustomExport or ''):match('^([^:]+):(.+)$')
            if resource and exportName then exports[resource][exportName](vehicle, plate) end
        end
    end)
end

local function monitorMissionVehicle(token)
    CreateThread(function()
        while mission and mission.token == token do
            local vehicle
            if NetworkDoesEntityExistWithNetworkId(mission.netId) then
                local streamedVehicle = NetToVeh(mission.netId)
                if streamedVehicle ~= 0 and DoesEntityExist(streamedVehicle) then
                    vehicle = streamedVehicle
                    mission.vehicle = vehicle
                    if not mission.vehicleConfigured then
                        SetVehicleOnGroundProperly(vehicle)
                        mission.vehicleConfigured = true
                    end
                end
            end

            if vehicle and mission.hacked and not mission.keysGiven then
                giveVehicleKeys(vehicle)
                mission.keysGiven = true
            end

            Wait(vehicle and 1000 or 500)
        end
    end)
end

local function finishHack(success)
    if not mission then return end
    Core.TriggerCallback('jd-carstealing:finishHack', function(result)
        if not mission then return end
        if not result or not result.ok then
            if result and result.failed then Core.Notification(language('LostGame'), 'error') end
            cleanup()
            return
        end

        mission.hacked = true
        local vehicle = mission.vehicle or awaitVehicle(mission.netId, 5000)
        if vehicle then
            mission.vehicle = vehicle
            giveVehicleKeys(vehicle)
            mission.keysGiven = true
        end
        task(language('SuccessOpen'))

        local item = ox_inventory:GetSlotWithItem(Config.Item.Name or 'weapon_digiscanner')
        if item then TriggerServerEvent('jd-carstealing:removeDurability', mission.token, item.slot) end
    end, mission.token, mission.hackSession, success == true)
end

local function startHack()
    if not mission or mission.hacking then return end
    mission.hacking = true
    Core.TriggerCallback('jd-carstealing:beginHack', function(result)
        if not mission then return end
        if not result or not result.ok then
            mission.hacking = false
            Core.Notification(language('MissionError'), 'error')
            return
        end
        mission.hackSession = result.session
        local started = StartMinigame(function(success)
            if mission then mission.hacking = false end
            SetNuiFocus(false, false)
            finishHack(success)
        end, Config.Bridge.MiniGame)
        if not started then
            mission.hacking = false
            finishHack(false)
            Core.Notification(language('MissionError'), 'error')
        end
    end, mission.token)
end

local function beginMission(data)
    mission = {
        token = data.token,
        netId = data.netId,
        model = data.model,
        scanner = data.scanner,
        vehicleCoords = data.vehicleCoords,
        hacked = data.state == 'delivering'
    }

    if data.state ~= 'delivering' then
        task(language('GoAndFind'))
        SetupDigiScanner(data.scanner, {
            event = startHack,
            isAction = true,
            args = {},
            vehicleCoords = data.vehicleCoords,
            blip = {
                text = language('BlipName'), sprite = 9, display = 2,
                scale = Config.Stealing_Cars.Blip.Scale, color = 2, opacity = 65
            },
            interact = { interactKey = 38, interactMessage = language('OpenMinigame') }
        })
    end
    monitorMissionVehicle(data.token)
    if Config.Debug then print(('[jd-carstealing:debug] mission %s netId %s'):format(data.token, data.netId)) end
    if data.restored then Core.Notification(language('MissionRestored'), 'success') end
end

local function requestMission()
    if mission then
        Core.Notification(language('WaitTime'), 'error')
        return
    end
    Core.TriggerCallback('jd-carstealing:startMission', function(result)
        if not result or not result.ok then
            local reasons = {
                police = 'NoMuchPd', item = 'NoItem', cooldown = 'WaitTime',
                active = 'WaitTime', wait = 'WaitTime'
            }
            Core.Notification(language(reasons[result and result.reason] or 'MissionError'), 'error')
            return
        end
        beginMission(result)
    end)
end

local function createContactPed()
    local model = loadModel(Config.Stealing_Cars.Ped.Ped)
    if not model then
        print('^1[jd-carstealing]^7 Невалиден модел за контактното NPC.')
        return
    end
    local coords = Config.Stealing_Cars.Ped.Loc
    contactPed = CreatePed(0, model, coords.x, coords.y, coords.z - 0.99, coords.w, false, false)
    SetModelAsNoLongerNeeded(model)
    if not DoesEntityExist(contactPed) then return end
    configurePed(contactPed)
    ox_target:addLocalEntity(contactPed, {{
        name = 'jd_carstealing_start',
        icon = 'fa-solid fa-user-ninja',
        label = language('TakeMission'),
        distance = 2.0,
        onSelect = requestMission
    }})
end

RegisterNetEvent('jd-carstealing:deliveryReady', function(data)
    if not mission or data.token ~= mission.token or data.netId ~= mission.netId then return end
    mission.delivery = data.coords

    deliveryBlip = AddBlipForCoord(data.coords.x, data.coords.y, data.coords.z)
    SetBlipSprite(deliveryBlip, 225)
    SetBlipColour(deliveryBlip, 1)
    SetBlipScale(deliveryBlip, 0.8)
    SetBlipRoute(deliveryBlip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(language('CarBuy'))
    EndTextCommandSetBlipName(deliveryBlip)
    SetNewWaypoint(data.coords.x, data.coords.y)
    task(language('deliveryLocation'))

    deliveryZone = ox_target:addSphereZone({
        name = 'jd_carstealing_delivery',
        coords = data.coords.xyz,
        radius = Config.Security.DeliveryDistance,
        debug = Config.Debug,
        options = {{
            icon = 'fa-solid fa-car',
            label = language('SellCar'),
            distance = Config.Security.DeliveryDistance,
            canInteract = function()
                if not mission then return false end
                local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
                return vehicle ~= 0 and VehToNet(vehicle) == mission.netId and GetPedInVehicleSeat(vehicle, -1) == PlayerPedId()
            end,
            onSelect = function()
                if not mission or mission.delivering then return end
                mission.delivering = true
                Core.TriggerCallback('jd-carstealing:deliver', function(result)
                    if not mission then return end
                    mission.delivering = false
                    if result and result.ok then cleanup() return end
                    local messages = {
                        driver = 'NotDriver', distance = 'TooFar', vehicle = 'VehicleMissing',
                        inventory = 'InventoryFull', mission = 'MissionError', payment = 'MissionError',
                        bucket = 'WrongBucket', scanner_delete = 'ScannerDeleteFailed'
                    }
                    Core.Notification(language(messages[result and result.reason] or 'MissionError'), 'error')
                end, mission.token, mission.netId)
            end
        }}
    })
end)

RegisterNetEvent('jd-carstealing:missionEnded', function(reason)
    if reason == 'expired' then Core.Notification(language('MissionExpired'), 'error')
    elseif reason == 'vehicle_missing' then Core.Notification(language('VehicleMissing'), 'error')
    elseif reason == 'dead' then Core.Notification(language('PlayerDead'), 'error')
    elseif reason == 'cuffed' then Core.Notification(language('PlayerCuffed'), 'error')
    elseif reason == 'bucket' then Core.Notification(language('WrongBucket'), 'error')
    elseif reason == 'too_far' then Core.Notification(language('TooFarMission'), 'error') end
    cleanup()
end)

RegisterNetEvent('jd-carstealing:missionVehicleReplaced', function(netId, vehicleCoords)
    if not mission then return end
    mission.netId = netId
    mission.vehicleCoords = vehicleCoords
    mission.vehicle = nil
    mission.keysGiven = false
    mission.vehicleConfigured = false
end)

RegisterNetEvent('jd-carstealing:dispatch', function(netId)
    if Config.Dispatch.Type == 'none' then return end
    local vehicle = awaitVehicle(netId, 5000)
    local coords = GetEntityCoords(PlayerPedId())
    if Config.Dispatch.Type == 'ps-dispatch' and GetResourceState('ps-dispatch') == 'started' then
        pcall(function() exports['ps-dispatch']:VehicleTheft(vehicle) end)
    elseif Config.Dispatch.Type == 'cd_dispatch' and GetResourceState('cd_dispatch') == 'started' then
        TriggerServerEvent('cd_dispatch:AddNotification', {
            job_table = { Config.PoliceJob }, coords = coords, title = 'Кражба на автомобил',
            message = 'Получен е сигнал за откраднат автомобил.', flash = 0, unique_id = tostring(netId), blip = {}
        })
    elseif Config.Dispatch.Type == 'qs-dispatch' and GetResourceState('qs-dispatch') == 'started' then
        TriggerServerEvent('qs-dispatch:server:CreateDispatchCall', {
            job = { Config.PoliceJob }, callLocation = coords, callCode = { code = '10-15', snippet = 'Кражба на автомобил' },
            message = 'Откраднат автомобил', flashes = false, image = nil, blip = { sprite = 161, color = 1, scale = 1.0 }
        })
    elseif Config.Dispatch.Type == 'custom' and Config.Dispatch.Event ~= '' then
        TriggerServerEvent(Config.Dispatch.Event, {
            coords = coords, title = 'Кражба на автомобил', type = '215', job = Config.PoliceJob,
            metadata = { netId = netId }
        })
    end
end)

RegisterNetEvent('jd-carstealing:PDTracker', function(netId, enabled)
    if Core.GetJob() ~= Config.PoliceJob then return end
    removeBlipSafe(policeBlips[netId])
    policeBlips[netId] = nil
    if not enabled then return end

    local vehicle = awaitVehicle(netId, 10000)
    if not vehicle then return end
    local blip = AddBlipForEntity(vehicle)
    policeBlips[netId] = blip
    SetBlipSprite(blip, 161)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, 1.0)
    SetBlipColour(blip, 1)
    SetBlipAsShortRange(blip, false)
    PulseBlip(blip)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Кражба на автомобил')
    EndTextCommandSetBlipName(blip)

    SetTimeout(Config.Wait.WhenPlayerCanGoSell, function()
        removeBlipSafe(policeBlips[netId])
        policeBlips[netId] = nil
    end)
end)

CreateThread(createContactPed)

CreateThread(function()
    Wait(3000)
    local attempts = 0
    local function restore()
        attempts = attempts + 1
        Core.TriggerCallback('jd-carstealing:restoreMission', function(result)
            if result and result.ok and not mission then
                beginMission(result)
            elseif result and result.reason == 'item' then
                Core.Notification(language('NoItem'), 'error')
            elseif result and result.reason == 'not_ready' and attempts < 10 then
                SetTimeout(2000, restore)
            end
        end)
    end
    restore()
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    removeEntitySafe(contactPed)
    cleanup()
    for _, blip in pairs(policeBlips) do removeBlipSafe(blip) end
end)
