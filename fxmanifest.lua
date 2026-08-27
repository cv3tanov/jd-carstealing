fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'jd-scripts'
description 'Simple Car Robbery'
version '3.0.0'

shared_script 'config.lua'

client_scripts {
    'client/*.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/*.lua'
}

ui_page 'html/index.html'

files {
	'html/index.html',
	'html/style.css',
	'html/js/*.js',
	'locales/*.json',
}

dependencies {
    'jd-core',
    'oxmysql',
    'ox_target',
    'ox_inventory'
}
