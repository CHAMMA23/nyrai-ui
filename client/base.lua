-- Safe bootstrap defaults; the supplied menu files replace these functions.
function IsMenuVisible()
    return false
end

function IsPauseMenuVisible()
    return false
end

function IsRankedMenuVisible()
    return false
end

-- The minimap controller owns visibility; freeroam starts without radar.
CreateThread(function()
    while not LocalPlayer.state.uisReady or not LocalPlayer.state.isLoaded do
        Wait(100)
    end
    RefreshMinimapRadarVisibility()
end)
