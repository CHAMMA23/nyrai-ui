-- NYRA-I UI server bridge: K-menu weapons, career, chat styling, outfits, leaderboards, player cards.
local core = exports.core
local Guard = require '@core.modules.guard'
local chatStyle = require '@core.modules.chat-style'
local chatTags = require '@core.modules.chat-tags'
local ranks = require '@core.modules.ranks'
local sharedConfig = require 'config.shared'

local PAGE_SIZE = 25
local BASE_OUTFIT_SLOTS = 3
local MAX_OUTFIT_SLOTS = 20
local OUTFIT_SLOT_PRICE = sharedConfig.outfitSlotPrice or 250

local function decode(value, fallback)
    if type(value) ~= 'string' or value == '' then return fallback end
    local ok, result = pcall(json.decode, value)
    return ok and result or fallback
end

local function avatarFromRow(metadata)
    return core:GetAvatar(decode(metadata, {}))
end

---------------------------------------------------------------------------
-- 1. K-menu global weapons
---------------------------------------------------------------------------

local function canUseAceWeapon(source, name, weapon)
    if not weapon.ace then return true end
    if IsPlayerAceAllowed(source, weapon.ace) or IsPlayerAceAllowed(source, 'nyra-i.admin') then return true end
    if GetResourceState('shop') == 'started' then
        local ok, owned = pcall(function() return exports.shop:IsItemOwned(source, name) end)
        if ok and owned then return true end
    end
    return false
end

lib.callback.register('ui:server:getWhitelistedWeapons', function(source)
    local allowed = {}
    for name, weapon in pairs(core:GetWeapons() or {}) do
        if weapon.ace and canUseAceWeapon(source, name, weapon) then
            allowed[name] = true
        end
    end
    return allowed
end)

local function inFreeRoam(source)
    local state = Player(source).state
    if state.isDead then return false end
    if state.activityOwner == 'lobby' then
        -- Free roam custom lobbies allow the K-menu too.
        local bucket = GetPlayerRoutingBucket(source)
        return state.lobbyFreeroam == true and bucket >= 1000 and bucket < 2000
    end
    return not state.activityOwner and GetPlayerRoutingBucket(source) == 0
end

RegisterNetEvent('uis:server:spawnGlobalWeapon', function(weaponName)
    local src = source
    if not Guard.rateLimit(src, 'kmenuWeapon', 6, 3000) then return end
    if type(weaponName) ~= 'string' then return end
    weaponName = weaponName:upper()
    local weapon = (core:GetWeapons() or {})[weaponName]
    if not weapon then return end
    if not inFreeRoam(src) then
        return core:Notify(src, 'error', 'Weapons can only be spawned in free roam.')
    end
    if Player(src).state.inSafezone then
        return core:Notify(src, 'error', 'You cannot spawn weapons inside a safe zone.')
    end
    if not canUseAceWeapon(src, weaponName, weapon) then
        return core:Notify(src, 'error', 'You do not have access to this weapon.')
    end
    -- Base weapons come out in the player's equipped locker skin.
    if GetResourceState('shop') == 'started' then
        local ok, skinned = pcall(function() return exports.shop:ResolveWeaponSkin(src, weaponName) end)
        if ok and type(skinned) == 'string' and skinned ~= weaponName then weaponName = skinned end
    end
    if core:GiveWeapon(src, weaponName, 250) ~= false then
        TriggerClientEvent('uis:equipGrantedWeapon', src, weaponName)
    end
end)

RegisterNetEvent('uis:server:removeGlobalWeapon', function(weaponName)
    local src = source
    if type(weaponName) ~= 'string' or not Guard.rateLimit(src, 'kmenuWeapon', 6, 3000) then return end
    if not inFreeRoam(src) then return end
    weaponName = weaponName:upper()
    core:RemoveWeapon(src, weaponName)
    -- The K-menu lists base names; also take back the skin that was handed out for it.
    if GetResourceState('shop') == 'started' then
        local ok, skinned = pcall(function() return exports.shop:ResolveWeaponSkin(src, weaponName) end)
        if ok and type(skinned) == 'string' and skinned ~= weaponName then core:RemoveWeapon(src, skinned) end
    end
end)

RegisterNetEvent('uis:server:removeAllGlobalWeapons', function()
    local src = source
    if not Guard.rateLimit(src, 'kmenuWeapon', 6, 3000) or not inFreeRoam(src) then return end
    core:RemoveAllWeapons(src)
end)

---------------------------------------------------------------------------
-- 2. Personal bio
---------------------------------------------------------------------------

lib.callback.register('ui:server:setPersonalBio', function(source, bio)
    if not Guard.rateLimit(source, 'bio', 3, 10000) then return false, 'Please wait before changing your bio again.' end
    if bio == nil or bio == '' then
        core:SetMetadata(source, 'personal_bio', '')
        return true
    end
    local text = Guard.text(bio, 1, 160)
    if not text then return false, 'Bios are limited to 160 characters.' end
    if GetResourceState('profanity') == 'started' then
        local ok, clean = pcall(function() return exports.profanity:IsClean(text) end)
        if ok and clean == false then return false, 'Your bio contains blocked words.' end
    end
    core:SetMetadata(source, 'personal_bio', text)
    return true
end)

---------------------------------------------------------------------------
-- 3. Chat colors, name colors and tags
---------------------------------------------------------------------------

lib.callback.register('ui:server:getChatColors', function(source)
    local player = core:GetPlayer(source)
    return chatStyle.textColorOptions(source, player and player.metadata)
end)

lib.callback.register('ui:server:setChatColor', function(source, colorId)
    if type(colorId) ~= 'string' or not chatStyle.ownsTextColor(source, colorId) then return false end
    core:SetMetadata(source, 'chat_color', colorId)
    return true
end)

lib.callback.register('ui:server:getNameColors', function(source)
    local player = core:GetPlayer(source)
    return chatStyle.nameColorOptions(source, player and player.metadata)
end)

lib.callback.register('ui:server:setNameColor', function(source, colorId)
    colorId = tostring(colorId)
    if not chatStyle.canUseNameColor(source, colorId) then return false end
    core:SetMetadata(source, 'name_color', colorId)
    return true
end)

lib.callback.register('ui:server:getChatTagsData', function(source)
    local player = core:GetPlayer(source)
    local tags = chatTags.list(source)
    local active = player and player.metadata and player.metadata.chat_tag
    local valid = false
    for _, tag in ipairs(tags) do
        if tag.name == active then valid = true break end
    end
    return { tags = tags, activeTag = valid and active or nil }
end)

lib.callback.register('ui:server:setActiveChatTag', function(source, name)
    if type(name) ~= 'string' then return false end
    for _, tag in ipairs(chatTags.list(source)) do
        if tag.name == name then
            core:SetMetadata(source, 'chat_tag', name)
            return true
        end
    end
    return false
end)

lib.callback.register('ui:server:unsetActiveChatTag', function(source)
    core:SetMetadata(source, 'chat_tag', nil)
    return true
end)

---------------------------------------------------------------------------
-- 4. Career
---------------------------------------------------------------------------

--- Resolves the career target: another user by userId or the caller.
local function careerTarget(source, payload)
    local userId = type(payload) == 'table' and tonumber(payload.userId) or nil
    if userId then
        return MySQL.single.await('SELECT id, identifier, username, metadata, UNIX_TIMESTAMP(created_at) AS created FROM users WHERE id = ?', { userId })
    end
    local player = core:GetPlayer(source)
    if not player then return nil end
    return MySQL.single.await('SELECT id, identifier, username, metadata, UNIX_TIMESTAMP(created_at) AS created FROM users WHERE identifier = ?', { player.identifier })
end

lib.callback.register('career:server:getData', function(source, payload)
    if not Guard.rateLimit(source, 'career', 20, 5000) then return nil end
    local user = careerTarget(source, payload)
    if not user then return { personalBio = '', discord = { username = '' } } end
    local metadata = decode(user.metadata, {})
    return {
        userId = user.id,
        username = user.username,
        avatar = core:GetAvatar(metadata),
        createdAt = (tonumber(user.created) or os.time()) * 1000,
        personalBio = metadata.personal_bio or '',
        discord = { username = metadata.discord_username or '' },
    }
end)

local careerModes = { all_stats = true, hopouts = true, wingman = true, tdm = true, gungame = true, pistol_ffa = true, rifle_ffa = true }

lib.callback.register('career:server:getStats', function(source, payload)
    if not Guard.rateLimit(source, 'career', 20, 5000) then return nil end
    local user = careerTarget(source, payload)
    if not user then return nil end
    local mode = type(payload) == 'table' and careerModes[payload.gamemode] and payload.gamemode or 'all_stats'
    local stats = core:GetModeStats(user.identifier, mode) or {}
    local kills, deaths = tonumber(stats.kills) or 0, tonumber(stats.deaths) or 0
    local wins, losses = tonumber(stats.wins) or 0, tonumber(stats.losses) or 0
    return {
        kills = kills,
        deaths = deaths,
        assists = tonumber(stats.assists) or 0,
        matches = tonumber(stats.matches_played) or (wins + losses),
        headshots = tonumber(stats.headshots) or 0,
        kdr = deaths > 0 and kills / deaths or kills,
        wlr = losses > 0 and wins / losses or wins,
        wins = wins,
        losses = losses,
        elo = tonumber(stats.elo) or 0,
    }
end)

local metricColumns = { kills = true, deaths = true, wins = true, losses = true }

lib.callback.register('career:server:getStatSeries', function(source, data)
    if not Guard.rateLimit(source, 'career', 20, 5000) then return nil end
    if type(data) ~= 'table' or not metricColumns[data.metric] then return { points = {} } end
    local user = careerTarget(source, data)
    if not user then return { points = {} } end
    local now = os.time()
    local range = data.range
    local buckets, labels, since, bucketOf = {}, {}, 0, nil

    if range == 'weekly' then
        since = now - 7 * 86400
        for i = 6, 0, -1 do
            labels[#labels + 1] = os.date('!%a', now - i * 86400):upper()
        end
        bucketOf = function(t) return 7 - math.floor((now - t) / 86400) end
    elseif range == 'season' then
        since = now - 12 * 604800
        for i = 1, 12 do labels[i] = 'W' .. i end
        bucketOf = function(t) return 12 - math.floor((now - t) / 604800) end
    else
        since = now - 14 * 30 * 86400
        for i = 13, 0, -1 do
            labels[#labels + 1] = os.date('!%b', now - i * 30 * 86400):upper()
        end
        bucketOf = function(t) return 14 - math.floor((now - t) / (30 * 86400)) end
    end

    for i = 1, #labels do buckets[i] = 0 end
    local rows = MySQL.query.await([[
        SELECT UNIX_TIMESTAMP(mh.created_at) AS t, mp.kills, mp.deaths, mp.won
        FROM match_players mp JOIN match_history mh ON mh.id = mp.match_id
        WHERE mp.identifier = ? AND mh.created_at >= FROM_UNIXTIME(?) LIMIT 5000
    ]], { user.identifier, since }) or {}
    for _, row in ipairs(rows) do
        local index = bucketOf(tonumber(row.t) or now)
        if index >= 1 and index <= #labels then
            local value
            if data.metric == 'wins' then value = tonumber(row.won) == 1 and 1 or 0
            elseif data.metric == 'losses' then value = tonumber(row.won) == 1 and 0 or 1
            else value = tonumber(row[data.metric]) or 0 end
            buckets[index] = buckets[index] + value
        end
    end

    local points = {}
    for i, label in ipairs(labels) do points[i] = { label = label, value = buckets[i] } end
    return { points = points }
end)

local modeLabels = { hopouts = 'Hopouts', wingman = 'Facechecks', tdm = 'Team Deathmatch', gungame = 'Gun Game', pistol_ffa = 'Pistol FFA', rifle_ffa = 'Rifle FFA' }

lib.callback.register('career:server:getMatchHistoryData', function(source, data)
    if not Guard.rateLimit(source, 'career', 20, 5000) then return {} end
    local user = careerTarget(source, data)
    if not user then return {} end
    local rows = MySQL.query.await([[
        SELECT mh.id, mh.mode, mh.map_name, mh.map_image, mh.formation, UNIX_TIMESTAMP(mh.created_at) AS t,
            mp.won, mp.elo_before, mp.elo_after
        FROM match_players mp JOIN match_history mh ON mh.id = mp.match_id
        WHERE mp.identifier = ? ORDER BY mh.id DESC LIMIT 30
    ]], { user.identifier }) or {}
    local history = {}
    for _, row in ipairs(rows) do
        history[#history + 1] = {
            matchId = row.id,
            label = row.map_name,
            image = row.map_image or ('maps/%s.webp'):format(row.map_name),
            mode = modeLabels[row.mode] or row.mode,
            formation = row.formation or '',
            startTime = tonumber(row.t) or 0,
            isVictory = tonumber(row.won) == 1,
            eloChange = (tonumber(row.elo_after) or 0) - (tonumber(row.elo_before) or 0),
        }
    end
    return history
end)

lib.callback.register('career:server:getMatchDetails', function(source, payload)
    if not Guard.rateLimit(source, 'career', 20, 5000) then return nil end
    local matchId = type(payload) == 'table' and tonumber(payload.matchId) or tonumber(payload)
    if not matchId then return nil end
    local match = MySQL.single.await('SELECT * FROM match_history WHERE id = ?', { matchId })
    if not match then return nil end
    local user = careerTarget(source, payload)
    local rows = MySQL.query.await([[
        SELECT mp.*, u.metadata FROM match_players mp LEFT JOIN users u ON u.identifier = mp.identifier
        WHERE mp.match_id = ? ORDER BY mp.kills DESC
    ]], { matchId }) or {}
    local teams = { red = { score = tonumber(match.score_red) or 0, players = {} }, blue = { score = tonumber(match.score_blue) or 0, players = {} } }
    local isVictory = false
    for _, row in ipairs(rows) do
        local kills, deaths = tonumber(row.kills) or 0, tonumber(row.deaths) or 0
        local team = teams[row.team] or (row.team == 'b' and teams.blue) or teams.red
        team.players[#team.players + 1] = {
            username = row.username,
            avatar = avatarFromRow(row.metadata),
            kills = kills,
            deaths = deaths,
            kd = deaths > 0 and kills / deaths or kills,
            damage = tonumber(row.damage) or 0,
            headshot = kills > 0 and math.floor((tonumber(row.headshots) or 0) / kills * 100) or 0,
            rank = ranks.progress(row.elo_after).tier,
        }
        if user and row.identifier == user.identifier then isVictory = tonumber(row.won) == 1 end
    end
    local clips = {}
    if GetResourceState('killclips') == 'started' then
        local ok, list = pcall(function() return exports.killclips:GetClipsForMatch(matchId) end)
        clips = ok and type(list) == 'table' and list or {}
    end
    return { matchId = matchId, isVictory = isVictory, teams = teams, clips = clips }
end)

RegisterNetEvent('career:server:fetchRanks', function(modeType)
    local src = source
    if not Guard.rateLimit(src, 'ranks', 5, 5000) then return end
    local mode = (modeType == 'wingman' or modeType == 'hopouts') and modeType or 'hopouts'
    local list = ranks.ranges()
    local counts = MySQL.query.await('SELECT elo FROM mode_stats WHERE mode = ? AND matches_played > 0', { mode }) or {}
    for _, row in ipairs(counts) do
        local elo = tonumber(row.elo) or 0
        for i = #list, 1, -1 do
            if elo >= list[i].minElo then
                list[i].numPlayers = list[i].numPlayers + 1
                break
            end
        end
    end
    TriggerClientEvent('career:client:setRanks', src, list, modeType)
end)

---------------------------------------------------------------------------
-- 5. Leaderboards
---------------------------------------------------------------------------

local unrankedCategories = { all_modes = true, gungame = true, pistol_ffa = true, rifle_ffa = true }
local leaderboardCategories = { all_modes = true, gungame = true, pistol_ffa = true, rifle_ffa = true, hopouts = true, wingman = true, tdm = true }

local function leaderboardPlayers(category, cursor)
    category = leaderboardCategories[category] and category or 'all_modes'
    local offset = math.max(0, math.floor(tonumber(cursor) or 0))
    local where, params, order = '', {}, 'kills DESC'
    if category ~= 'all_modes' then
        where = 'WHERE s.mode = ?'
        params[1] = category
        order = unrankedCategories[category] and 'wins DESC, kills DESC' or 'elo DESC, wins DESC'
    else
        order = 'kills DESC, wins DESC'
    end
    params[#params + 1] = PAGE_SIZE + 1
    params[#params + 1] = offset
    local rows = MySQL.query.await(([[
        SELECT u.id, u.username, u.metadata, g.name AS gang_id, COALESCE(g.label, g.name) AS gang_label, g.color AS gang_color,
            SUM(s.kills) kills, SUM(s.deaths) deaths, SUM(s.wins) wins, SUM(s.losses) losses,
            SUM(s.headshots) headshots, SUM(s.playtime) playtime, MAX(s.elo) elo
        FROM mode_stats s
        JOIN users u ON u.identifier = s.identifier
        LEFT JOIN gang_members gm ON gm.identifier = s.identifier
        LEFT JOIN gangs g ON g.id = gm.gang_id
        %s
        GROUP BY u.id, u.username, u.metadata, g.name, g.label, g.color
        ORDER BY %s LIMIT ? OFFSET ?
    ]]):format(where, order), params) or {}

    local players = {}
    for index, row in ipairs(rows) do
        if index > PAGE_SIZE then break end
        local elo = tonumber(row.elo) or 0
        local place = offset + index
        players[index] = {
            id = row.id,
            username = row.username,
            avatar = avatarFromRow(row.metadata),
            gang = row.gang_id and { id = row.gang_id, label = row.gang_label, color = row.gang_color or '#2cb2c7' } or nil,
            kills = tonumber(row.kills) or 0,
            deaths = tonumber(row.deaths) or 0,
            wins = tonumber(row.wins) or 0,
            losses = tonumber(row.losses) or 0,
            headshots = tonumber(row.headshots) or 0,
            playtime = tonumber(row.playtime) or 0,
            elo = not unrankedCategories[category] and elo or nil,
            rank = not unrankedCategories[category] and ranks.progress(elo).tier or nil,
            rankPosition = place,
            leaderboardPlace = place,
        }
    end
    return { players = players, nextCursor = #rows > PAGE_SIZE and offset + PAGE_SIZE or nil }
end

local function leaderboardGangs(category, cursor)
    category = leaderboardCategories[category] and category or 'all_modes'
    local offset = math.max(0, math.floor(tonumber(cursor) or 0))
    local filter = category == 'all_modes' and '' or ' AND s.mode = ?'
    local params = category == 'all_modes' and {} or { category }
    params[#params + 1] = PAGE_SIZE + 1
    params[#params + 1] = offset
    local rows = MySQL.query.await(([[
        SELECT g.name AS id, COALESCE(g.label, g.name) AS label, g.tag, g.color,
            COALESCE(SUM(s.kills),0) kills, COALESCE(SUM(s.deaths),0) deaths,
            COALESCE(SUM(s.wins),0) wins, COALESCE(SUM(s.losses),0) losses,
            COALESCE(AVG(NULLIF(s.elo,0)),0) avgElo
        FROM gangs g
        LEFT JOIN gang_members gm ON gm.gang_id = g.id
        LEFT JOIN mode_stats s ON s.identifier = gm.identifier%s
        GROUP BY g.id, g.name, g.label, g.tag, g.color
        ORDER BY wins DESC, kills DESC LIMIT ? OFFSET ?
    ]]):format(filter), params) or {}
    local gangs = {}
    for index, row in ipairs(rows) do
        if index > PAGE_SIZE then break end
        local wins, losses = tonumber(row.wins) or 0, tonumber(row.losses) or 0
        local avg = math.floor(tonumber(row.avgElo) or 0)
        gangs[index] = {
            id = row.id, label = row.label, tag = row.tag, color = row.color or '#2cb2c7',
            kills = tonumber(row.kills) or 0, deaths = tonumber(row.deaths) or 0,
            wins = wins, losses = losses, lobbies = wins + losses,
            avgElo = avg, elo = avg, rank = offset + index,
        }
    end
    return { gangs = gangs, nextCursor = #rows > PAGE_SIZE and offset + PAGE_SIZE or nil }
end

lib.callback.register('uis:server:getLeaderboardPlayers', function(source, data)
    if not Guard.rateLimit(source, 'leaderboard', 10, 5000) then return nil end
    data = type(data) == 'table' and data or {}
    return leaderboardPlayers(data.category, data.cursor)
end)

lib.callback.register('uis:server:getLeaderboardGangs', function(source, data)
    if not Guard.rateLimit(source, 'leaderboard', 10, 5000) then return nil end
    data = type(data) == 'table' and data or {}
    return leaderboardGangs(data.category, data.cursor)
end)

RegisterNetEvent('uis:server:getInitialLeaderboardData', function()
    local src = source
    if not Guard.rateLimit(src, 'leaderboardInit', 2, 10000) then return end
    TriggerClientEvent('uis:setInitialLeaderboardData', src, { players = leaderboardPlayers('all_modes', 0).players })
end)

---------------------------------------------------------------------------
-- 6. Outfits
---------------------------------------------------------------------------

local function cleanParts(list, idKey, maxEntries)
    if type(list) ~= 'table' then return nil end
    local result = {}
    for _, part in pairs(list) do
        if type(part) ~= 'table' then return nil end
        local id = Guard.toInt(part[idKey], -1, 20)
        local drawable = Guard.toInt(part.drawable, -1, 4096)
        local texture = Guard.toInt(part.texture, -1, 255)
        if not id or not drawable or not texture then return nil end
        result[#result + 1] = { [idKey] = id, drawable = drawable, texture = texture }
        if #result > maxEntries then return nil end
    end
    return result
end

local function maxOutfits(player)
    local extra = tonumber(player.metadata and player.metadata.outfit_slots) or 0
    return math.min(MAX_OUTFIT_SLOTS, BASE_OUTFIT_SLOTS + extra)
end

local function outfitsOf(player)
    local list = player.metadata and player.metadata.outfits
    return type(list) == 'table' and list or {}
end

lib.callback.register('pausemenu:server:fetchOutfits', function(source)
    local player = core:GetPlayer(source)
    if not player then return {}, BASE_OUTFIT_SLOTS end
    return outfitsOf(player), maxOutfits(player)
end)

lib.callback.register('pausemenu:server:createOutfit', function(source, label, appearance)
    if not Guard.rateLimit(source, 'outfit', 3, 5000) then return false, 'Please wait a moment.' end
    local player = core:GetPlayer(source)
    if not player then return false, 'Player not loaded' end
    label = Guard.text(label, 1, 24)
    if not label then return false, 'Outfit names are 1-24 characters.' end
    if type(appearance) ~= 'table' or (appearance.model ~= 'mp_m_freemode_01' and appearance.model ~= 'mp_f_freemode_01') then
        return false, 'Outfits can only be saved on a freemode character.'
    end
    local components = cleanParts(appearance.components, 'component_id', 12)
    local props = cleanParts(appearance.props, 'prop_id', 13)
    if not components or not props then return false, 'Invalid outfit data.' end

    local outfits = outfitsOf(player)
    if #outfits >= maxOutfits(player) then return false, 'All outfit slots are full.' end
    local nextId = (tonumber(player.metadata.outfit_next_id) or 0) + 1
    local outfit = {
        outfitId = nextId,
        label = label,
        model = appearance.model,
        appearance = { model = appearance.model, components = components, props = props },
    }
    outfits[#outfits + 1] = outfit
    core:SetMetadata(source, 'outfit_next_id', nextId)
    core:SetMetadata(source, 'outfits', outfits)
    return outfit
end)

lib.callback.register('pausemenu:server:equipOutfitId', function(source, outfitId)
    if not Guard.rateLimit(source, 'outfit', 5, 5000) then return false, 'Please wait a moment.' end
    local player = core:GetPlayer(source)
    if not player then return false, 'Player not loaded' end
    outfitId = tonumber(outfitId)
    for _, outfit in ipairs(outfitsOf(player)) do
        if outfit.outfitId == outfitId then
            local current = player.appearance and player.appearance.model
            if current and outfit.model and current ~= outfit.model then
                return false, 'This outfit was saved on a different character model.'
            end
            return outfit.appearance
        end
    end
    return false, 'Outfit not found.'
end)

lib.callback.register('pausemenu:server:deleteOutfitId', function(source, outfitId)
    local player = core:GetPlayer(source)
    if not player then return false, 'Player not loaded' end
    outfitId = tonumber(outfitId)
    local outfits = outfitsOf(player)
    for index, outfit in ipairs(outfits) do
        if outfit.outfitId == outfitId then
            table.remove(outfits, index)
            core:SetMetadata(source, 'outfits', outfits)
            return true
        end
    end
    return false, 'Outfit not found.'
end)

lib.callback.register('pausemenu:server:purchaseOutfitSlot', function(source)
    if not Guard.rateLimit(source, 'outfitSlot', 2, 5000) then return false, 'Please wait a moment.' end
    local player = core:GetPlayer(source)
    if not player then return false, 'Player not loaded' end
    if maxOutfits(player) >= MAX_OUTFIT_SLOTS then return false, 'You already own every outfit slot.' end
    if not core:RemoveCoins(source, OUTFIT_SLOT_PRICE, 'Outfit slot') then
        return false, ('You need %s coins.'):format(OUTFIT_SLOT_PRICE)
    end
    core:SetMetadata(source, 'outfit_slots', (tonumber(player.metadata.outfit_slots) or 0) + 1)
    return true
end)

---------------------------------------------------------------------------
-- 7. Player cards, hardware report
---------------------------------------------------------------------------

lib.callback.register('uis:server:playerCards', function(source, ids)
    if type(ids) ~= 'table' or not Guard.rateLimit(source, 'playerCards', 3, 2000) then return {} end
    local result = {}
    for i = 1, math.min(#ids, 8) do
        local target = core:GetPlayer(tonumber(ids[i]))
        if target then
            local gang = Player(target.source).state.gang
            local elo = tonumber(target.metadata and target.metadata.lobby_elo) or 0
            result[#result + 1] = {
                source = target.source,
                userId = target.userId,
                username = target.username,
                avatar = core:GetAvatar(target),
                gang = type(gang) == 'table' and { tag = gang.tag, label = gang.label, color = gang.color } or nil,
                rank = ranks.progress(elo).tier,
                callingCard = target.metadata and target.metadata.calling_card or nil,
            }
        end
    end
    return result
end)

local hardware = {}

RegisterNetEvent('ui:server:reportHardware', function(data)
    local src = source
    if hardware[src] or type(data) ~= 'table' or not Guard.jsonFits(data, 4096) then return end
    hardware[src] = Guard.plain(data, 3)
end)

AddEventHandler('playerDropped', function()
    hardware[source] = nil
end)

exports('GetHardwareReport', function(src)
    return hardware[src]
end)
