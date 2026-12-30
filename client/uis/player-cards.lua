local config = require 'config.player-cards'
local slots, nearby = {}, {}
local inMatch = false
RegisterNetEvent('hopouts:initGame', function()
    inMatch = true
    nearby = {}
end)
RegisterNetEvent('hopouts:stopGame', function()
    inMatch = false
end)
local function visible()
    return config.enabled
        and LocalPlayer.state.isLoaded
        and LocalPlayer.state.inGreenzone == true
        and not inMatch
        and not IsNuiFocused()
        and not IsPauseMenuActive()
        and not IsScreenFadedOut()
        and not IsScreenFadingOut()
end
CreateThread(function()
    if not config.enabled then
        return
    end
    while true do
        local nextNearby = {}
        if visible() then
            local origin = GetEntityCoords(cache.ped)
            for _, player in ipairs(GetActivePlayers()) do
                local ped = GetPlayerPed(player)
                local distance = #(origin - GetEntityCoords(ped))
                if
                    player ~= cache.playerId
                    and distance < config.distance
                    and IsEntityVisible(ped)
                    and not IsEntityDead(ped)
                    and HasEntityClearLosToEntity(cache.ped, ped, 17)
                then
                    nextNearby[#nextNearby + 1] =
                        { source = GetPlayerServerId(player), ped = ped, distance = distance }
                end
            end
            table.sort(nextNearby, function(a, b)
                return a.distance < b.distance
            end)
            while #nextNearby > config.maxCards do
                table.remove(nextNearby)
            end
            local ids, occupied = {}, {}
            for i, entry in ipairs(nextNearby) do
                ids[i] = entry.source
                for _, slot in pairs(slots) do
                    if slot.data and slot.data.source == entry.source then
                        entry.slot = slot
                        occupied[slot] = true
                        break
                    end
                end
            end
            if #ids > 0 then
                local ok, data = pcall(lib.callback.await, 'uis:server:playerCards', false, ids)
                if ok and type(data) == 'table' then
                    local bySource = {}
                    for _, entry in ipairs(data) do
                        bySource[entry.source] = entry
                    end
                    for _, entry in ipairs(nextNearby) do
                        local profile = bySource[entry.source]
                        if profile then
                            if not entry.slot then
                                for i = 1, config.maxCards do
                                    if not occupied[slots[i]] then
                                        if not slots[i] then
                                            local dui = CreateDui(
                                                ('https://cfx-nui-%s/web/build/player-card.html'):format(
                                                    GetCurrentResourceName()
                                                ),
                                                720,
                                                220
                                            )
                                            local name = 'nvm_player_card_' .. i
                                            local txd = CreateRuntimeTxd(name)
                                            CreateRuntimeTextureFromDuiHandle(txd, 'card', GetDuiHandle(dui))
                                            slots[i] = { dui = dui, name = name }
                                        end
                                        entry.slot = slots[i]
                                        occupied[entry.slot] = true
                                        break
                                    end
                                end
                            end
                            if entry.slot then
                                entry.slot.data = profile
                            end
                        end
                    end
                end
            end
        end
        nearby = visible() and nextNearby or {}
        Wait(2000)
    end
end)
-- Repeat the latest payload while visible so a newly loaded DUI never misses it.
CreateThread(function()
    while true do
        for _, slot in pairs(slots) do
            if visible() and slot.data and IsDuiAvailable(slot.dui) then
                local index = GetPlayerFromServerId(slot.data.source)
                local talking = index ~= -1 and MumbleIsPlayerTalking(index)
                slot.data.isTalking = talking == true or talking == 1
                SendDuiMessage(slot.dui, json.encode(slot.data))
            end
        end
        Wait(500)
    end
end)
CreateThread(function()
    while true do
        if visible() then
            local origin = GetEntityCoords(cache.ped)
            local width, height = GetActiveScreenResolution()
            for _, entry in ipairs(nearby) do
                local ped, slot = entry.ped, entry.slot
                if
                    slot
                    and DoesEntityExist(ped)
                    and GetPlayerPed(GetPlayerFromServerId(entry.source)) == ped
                    and IsEntityVisible(ped)
                    and IsEntityOnScreen(ped)
                    and not IsEntityDead(ped)
                    and HasEntityClearLosToEntity(cache.ped, ped, 17)
                then
                    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.55)
                    local distance = #(origin - head)
                    if distance <= config.distance then
                        local shown, x, y = GetScreenCoordFromWorldCoord(head.x, head.y, head.z)
                        if shown then
                            local pixelWidth = math.min(360, math.max(150, 1150 / math.max(distance, 1)))
                                * height
                                / 1080
                            DrawSprite(
                                slot.name,
                                'card',
                                x,
                                y - (pixelWidth * 220 / 720 / height) / 2,
                                pixelWidth / width,
                                pixelWidth * 220 / 720 / height,
                                0.0,
                                255,
                                255,
                                255,
                                255
                            )
                        end
                    end
                end
            end
        end
        Wait(#nearby > 0 and 0 or 200)
    end
end)
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then
        return
    end
    for _, slot in pairs(slots) do
        DestroyDui(slot.dui)
    end
end)
