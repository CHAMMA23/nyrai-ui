local utils = require '@core.modules.utils'

local playerState = LocalPlayer.state

local KVP_KEYS = {
    vitalsStyle = 'nyrai_v5:vitalsStyle',
    showHud = 'nyrai_v5:showHud',
    hudLocation = 'nyrai_v5:hudLocation',
    killfeed = 'nyrai_v5:killfeed',
    healthColor = 'nyrai_v5:healthColor',
    armorColor = 'nyrai_v5:armorColor',
    watermark = 'nyrai_v5:watermark',
    killText = 'nyrai_v5:killText',
    mic = 'nyrai_v5:mic',
    crosshair = 'nyrai_v5:crosshair',
    minimap = 'nyrai_v5:minimapVisible',
}

local weaponGroups = {
    [416676503] = 'pistol',
    [970310034] = 'rifle',
    [1159398588] = 'rifle',
    [860033945] = 'rifle',
    [-957766203] = 'rifle',
    [-1212426201] = 'rifle',
    [690389602] = 'pistol',
    [-1569042529] = 'rifle',
}

local isWatermarkEnabled = utils.safeGetKvp(GetResourceKvpString, KVP_KEYS.watermark, 'true') == 'true'
local isVitalsEnabled = utils.safeGetKvp(GetResourceKvpString, KVP_KEYS.showHud, 'true') == 'true'
local isKillfeedEnabled = utils.safeGetKvp(GetResourceKvpString, KVP_KEYS.killfeed, 'true') == 'true'
local hudLocation = utils.safeGetKvp(GetResourceKvpString, KVP_KEYS.hudLocation, 'bottom-center')
local healthColor = utils.safeGetKvp(GetResourceKvpString, KVP_KEYS.healthColor, '#2cb2c7')
local armorColor = utils.safeGetKvp(GetResourceKvpString, KVP_KEYS.armorColor, '#4A90E2')

-- Migrate the inherited theme defaults once, retaining custom HUD colors and placement.
if utils.safeGetKvp(GetResourceKvpInt, 'nyrai:uiThemeVersion', 0) < 2 then
    local retired = {
        ['#fc264c'] = true,
        ['#ff0039'] = true,
        ['#ff1744'] = true,
        ['#ff0040'] = true,
        ['#ff1942'] = true,
        ['#e02242'] = true,
        ['#e31f43'] = true,
        ['#ef5350'] = true,
    }
    if retired[healthColor:lower()] then
        healthColor = '#2cb2c7'
        SetResourceKvp(KVP_KEYS.healthColor, healthColor)
    end
    if armorColor:lower() == '#fff' or armorColor:lower() == '#ffffff' then
        armorColor = '#2cb2c7'
        SetResourceKvp(KVP_KEYS.armorColor, armorColor)
    end
    SetResourceKvpInt('nyrai:uiThemeVersion', 2)
end
local isMicEnabled = utils.safeGetKvp(GetResourceKvpString, KVP_KEYS.mic, 'true') == 'true'
local isKillTextEnabled = utils.safeGetKvp(GetResourceKvpString, KVP_KEYS.killText, 'true') == 'true'
local isCrosshairEnabled = utils.safeGetKvp(GetResourceKvpString, KVP_KEYS.crosshair, 'true') == 'true'
local isMinimapEnabled = utils.safeGetKvp(GetResourceKvpString, KVP_KEYS.minimap, 'true') == 'true'
-- Minimal is the sole HUD, including for clients with an older saved style.
local vitalsStyle = 5
SetResourceKvpInt(KVP_KEYS.vitalsStyle, vitalsStyle)
if utils.safeGetKvp(GetResourceKvpInt, 'nyrai:minimalHudVersion', 0) < 1 then
    if armorColor:lower() == '#2cb2c7' or armorColor:lower() == '#fff' or armorColor:lower() == '#ffffff' then
        armorColor = '#4A90E2'
        SetResourceKvp(KVP_KEYS.armorColor, armorColor)
    end
    SetResourceKvpInt('nyrai:minimalHudVersion', 1)
end

local wasTalking = false
local lastHealth = nil
local lastArmor = nil

-- Code can show/hide vitals (e.g. loading, transitions). User can disable vitals in settings.
-- Effective = both code and user allow visibility. We only send that to NUI and only run health/armor updates when effective.
local codeVitalsVisible = true
local appearanceVisible = false
local stationPromptVisible = false

---@return boolean
local function getVitalsEffective()
    return codeVitalsVisible and isVitalsEnabled and not appearanceVisible and not stationPromptVisible
end

local function pushVitalsVisible()
    SendNUIMessage({ action = 'setVitalsVisible', data = getVitalsEffective() })
end

---@param value boolean
local function setVitalsVisible(value)
    codeVitalsVisible = value
    pushVitalsVisible()
end

exports('setVitalsVisible', setVitalsVisible)

AddEventHandler('ui:stationPromptVisibilityChanged', function(visible)
    stationPromptVisible = visible == true
    pushVitalsVisible()
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource == 'misc' then
        stationPromptVisible = false
        pushVitalsVisible()
    end
end)

AddEventHandler('ui:appearanceVisibilityChanged', function(visible)
    appearanceVisible = visible == true
    pushVitalsVisible()
end)
AddEventHandler('onClientResourceStop', function(resource)
    if resource == 'appearance' then
        appearanceVisible = false
        pushVitalsVisible()
    end
end)

-- Same two-layer logic as vitals: code can show/hide (e.g. loading), user preference takes priority.
local codeWatermarkMicVisible = true

---@return boolean
local function getWatermarkMicEffective()
    return codeWatermarkMicVisible and (isWatermarkEnabled or isMicEnabled)
end

local function pushWatermarkMicVisible()
    SendNUIMessage({ action = 'setWatermarkMicVisible', data = getWatermarkMicEffective() })
end

---@param value boolean
local function setWatermarkMicVisible(value)
    codeWatermarkMicVisible = value
    pushWatermarkMicVisible()
end

exports('setWatermarkMicVisible', setWatermarkMicVisible)

---@param data table
local function addKillfeed(data)
    if not isKillfeedEnabled then
        return
    end

    SendNUIMessage({ action = 'addKillfeed', data = data })
end

exports('addKillfeed', addKillfeed)
RegisterNetEvent('uis:addKillfeed', addKillfeed)

---@param data table
local function addKillNoti(data)
    if not isKillTextEnabled then
        return
    end

    SendNUIMessage({ action = 'addKillNoti', data = data })
end

exports('addKillNoti', addKillNoti)
RegisterNetEvent('uis:addKillNoti', addKillNoti)

---@param data table
AddEventHandler('core:playerKilled', function(data)
    if GlobalState.disableKillfeed then
        return
    end

    local killer = NetworkGetPlayerIndexFromPed(data.killer)
    local victim = NetworkGetPlayerIndexFromPed(data.victim)

    local killerSrc = GetPlayerServerId(killer)
    local victimSrc = GetPlayerServerId(victim)

    local killerState = Player(killerSrc).state
    local victimState = Player(victimSrc).state

    addKillfeed({
        isHeadshot = data.headshot,
        weaponType = weaponGroups[GetWeapontypeGroup(data.weaponHash)] or 'suicide',
        shouldHighlight = cache.serverId == killerSrc or cache.serverId == victimSrc,
        killer = {
            id = killerState.userId,
            username = killerState.username,
            bannerImage = killerState.callingCard or 'ccs/default_red.webp',
        },
        victim = {
            id = victimState.userId,
            username = victimState.username,
            bannerImage = victimState.callingCard or 'ccs/default_red.webp',
        },
    })

    if cache.serverId == killerSrc then
        addKillNoti({ username = victimState.username })
    end
end)

---@param style number
RegisterNUICallback('changeVitalsStyle', function(style, cb)
    if type(style) == 'number' then
        SetResourceKvpInt(KVP_KEYS.vitalsStyle, 5)
        vitalsStyle = 5
    end

    cb(true)
end)

---@param value boolean
RegisterNUICallback('toggleHud', function(value, cb)
    SetResourceKvp(KVP_KEYS.showHud, value and 'true' or 'false')

    isVitalsEnabled = value
    pushVitalsVisible()

    cb(true)
end)

---@param value boolean
RegisterNUICallback('toggleKillfeed', function(value, cb)
    SetResourceKvp(KVP_KEYS.killfeed, value and 'true' or 'false')
    isKillfeedEnabled = value

    cb(true)
end)

---@param location string
RegisterNUICallback('changeHudLocation', function(location, cb)
    if type(location) == 'string' then
        SetResourceKvp(KVP_KEYS.hudLocation, location)
    end

    cb(true)
end)

---@param hex string
RegisterNUICallback('changeHealthColor', function(hex, cb)
    if type(hex) == 'string' then
        SetResourceKvp(KVP_KEYS.healthColor, hex)
    end

    cb(true)
end)

---@param hex string
RegisterNUICallback('changeArmorColor', function(hex, cb)
    if type(hex) == 'string' then
        SetResourceKvp(KVP_KEYS.armorColor, hex)
    end

    cb(true)
end)

---@param value boolean
RegisterNUICallback('toggleWatermark', function(value, cb)
    SetResourceKvp(KVP_KEYS.watermark, value and 'true' or 'false')

    isWatermarkEnabled = value
    pushWatermarkMicVisible()

    cb(true)
end)

---@param value boolean
RegisterNUICallback('toggleMicIndicator', function(value, cb)
    SetResourceKvp(KVP_KEYS.mic, value and 'true' or 'false')

    isMicEnabled = value
    pushWatermarkMicVisible()

    cb(true)
end)

---@param value boolean
RegisterNUICallback('toggleKillText', function(value, cb)
    SetResourceKvp(KVP_KEYS.killText, value and 'true' or 'false')
    isKillTextEnabled = value

    cb(true)
end)

---@param value boolean
RegisterNUICallback('toggleCrosshair', function(value, cb)
    SetResourceKvp(KVP_KEYS.crosshair, value and 'true' or 'false')
    isCrosshairEnabled = value

    cb(true)
end)

---@param value boolean
RegisterNUICallback('toggleMinimap', function(value, cb)
    SetResourceKvp(KVP_KEYS.minimap, value and 'true' or 'false')
    isMinimapEnabled = value

    SetMinimapRadarEnabled(isMinimapEnabled)

    cb(true)
end)

RegisterNUICallback('startVitalsPositionCustomize', function(_, cb)
    SetNuiFocus(true, true)

    cb(true)
end)

---@param data table
RegisterNUICallback('endVitalsPositionCustomize', function(data, cb)
    SetNuiFocus(false, false)

    cb(true)
end)

CreateThread(function()
    while not playerState.uisReady do
        Wait(100)
    end

    SendNUIMessage({ action = 'setVitalsStyle', data = math.clamp(vitalsStyle, 1, 6) })

    SendNUIMessage({
        action = 'setHudSettings',
        data = {
            showHud = isVitalsEnabled,
            hudLocation = hudLocation,
            killfeed = isKillfeedEnabled,
            watermark = isWatermarkEnabled,
            mic = isMicEnabled,
            killText = isKillTextEnabled,
            crosshair = isCrosshairEnabled,
            minimap = isMinimapEnabled,
            healthColor = healthColor,
            armorColor = armorColor,
        },
    })

    SetMinimapRadarEnabled(isMinimapEnabled)

    while not playerState.isLoaded do
        Wait(100)
    end

    Wait(1000)

    pushVitalsVisible()
    pushWatermarkMicVisible()

    while true do
        local isTalking = NetworkIsPlayerTalking(cache.playerId)

        if isTalking ~= wasTalking then
            TriggerEvent('ui:onLocalPlayerTalk', isTalking)

            if getWatermarkMicEffective() then
                SendNUIMessage({ action = 'setIsTalking', data = isTalking })
            end

            wasTalking = isTalking
        end

        if getVitalsEffective() then
            local health = lib.math.clamp(GetEntityHealth(cache.ped) - 100, 0, 100)

            if lastHealth ~= health then
                SendNUIMessage({ action = 'setVitalsHealth', data = health })
                lastHealth = health
            end

            local armor = lib.math.clamp(GetPedArmour(cache.ped), 0, 100)

            if lastArmor ~= armor then
                SendNUIMessage({ action = 'setVitalsArmor', data = armor })
                lastArmor = armor
            end
        end

        Wait(100)
    end
end)
