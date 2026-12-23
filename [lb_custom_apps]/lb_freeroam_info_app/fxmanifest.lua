fx_version 'cerulean'
game 'gta5'
description 'FreeRoam Info for LB Phone and LB Tablet'
version '1.0.0'

shared_script '@ox_lib/init.lua'
client_scripts { 'config.lua', 'client.lua' }
ui_page 'phone/host.html'
files {
    'phone/host.html',
    'phone/index.html',
    'phone/app.js',
    'phone/style.css',
    'phone/icon.svg'
}

dependency 'ox_lib'
