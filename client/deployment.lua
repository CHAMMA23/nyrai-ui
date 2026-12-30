RegisterNUICallback('deployment:store', function(_, cb)
    local url = GetConvar('nyra-i:storeUrl', '')
    local host = url:lower():match('^https://([%w%.%-]+)[/]?')
    if host then
        SendNUIMessage({ action = 'nyrai:openStore', url = url })
    else
        TriggerEvent('uis:notify', { type = 'inform', text = 'The NYRA-I coin store is not configured yet.' })
    end
    cb(true)
end)

RegisterNUICallback('deployment:clipboard', function(value, cb)
    if type(value) ~= 'string' or #value > 4096 then
        return cb(false)
    end
    lib.setClipboard(value)
    cb(true)
end)

RegisterNUICallback('deployment:discord', function(_, cb)
    local url = GetConvar('nyra-i:discordUrl', '')
    if url:match('^https://discord%.gg/[%w%-]+$') or url:match('^https://discord%.com/invite/[%w%-]+$') then
        SendNUIMessage({ action = 'nyrai:openUrl', url = url })
        cb(true)
        return
    end
    TriggerEvent('uis:notify', { type = 'inform', text = 'The NYRA-I Discord invite is not configured yet.' })
    cb(false)
end)

exports('setProfileBackground', function(id)
    SendNUIMessage({ action = 'nyrai:setProfileBackground', data = id })
end)

local charmPreviewRevision = 0
RegisterNUICallback('previewCharmBase', function(data, cb)
    charmPreviewRevision = charmPreviewRevision + 1
    local revision = charmPreviewRevision
    if type(data) ~= 'table' or type(data.baseWeaponName) ~= 'string' then
        cb(false)
        return
    end
    if not CanUsePauseOrRankedMenu(cb) then
        return
    end
    CreateThread(function()
        local deadline = GetGameTimer() + 2000
        while revision == charmPreviewRevision and GetGameTimer() < deadline do
            local context = exports.shop:getPreviewContext()
            if context and context.type == 'ped' then
                cb(exports.weaponcosmetics:previewBaseOnPed(data.baseWeaponName))
                return
            end
            Wait(50)
        end
        cb(false)
    end)
end)
