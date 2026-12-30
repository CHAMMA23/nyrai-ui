local locations = require '@core.data.locations'
local hopoutsConfig = require '@hopouts.config.shared'

local core = exports.core
local ui = exports.ui

local playerState = LocalPlayer.state

local metadata = {}

local VALID_WEATHER = {
    EXTRASUNNY = true,
    CLEAR = true,
    NEUTRAL = true,
    SMOG = true,
    FOGGY = true,
    OVERCAST = true,
    CLOUDS = true,
    CLEARING = true,
    RAIN = true,
    THUNDER = true,
    SNOW = true,
    BLIZZARD = true,
    SNOWLIGHT = true,
    XMAS = true,
    HALLOWEEN = true,
}
---@param name string
---@return string
local function normalizeMapName(name)
    return string.lower(string.gsub(name, '[%s_%-]', ''))
end

---@param a string
---@param b string
---@return boolean
local function mapNamesMatch(a, b)
    local na = normalizeMapName(a)
    local nb = normalizeMapName(b)
    return na == nb or string.find(na, nb, 1, true) ~= nil or string.find(nb, na, 1, true) ~= nil
end

---@param image? string
---@return string
local function formatLobbyMapImage(image)
    if type(image) ~= 'string' then
        return 'unknown.webp'
    end

    return string.gsub(image, '^locations/', '')
end

---@param label string
---@return boolean
local function hasLobbyLocation(label)
    for locId, locData in pairs(locations) do
        if
            not locData.disableLobbyUsage
            and (
                locId == label
                or locData.label == label
                or mapNamesMatch(label, locData.label)
                or mapNamesMatch(label, locId)
            )
        then
            return true
        end
    end

    return false
end

---@param key string
---@param value boolean
local function setMetadata(key, value)
    metadata[key] = value
end

---@param key? string
local function clearMetadata(key)
    if key then
        metadata[key] = nil
        return
    end

    metadata = {}
end

local function applyHeadshotState()
    if next(metadata) then
        playerState.criticalHits = not not metadata.headshots
        playerState.useNativeHeadDamage = false
    else
        playerState.criticalHits = true
        playerState.useNativeHeadDamage = false
    end
end

local function applyLobbyEnvironment()
    if type(metadata.weather) == 'string' and VALID_WEATHER[metadata.weather] then
        ui:setWeather(metadata.weather)
    else
        ui:resetWeather()
    end

    if type(metadata.time) == 'number' and metadata.time >= 0 and metadata.time <= 23 then
        ui:setTime(metadata.time)
    else
        ui:resetTime()
    end
end

local function clearLobbyEnvironment()
    ui:resetWeather()
    ui:resetTime()
end

local function applyLobbyWindyEffects()
    if next(metadata) then
        ui:setWindyScreenshake(not not metadata.screenshake)
        ui:setWindyRecoil(not not metadata.recoil)
    else
        ui:clearWindyEffects()
    end
end

local function clearLobbyWindyEffects()
    ui:clearWindyEffects()
end

local function applyLobbyAimCooldown()
    if next(metadata) then
        -- Speedboosting enabled = no cooldown; disabled = anti-speedboost cooldown
        SetAimCooldown(metadata.speedboosting == false and 300 or 0)
    else
        SetAimCooldown(0)
    end
end

local function clearLobbyAimCooldown()
    SetAimCooldown(0)
end

---@param coords vector4
local function teleportIntoLobby(coords)
    if not coords then
        return
    end
    ui:disableMenu()
    core:TeleportToCoords(coords, true)
    ui:enableMenu()
end

RegisterNUICallback('getGamemodeMaps', function(data, cb)
    local result = lib.callback.await('uis:server:getGamemodeMaps', false, {
        gamemode = data.gamemode,
        slots = data.slots,
    })
    cb(result or {})
end)

RegisterNUICallback('getFfaMaps', function(data, cb)
    local result = lib.callback.await('uis:server:getFfaMaps', false, {
        gamemode = data.gamemode,
        slots = data.slots,
    })
    cb(result or {})
end)

---@param data table
RegisterNUICallback('createLobby', function(data, cb)
    local lobbyMetadata = {
        headshots = data.headshots,
        qPeak = data.qPeak,
        siphon = not not data.siphon,
        screenshake = not not data.screenshake,
        recoil = not not data.recoil,
        instantRevive = not not data.instantRevive,
        speedboosting = data.speedboosting ~= false,
    }

    if type(data.weather) == 'string' and data.weather ~= '' and VALID_WEATHER[data.weather] then
        lobbyMetadata.weather = data.weather
    end

    if type(data.time) == 'number' and data.time >= 0 and data.time <= 23 then
        lobbyMetadata.time = math.floor(data.time)
    end

    local result, err = lib.callback.await('uis:server:createLobby', false, {
        password = data.password,
        slots = data.slots,
        mapId = data.mapId,
        gamemode = data.gamemode or 'freeroam',
        metadata = lobbyMetadata,
        ffaLocationIndex = data.ffaLocationIndex,
    })

    if not result then
        lib.print.error('Unable to create lobby:', err)

        return cb({ success = false, error = err })
    end

    cb({ success = true })

    SendNUIMessage({
        action = 'setMyLobbyId',
        data = result.lobbyId,
    })

    SendNUIMessage({
        action = 'setLobbyConfig',
        data = {
            password = data.password or '',
            mapId = result.mapId,
            gamemode = result.gamemode or 'freeroam',
            slots = data.slots,
            metadata = lobbyMetadata,
            isOwner = true,
            ffaLocationIndex = result.ffaLocationIndex,
        },
    })

    SendNUIMessage({ action = 'setSelectedPage', data = 'lobbies-members' })

    for k, v in pairs(lobbyMetadata) do
        setMetadata(k, v)
    end

    applyHeadshotState()
    applyLobbyEnvironment()
    applyLobbyWindyEffects()
    applyLobbyAimCooldown()
    teleportIntoLobby(result.coords)
end)

RegisterNUICallback('getAllLobbies', function(_, cb)
    local lobbies = lib.callback.await('uis:server:getAllLobbies', false)

    cb(lobbies)
end)

---@param data { password: string, lobbyId: integer }
RegisterNUICallback('joinLobby', function(data, cb)
    local result, err = lib.callback.await('uis:server:joinLobby', false, data.lobbyId, data.password)

    if not result then
        lib.print.error('Unable to join lobby:', err)

        return cb({ success = false, error = err })
    end

    cb({ success = true })

    SendNUIMessage({
        action = 'setMyLobbyId',
        data = result.lobbyId,
    })

    SendNUIMessage({ action = 'setSelectedPage', data = 'lobbies-members' })
    if result.config then
        SendNUIMessage({ action = 'setLobbyConfig', data = result.config })
    end

    for k, v in pairs(result.metadata or {}) do
        setMetadata(k, v)
    end

    applyHeadshotState()
    applyLobbyEnvironment()
    applyLobbyWindyEffects()
    applyLobbyAimCooldown()
    teleportIntoLobby(result.coords)
end)

RegisterNUICallback('deleteMyLobby', function(_, cb)
    local success, err = lib.callback.await('uis:server:deleteMyLobby', false)

    if not success then
        lib.print.error('Unable to delete lobby:', err)

        return cb({ success = false, error = err })
    end

    cb({ success = true })
end)

RegisterNUICallback('leaveLobby', function(_, cb)
    local success, err = lib.callback.await('uis:server:leaveLobby', false)

    if not success then
        lib.print.error('Unable to leave lobby:', err)

        return cb({ success = false, error = err })
    end

    cb({ success = true })

    clearMetadata()
    applyHeadshotState()
    clearLobbyEnvironment()
    clearLobbyWindyEffects()
    clearLobbyAimCooldown()
    TriggerEvent('core:client:teleportToSpawn')
end)

RegisterNetEvent('uis:forceRefreshLobbies', function()
    SendNUIMessage({ action = 'forceRefreshLobbies' })
end)

---@param lobbyId integer
---@param playerCount integer
RegisterNetEvent('uis:lobbyPlayerCountUpdated', function(lobbyId, playerCount)
    SendNUIMessage({
        action = 'lobbyPlayerCountUpdated',
        data = { lobbyId = lobbyId, playerCount = playerCount },
    })
end)

RegisterNetEvent('uis:leftLobby', function()
    SendNUIMessage({ action = 'setMyLobbyId', data = nil })
    clearMetadata()
    applyHeadshotState()
    clearLobbyEnvironment()
    clearLobbyWindyEffects()
    clearLobbyAimCooldown()
end)

---@param players table
RegisterNetEvent('uis:setLobbyPlayers', function(players)
    SendNUIMessage({ action = 'setLobbyPlayers', data = players })
end)

---@param config table
RegisterNetEvent('uis:setLobbyConfig', function(config)
    clearMetadata()

    if type(config.metadata) == 'table' then
        for k, v in pairs(config.metadata) do
            setMetadata(k, v)
        end
    end

    applyHeadshotState()
    applyLobbyEnvironment()
    applyLobbyWindyEffects()
    applyLobbyAimCooldown()
    SendNUIMessage({ action = 'setLobbyConfig', data = config })
end)

RegisterNetEvent('uis:teleportLobbyPlayers', function(coords)
    teleportIntoLobby(coords)
end)

---@param page string
RegisterNetEvent('uis:setSelectedPage', function(page)
    SendNUIMessage({ action = 'setSelectedPage', data = page })
end)

RegisterNUICallback('lobbiesBrowseMounted', function(_, cb)
    TriggerServerEvent('uis:server:lobbiesBrowseOpened')

    cb(1)
end)

RegisterNUICallback('lobbiesBrowseUnmounted', function(_, cb)
    TriggerServerEvent('uis:server:lobbiesBrowseClosed')

    cb(1)
end)

RegisterNUICallback('getLobbyPlayers', function(_, cb)
    local players = lib.callback.await('uis:server:getLobbyPlayers', false)
    cb(players or {})
end)

---@param data { userId: integer }
RegisterNUICallback('kickLobbyPlayer', function(data, cb)
    local success, err = lib.callback.await('uis:server:kickLobbyPlayer', false, data)
    if not success then
        lib.print.error('kickLobbyPlayer failed:', err)
        return cb({ success = false, error = err })
    end
    cb({ success = true })
end)

---@param data { userId: integer, team: string|nil }
RegisterNUICallback('setPlayerTeam', function(data, cb)
    local success, err = lib.callback.await('uis:server:setPlayerTeam', false, data)
    if not success then
        lib.print.error('setPlayerTeam failed:', err)
        return cb({ success = false, error = err })
    end
    cb({ success = true })
end)

---@param newSlots integer
RegisterNUICallback('setLobbySlots', function(newSlots, cb)
    local success, err = lib.callback.await('uis:server:setLobbySlots', false, newSlots)
    if not success then
        lib.print.error('setLobbySlots failed:', err)
        return cb({ success = false, error = err })
    end
    cb({ success = true })
end)

---@param data { password?: string, slots: integer, mapId: string, gamemode?: string, headshots?: boolean, qPeak?: boolean, weather?: string|null, time?: number|null, siphon?: boolean, screenshake?: boolean, recoil?: boolean, instantRevive?: boolean, speedboosting?: boolean }
RegisterNUICallback('updateLobbyConfig', function(data, cb)
    local lobbyMetadata = {
        headshots = not not data.headshots,
        qPeak = not not data.qPeak,
        siphon = not not data.siphon,
        screenshake = not not data.screenshake,
        recoil = not not data.recoil,
        instantRevive = not not data.instantRevive,
        speedboosting = data.speedboosting ~= false,
    }

    if type(data.weather) == 'string' and data.weather ~= '' and VALID_WEATHER[data.weather] then
        lobbyMetadata.weather = data.weather
    end

    if type(data.time) == 'number' and data.time >= 0 and data.time <= 23 then
        lobbyMetadata.time = math.floor(data.time)
    end

    local success, err = lib.callback.await('uis:server:updateLobbyConfig', false, {
        password = data.password,
        slots = data.slots,
        mapId = data.mapId,
        gamemode = data.gamemode,
        metadata = lobbyMetadata,
        ffaLocationIndex = data.ffaLocationIndex,
    })

    if not success then
        lib.print.error('updateLobbyConfig failed:', err)
        return cb({ success = false, error = err })
    end

    cb({ success = true })
end)

---@param data { teamA: integer[], teamB: integer[] }
RegisterNUICallback('startLobbyGame', function(data, cb)
    local success, err = lib.callback.await('uis:server:startLobbyGame', false, data)
    if not success and err then
        lib.print.error('startLobbyGame failed:', err)
        return cb({ success = false, error = err })
    end
    cb({ success = success or false })
end)

---@param ownerSource Source
RegisterNetEvent('uis:lobbyDisbanded', function(ownerSource)
    TriggerEvent('core:client:teleportToSpawn')
    clearMetadata()
    applyHeadshotState()
    clearLobbyEnvironment()
    clearLobbyWindyEffects()
    clearLobbyAimCooldown()

    SendNUIMessage({ action = 'setMyLobbyId', data = nil })

    if ownerSource ~= cache.serverId then
        ui:notify({ type = 'error', text = 'The owner disbanded the lobby' })
        SendNUIMessage({ action = 'lobbyDisbanded' })
    end
end)

RegisterNetEvent('uis:applyLobbyKillSiphon', function(maxArmor)
    if not next(metadata) or not metadata.siphon then
        return
    end

    maxArmor = maxArmor or 100

    local health = GetEntityHealth(cache.ped)
    local maxHealth = GetEntityMaxHealth(cache.ped)
    local armor = GetPedArmour(cache.ped)
    local siphon = 50

    local roomForHealth = maxHealth - health
    local toHealth = math.min(siphon, math.max(0, roomForHealth))
    local toArmor = siphon - toHealth

    if toHealth > 0 then
        SetEntityHealth(cache.ped, health + toHealth)
    end

    if toArmor > 0 then
        SetPedArmour(cache.ped, math.min(maxArmor, armor + toArmor))
    end

    if cache.weapon then
        SetAmmoInClip(cache.ped, cache.weapon, GetMaxAmmoInClip(cache.ped, cache.weapon, true))
    end
end)

AddStateBagChangeHandler('isDead', ('player:%s'):format(cache.serverId), function(_, _, value)
    if not value then
        return
    end

    if not next(metadata) or not metadata.instantRevive then
        return
    end

    SetTimeout(1000, function()
        if not playerState.isDead then
            return
        end

        if not next(metadata) or not metadata.instantRevive then
            return
        end

        exports.core:reviveSelf(nil, true)
    end)
end)

CreateThread(function()
    while true do
        if next(metadata) and not metadata.qPeak then
            DisableControlAction(0, 44, true)
        end

        Wait(0)
    end
end)

CreateThread(function()
    while true do
        if next(metadata) and (metadata.weather or metadata.time ~= nil) then
            applyLobbyEnvironment()
        end

        Wait(1000)
    end
end)

CreateThread(function()
    while not playerState.uisReady do
        Wait(100)
    end

    local maps = lib.callback.await('uis:server:getLobbyMaps', false) or {}
    for _, map in ipairs(maps) do
        map.image = formatLobbyMapImage(map.image)
    end
    SendNUIMessage({ action = 'setLobbyMaps', data = maps })
end)
