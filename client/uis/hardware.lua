local reported = false

---@param data HardwareReport
RegisterNUICallback('receivedAccountInfo', function(data, cb)
    cb(1)

    if reported then
        return
    end

    reported = true

    TriggerServerEvent('ui:server:reportHardware', data)
end)
