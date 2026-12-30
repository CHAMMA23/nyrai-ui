local function sync()
    SendNUIMessage({ action = 'setSessionIds', data = GlobalState.NvmSessionIds or {} })
end
AddStateBagChangeHandler('NvmSessionIds', 'global', function(_, _, value)
    SendNUIMessage({ action = 'setSessionIds', data = value or {} })
end)
RegisterNUICallback('getSessionIds', function(_, cb) cb(GlobalState.NvmSessionIds or {}) end)
CreateThread(function() Wait(1000); sync() end)
