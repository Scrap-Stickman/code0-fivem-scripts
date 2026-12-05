-- knowayest (electric KnoWay / Waymo):
-- 1) Ambient traffic: mute NPC driver, lock doors, sometimes rear riders already inside
-- 2) Delete empty nearly-stopped ambient spawns (not service curb waits)
-- 3) Realistic service scenes: curb wait + hazards on safe non-highway streets,
--    NPCs walk over and board rear, trip to drop-off, exit and walk away
-- 4) Players cannot steal NPC / service vans; vMenu player drivers stay unlocked

local MODEL = GetHashKey('knowayest')
local DRIVER_MODEL = `a_m_y_business_01`

-- Ambient: ~55% of NPC-driven knowayest get rear passengers already seated.
local PASSENGER_CHANCE = 55
local PASSENGER_MODELS = {
    `a_m_y_business_01`,
    `a_f_y_business_01`,
    `a_m_m_business_01`,
    `a_f_y_business_02`,
    `a_m_y_hipster_01`,
    `a_f_y_hipster_01`,
    `a_m_y_bevhills_01`,
    `a_f_y_bevhills_01`,
    `a_m_y_smartcaspat_01`,
    `a_f_y_tourist_01`,
    `a_m_m_tourist_01`,
    `a_f_m_tourist_01`,
    `a_m_y_vinewood_01`,
    `a_f_y_vinewood_01`,
    `a_m_y_stlat_01`,
    `a_f_y_fitness_01`,
}

-- seat 1 = rear left, seat 2 = rear right (LAYOUT_STANDARD)
local REAR_SEATS = { 1, 2 }

-- Empty+stopped ambient (not service) => treat as parked spawn and delete.
local PARKED_GRACE_MS = 2500
local PARKED_SPEED = 0.45

-- Realistic Waymo curb pickup / drop-off scenes (client-owned, near local player).
local SERVICE = {
    MAX_ACTIVE = 2,              -- concurrent scenes per client
    CHECK_MS = 40000,            -- how often we consider spawning
    SPAWN_CHANCE = 38,           -- % chance when eligible
    COOLDOWN_MS = 75000,         -- after a scene ends / fails
    MIN_DIST = 50.0,             -- spawn distance from player
    MAX_DIST = 150.0,
    CURB_OFFSET = 3.2,           -- meters toward curb from centerline
    WAIT_TIMEOUT_MS = 95000,     -- cancel if riders never board
    BOARD_TIMEOUT_MS = 55000,
    TRIP_MIN = 200.0,
    TRIP_MAX = 700.0,
    ARRIVE_DIST = 14.0,
    CLEANUP_WALK_MS = 12000,
    DRIVE_AWAY_MS = 18000,
    HIGHWAY_FLAG = 1 << 6,       -- GetVehicleNodeProperties HIGHWAY
}

local passengerTried = {}
local emptySince = {}
local serviceVehs = {}           -- [veh] = true for scripted service vans
local activeScenes = 0
local lastServiceAt = 0
local loadedPassengerModels = false

local HIGHWAY_NAME_PATTERNS = {
    'freeway', 'fwy', 'highway', 'hwy', 'motorway', 'interstate',
    'olympic', 'del perro fwy', 'los santos freeway', 'senora fwy',
    'la puerta fwy', 'elysian', 'palomino fwy',
}

----------------------------------------------------------------
-- Shared helpers
----------------------------------------------------------------

local function isPlayerPed(ped)
    if ped == 0 or not DoesEntityExist(ped) then
        return false
    end
    if ped == PlayerPedId() then
        return true
    end
    return IsPedAPlayer(ped)
end

local function muteDriver(ped)
    SetEntityVisible(ped, false, false)
    SetEntityAlpha(ped, 0, false)
    DisablePedPainAudio(ped, true)
    StopPedSpeaking(ped, true)
    SetPedCanPlayAmbientAnims(ped, false)
    SetPedCanPlayAmbientBaseAnims(ped, false)
    SetPedCanPlayGestureAnims(ped, false)
    SetPedCanPlayVisemeAnims(ped, false, false)
    SetPedCanBeDraggedOut(ped, false)
    if IsAmbientSpeechPlaying(ped) then
        StopCurrentPlayingAmbientSpeech(ped)
    end
    if IsAnySpeechPlaying(ped) then
        StopCurrentPlayingSpeech(ped)
    end
end

local function lockKnoway(veh)
    -- 2 = locked for players (cannot enter). Re-applied often so it sticks.
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleDoorsLockedForAllPlayers(veh, true)
    SetVehicleDoorsLockedForPlayer(veh, PlayerId(), true)
    SetVehicleNeedsToBeHotwired(veh, false)
    SetVehicleHasBeenOwnedByPlayer(veh, false)
end

local function unlockForNpcBoard(veh)
    -- Briefly unlocked so TaskEnterVehicle can seat rear riders.
    -- Still eject players via ejectLocalThief while this is open.
    SetVehicleDoorsLocked(veh, 1)
    SetVehicleDoorsLockedForAllPlayers(veh, false)
end

local function setHazards(veh, on)
    SetVehicleIndicatorLights(veh, 0, on)
    SetVehicleIndicatorLights(veh, 1, on)
end

local function requestModel(hash)
    if HasModelLoaded(hash) then
        return true
    end
    RequestModel(hash)
    local tries = 0
    while not HasModelLoaded(hash) and tries < 80 do
        Wait(10)
        tries = tries + 1
    end
    return HasModelLoaded(hash)
end

local function ensurePassengerModels()
    if loadedPassengerModels then
        return
    end
    for i = 1, #PASSENGER_MODELS do
        requestModel(PASSENGER_MODELS[i])
    end
    loadedPassengerModels = true
end

local function randomPassengerModel()
    ensurePassengerModels()
    return PASSENGER_MODELS[math.random(1, #PASSENGER_MODELS)]
end

local function createRearPassenger(veh, seat)
    if not IsVehicleSeatFree(veh, seat) then
        return nil
    end
    local model = randomPassengerModel()
    if not requestModel(model) then
        return nil
    end

    local ped = CreatePedInsideVehicle(veh, 4, model, seat, true, false)
    if ped == 0 or not DoesEntityExist(ped) then
        local c = GetEntityCoords(veh)
        ped = CreatePed(4, model, c.x, c.y, c.z + 1.0, GetEntityHeading(veh), true, false)
        if ped ~= 0 and DoesEntityExist(ped) then
            SetPedIntoVehicle(ped, veh, seat)
        else
            return nil
        end
    end

    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 46, true)
    SetPedCanBeDraggedOut(ped, false)
    SetPedCanBeTargetted(ped, false)
    RemoveAllPedWeapons(ped, true)
    SetPedKeepTask(ped, true)
    return ped
end

local function hardenRider(ped)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 46, true)
    SetPedCanBeDraggedOut(ped, false)
    SetPedCanBeTargetted(ped, false)
    RemoveAllPedWeapons(ped, true)
    SetPedKeepTask(ped, true)
    SetPedConfigFlag(ped, 32, false) -- PED_FLAG_CanFlyThroughWindscreen off noise
end

local function streetNameAt(x, y, z)
    local streetHash, crossingHash = GetStreetNameAtCoord(x, y, z)
    local a = GetStreetNameFromHashKey(streetHash) or ''
    local b = GetStreetNameFromHashKey(crossingHash) or ''
    return (a .. ' ' .. b):lower()
end

local function isHighwayAt(x, y, z)
    local ok, _density, flags = GetVehicleNodeProperties(x, y, z)
    if ok and flags and (flags & SERVICE.HIGHWAY_FLAG) ~= 0 then
        return true
    end
    local name = streetNameAt(x, y, z)
    for i = 1, #HIGHWAY_NAME_PATTERNS do
        if name:find(HIGHWAY_NAME_PATTERNS[i], 1, true) then
            return true
        end
    end
    return false
end

local function groundZ(x, y, z)
    local found, gz = GetGroundZFor_3dCoord(x, y, z + 2.0, false)
    if found then
        return gz
    end
    return z
end

local function unpackPos(a, b, c)
    -- FiveM may return vector3 OR separate x,y,z.
    if a == nil then
        return nil
    end
    if type(a) == 'vector3' or (type(a) == 'userdata' and a.x) then
        return a.x + 0.0, a.y + 0.0, a.z + 0.0
    end
    if type(a) == 'table' and a.x then
        return a.x + 0.0, a.y + 0.0, a.z + 0.0
    end
    if type(a) == 'number' and type(b) == 'number' and type(c) == 'number' then
        return a + 0.0, b + 0.0, c + 0.0
    end
    return nil
end

local function getNthNode(x, y, z, nth)
    -- Standard FiveM: bool, vector3, heading, lanes
    local found, node, heading = GetNthClosestVehicleNodeWithHeading(x, y, z, nth, 0, 3.0, 0)
    if not found or node == nil then
        return nil
    end
    local px, py, pz = unpackPos(node)
    if not px then
        return nil
    end
    -- Reject unloaded / invalid (0,0,0) nodes.
    if math.abs(px) < 0.1 and math.abs(py) < 0.1 then
        return nil
    end
    if type(heading) ~= 'number' then
        heading = 0.0
    end
    return px, py, pz, heading
end
local function curbFromNode(nx, ny, nz, heading)
    local rad = math.rad(heading)
    -- GTA forward: (-sin, cos); right: (cos, sin)
    local rx = math.cos(rad)
    local ry = math.sin(rad)
    local offset = SERVICE.CURB_OFFSET + (math.random() * 1.2)
    local cx = nx + rx * offset
    local cy = ny + ry * offset
    local cz = groundZ(cx, cy, nz)

    -- Prefer engine road-boundary when available.
    local b1, b2, b3, b4 = GetRoadBoundaryUsingHeading(nx, ny, nz, heading)
    local bx, by, bz
    if b1 == true then
        bx, by, bz = unpackPos(b2, b3, b4)
    else
        bx, by, bz = unpackPos(b1, b2, b3)
    end
    if bx and by then
        bz = bz or nz
        local dist = #(vector3(nx, ny, nz) - vector3(bx, by, bz))
        if dist > 1.5 and dist < 8.0 and not isHighwayAt(bx, by, bz) then
            return bx, by, groundZ(bx, by, bz), heading
        end
    end

    return cx, cy, cz, heading
end

local function findSafeCurbNear(px, py, pz, minDist, maxDist)
    for attempt = 1, 18 do
        local ang = math.random() * math.pi * 2.0
        local dist = minDist + math.random() * (maxDist - minDist)
        local sx = px + math.cos(ang) * dist
        local sy = py + math.sin(ang) * dist
        local sz = pz

        for n = 0, 10 do
            local nx, ny, nz, heading = getNthNode(sx, sy, sz, n)
            if nx then
                local nodeDist = #(vector3(px, py, pz) - vector3(nx, ny, nz))
                if nodeDist >= (minDist - 15.0) and nodeDist <= (maxDist + 25.0) then
                    if not isHighwayAt(nx, ny, nz) then
                        local cx, cy, cz, ch = curbFromNode(nx, ny, nz, heading)
                        if not isHighwayAt(cx, cy, cz) then
                            -- Reject if still essentially on a freeway-adjacent node.
                            local ok2, _d, flags2 = GetVehicleNodeProperties(cx, cy, cz)
                            if not (ok2 and flags2 and (flags2 & SERVICE.HIGHWAY_FLAG) ~= 0) then
                                return cx, cy, cz, ch
                            end
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function findDropoffNear(ox, oy, oz)
    for attempt = 1, 16 do
        local ang = math.random() * math.pi * 2.0
        local dist = SERVICE.TRIP_MIN + math.random() * (SERVICE.TRIP_MAX - SERVICE.TRIP_MIN)
        local tx = ox + math.cos(ang) * dist
        local ty = oy + math.sin(ang) * dist
        local nx, ny, nz, heading = getNthNode(tx, ty, oz, 0)
        if nx and not isHighwayAt(nx, ny, nz) then
            local cx, cy, cz, ch = curbFromNode(nx, ny, nz, heading)
            if not isHighwayAt(cx, cy, cz) then
                return cx, cy, cz, ch
            end
        end
    end
    return nil
end

local function deleteEntitySafe(ent)
    if ent and ent ~= 0 and DoesEntityExist(ent) then
        SetEntityAsMissionEntity(ent, true, true)
        DeleteEntity(ent)
    end
end

----------------------------------------------------------------
-- Ambient passengers / parked cleanup / anti-steal
----------------------------------------------------------------

local function maybeAddPassengers(veh)
    if passengerTried[veh] or serviceVehs[veh] then
        return
    end
    passengerTried[veh] = true

    if NetworkGetEntityIsNetworked(veh) then
        if NetworkGetEntityOwner(veh) ~= PlayerId() then
            return
        end
    end

    local driver = GetPedInVehicleSeat(veh, -1)
    if driver == 0 or not DoesEntityExist(driver) or isPlayerPed(driver) then
        return
    end

    if math.random(1, 100) > PASSENGER_CHANCE then
        return
    end

    local count = math.random(1, 2)
    local seats = { REAR_SEATS[1], REAR_SEATS[2] }
    if math.random(1, 2) == 2 then
        seats[1], seats[2] = seats[2], seats[1]
    end

    for i = 1, count do
        createRearPassenger(veh, seats[i])
    end
end

local function vehicleHasAnyPed(veh)
    for seat = -1, 6 do
        local ped = GetPedInVehicleSeat(veh, seat)
        if ped ~= 0 and DoesEntityExist(ped) then
            return true
        end
    end
    return false
end

local function isPlayerDriven(veh)
    local driver = GetPedInVehicleSeat(veh, -1)
    return driver ~= 0 and isPlayerPed(driver)
end

local function tryDeleteParked(veh)
    if serviceVehs[veh] then
        emptySince[veh] = nil
        return false
    end

    if isPlayerDriven(veh) then
        emptySince[veh] = nil
        return false
    end

    if vehicleHasAnyPed(veh) then
        emptySince[veh] = nil
        return false
    end

    if GetEntitySpeed(veh) >= PARKED_SPEED then
        emptySince[veh] = nil
        return false
    end

    local now = GetGameTimer()
    if not emptySince[veh] then
        emptySince[veh] = now
        return false
    end
    if now - emptySince[veh] < PARKED_GRACE_MS then
        return false
    end

    if NetworkGetEntityIsNetworked(veh) and NetworkGetEntityOwner(veh) ~= PlayerId() then
        return false
    end

    SetEntityAsMissionEntity(veh, true, true)
    DeleteVehicle(veh)
    emptySince[veh] = nil
    passengerTried[veh] = nil
    return true
end

local function ejectLocalThief(veh)
    local ped = PlayerPedId()
    if not IsPedInVehicle(ped, veh, false) then
        local trying = GetVehiclePedIsTryingToEnter(ped)
        if trying == veh then
            local d = GetPedInVehicleSeat(veh, -1)
            if d == 0 or (d ~= 0 and not isPlayerPed(d)) then
                ClearPedTasks(ped)
            end
        end
        return
    end

    local driver = GetPedInVehicleSeat(veh, -1)
    if driver ~= 0 and isPlayerPed(driver) and driver == ped then
        SetVehicleDoorsLocked(veh, 1)
        SetVehicleDoorsLockedForAllPlayers(veh, false)
        return
    end

    TaskLeaveVehicle(ped, veh, 16)
    ClearPedTasksImmediately(ped)
end

----------------------------------------------------------------
-- Service scene: curb wait -> board -> trip -> drop-off
----------------------------------------------------------------

local function spawnServiceDriver(veh)
    if not requestModel(DRIVER_MODEL) then
        return nil
    end
    local ped = CreatePedInsideVehicle(veh, 4, DRIVER_MODEL, -1, true, false)
    if ped == 0 or not DoesEntityExist(ped) then
        local c = GetEntityCoords(veh)
        ped = CreatePed(4, DRIVER_MODEL, c.x, c.y, c.z + 1.0, GetEntityHeading(veh), true, false)
        if ped ~= 0 and DoesEntityExist(ped) then
            SetPedIntoVehicle(ped, veh, -1)
        else
            return nil
        end
    end
    muteDriver(ped)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 46, true)
    SetPedCanBeDraggedOut(ped, false)
    SetDriverAbility(ped, 1.0)
    SetDriverAggressiveness(ped, 0.0)
    SetPedKeepTask(ped, true)
    return ped
end

local function spawnWalkerNear(cx, cy, cz, heading)
    local model = randomPassengerModel()
    if not requestModel(model) then
        return nil
    end
    local ang = math.rad(heading + (math.random(0, 1) == 0 and 90 or -90) + math.random(-35, 35))
    local dist = 12.0 + math.random() * 22.0
    local px = cx + math.cos(ang) * dist
    local py = cy + math.sin(ang) * dist
    local pz = groundZ(px, py, cz)
    local ped = CreatePed(4, model, px, py, pz, math.random(0, 359) + 0.0, true, false)
    if ped == 0 or not DoesEntityExist(ped) then
        return nil
    end
    hardenRider(ped)
    return ped
end

local function waitUntil(pred, timeoutMs, stepMs)
    local deadline = GetGameTimer() + timeoutMs
    stepMs = stepMs or 400
    while GetGameTimer() < deadline do
        if pred() then
            return true
        end
        Wait(stepMs)
    end
    return pred()
end

local function cleanupScene(scene)
    if scene.riders then
        for i = 1, #scene.riders do
            deleteEntitySafe(scene.riders[i])
        end
    end
    if scene.veh and DoesEntityExist(scene.veh) then
        serviceVehs[scene.veh] = nil
        passengerTried[scene.veh] = nil
        setHazards(scene.veh, false)
        deleteEntitySafe(scene.driver)
        deleteEntitySafe(scene.veh)
    else
        deleteEntitySafe(scene.driver)
    end
    activeScenes = math.max(0, activeScenes - 1)
    lastServiceAt = GetGameTimer()
end

local function runServiceScene(cx, cy, cz, heading)
    activeScenes = activeScenes + 1

    if not requestModel(MODEL) then
        activeScenes = math.max(0, activeScenes - 1)
        lastServiceAt = GetGameTimer()
        return
    end

    RequestCollisionAtCoord(cx, cy, cz)
    local colTries = 0
    while not HasCollisionLoadedAroundEntity(PlayerPedId()) and colTries < 20 do
        Wait(50)
        colTries = colTries + 1
    end

    local veh = CreateVehicle(MODEL, cx, cy, cz + 0.3, heading, true, false)
    if veh == 0 or not DoesEntityExist(veh) then
        activeScenes = math.max(0, activeScenes - 1)
        lastServiceAt = GetGameTimer()
        return
    end

    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleOnGroundProperly(veh)
    SetVehicleEngineOn(veh, true, true, false)
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleNumberPlateText(veh, 'KNOWAY')
    SetEntityCanBeDamaged(veh, false)
    SetVehicleCanBeVisiblyDamaged(veh, false)
    serviceVehs[veh] = true
    passengerTried[veh] = true -- don't ambient-fill while waiting

    local driver = spawnServiceDriver(veh)
    if not driver then
        serviceVehs[veh] = nil
        deleteEntitySafe(veh)
        activeScenes = math.max(0, activeScenes - 1)
        lastServiceAt = GetGameTimer()
        return
    end

    local scene = { veh = veh, driver = driver, riders = {} }

    -- Parked on shoulder / curb with hazards, waiting for riders.
    TaskVehicleTempAction(driver, veh, 1, 5000) -- brake / hold
    SetVehicleHandbrake(veh, true)
    SetVehicleForwardSpeed(veh, 0.0)
    setHazards(veh, true)
    lockKnoway(veh)
    muteDriver(driver)

    local riderCount = math.random(1, 2)
    for i = 1, riderCount do
        local ped = spawnWalkerNear(cx, cy, cz, heading)
        if ped then
            scene.riders[#scene.riders + 1] = ped
        end
    end

    if #scene.riders == 0 then
        -- No riders available: drive away empty shortly.
        Wait(4000)
        setHazards(veh, false)
        SetVehicleHandbrake(veh, false)
        TaskVehicleDriveWander(driver, veh, 18.0, 786603)
        Wait(SERVICE.DRIVE_AWAY_MS)
        cleanupScene(scene)
        return
    end

    -- Walk to the van, then board rear seats.
    unlockForNpcBoard(veh)
    local seats = { REAR_SEATS[1], REAR_SEATS[2] }
    if math.random(1, 2) == 2 then
        seats[1], seats[2] = seats[2], seats[1]
    end

    for i = 1, #scene.riders do
        local ped = scene.riders[i]
        local seat = seats[((i - 1) % #seats) + 1]
        TaskGoToEntity(ped, veh, -1, 4.5, 1.15, 1073741824, 0)
    end

    -- Give them time to approach before enter tasks.
    local approachOk = waitUntil(function()
        if not DoesEntityExist(veh) then return true end
        local ready = 0
        for i = 1, #scene.riders do
            local ped = scene.riders[i]
            if DoesEntityExist(ped) then
                if #(GetEntityCoords(ped) - GetEntityCoords(veh)) < 6.5 then
                    ready = ready + 1
                end
            end
        end
        return ready >= #scene.riders
    end, SERVICE.WAIT_TIMEOUT_MS, 500)

    if not DoesEntityExist(veh) then
        cleanupScene(scene)
        return
    end

    if not approachOk then
        -- Riders never showed — cancel like a real missed pickup.
        setHazards(veh, false)
        SetVehicleHandbrake(veh, false)
        lockKnoway(veh)
        TaskVehicleDriveWander(driver, veh, 18.0, 786603)
        for i = 1, #scene.riders do
            if DoesEntityExist(scene.riders[i]) then
                TaskWanderStandard(scene.riders[i], 10.0, 10)
            end
        end
        Wait(SERVICE.DRIVE_AWAY_MS)
        cleanupScene(scene)
        return
    end

    unlockForNpcBoard(veh)
    for i = 1, #scene.riders do
        local ped = scene.riders[i]
        local seat = seats[((i - 1) % #seats) + 1]
        if DoesEntityExist(ped) then
            ClearPedTasks(ped)
            TaskEnterVehicle(ped, veh, 20000, seat, 1.0, 1, 0)
        end
    end

    local boarded = waitUntil(function()
        if not DoesEntityExist(veh) then return true end
        local inside = 0
        for i = 1, #scene.riders do
            local ped = scene.riders[i]
            if DoesEntityExist(ped) and IsPedInVehicle(ped, veh, false) then
                inside = inside + 1
            end
        end
        return inside >= #scene.riders
    end, SERVICE.BOARD_TIMEOUT_MS, 400)

    -- Force-seat anyone still stuck outside so the trip can continue.
    if DoesEntityExist(veh) then
        for i = 1, #scene.riders do
            local ped = scene.riders[i]
            local seat = seats[((i - 1) % #seats) + 1]
            if DoesEntityExist(ped) and not IsPedInVehicle(ped, veh, false) then
                ClearPedTasksImmediately(ped)
                SetPedIntoVehicle(ped, veh, seat)
            end
        end
    end

    lockKnoway(veh)
    setHazards(veh, false)
    SetVehicleHandbrake(veh, false)
    muteDriver(driver)

    if not DoesEntityExist(veh) then
        cleanupScene(scene)
        return
    end

    local dx, dy, dz, dheading = findDropoffNear(cx, cy, cz)
    if not dx then
        TaskVehicleDriveWander(driver, veh, 18.0, 786603)
        Wait(SERVICE.DRIVE_AWAY_MS)
        cleanupScene(scene)
        return
    end

    -- Driving style 786603 = normal / obey lights.
    TaskVehicleDriveToCoordLongrange(driver, veh, dx, dy, dz, 17.0, 786603, SERVICE.ARRIVE_DIST)

    local arrived = waitUntil(function()
        if not DoesEntityExist(veh) or not DoesEntityExist(driver) then
            return true
        end
        muteDriver(driver)
        lockKnoway(veh)
        local pos = GetEntityCoords(veh)
        return #(pos - vector3(dx, dy, dz)) <= (SERVICE.ARRIVE_DIST + 6.0)
            or GetEntitySpeed(veh) < 0.35 and #(pos - vector3(dx, dy, dz)) < 28.0
    end, 180000, 600)

    if not DoesEntityExist(veh) then
        cleanupScene(scene)
        return
    end

    -- Pull to curb at destination with hazards briefly.
    setHazards(veh, true)
    SetVehicleForwardSpeed(veh, 0.0)
    SetVehicleHandbrake(veh, true)
    TaskVehicleTempAction(driver, veh, 1, 3000)
    Wait(1200)

    unlockForNpcBoard(veh)
    for i = 1, #scene.riders do
        local ped = scene.riders[i]
        if DoesEntityExist(ped) and IsPedInVehicle(ped, veh, false) then
            TaskLeaveVehicle(ped, veh, 0)
        end
    end

    waitUntil(function()
        local out = 0
        for i = 1, #scene.riders do
            local ped = scene.riders[i]
            if not DoesEntityExist(ped) or not IsPedInVehicle(ped, veh, false) then
                out = out + 1
            end
        end
        return out >= #scene.riders
    end, 20000, 400)

    lockKnoway(veh)

    -- Riders walk away from the curb.
    for i = 1, #scene.riders do
        local ped = scene.riders[i]
        if DoesEntityExist(ped) then
            local p = GetEntityCoords(ped)
            local away = GetOffsetFromEntityInWorldCoords(veh, (i == 1 and -6.0 or 6.0), 8.0, 0.0)
            TaskGoStraightToCoord(ped, away.x, away.y, away.z, 1.0, 10000, GetEntityHeading(ped), 0.5)
        end
    end

    Wait(2500)
    setHazards(veh, false)
    SetVehicleHandbrake(veh, false)
    if DoesEntityExist(driver) and DoesEntityExist(veh) then
        muteDriver(driver)
        TaskVehicleDriveWander(driver, veh, 18.0, 786603)
    end

    Wait(SERVICE.CLEANUP_WALK_MS)
    -- Delete walkers after they leave; van despawns shortly after driving off.
    for i = 1, #scene.riders do
        deleteEntitySafe(scene.riders[i])
    end
    scene.riders = {}
    Wait(SERVICE.DRIVE_AWAY_MS)
    cleanupScene(scene)
end

local function countNearbyKnoway(px, py, pz, radius)
    local n = 0
    local vehicles = GetGamePool('CVehicle')
    for i = 1, #vehicles do
        local veh = vehicles[i]
        if DoesEntityExist(veh) and GetEntityModel(veh) == MODEL then
            if #(GetEntityCoords(veh) - vector3(px, py, pz)) <= radius then
                n = n + 1
            end
        end
    end
    return n
end

local function tryStartServiceScene()
    if activeScenes >= SERVICE.MAX_ACTIVE then
        return
    end
    local now = GetGameTimer()
    if now - lastServiceAt < SERVICE.COOLDOWN_MS then
        return
    end
    if math.random(1, 100) > SERVICE.SPAWN_CHANCE then
        lastServiceAt = now -- soft backoff so we don't roll every tick
        return
    end

    local ped = PlayerPedId()
    if ped == 0 or not DoesEntityExist(ped) then
        return
    end
    local pcoords = GetEntityCoords(ped)

    -- Don't spam if several knoway already around the player.
    if countNearbyKnoway(pcoords.x, pcoords.y, pcoords.z, 120.0) >= 3 then
        lastServiceAt = now
        return
    end

    -- Never start a curb wait if the player themselves is on a highway.
    if isHighwayAt(pcoords.x, pcoords.y, pcoords.z) then
        lastServiceAt = now
        return
    end

    local cx, cy, cz, heading = findSafeCurbNear(
        pcoords.x, pcoords.y, pcoords.z,
        SERVICE.MIN_DIST, SERVICE.MAX_DIST
    )
    if not cx then
        lastServiceAt = now
        return
    end

    lastServiceAt = now
    CreateThread(function()
        runServiceScene(cx, cy, cz, heading)
    end)
end

----------------------------------------------------------------
-- Keep model unsuppressed so ambient population can spawn it.
----------------------------------------------------------------
CreateThread(function()
    while true do
        if not HasModelLoaded(MODEL) then
            RequestModel(MODEL)
            local tries = 0
            while not HasModelLoaded(MODEL) and tries < 50 do
                Wait(100)
                tries = tries + 1
            end
        end
        SetVehicleModelIsSuppressed(MODEL, false)
        Wait(2000)
    end
end)

----------------------------------------------------------------
-- Ambient watch: mute, lock, passengers, anti-steal, delete parked.
----------------------------------------------------------------
CreateThread(function()
    while true do
        local vehicles = GetGamePool('CVehicle')
        local seen = {}

        for i = 1, #vehicles do
            local veh = vehicles[i]
            if DoesEntityExist(veh) and GetEntityModel(veh) == MODEL then
                seen[veh] = true

                if tryDeleteParked(veh) then
                    goto continue
                end

                local driver = GetPedInVehicleSeat(veh, -1)
                if driver ~= 0 and DoesEntityExist(driver) and not isPlayerPed(driver) then
                    muteDriver(driver)
                    lockKnoway(veh)
                    maybeAddPassengers(veh)
                elseif serviceVehs[veh] then
                    lockKnoway(veh)
                end

                ejectLocalThief(veh)
            end
            ::continue::
        end

        for veh, _ in pairs(passengerTried) do
            if not seen[veh] or not DoesEntityExist(veh) then
                passengerTried[veh] = nil
            end
        end
        for veh, _ in pairs(emptySince) do
            if not seen[veh] or not DoesEntityExist(veh) then
                emptySince[veh] = nil
            end
        end
        for veh, _ in pairs(serviceVehs) do
            if not seen[veh] or not DoesEntityExist(veh) then
                serviceVehs[veh] = nil
            end
        end

        Wait(200)
    end
end)

----------------------------------------------------------------
-- Service scene scheduler
----------------------------------------------------------------
CreateThread(function()
    Wait(15000) -- let the client settle after join
    while true do
        tryStartServiceScene()
        Wait(SERVICE.CHECK_MS)
    end
end)
