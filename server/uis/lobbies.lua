-- NYRA-I custom lobbies and the staff live-games view.
local core = exports.core
local Guard = require '@core.modules.guard'
local locations = require '@core.data.locations'

local MAX_LOBBIES = 50
local MIN_SLOTS, MAX_SLOTS = 2, 64
local DEFAULT_SPAWN = vec4(-4500.0659, -4500.1006, 1201.0615, 1.2051)

local GAMEMODES = {
    freeroam = { label = 'FREEROAM', type = 'freeroam' },
    hopouts = { label = 'HOP OUTS', type = 'team' },
    rifle_ffa = { label = 'RIFLE FFA', type = 'ffa' },
    pistol_ffa = { label = 'PISTOL FFA', type = 'ffa' },
    gungame = { label = 'GUN GAME', type = 'ffa' },
    car_fights_ffa = { label = 'CAR FIGHTS', type = 'ffa' },
}

local VALID_WEATHER = {
    EXTRASUNNY = true, CLEAR = true, NEUTRAL = true, SMOG = true, FOGGY = true, OVERCAST = true, CLOUDS = true,
    CLEARING = true, RAIN = true, THUNDER = true, SNOW = true, BLIZZARD = true, SNOWLIGHT = true, XMAS = true, HALLOWEEN = true,
}
local BOOL_FLAGS = { 'headshots', 'qPeak', 'siphon', 'screenshake', 'recoil', 'instantRevive', 'speedboosting' }

local lobbies = {}   -- [id] = lobby
local lobbyOf = {}   -- [src] = id
local browsing = {}  -- [src] = true
local nextLobbyId = 1

local function online(src) return src and src > 0 and GetPlayerPing(src) > 0 end

---------------------------------------------------------------------------
-- Maps
---------------------------------------------------------------------------

local function freeroamMaps()
    local maps = {}
    for id, loc in pairs(locations) do
        if not loc.disableLobbyUsage and loc.coords then
            maps[#maps + 1] = {
                id = id, name = loc.label or id, label = loc.label or id, image = loc.image or 'unknown.webp',
                description = loc.description or '', coords = loc.coords, category = loc.category or 'arenas',
            }
        end
    end
    table.sort(maps, function(a, b) return a.label < b.label end)
    return maps
end
local freeroamList = freeroamMaps()

local function teamMaps(slots)
    if GetResourceState('ranked') ~= 'started' then return {} end
    local ok, list = pcall(function() return exports.ranked:GetLobbyMaps() end)
    if not ok or type(list) ~= 'table' then return {} end
    local perTeam = math.ceil((tonumber(slots) or 2) / 2)
    local result = {}
    for _, map in ipairs(list) do
        if (map.capacity or 5) >= perTeam then result[#result + 1] = map end
    end
    return result
end

local function ffaMaps(mode)
    if GetResourceState('gamemodes') ~= 'started' then return {} end
    local ok, list = pcall(function() return exports.gamemodes:GetMapList(mode) end)
    return ok and type(list) == 'table' and list or {}
end

local function findMap(list, id)
    for _, map in ipairs(list) do
        if map.id == id then return map end
    end
end

local function waitingCoords(lobby)
    local loc = locations[lobby.mapId]
    if lobby.gamemode == 'freeroam' and loc and not loc.disableLobbyUsage then return loc.coords end
    local range = locations.nyrai_gunrange
    return range and range.coords or DEFAULT_SPAWN
end

local function mapLabel(lobby)
    if lobby.gamemode == 'freeroam' then
        local loc = locations[lobby.mapId]
        return loc and loc.label or lobby.mapId, loc and loc.image or 'unknown.webp'
    end
    local list = GAMEMODES[lobby.gamemode].type == 'team' and teamMaps(MAX_SLOTS) or ffaMaps(lobby.gamemode)
    local map = findMap(list, lobby.mapId)
    return map and map.label or (lobby.mapId or 'Random'), map and map.image or 'unknown.webp'
end

---------------------------------------------------------------------------
-- Validation
---------------------------------------------------------------------------

local function sanitizeMetadata(input)
    input = type(input) == 'table' and input or {}
    local meta = {}
    for _, key in ipairs(BOOL_FLAGS) do meta[key] = input[key] == true end
    meta.speedboosting = input.speedboosting ~= false
    if type(input.weather) == 'string' and VALID_WEATHER[input.weather] then meta.weather = input.weather end
    local time = tonumber(input.time)
    if time and time >= 0 and time <= 23 then meta.time = math.floor(time) end
    return meta
end

local function validateConfig(data, current)
    data = type(data) == 'table' and data or {}
    local gamemode = data.gamemode or (current and current.gamemode) or 'freeroam'
    if not GAMEMODES[gamemode] then return nil, 'Unknown gamemode.' end
    local slots = Guard.toInt(data.slots or (current and current.slots) or 10, MIN_SLOTS, MAX_SLOTS)
    if not slots then return nil, ('Slots must be between %s and %s.'):format(MIN_SLOTS, MAX_SLOTS) end

    local password = data.password
    if password == nil and current then password = current.password end
    if password ~= nil and type(password) ~= 'string' then return nil, 'Invalid password.' end
    password = password or ''
    if #password > 32 then return nil, 'Password is too long.' end

    local mapId = data.mapId
    if mapId == nil and current and current.gamemode == gamemode then mapId = current.mapId end
    local kind = GAMEMODES[gamemode].type
    local ffaLocationIndex
    if kind == 'freeroam' then
        local loc = type(mapId) == 'string' and locations[mapId]
        if not loc or loc.disableLobbyUsage then mapId = freeroamList[1] and freeroamList[1].id end
    elseif kind == 'team' then
        if mapId ~= nil and not findMap(teamMaps(slots), mapId) then return nil, 'That map does not fit this many players.' end
    else
        local list = ffaMaps(gamemode)
        local map = (mapId and findMap(list, mapId)) or list[Guard.toInt(data.ffaLocationIndex, 1, #list) or 0]
        mapId = map and map.id or nil
        ffaLocationIndex = map and map.locationIndex or nil
    end
    return {
        gamemode = gamemode, slots = slots, password = password, mapId = mapId,
        ffaLocationIndex = ffaLocationIndex, metadata = sanitizeMetadata(data.metadata or (current and current.metadata)),
    }
end

---------------------------------------------------------------------------
-- Payloads and broadcasts
---------------------------------------------------------------------------

local function memberCount(lobby)
    local n = 0
    for _ in pairs(lobby.players) do n = n + 1 end
    return n
end

local function configFor(lobby, src)
    return {
        password = src == lobby.owner and lobby.password or '',
        mapId = lobby.mapId, gamemode = lobby.gamemode, slots = lobby.slots, metadata = lobby.metadata,
        isOwner = src == lobby.owner, inGame = lobby.inGame == true, ffaLocationIndex = lobby.ffaLocationIndex,
    }
end

local function playersPayload(lobby)
    local players, teamA, teamB, spectators = {}, {}, {}, {}
    for src, member in pairs(lobby.players) do
        players[#players + 1] = { userId = member.userId, username = member.username, avatar = member.avatar, source = src, isOwner = src == lobby.owner }
        if member.team == 'a' then teamA[#teamA + 1] = member.userId
        elseif member.team == 'b' then teamB[#teamB + 1] = member.userId
        elseif member.team == 'spectator' then spectators[#spectators + 1] = member.userId end
    end
    table.sort(players, function(a, b) return a.userId < b.userId end)
    return { players = players, teamA = teamA, teamB = teamB, spectators = spectators }
end

local function summary(lobby)
    local label, image = mapLabel(lobby)
    return {
        id = lobby.id, playerLimit = lobby.slots, playerCount = memberCount(lobby), isPrivate = lobby.password ~= '',
        username = lobby.ownerName, gamemode = GAMEMODES[lobby.gamemode].label, map = label,
        image = type(image) == 'string' and image:gsub('^locations/', '') or 'unknown.webp', inGame = lobby.inGame == true,
    }
end

local function refreshBrowsers()
    for src in pairs(browsing) do
        if online(src) then TriggerClientEvent('uis:forceRefreshLobbies', src) else browsing[src] = nil end
    end
end

local function pushCount(lobby)
    local count = memberCount(lobby)
    for src in pairs(browsing) do
        if online(src) then TriggerClientEvent('uis:lobbyPlayerCountUpdated', src, lobby.id, count) end
    end
end

local function pushPlayers(lobby)
    local payload = playersPayload(lobby)
    for src in pairs(lobby.players) do
        if online(src) then TriggerClientEvent('uis:setLobbyPlayers', src, payload) end
    end
end

local function pushConfig(lobby)
    for src in pairs(lobby.players) do
        if online(src) then TriggerClientEvent('uis:setLobbyConfig', src, configFor(lobby, src)) end
    end
end

---------------------------------------------------------------------------
-- Membership
---------------------------------------------------------------------------

local function applyMemberState(src, lobby)
    local state = Player(src).state
    state:set('activityOwner', 'lobby', true)
    state:set('lobbyFreeroam', lobby.gamemode == 'freeroam', true)
    state:set('inSafezone', false, true)
    state:set('pvpAllowed', true, true)
    state:set('isDead', false, true)
    core:SetPlayerRoutingBucket(src, lobby.bucket)
end

local function clearMemberState(src)
    local state = Player(src).state
    if state.activityOwner == 'lobby' then state:set('activityOwner', nil, true) end
    state:set('lobbyFreeroam', nil, true)
    state:set('inSafezone', true, true)
    state:set('pvpAllowed', false, true)
    if GetPlayerRoutingBucket(src) >= 1000 and GetPlayerRoutingBucket(src) < 2000 then core:SetPlayerRoutingBucket(src, 0) end
end

local function addMember(lobby, src, player)
    lobby.players[src] = { userId = player.userId, username = player.username, avatar = core:GetAvatar(player), team = nil }
    lobbyOf[src] = lobby.id
    applyMemberState(src, lobby)
end

local function disband(lobby)
    local owner = lobby.owner
    for src in pairs(lobby.players) do
        lobbyOf[src] = nil
        if online(src) then
            local inMatch = lobby.inGame and Player(src).state.activityOwner ~= 'lobby'
            if not inMatch then
                clearMemberState(src)
                TriggerClientEvent('uis:lobbyDisbanded', src, owner)
            else
                TriggerClientEvent('uis:leftLobby', src)
            end
        end
    end
    lobbies[lobby.id] = nil
    refreshBrowsers()
end

local function removeMember(src, silent)
    local lobby = lobbies[lobbyOf[src] or -1]
    lobbyOf[src] = nil
    if not lobby then return false end
    lobby.players[src] = nil
    if online(src) then
        clearMemberState(src)
        if not silent then TriggerClientEvent('uis:leftLobby', src) end
    end
    if lobby.owner == src or memberCount(lobby) == 0 then
        disband(lobby)
    else
        pushPlayers(lobby)
        pushCount(lobby)
    end
    return true
end

local function memberByUserId(lobby, userId)
    userId = tonumber(userId)
    for src, member in pairs(lobby.players) do
        if member.userId == userId then return src, member end
    end
end

local function ownedLobby(src)
    local lobby = lobbies[lobbyOf[src] or -1]
    if not lobby then return nil, 'You are not in a lobby.' end
    if lobby.owner ~= src then return nil, 'Only the lobby owner can do that.' end
    return lobby
end

---------------------------------------------------------------------------
-- Callbacks
---------------------------------------------------------------------------

lib.callback.register('uis:server:getLobbyMaps', function()
    return freeroamList
end)

lib.callback.register('uis:server:getGamemodeMaps', function(_, data)
    data = type(data) == 'table' and data or {}
    local gamemode = GAMEMODES[data.gamemode] and data.gamemode or 'hopouts'
    if GAMEMODES[gamemode].type == 'team' then return teamMaps(data.slots) end
    if GAMEMODES[gamemode].type == 'ffa' then return ffaMaps(gamemode) end
    return freeroamList
end)

lib.callback.register('uis:server:getFfaMaps', function(_, data)
    data = type(data) == 'table' and data or {}
    local gamemode = GAMEMODES[data.gamemode] and data.gamemode or 'freeroam'
    local kind = GAMEMODES[gamemode].type
    if kind == 'ffa' then return ffaMaps(gamemode) end
    if kind == 'team' then return teamMaps(data.slots) end
    return freeroamList
end)

lib.callback.register('uis:server:getAllLobbies', function(source)
    if not Guard.rateLimit(source, 'lobbyList', 6, 5000) then return {} end
    local list = {}
    for _, lobby in pairs(lobbies) do list[#list + 1] = summary(lobby) end
    return list
end)

lib.callback.register('uis:server:createLobby', function(source, data)
    if not Guard.rateLimit(source, 'lobbyCreate', 2, 10000) then return nil, 'Please wait before creating another lobby.' end
    local player = core:GetPlayer(source)
    if not player then return nil, 'Player not loaded' end
    if lobbyOf[source] then return nil, 'Leave your current lobby first.' end
    if Guard.activity(source) then return nil, 'Leave your current activity first (/leave).' end
    local count = 0
    for _ in pairs(lobbies) do count = count + 1 end
    if count >= MAX_LOBBIES then return nil, 'The lobby limit has been reached.' end

    local cfg, err = validateConfig(data)
    if not cfg then return nil, err end
    local id = nextLobbyId
    nextLobbyId = nextLobbyId + 1
    local lobby = {
        id = id, bucket = 1000 + (id % 1000), owner = source, ownerName = player.username,
        gamemode = cfg.gamemode, slots = cfg.slots, password = cfg.password, mapId = cfg.mapId,
        ffaLocationIndex = cfg.ffaLocationIndex, metadata = cfg.metadata, players = {}, inGame = false,
    }
    lobbies[id] = lobby
    addMember(lobby, source, player)
    refreshBrowsers()
    core:Log('INFO', ('%s created lobby #%s (%s)'):format(player.username, id, lobby.gamemode), source)
    return { lobbyId = id, mapId = lobby.mapId, gamemode = lobby.gamemode, ffaLocationIndex = lobby.ffaLocationIndex, coords = waitingCoords(lobby) }
end)

lib.callback.register('uis:server:joinLobby', function(source, lobbyId, password)
    if not Guard.rateLimit(source, 'lobbyJoin', 4, 5000) then return nil, 'Please wait a moment.' end
    local player = core:GetPlayer(source)
    local lobby = lobbies[tonumber(lobbyId) or -1]
    if not player then return nil, 'Player not loaded' end
    if not lobby then return nil, 'That lobby no longer exists.' end
    if lobbyOf[source] == lobby.id then return nil, 'You are already in this lobby.' end
    if lobbyOf[source] then return nil, 'Leave your current lobby first.' end
    if Guard.activity(source) then return nil, 'Leave your current activity first (/leave).' end
    if lobby.inGame then return nil, 'A game is in progress in this lobby.' end
    if memberCount(lobby) >= lobby.slots then return nil, 'Lobby is full' end
    if lobby.password ~= '' and password ~= lobby.password then return nil, 'Incorrect password' end
    addMember(lobby, source, player)
    pushPlayers(lobby)
    pushCount(lobby)
    return { lobbyId = lobby.id, config = configFor(lobby, source), metadata = lobby.metadata, coords = waitingCoords(lobby) }
end)

lib.callback.register('uis:server:leaveLobby', function(source)
    if not lobbyOf[source] then return nil, 'You are not in a lobby.' end
    removeMember(source, true)
    return true
end)

lib.callback.register('uis:server:deleteMyLobby', function(source)
    local lobby, err = ownedLobby(source)
    if not lobby then return nil, err end
    disband(lobby)
    return true
end)

lib.callback.register('uis:server:getLobbyPlayers', function(source)
    local lobby = lobbies[lobbyOf[source] or -1]
    if not lobby then return nil end
    local payload = playersPayload(lobby)
    payload.config = configFor(lobby, source)
    return payload
end)

lib.callback.register('uis:server:kickLobbyPlayer', function(source, data)
    local lobby, err = ownedLobby(source)
    if not lobby then return nil, err end
    local target = memberByUserId(lobby, type(data) == 'table' and data.userId or data)
    if not target or target == source then return nil, 'Player not found.' end
    if lobby.inGame then return nil, 'You cannot kick players during a game.' end
    removeMember(target, false)
    TriggerClientEvent('core:client:teleportToSpawn', target)
    TriggerClientEvent('uis:notify', target, { type = 'error', text = 'You were kicked from the lobby' })
    return true
end)

lib.callback.register('uis:server:setPlayerTeam', function(source, data)
    local lobby, err = ownedLobby(source)
    if not lobby then return nil, err end
    if type(data) ~= 'table' then return nil, 'Invalid request.' end
    if lobby.inGame then return nil, 'A game is in progress.' end
    local team = data.team
    if team ~= nil and team ~= 'a' and team ~= 'b' and team ~= 'spectator' then return nil, 'Invalid team.' end
    local target, member = memberByUserId(lobby, data.userId)
    if not target then return nil, 'Player not found.' end
    if team == 'a' or team == 'b' then
        local perTeam, count = math.max(1, math.ceil(lobby.slots / 2)), 0
        for _, other in pairs(lobby.players) do
            if other.team == team and other ~= member then count = count + 1 end
        end
        if count >= perTeam then return nil, 'That team is full.' end
    end
    member.team = team
    pushPlayers(lobby)
    return true
end)

lib.callback.register('uis:server:setLobbySlots', function(source, slots)
    local lobby, err = ownedLobby(source)
    if not lobby then return nil, err end
    slots = Guard.toInt(slots, MIN_SLOTS, MAX_SLOTS)
    if not slots then return nil, ('Slots must be between %s and %s.'):format(MIN_SLOTS, MAX_SLOTS) end
    if slots < memberCount(lobby) then return nil, 'There are more players than slots.' end
    lobby.slots = slots
    pushConfig(lobby)
    refreshBrowsers()
    return true
end)

lib.callback.register('uis:server:updateLobbyConfig', function(source, data)
    if not Guard.rateLimit(source, 'lobbyConfig', 4, 4000) then return nil, 'Please wait a moment.' end
    local lobby, err = ownedLobby(source)
    if not lobby then return nil, err end
    if lobby.inGame then return nil, 'A game is in progress.' end
    local cfg, cfgErr = validateConfig(data, lobby)
    if not cfg then return nil, cfgErr end
    if cfg.slots < memberCount(lobby) then return nil, 'There are more players than slots.' end
    local oldCoords = waitingCoords(lobby)
    local oldFreeroam = lobby.gamemode == 'freeroam'
    for key, value in pairs(cfg) do lobby[key] = value end
    if (lobby.gamemode == 'freeroam') ~= oldFreeroam then
        for src in pairs(lobby.players) do Player(src).state:set('lobbyFreeroam', lobby.gamemode == 'freeroam', true) end
    end
    pushConfig(lobby)
    refreshBrowsers()
    local coords = waitingCoords(lobby)
    if coords ~= oldCoords then
        for src in pairs(lobby.players) do
            if online(src) then TriggerClientEvent('uis:teleportLobbyPlayers', src, coords) end
        end
    end
    return true
end)

local function sourcesFor(lobby, userIds)
    local list, seen = {}, {}
    for _, userId in ipairs(type(userIds) == 'table' and userIds or {}) do
        local src = memberByUserId(lobby, userId)
        if src and not seen[src] and online(src) then
            seen[src] = true
            list[#list + 1] = src
        end
    end
    return list, seen
end

lib.callback.register('uis:server:startLobbyGame', function(source, data)
    if not Guard.rateLimit(source, 'lobbyStart', 2, 5000) then return nil, 'Please wait a moment.' end
    local lobby, err = ownedLobby(source)
    if not lobby then return nil, err end
    if lobby.inGame then return nil, 'A game is already running.' end
    data = type(data) == 'table' and data or {}
    local kind = GAMEMODES[lobby.gamemode].type
    if kind == 'freeroam' then return nil, 'Change the gamemode to start a game.' end

    local _, spectators = sourcesFor(lobby, data.spectators)
    if kind == 'team' then
        if GetResourceState('ranked') ~= 'started' then return nil, 'Hopouts is unavailable right now.' end
        if not lobby.mapId then return nil, 'Select a map first.' end
        local teamA, seenA = sourcesFor(lobby, data.teamA)
        local teamB = {}
        for _, src in ipairs((sourcesFor(lobby, data.teamB))) do
            if not seenA[src] and not spectators[src] then teamB[#teamB + 1] = src end
        end
        local filteredA = {}
        for _, src in ipairs(teamA) do if not spectators[src] then filteredA[#filteredA + 1] = src end end
        if #filteredA == 0 or #teamB == 0 then return nil, 'Both teams need players.' end
        local matchId, startErr = exports.ranked:StartCustomMatch(filteredA, teamB, lobby.mapId, 'lobby:' .. lobby.id, { ranked = false })
        if not matchId then return nil, startErr or 'Unable to start the match.' end
        lobby.inGame, lobby.matchId = true, matchId
    else
        if GetResourceState('gamemodes') ~= 'started' then return nil, 'Game modes are unavailable right now.' end
        local players = {}
        for src in pairs(lobby.players) do
            if not spectators[src] and online(src) then players[#players + 1] = src end
        end
        if #players < 2 then return nil, 'At least two players are required.' end
        for _, src in ipairs(players) do Player(src).state:set('activityOwner', nil, true) end
        local instanceId, startErr = exports.gamemodes:StartPrivate(lobby.gamemode, players, lobby.mapId, 'lobby:' .. lobby.id)
        if not instanceId then
            for _, src in ipairs(players) do applyMemberState(src, lobby) end
            return nil, startErr or 'Unable to start the game.'
        end
        lobby.inGame, lobby.instanceId = true, instanceId
    end
    pushConfig(lobby)
    refreshBrowsers()
    return true
end)

local function returnToLobby(lobbyId, sources)
    local id = type(lobbyId) == 'string' and tonumber(lobbyId:match('^lobby:(%d+)$'))
    local lobby = id and lobbies[id]
    if not lobby then
        for _, src in ipairs(sources or {}) do
            if online(src) then
                TriggerClientEvent('uis:leftLobby', src)
                TriggerClientEvent('core:client:teleportToSpawn', src, true)
            end
        end
        return
    end
    lobby.inGame, lobby.matchId, lobby.instanceId = false, nil, nil
    SetTimeout(1500, function()
        local coords = waitingCoords(lobby)
        for src in pairs(lobby.players) do
            if online(src) and lobbyOf[src] == lobby.id then
                applyMemberState(src, lobby)
                TriggerClientEvent('core:client:recover', src, 'respawn', coords)
                TriggerClientEvent('uis:setLobbyConfig', src, configFor(lobby, src))
            end
        end
        pushPlayers(lobby)
        refreshBrowsers()
    end)
end

AddEventHandler('ranked:matchEnded', function(_, _, lobbyId, players)
    if type(lobbyId) ~= 'string' or not lobbyId:find('^lobby:') then return end
    local sources = {}
    for _, p in ipairs(players or {}) do sources[#sources + 1] = p.source end
    returnToLobby(lobbyId, sources)
end)

AddEventHandler('gamemodes:privateEnded', function(lobbyId, sources)
    if type(lobbyId) ~= 'string' or not lobbyId:find('^lobby:') then return end
    returnToLobby(lobbyId, sources)
end)

-- Kill siphon for lobby fights (outside running games).
AddEventHandler('core:server:playerKilled', function(victimSrc, killerSrc)
    if not killerSrc then return end
    local lobby = lobbies[lobbyOf[killerSrc] or -1]
    if not lobby or lobby.inGame or not lobby.metadata.siphon or lobbyOf[victimSrc] ~= lobby.id then return end
    TriggerClientEvent('uis:applyLobbyKillSiphon', killerSrc, 100)
end)

RegisterNetEvent('uis:server:lobbiesBrowseOpened', function() browsing[source] = true end)
RegisterNetEvent('uis:server:lobbiesBrowseClosed', function() browsing[source] = nil end)

AddEventHandler('playerDropped', function()
    local src = source
    browsing[src] = nil
    removeMember(src, true)
end)

exports('RemovePlayerFromLobby', function(src) return removeMember(src, true) end)
exports('GetPlayerLobby', function(src)
    local lobby = lobbies[lobbyOf[src] or -1]
    return lobby and { id = lobby.id, owner = lobby.owner, gamemode = lobby.gamemode, bucket = lobby.bucket } or nil
end)

---------------------------------------------------------------------------
-- Staff live games
---------------------------------------------------------------------------

local viewing = {} -- [staffSrc] = previous bucket

local function parseGameId(gameId)
    if type(gameId) == 'number' then return 'hopouts', gameId end
    if type(gameId) ~= 'string' then return nil end
    local kind, id = gameId:match('^(%a+):(%d+)$')
    return kind, tonumber(id)
end

local function liveGames()
    local list = {}
    if GetResourceState('ranked') == 'started' then
        for _, match in ipairs(exports.ranked:GetLiveMatches() or {}) do
            list[#list + 1] = {
                id = 'hopouts:' .. match.id, label = ('Hopouts #%s'):format(match.id), mode = match.mode,
                map = { label = match.map }, players = match.players, isFrozen = match.frozen == true,
                score = match.score, bucket = match.bucket,
            }
        end
    end
    if GetResourceState('gamemodes') == 'started' then
        for _, instance in ipairs(exports.gamemodes:GetInstances() or {}) do
            local id = tonumber(tostring(instance.id):match('(%d+)$'))
            list[#list + 1] = {
                id = 'gm:' .. id, label = ('%s #%s'):format(instance.mode, id), mode = instance.mode,
                map = { label = instance.map }, players = #instance.players, isFrozen = false, bucket = instance.bucket,
                playerList = instance.players,
            }
        end
    end
    return list
end

local function findGame(gameId)
    for _, game in ipairs(liveGames()) do
        if game.id == gameId or (type(gameId) == 'number' and game.id == 'hopouts:' .. gameId) then return game end
    end
end

lib.callback.register('ui:server:getAllLiveGames', function(source)
    if not Guard.isStaff(source) then return {} end
    local list = liveGames()
    for _, game in ipairs(list) do game.playerList = nil end
    return list
end)

lib.callback.register('ui:server:toggleGameFreeze', function(source, gameId)
    if not Guard.hasPermission(source, 'nyra-i.manage') then return false, false, 'You do not have permission.' end
    local kind, id = parseGameId(gameId)
    if kind ~= 'hopouts' or not id then return false, false, 'Only hopouts matches can be frozen.' end
    local current = findGame('hopouts:' .. id)
    if not current then return false, false, 'That game has ended.' end
    local frozen = exports.ranked:SetMatchFrozen(id, not current.isFrozen)
    core:Log('WARN', ('Staff %s match #%s'):format(frozen and 'froze' or 'unfroze', id), source)
    return frozen == true, true, frozen and 'Match frozen' or 'Match resumed'
end)

lib.callback.register('ui:server:viewLiveGame', function(source, gameId)
    if not Guard.isStaff(source) then return false, 'You do not have permission.' end
    local game = findGame(gameId)
    if not game then return false, 'That game has ended.' end
    if Guard.activity(source) and not viewing[source] then return false, 'Leave your current activity first (/leave).' end
    local kind, id = parseGameId(game.id)
    local center
    if kind == 'hopouts' then center = exports.ranked:GetMatchCenter(id) end
    if not center and game.playerList and game.playerList[1] then
        local ped = GetPlayerPed(game.playerList[1].id)
        if ped ~= 0 then center = GetEntityCoords(ped) end
    end
    viewing[source] = viewing[source] or GetPlayerRoutingBucket(source)
    core:SetPlayerRoutingBucket(source, game.bucket)
    Player(source).state:set('adminSpectating', game.id, true)
    if center then TriggerClientEvent('uis:teleportLobbyPlayers', source, vec4(center.x, center.y, center.z + 25.0, 0.0)) end
    core:Log('INFO', ('Staff is viewing live game %s'):format(game.id), source)
    return true
end)

lib.callback.register('ui:server:leaveLiveGame', function(source)
    if viewing[source] == nil then return false, 'You are not viewing a game.' end
    core:SetPlayerRoutingBucket(source, viewing[source])
    viewing[source] = nil
    Player(source).state:set('adminSpectating', nil, true)
    TriggerClientEvent('core:client:teleportToSpawn', source)
    return true
end)

lib.callback.register('ui:server:getLiveGamePlayers', function(source, gameId)
    if not Guard.isStaff(source) then return {} end
    local game = findGame(gameId)
    if not game then return {} end
    local kind, id = parseGameId(game.id)
    if kind == 'hopouts' then
        local list = {}
        for _, p in ipairs(exports.ranked:GetMatchPlayers(id) or {}) do
            list[#list + 1] = { id = p.source, userId = p.id, username = p.username, avatar = p.avatar, team = p.team, kills = p.kills, deaths = p.deaths }
        end
        return list
    end
    return game.playerList or {}
end)

AddEventHandler('playerDropped', function()
    viewing[source] = nil
end)
