fx_version 'cerulean'
game 'gta5'
description 'Save Cars for LB Phone and LB Tablet'
version '1.0.0'

shared_script '@ox_lib/init.lua'
client_script 'client.lua'
ui_page 'phone/host.html'
files {
    'phone/host.html',
    'phone/index.html',
    'phone/app.js',
    'phone/style.css',
    'phone/icon.svg'
}

dependency 'ox_lib'
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@qbx_core/modules/lib.lua',
    'config.lua',
    'server.lua'
}
dependencies { '/onesync', 'oxmysql', 'qbx_core', 'qbx_vehiclekeys', 'lb_carapp' }
