local callback = nil
local inMinigame = false
local nuiTimeout

local minigamesTable = { -- default game settings
    path = {game = "path", settings = {gridSize = 19, lives = 3, timeLimit = 10000}},
    spot = {game = "spot", settings = {gridSize = 6, timeLimit = 8000, charSet = "alphabet", required = 10}},
    math = {game = "math", settings = {timeLimit = 300000}}
}

function StartMinigame(cb, gameName, gameSettings)
    if inMinigame or type(cb) ~= 'function' then return false end

    if minigamesTable[gameName] then
        if not gameSettings then
            gameSettings = minigamesTable[gameName].settings
        end

        SendNUIMessage({
            action = "startGame",
            game = gameName,
            settings = gameSettings
        })
        
        SetNuiFocus(true, true)
        inMinigame = true

        callback = cb
        local maximumTime = (tonumber(gameSettings.timeLimit) or 10000) + 5000 + (Config.NUI.TimeoutBuffer or 10000)
        nuiTimeout = SetTimeout(maximumTime, function()
            if not inMinigame then return end
            local expired = callback
            callback = nil
            inMinigame = false
            SetNuiFocus(false, false)
            SendNUIMessage({ action = 'forceClose' })
            if expired then expired(false) end
            local locale = json.decode(LoadResourceFile(GetCurrentResourceName(), ('locales/%s.json'):format(Config.Lang)) or '{}') or {}
            TriggerEvent('QBCore:Notify', locale.NuiTimeout or 'NUI timeout', 'error')
        end)
        return true
    end
    return false
end

RegisterNUICallback("endGame", function(data, cb)
    local finished = callback
    if nuiTimeout then ClearTimeout(nuiTimeout) nuiTimeout = nil end
    callback = nil
    inMinigame = false
    SetNuiFocus(false, false)
    cb({ ok = true })
    if finished then finished(data and data.success == true) end
end)

CreateThread(function()
    for _, delay in ipairs({ 0, 500, 2000 }) do
        Wait(delay)
        SetNuiFocus(false, false)
        SendNUIMessage({ action = 'forceClose' })
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    callback = nil
    if nuiTimeout then ClearTimeout(nuiTimeout) nuiTimeout = nil end
    inMinigame = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'forceClose' })
end)

exports('StartMinigame', StartMinigame)
