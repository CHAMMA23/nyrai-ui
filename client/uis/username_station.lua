local visible = false
local station = vec3(-6184.77, -5168.55, 934.04) -- misc/username-station ped (TMF lobby)

local function close()
    if not visible then
        return
    end
    visible = false
    SendNUIMessage({ action = 'setUsernameStationVisible', data = false })
    SetNuiFocus(false, false)
    TriggerEvent('ui:stationPromptVisibilityChanged', false)
end

exports('openUsernameStation', function()
    if visible or IsNuiFocused() or #(GetEntityCoords(PlayerPedId()) - station) > 3.0 then
        return
    end
    visible = true
    TriggerEvent('ui:stationPromptVisibilityChanged', true)
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'setUsernameStationVisible', data = true })
end)

RegisterNUICallback('closeUsernameStation', function(_, cb)
    close()
    cb(true)
end)

RegisterNUICallback('checkStationUsername', function(username, cb)
    if not visible then
        cb({ success = false })
        return
    end
    local success, err = lib.callback.await('shop:server:checkUsername', false, username)
    cb({ success = success == true, error = err })
end)

RegisterNUICallback('purchaseStationUsername', function(username, cb)
    if not visible then
        cb({ success = false })
        return
    end
    local success, err = lib.callback.await('shop:server:purchaseUsernameChange', false, username)
    cb({ success = success == true, error = err })
    if success then
        close()
        exports.ui:notify({ type = 'success', text = 'Username changed. 1,000 coins spent.' })
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        close()
    end
end)
