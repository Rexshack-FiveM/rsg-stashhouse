fx_version 'cerulean'
game 'gta5'
name 'rsg-stashhouse'
author 'RexShack'
version '1.1.0'
repository 'https://github.com/Rexshack-FiveM/rsg-stashhouse'
description 'RSG stash house raids for FiveM for GTA V Enhanced: break in, take out the dealers, find the combination, crack the safe and get away'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua', 'shared/locations.lua' }
client_scripts { 'client/props.lua', 'client/main.lua', 'client/interior.lua', 'client/safe.lua', 'client/gang.lua' }
server_scripts { '@rsg-core/shared/economy.lua', 'server/main.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core' }
