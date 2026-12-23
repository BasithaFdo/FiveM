fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'lb_carapp'
description 'Car Showroom App for Sky Phone (Qbox)'
version '1.1.0'

shared_scripts {
    '@qbx_core/shared/locale.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    'server/main.lua'
}

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/icon.svg',
    'sql/install.sql'
}

dependencies {
    'qbx_core',
    'qbx_vehiclekeys',
    'oxmysql',
    'ox_lib'
}
