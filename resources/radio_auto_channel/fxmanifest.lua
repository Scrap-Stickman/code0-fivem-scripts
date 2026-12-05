fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'radio_auto_channel'
author 'Vincent Binimelis'
description 'Auto-joins radio channel 1 in emergency-class vehicles and adds a /radio command on top of pma-voice'
version '1.0.0'

-- Requires the pma-voice resource (started under the name `pma`).
dependency 'pma'

client_script 'client.lua'
