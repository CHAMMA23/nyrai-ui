AddEventHandler('killclips:client:hudMark', function(gameId, sequence, ageMs, preMs, postMs)
    SendNUIMessage({
        action = 'killclipsHudMark',
        data = {
            gameId = gameId,
            seq = sequence,
            ageMs = ageMs,
            preMs = preMs,
            postMs = postMs,
        },
    })
end)

AddEventHandler('killclips:client:hudSnapshot', function(data)
    SendNUIMessage({ action = 'killclipsHudSnapshot', data = data })
end)

AddEventHandler('killclips:client:hudPull', function()
    SendNUIMessage({ action = 'killclipsHudPull' })
end)

RegisterNUICallback('killclipsHud', function(data, cb)
    cb(1)
    if type(data) ~= 'table' or type(data.items) ~= 'table' or #data.items > 32 then
        return
    end
    TriggerEvent('killclips:client:hud', data.items)
end)
