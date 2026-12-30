local function number(value, maximum)
    value = tonumber(value)
    if not value or value ~= value or math.abs(value) == math.huge then
        return 0
    end
    return math.max(0, math.min(value, maximum or 2147483647))
end

-- Both the live TAB view and round-ending view use the latest UI contract.
return function(data)
    data = type(data) == 'table' and data or {}
    local teams = type(data.teams) == 'table' and data.teams or {}
    local result = { currentRound = number(data.currentRound), teams = {} }
    for key, fallback in pairs({ blue = 'Blue', red = 'Green' }) do
        local team = type(teams[key]) == 'table' and teams[key] or {}
        local players = {}
        for _, player in ipairs(type(team.players) == 'table' and team.players or {}) do
            if type(player) == 'table' then
                local row = {}
                for field, value in pairs(player) do
                    row[field] = value
                end
                for _, field in ipairs({ 'kills', 'deaths', 'damage', 'ping', 'winStreak' }) do
                    row[field] = number(row[field])
                end
                row.headshotPercent = number(row.headshotPercent, 100)
                row.name = row.name or row.username
                if row.disconnected then
                    row.username = (row.name or 'Player') .. ' (DISCONNECTED)'
                    row.isTalking = false
                end
                players[#players + 1] = row
            end
        end
        result.teams[key] = {
            displayName = type(team.displayName) == 'string'
                    and team.displayName ~= ''
                    and team.displayName:lower() ~= 'red'
                    and team.displayName
                or fallback,
            score = number(team.score),
            players = players,
        }
    end
    return result
end
