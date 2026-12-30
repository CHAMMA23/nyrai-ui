local settings = require 'config.native-settings'
local byId = {}
for _, setting in ipairs(settings) do
    byId[setting.id] = setting
end

RegisterNUICallback('getNativeSettings', function(_, cb)
    local rows = {}
    for _, setting in ipairs(settings) do
        local value = GetConvarInt('profile_' .. setting.id, -999)
        -- Only expose preferences registered by the running FiveM client.
        if value ~= -999 then
            rows[#rows + 1] = {
                id = setting.id,
                group = setting.group,
                label = setting.label,
                min = setting.min,
                max = setting.max,
                options = setting.options,
                value = value,
            }
        end
    end
    cb(rows)
end)

RegisterNUICallback('setNativeSetting', function(data, cb)
    local setting = type(data) == 'table' and byId[data.id]
    local value = setting and data.value
    if
        not setting
        or type(value) ~= 'number'
        or value % 1 ~= 0
        or value < setting.min
        or value > setting.max
        or GetConvarInt('profile_' .. setting.id, -999) == -999
    then
        cb(false)
        return
    end
    ExecuteCommand(('seta profile_%s %d'):format(setting.id, value))
    -- FiveM applies profile preferences on the next game frame. Confirm that
    -- the client accepted the value instead of acknowledging a failed command.
    Wait(0)
    cb(GetConvarInt('profile_' .. setting.id, -999) == value)
end)
