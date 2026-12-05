fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'knoway_robotaxi'
author 'Vincent Binimelis'
description 'Waymo-style robotaxi behaviour for an addon electric van (model name: knowayest): locked ambient traffic, curb pickups with hazards, walk-in boarding, drop-offs'
version '1.0.0'

-- NOTE: this resource only contains the behaviour script. It expects an addon
-- vehicle with the spawn name `knowayest` to be streamed by another resource
-- (the vehicle model is third-party and is NOT included in this repo).

client_script 'client.lua'
