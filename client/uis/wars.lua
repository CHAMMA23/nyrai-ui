RegisterNUICallback('getWars', function(_, cb)
    local data, err = lib.callback.await('wars:server:get', false)
    cb(data or { error = err })
end)

RegisterNUICallback('warAction', function(data, cb)
    if type(data) ~= 'table' then
        cb({ ok = false })
        return
    end
    local ok, err = lib.callback.await('wars:server:action', false, data.action, data.data)
    cb({ ok = ok == true, error = type(err) == 'string' and err or nil })
end)

RegisterNetEvent('wars:update', function(data)
    SendNUIMessage({ action = 'setWars', data = data })
end)

RegisterNUICallback('joinAnnouncedWar', function(data, cb)
    if type(data) ~= 'table' or not tonumber(data.id) then
        cb({ ok = false, error = 'Invalid war.' })
        return
    end
    local ok, err = lib.callback.await('wars:server:action', false, 'join', { id = data.id })
    if ok then
        TriggerEvent('ranked:setInBackground', true)
        exports.ui:closeRankedMenu()
        exports.ui:setChatInputVisible(false)
        SendNUIMessage({ action = 'setSelectedPage', data = 'wars' })
        exports.ui:openMenu()
    end
    cb({ ok = ok == true, error = type(err) == 'string' and err or nil })
end)

RegisterNUICallback('getSelfPresence', function(_, cb)
    cb(lib.callback.await('friends:server:selfPresence', false) or {})
end)
