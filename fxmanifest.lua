fx_version 'cerulean'
game 'gta5'

name 'ui'
description 'NYRA-I ui'
version '1.0.0'

dependencies {
    'ox_lib',
    'core',
}

shared_scripts {
    '@ox_lib/init.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/uis/*.lua',
}

client_scripts {
    '@core/client/init.lua',
    '@core/modules/playerdata.lua',
    'client/main.lua',
    'client/base.lua',
    'client/minimap_anchor.lua',
    'client/minimap.lua',
    'client/uis/*.lua',
    'client/integration.lua',
    'client/deployment.lua',
    'client/coin_store.lua',
    'client/lobby_scene.lua',
}

files {
    'config/**/*.lua',
    'config/*.json',
    'client/scoreboard.lua',
}

ui_page 'web/build/index.html'

files {
    'web/build/index.html',
    'web/build/**/*',
    'squaremap.ytd',
}

lua54 'yes'
use_experimental_fxv2_oal 'yes'
