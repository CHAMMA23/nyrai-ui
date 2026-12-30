local playerState = LocalPlayer.state
local requestedRankMode = nil

RegisterNUICallback('getKillClipPlayback', function(data, cb)
    if GetResourceState('killclips') ~= 'started' then
        cb(false)
        return
    end
    cb(lib.callback.await('killclips:server:playback', false, data) or false)
end)

---@param modeType RankedModeType
RegisterNUICallback('fetchCareerRanks', function(modeType, cb)
    requestedRankMode = modeType
    TriggerServerEvent('career:server:fetchRanks', modeType)
    cb(1)
end)

RegisterNUICallback('getMatchHistory', function(data, cb)
    local history = lib.callback.await('career:server:getMatchHistoryData', false, data)

    cb(history)
end)

---@param payload { gamemode: string, userId: number? }
RegisterNUICallback('getCareerStats', function(payload, cb)
    local data = lib.callback.await('career:server:getStats', false, payload)

    cb(data)
end)

---@param data { metric: string, range: string }
RegisterNUICallback('getCareerStatSeries', function(data, cb)
    local response = lib.callback.await('career:server:getStatSeries', false, data)

    cb(response)
end)

RegisterNUICallback('getCareerData', function(payload, cb)
    local data = lib.callback.await('career:server:getData', false, payload)

    cb(type(data) == 'table' and data or { personalBio = '', discord = { username = '' } })
end)

---@param input string
RegisterNUICallback('savePersonalBio', function(input, cb)
    local success, err = lib.callback.await('ui:server:setPersonalBio', false, input)

    if not success then
        lib.print.error(err)
        exports.ui:notify({ type = 'error', text = err })
    end

    cb(success)
end)

---@param payload { matchId: number, userId: number? }
RegisterNUICallback('getCareerMatchDetails', function(payload, cb)
    local data = lib.callback.await('career:server:getMatchDetails', false, payload)

    cb(data)
end)

---@param ranks table
RegisterNetEvent('career:client:setRanks', function(ranks, modeType)
    if modeType and requestedRankMode and modeType ~= requestedRankMode then
        return
    end
    SendNUIMessage({
        action = 'setCareerRanks',
        data = ranks,
    })
end)

---@param history table
RegisterNetEvent('career:client:setMatchHistory', function(history)
    SendNUIMessage({
        action = 'setCareerMatchHistory',
        data = history,
    })
end)

---@param key string
---@param value any
RegisterNetEvent('core:client:onSetMetadata', function(key, value)
    if key ~= 'personal_bio' then
        return
    end

    SendNUIMessage({
        action = 'setPersonalBio',
        data = value,
    })
end)

CreateThread(function()
    while not playerState.uisReady do
        Wait(0)
    end

    while not playerState.isLoaded do
        Wait(0)
    end

    SendNUIMessage({ action = 'setPersonalBio', data = PlayerData.metadata.personal_bio or '' })
end)
