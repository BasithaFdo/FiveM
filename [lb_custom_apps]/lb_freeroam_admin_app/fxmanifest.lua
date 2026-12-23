fx_version 'cerulean'
game 'gta5'

name 'lb_freeroam_admin_app'
description 'Unified FreeRoam administration app for LB Phone and LB Tablet'
author 'Basitha / PAKE Server'
version '1.0.0'

lua54 'yes'

ui_page 'ui/host.html'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua'
}

client_script 'client/main.lua'
server_script 'server/main.lua'

files {
    'ui/host.html',
    'ui/index.html',
    'ui/style.css',
    'ui/app.js',
    'ui/icon.svg'
}

dependencies {
    'ox_lib'
}
