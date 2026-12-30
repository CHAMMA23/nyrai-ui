local hopouts = exports.hopouts
local normalizeScoreboard = require 'client.scoreboard'

---@param leftVisible boolean
---@param rightVisible boolean
local function setHopoutsTeammatesVisible(leftVisible, rightVisible)
    SendNUIMessage({
        action = 'setHopoutsTeammatesVisible',
        data = {
            left = leftVisible,
            right = rightVisible,
        },
    })
end

exports('setHopoutsTeammatesVisible', setHopoutsTeammatesVisible)

---@param leftData table
---@param rightData table
local function setHopoutsTeammatesData(leftData, rightData)
    SendNUIMessage({
        action = 'setHopoutsTeammatesData',
        data = {
            left = leftData or {},
            right = rightData or {},
        },
    })
end

exports('setHopoutsTeammatesData', setHopoutsTeammatesData)

---@param isVisible boolean
local function setHopoutsGameStatsVisible(isVisible)
    SendNUIMessage({ action = 'setHopoutsGameStatsVisible', data = isVisible })
end

exports('setHopoutsGameStatsVisible', setHopoutsGameStatsVisible)

---@param isVisible boolean
local function setHopoutsGameStatsTimeFrozen(isVisible)
    SendNUIMessage({ action = 'setHopoutsGameStatsTimeFrozen', data = isVisible })
end

exports('setHopoutsGameStatsTimeFrozen', setHopoutsGameStatsTimeFrozen)

---@param data table
local function setHopoutsGameStatsData(data)
    SendNUIMessage({ action = 'setHopoutsGameStatsData', data = data })
end

exports('setHopoutsGameStatsData', setHopoutsGameStatsData)

---@param isVisible boolean
local function setHopoutsHotbarVisible(isVisible)
    SendNUIMessage({ action = 'setHopoutsHotbarVisible', data = isVisible })
end

exports('setHopoutsHotbarVisible', setHopoutsHotbarVisible)

---@param data table
local function setHopoutsHotbarData(data)
    SendNUIMessage({ action = 'setHopoutsHotbarData', data = data })
end

exports('setHopoutsHotbarData', setHopoutsHotbarData)

---@param isVisible boolean
local function setRifleFfaHotbarVisible(isVisible)
    SendNUIMessage({ action = 'setRifleFfaHotbarVisible', data = isVisible })
end

exports('setRifleFfaHotbarVisible', setRifleFfaHotbarVisible)

---@param data table
local function setRifleFfaHotbarData(data)
    SendNUIMessage({ action = 'setRifleFfaHotbarData', data = data })
end

exports('setRifleFfaHotbarData', setRifleFfaHotbarData)

---@param isVisible boolean
local function setGasMovingVisible(isVisible)
    SendNUIMessage({ action = 'setGasMovingVisible', data = isVisible })
end

exports('setGasMovingVisible', setGasMovingVisible)

---@param isVisible boolean
local function setSpectateVisible(isVisible)
    SendNUIMessage({ action = 'setSpectateVisible', data = isVisible })
end

exports('setSpectateVisible', setSpectateVisible)

---@param data table
local function setSpectateData(data)
    SendNUIMessage({ action = 'setSpectateData', data = data })
end

exports('setSpectateData', setSpectateData)

local scoreboardData
local scoreboardVisible = false
local hasScoreboardThread = false
local scoreboardKeepControls = false

---@param isVisible boolean
---@param isWinner boolean
---@param keepControls boolean?
local function setHopoutScoreboardVisible(isVisible, isWinner, keepControls, preserveBlur)
    SetResultRadarBlocked('scoreboard', isVisible)
    SendNUIMessage({
        action = 'setHopoutScoreboardVisible',
        data = {
            isVisible = isVisible,
            isWinner = isWinner,
            keepControls = keepControls == true,
        },
    })

    SetNuiFocus(isVisible, isVisible)
    SetNuiFocusKeepInput(isVisible)
    scoreboardKeepControls = keepControls == true

    if isVisible and not scoreboardKeepControls then
        TriggerScreenblurFadeIn(250)
    elseif not preserveBlur then
        TriggerScreenblurFadeOut(250)
    end

    scoreboardVisible = isVisible

    if scoreboardVisible and not hasScoreboardThread then
        hasScoreboardThread = true
        Citizen.CreateThreadNow(function()
            while scoreboardVisible do
                if not scoreboardKeepControls then
                    DisableAllControlActions(0)
                    EnableControlAction(0, 249, true) -- Push to talk during the cinematic scoreboard.
                end
                for i = 1, 6 do
                    DisableControlAction(0, i, true)
                end

                DisableControlAction(0, 24, true)
                DisableControlAction(0, 25, true)
                DisableControlAction(0, 257, true)

                Wait(0)
            end

            hasScoreboardThread = false
        end)
    end
end

exports('setHopoutScoreboardVisible', setHopoutScoreboardVisible)

local function setHopoutScoreboardData(data)
    scoreboardData = normalizeScoreboard(data)
    SendNUIMessage({ action = 'setHopoutScoreboardData', data = scoreboardData })
end

exports('setHopoutScoreboardData', setHopoutScoreboardData)

exports('setHopoutPlayerConnection', function(src, connected)
    if not scoreboardData then
        return
    end
    for _, team in pairs(scoreboardData.teams) do
        for _, player in ipairs(team.players) do
            if player.source == src then
                player.disconnected = not connected
                player.username = player.name or player.username
            end
        end
    end
    scoreboardData = normalizeScoreboard(scoreboardData)
    if scoreboardVisible then
        SendNUIMessage({ action = 'setHopoutScoreboardData', data = scoreboardData })
    end
end)

exports('replaceHopoutPlayerSource', function(old, current)
    if not scoreboardData then
        return
    end
    for _, team in pairs(scoreboardData.teams) do
        for _, player in ipairs(team.players) do
            if player.source == old then
                player.source = current
            end
        end
    end
end)

exports('setHopoutPlayerTalking', function(src, talking)
    if not scoreboardData then
        return
    end
    for _, team in pairs(scoreboardData.teams) do
        for _, player in ipairs(team.players) do
            if player.source == src then
                player.isTalking = talking == true
            end
        end
    end
    if scoreboardVisible then
        SendNUIMessage({ action = 'setHopoutScoreboardData', data = scoreboardData })
    end
end)

---@param isVisible boolean
local function setRoundMvpVisible(isVisible)
    SendNUIMessage({ action = 'setRoundMvpVisible', data = isVisible })
end

exports('setRoundMvpVisible', setRoundMvpVisible)

---@param data table
local function setRoundMvpData(data)
    SendNUIMessage({ action = 'setRoundMvpData', data = data })
end

exports('setRoundMvpData', setRoundMvpData)

---@param isVisible boolean
local function setSwitchSizesVisible(isVisible)
    SendNUIMessage({ action = 'setSwitchSizesVisible', data = isVisible })
end

exports('setSwitchSizesVisible', setSwitchSizesVisible)

---@param data table
local function setSwitchSidesData(data)
    SendNUIMessage({ action = 'setSwitchSidesData', data = data })
end

exports('setSwitchSidesData', setSwitchSidesData)

RegisterNUICallback('voteToKick', function(targetUserId, cb)
    local ok, message = lib.callback.await('hopouts:server:voteToKick', false, targetUserId)
    if message then
        exports.ui:notify({ text = message, type = ok and 'inform' or 'error' })
    end
    cb(ok == true)
end)

RegisterNUICallback('togglePlayerMute', function(targetUserId, cb)
    local isMuted
    if not LocalPlayer.state.activityOwner and GetResourceState('ranked') == 'started' then
        isMuted = exports.ranked:TogglePartyMute(targetUserId)
    else
        isMuted = hopouts:togglePlayerMute(targetUserId)
    end
    cb(isMuted)
end)

---@param isVisible boolean
local function setCombatReportVisible(isVisible)
    SendNUIMessage({ action = 'setCombatReportVisible', data = isVisible })
end

exports('setCombatReportVisible', setCombatReportVisible)

---@param data table
local function setCombatReportData(data)
    SendNUIMessage({ action = 'setCombatReportData', data = data })
end

exports('setCombatReportData', setCombatReportData)

---@param isVisible boolean
local function setMatchWinnerVisible(isVisible)
    if isVisible then
        TriggerScreenblurFadeOut(0)
    end
    SetResultRadarBlocked('winner', isVisible)
    SendNUIMessage({ action = 'setMatchWinnerVisible', data = isVisible })
end

exports('setMatchWinnerVisible', setMatchWinnerVisible)

---@param data table
local function setMatchWinnerData(data)
    SendNUIMessage({ action = 'setMatchWinnerData', data = data })
end

exports('setMatchWinnerData', setMatchWinnerData)

---@param positions table
local function setMatchWinnerPositions(positions)
    SendNUIMessage({ action = 'setMatchWinnerPositions', data = positions })
end

exports('setMatchWinnerPositions', setMatchWinnerPositions)

---@param isVisible boolean
---@param canInteract boolean?
local function setRequestDoubleVisible(isVisible, canInteract)
    SendNUIMessage({ action = 'setRequestDoubleVisible', data = isVisible })

    local hasFocus = isVisible and canInteract == true
    SetNuiFocus(hasFocus, hasFocus)
end

exports('setRequestDoubleVisible', setRequestDoubleVisible)

---@param data table
local function setRequestDoubleTeams(data)
    SendNUIMessage({ action = 'setRequestDoubleTeams', data = data })
end

exports('setRequestDoubleTeams', setRequestDoubleTeams)

---@param teamId string
---@param numAccepted integer
local function setRequestDoubleTeamCount(teamId, numAccepted)
    SendNUIMessage({
        action = 'setRequestDoubleTeamCount',
        data = {
            id = teamId,
            numAccepted = numAccepted,
        },
    })
end

exports('setRequestDoubleTeamCount', setRequestDoubleTeamCount)

---@param countdown integer
local function setRequestDoubleCountdown(countdown)
    SendNUIMessage({ action = 'setRequestDoubleCountdown', data = countdown })
end

exports('setRequestDoubleCountdown', setRequestDoubleCountdown)

---@param vote boolean
RegisterNUICallback('submitRequestDoubleVote', function(vote, cb)
    local success = hopouts:submitRequestDoubleVote(vote)
    cb(success)
end)

---@param enabled boolean
local function setSpeakingListEnabled(enabled)
    SendNUIMessage({ action = 'setSpeakingListEnabled', data = enabled })
end

exports('setSpeakingListEnabled', setSpeakingListEnabled)

---@param speaker table
local function addSpeakingListSpeaker(speaker)
    SendNUIMessage({ action = 'addSpeakingListSpeaker', data = speaker })
end

exports('addSpeakingListSpeaker', addSpeakingListSpeaker)

---@param id integer
local function removeSpeakingListSpeaker(id)
    SendNUIMessage({ action = 'removeSpeakingListSpeaker', data = id })
end

exports('removeSpeakingListSpeaker', removeSpeakingListSpeaker)

RegisterNUICallback('closeHeldScoreboard', function(_, cb)
    if scoreboardVisible and scoreboardKeepControls then
        setHopoutScoreboardVisible(false, false, true)
        TriggerEvent('ui:closeHeldScoreboard')
    end
    cb(true)
end)
function IsHopoutScoreboardVisible()
    return scoreboardVisible
end
function RestoreHopoutScoreboardFocus()
    if scoreboardVisible then
        SetNuiFocus(true, true)
        SetNuiFocusKeepInput(true)
    end
end

-- Observer presentation has its own visibility guard; late gameplay updates
-- must never reveal the observer's personal equipment or health HUD.
exports('setWarSpectatorVisible', function(visible)
    SetResultRadarBlocked('war-spectator', visible == true)
    SendNUIMessage({ action = 'setWarSpectatorVisible', data = visible == true })
end)
