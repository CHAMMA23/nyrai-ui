exports('setShopDailyCategories', function(data)
    SendNUIMessage({ action = 'setShopDailyCategories', data = data })
end)

RegisterNetEvent('core:client:syncPlayerData', function(data)
    if type(data) ~= 'table' then
        return
    end
    PlayerData = data
    SendNUIMessage({
        action = 'setUserData',
        data = { userId = data.userId, username = data.username, avatar = data.avatar },
    })
    SendNUIMessage({ action = 'setUserCoins', data = data.coins })
    SendNUIMessage({ action = 'setMaxOutfits', data = math.min(20, 5 + (data.metadata.outfitSlots or 0)) })
    SendNUIMessage({ action = 'setPersonalBio', data = data.metadata.personal_bio or '' })
end)
RegisterNetEvent('uis:rejoinedLobby', function(id)
    SendNUIMessage({ action = 'setMyLobbyId', data = id })
end)
RegisterNetEvent('core:onSetMetadata', function(key, value)
    if key == 'personal_bio' then
        SendNUIMessage({ action = 'setPersonalBio', data = value or '' })
    end
end)
-- Newly bought or granted skins appear in the K-menu weapon list without rejoining.
RegisterNetEvent('shop:setPurchasedItems', function()
    if LocalPlayer.state.uisReady and LocalPlayer.state.isLoaded then
        TriggerEvent('ui:forceRefreshGlobalWeapons')
    end
end)
AddEventHandler('core:onPlayerLoaded', function()
    CreateThread(function()
        while not LocalPlayer.state.uisReady or not LocalPlayer.state.isLoaded do
            Wait(100)
        end
        TriggerEvent('ui:forceRefreshGlobalWeapons')
    end)
end)
