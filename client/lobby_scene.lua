RegisterNUICallback('setLobbyHover', function(index, cb)
    if not IsRankedMenuVisible() or type(index) ~= 'number' or index % 1 ~= 0 or index < 0 or index > 5 then
        cb(false)
        return
    end
    cb(exports.ranked:setLobbyHover(index))
end)
