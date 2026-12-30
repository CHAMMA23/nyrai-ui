local key, default = 'nyrai_v5:playerOutlineColor', '#2cb2c7'
local function valid(value)
    return type(value) == 'string' and value:match('^#%x%x%x%x%x%x$') ~= nil
end
local color = GetResourceKvpString(key)
if not valid(color) then
    color = default
end
local function apply()
    -- Match the readable Lumia HUD preview's ped render technique.
    SetEntityDrawOutlineShader(1)
    SetEntityDrawOutlineRenderTechnique('waterreflection')
    SetEntityDrawOutlineColor(
        tonumber(color:sub(2, 3), 16),
        tonumber(color:sub(4, 5), 16),
        tonumber(color:sub(6, 7), 16),
        255
    )
end
exports('ApplyPlayerOutlineColor', apply)
RegisterNUICallback('getPlayerOutlineColor', function(_, cb)
    cb(color)
end)
RegisterNUICallback('setPlayerOutlineColor', function(data, cb)
    if not IsHudEditorActive() or (type(data) ~= 'table' or not valid(data.color)) then
        cb(false)
        return
    end
    color = data.color:lower()
    SetResourceKvp(key, color)
    apply()
    cb(true)
end)
local preview, previewPed, generation = false, nil, 0
local previewRenderFailed = false
local function stop()
    generation = generation + 1
    preview = false
    if previewPed and DoesEntityExist(previewPed) then
        SetEntityDrawOutline(previewPed, false)
    end
    previewPed = nil
end
RegisterNUICallback('previewPlayerOutline', function(data, cb)
    stop()
    preview = type(data) == 'table' and data.enabled == true and IsHudEditorActive()
    if preview then
        previewRenderFailed = false
        local token = generation
        local nextBounds = 0
        CreateThread(function()
            while preview and token == generation and IsHudEditorActive() do
                local ped = PlayerPedId()
                if previewPed ~= ped then
                    if previewPed and DoesEntityExist(previewPed) then
                        SetEntityDrawOutline(previewPed, false)
                    end
                    previewPed = ped
                end
                -- A native rendering failure must not disable the ped click target.
                if not previewRenderFailed then
                    local ok, err = pcall(function()
                        apply()
                        SetEntityDrawOutline(ped, true)
                    end)
                    if not ok then
                        previewRenderFailed = true
                        print('[NYRA-I] Outline preview rendering failed: ' .. tostring(err))
                    end
                end
                if GetGameTimer() >= nextBounds then
                nextBounds = GetGameTimer() + 100
                local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.25)
                local feet = GetEntityCoords(ped)
                local shown, x, y = GetScreenCoordFromWorldCoord(head.x, head.y, head.z)
                local bottomShown, bx, by = GetScreenCoordFromWorldCoord(feet.x, feet.y, feet.z - 1.0)
                SendNUIMessage({
                    action = 'playerOutlineBounds',
                    data = shown and {
                        x = bottomShown and (x + bx) / 2 or x,
                        top = math.max(0, y),
                        bottom = bottomShown and math.min(1, by) or 1,
                    } or false,
                })
                end
                Wait(0)
            end
            if token == generation then
                stop()
            end
        end)
    end
    cb(true)
end)
AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        stop()
    end
end)
