local shown = false
local inEmergencyRadio = false
local previousChannel = nil
local radioOverride = false

local function readRadioChannel()
    local state = LocalPlayer and LocalPlayer.state
    if not state then
        return nil
    end
    local channel = state.radioChannel
    if channel == nil then
        return nil
    end
    return tonumber(channel)
end

local function inClass18Vehicle()
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then
        return false
    end
    local vehicle = GetVehiclePedIsIn(ped, false)
    return vehicle ~= 0 and GetVehicleClass(vehicle) == 18
end

local function radioChat(message)
    TriggerEvent('chat:addMessage', {
        color = { 120, 190, 255 },
        multiline = false,
        args = { message }
    })
end

AddEventHandler('playerSpawned', function()
    if shown then
        return
    end
    shown = true

    TriggerEvent('chat:addMessage', {
        color = { 120, 190, 255 },
        multiline = false,
        args = { 'Voice: F11 switches whisper, normal, and shout. Hold Left Alt for the radio. Getting in a police car puts you on channel 1. Type /radio 1 to join, or /radio to leave.' }
    })
end)

RegisterCommand('radio', function(_, args)
    local raw = args[1]
    local n = tonumber(raw)

    if raw == nil or n == 0 then
        local ok = pcall(function()
            exports['pma']:removePlayerFromRadio()
        end)
        if not ok then
            return
        end
        if inEmergencyRadio or inClass18Vehicle() then
            -- stay off the radio while still sitting in this police car
            radioOverride = true
            inEmergencyRadio = false
        end
        radioChat('Left the radio.')
        return
    end

    if n >= 1 and n <= 1000 then
        n = math.floor(n)
        local ok = pcall(function()
            exports['pma']:setRadioChannel(n)
        end)
        if not ok then
            return
        end
        radioChat(('Radio channel %d.'):format(n))
        return
    end

    radioChat('Use /radio 1-1000, or /radio to leave.')
end, false)

CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/radio', 'Join a radio channel', {
        { name = 'channel', help = '1 to join, blank to leave' }
    })
end)

CreateThread(function()
    local micClicksEnabled = false

    while true do
        Wait(500)

        if not micClicksEnabled then
            local ok = pcall(function()
                -- this pma build has no voice_enableMicClicks convar; clicks are a client property, default on
                exports['pma']:setVoiceProperty('micClicks', true)
            end)
            micClicksEnabled = ok
        end

        local ped = PlayerPedId()
        local emergency = false
        if IsPedInAnyVehicle(ped, false) then
            local vehicle = GetVehiclePedIsIn(ped, false)
            if vehicle ~= 0 and GetVehicleClass(vehicle) == 18 then
                emergency = true
            end
        end

        if not emergency then
            radioOverride = false
        end

        if emergency and not inEmergencyRadio and not radioOverride then
            local channel = readRadioChannel()
            local ok = pcall(function()
                exports['pma']:setRadioChannel(1)
            end)
            if ok then
                previousChannel = channel
                inEmergencyRadio = true
            end
        elseif not emergency and inEmergencyRadio then
            local restore = previousChannel
            local ok = pcall(function()
                if restore and restore > 0 then
                    exports['pma']:setRadioChannel(restore)
                else
                    exports['pma']:removePlayerFromRadio()
                end
            end)
            if ok then
                previousChannel = nil
                inEmergencyRadio = false
            end
        end
    end
end)
