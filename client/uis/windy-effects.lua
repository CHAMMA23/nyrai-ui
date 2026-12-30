-- Lobby and practice rules opt in; ordinary gameplay remains recoil-free.
local recoil, screenshake = false, false
local function publish()
    LocalPlayer.state:set('nvmWeaponRecoil', recoil, false)
    LocalPlayer.state:set('nvmWeaponShake', screenshake, false)
end
exports('setWindyScreenshake', function(enabled)
    screenshake = enabled == true
    publish()
    if not screenshake then
        StopGameplayCamShaking(true)
    end
end)
exports('setWindyRecoil', function(enabled)
    recoil = enabled == true
    publish()
end)
exports('clearWindyEffects', function()
    recoil, screenshake = false, false
    publish()
    StopGameplayCamShaking(true)
end)
exports('isWindyScreenshakeEnabled', function()
    return screenshake
end)
exports('isWindyRecoilEnabled', function()
    return recoil
end)
AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        recoil, screenshake = false, false
        publish()
        StopGameplayCamShaking(true)
    end
end)
