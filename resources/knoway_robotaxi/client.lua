-- knowayest (electric KnoWay / Waymo):
-- 1) Ambient traffic: invisible quiet driver, doors locked for players,
--    sometimes rear riders already seated (ambient only).
-- 2) Empty, stopped ambient spawns are deleted (they always stay on the road).
-- 3) Waymo service, anywhere traffic is (not tied to the player's spot):
--    * an ambient KnoWay already driving in traffic gets "booked", or a fresh
--      one joins traffic out of sight somewhere in the streamed world
--    * hazards ON first -> gentle pull-over to a city curb (never highway)
--    * riders walk over from the sidewalk and really open/enter the rear doors
--      (TaskEnterVehicle only; no warping into seats)
--    * ride to a drop-off -> hazards first, gentle pull-over, full stop,
--      riders get out, close the door, walk to the sidewalk and wander off
-- 4) Players can never steal NPC / service vans (vMenu player drivers unlocked).
--    Doors are UNLOCKED for NPCs only during the board/exit window; the local
--    player stays barred and gets ejected/cleared if they try to get in.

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

-- seat 1 = rear left (door 2), seat 2 = rear right / curb side (door 3)
local REAR_SEATS = { 1, 2 }

-- Empty+stopped ambient (not service) => treat as parked spawn and delete.
local PARKED_GRACE_MS = 2500
local PARKED_SPEED = 0.45

local SERVICE = {
    MAX_ACTIVE = 2,              -- concurrent scenes run by this client
    CHECK_MS = 30000,            -- how often we consider starting one
    SPAWN_CHANCE = 50,           -- % chance when eligible
    COOLDOWN_MS = 60000,         -- after a scene starts / ends
    MAX_KNOWAY_STREAMED = 5,     -- don't add fresh vans if this many exist already
    FRESH_MIN_DIST = 110.0,      -- fresh vans join traffic out of sight, this far+
    FRESH_MAX_DIST = 380.0,
    CURB_OFFSET = 3.4,           -- fallback: meters right of road centre
    PULL_AHEAD_MIN = 30.0,       -- curb target distance ahead when pulling over
    PULL_AHEAD_MAX = 80.0,
    PULL_TIMEOUT_MS = 30000,
    MAX_DECEL_STEP = 0.5,        -- m/s per 200ms (~2.5 m/s^2, gentle)
    WAIT_TIMEOUT_MS = 90000,     -- riders must be seated by then
    REISSUE_ENTER_MS = 6000,
    EXIT_TIMEOUT_MS = 20000,
    TRIP_MIN = 300.0,
    TRIP_MAX = 1100.0,
    DROP_BEGIN_DIST = 90.0,      -- start drop-off routine this close
    TRIP_TIMEOUT_MS = 240000,
    SCENE_MAX_MS = 8 * 60000,
    RELEASE_DIST = 550.0,        -- far from local player => release scene
    HIGHWAY_FLAG = 1 << 6,       -- GetVehicleNodeProperties HIGHWAY
}

-- Normal, law-abiding traffic style.
local STYLE_NORMAL = 786603
-- Final curb glide: stop for cars/peds, steer around peds/objects, straight line.
local STYLE_CURB = 1 | 2 | 16 | 32 | 16777216

-- Service state shared with other clients (decorator) so their anti-steal
-- loop knows when doors are intentionally open for NPCs.
local DECOR = 'knoway_svc'
local SVC_NONE, SVC_LOCKED, SVC_DOORS = 0, 1, 2
DecorRegister(DECOR, 3)

local TASK_EXIT_VEHICLE = 2
local TASK_ENTER_VEHICLE = 160

local passengerTried = {}
local emptySince = {}
local serviceVehs = {}           -- [veh] = true for vans in a scripted scene
local svcStateLocal = {}         -- [veh] = SVC_* (authoritative on owner)
local scenes = {}                -- [scene] = true (for resource-stop cleanup)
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

local function ownsEntity(ent)
    if not ent or ent == 0 or not DoesEntityExist(ent) then
        return false
    end
    if not NetworkGetEntityIsNetworked(ent) then
        return true
    end
    return NetworkGetEntityOwner(ent) == PlayerId()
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

local function setSvcState(veh, st)
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        return
    end
    svcStateLocal[veh] = st
    if ownsEntity(veh) then
        DecorSetInt(veh, DECOR, st)
    end
end

local function getSvcState(veh)
    local st = svcStateLocal[veh]
    if st then
        return st
    end
    if DecorExistOn(veh, DECOR) then
        return DecorGetInt(veh, DECOR)
    end
    return SVC_NONE
end

local function lockKnoway(veh)
    -- 2 = locked (cannot enter). Re-applied often so it sticks.
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleDoorsLockedForAllPlayers(veh, true)
    SetVehicleDoorsLockedForPlayer(veh, PlayerId(), true)
    SetVehicleNeedsToBeHotwired(veh, false)
    SetVehicleHasBeenOwnedByPlayer(veh, false)
end

-- NPC board/exit window: doors physically UNLOCKED so riders can open them.
-- Only the per-player lock flag stays on (that flag never affects NPCs), and
-- ejectLocalThief still clears any player who tries to climb in.
local function openDoorsForNpc(veh)
    setSvcState(veh, SVC_DOORS)
    SetVehicleDoorsLocked(veh, 1)
    SetVehicleDoorsLockedForAllPlayers(veh, false)
    SetVehicleDoorsLockedForPlayer(veh, PlayerId(), true)
end

local function closeDoorsAfterNpc(veh)
    setSvcState(veh, SVC_LOCKED)
    lockKnoway(veh)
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

local function hardenRider(ped)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 46, true)
    SetPedCanBeDraggedOut(ped, false)
    SetPedCanBeTargetted(ped, false)
    RemoveAllPedWeapons(ped, true)
    SetPedKeepTask(ped, true)
    SetPedConfigFlag(ped, 32, false)
end

-- AMBIENT ONLY: riders who were already in the car when it streamed in.
local function createAmbientRearPassenger(veh, seat)
    if not IsVehicleSeatFree(veh, seat) then
        return nil
    end
    local model = randomPassengerModel()
    if not requestModel(model) then
        return nil
    end
    local ped = CreatePedInsideVehicle(veh, 4, model, seat, true, false)
    if ped == 0 or not DoesEntityExist(ped) then
        return nil
    end
    hardenRider(ped)
    return ped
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
    local found, node, heading = GetNthClosestVehicleNodeWithHeading(x, y, z, nth, 0, 3.0, 0)
    if not found or node == nil then
        return nil
    end
    local px, py, pz = unpackPos(node)
    if not px then
        return nil
    end
    if math.abs(px) < 0.1 and math.abs(py) < 0.1 then
        return nil
    end
    if type(heading) ~= 'number' then
        heading = 0.0
    end
    return px, py, pz, heading
end

local function fwdRight(heading)
    local rad = math.rad(heading)
    -- GTA forward: (-sin, cos); right: (cos, sin)
    return -math.sin(rad), math.cos(rad), math.cos(rad), math.sin(rad)
end

local function angleDiff(a, b)
    local d = (a - b) % 360.0
    if d > 180.0 then
        d = 360.0 - d
    end
    return d
end

-- Nearest sidewalk/pavement point (flags: 1 = pavement only, 8 = not water).
local function pavementNear(x, y, z, maxDist)
    local ok, p = GetSafeCoordForPed(x, y, z, true, 1 | 8)
    if not ok or not p then
        return nil
    end
    local px, py, pz = unpackPos(p)
    if not px then
        return nil
    end
    if maxDist and #(vector3(px, py, pz) - vector3(x, y, z)) > maxDist then
        return nil
    end
    return px, py, pz
end

-- Curb point to the RIGHT of a road node for a given travel heading.
local function curbFromNode(nx, ny, nz, heading)
    local _fx, _fy, rx, ry = fwdRight(heading)
    local b1, b2, b3, b4 = GetRoadBoundaryUsingHeading(nx, ny, nz, heading)
    local bx, by, bz
    if b1 == true then
        bx, by, bz = unpackPos(b2, b3, b4)
    elseif b1 ~= false then
        bx, by, bz = unpackPos(b1, b2, b3)
    end
    if bx and by then
        bz = bz or nz
        local dist = #(vector3(nx, ny, nz) - vector3(bx, by, bz))
        -- boundary must be on the right-hand side of travel
        local side = (bx - nx) * rx + (by - ny) * ry
        if dist > 2.0 and dist < 12.0 and side > 0.0 then
            -- pull the van's centre ~1.4m in from the curb line
            local k = (dist - 1.4) / dist
            local cx = nx + (bx - nx) * k
            local cy = ny + (by - ny) * k
            return cx, cy, groundZ(cx, cy, bz)
        end
    end
    local off = SERVICE.CURB_OFFSET + math.random() * 0.8
    local cx, cy = nx + rx * off, ny + ry * off
    return cx, cy, groundZ(cx, cy, nz)
end

-- A realistic stop: not a highway, and a real sidewalk right next to it.
local function validCurb(cx, cy, cz, heading)
    if isHighwayAt(cx, cy, cz) then
        return nil
    end
    local _fx, _fy, rx, ry = fwdRight(heading)
    local px, py, pz = pavementNear(cx + rx * 2.5, cy + ry * 2.5, cz, 7.0)
    if not px then
        return nil
    end
    -- sidewalk must be on the curb side, not across the street
    if (px - cx) * rx + (py - cy) * ry < 0.5 then
        return nil
    end
    return { x = px, y = py, z = pz }
end

-- Curb target ahead of a moving van, aligned with its travel direction.
local function findCurbAhead(veh)
    local pos = GetEntityCoords(veh)
    local vh = GetEntityHeading(veh)
    local fx, fy = fwdRight(vh)
    if isHighwayAt(pos.x, pos.y, pos.z) then
        return nil
    end
    local d = SERVICE.PULL_AHEAD_MIN
    while d <= SERVICE.PULL_AHEAD_MAX do
        local qx, qy = pos.x + fx * d, pos.y + fy * d
        local nx, ny, nz, nh = getNthNode(qx, qy, pos.z, 0)
        if nx and #(vector3(nx, ny, 0.0) - vector3(qx, qy, 0.0)) < 14.0 then
            if angleDiff(nh, vh) > 90.0 then
                nh = (nh + 180.0) % 360.0
            end
            if angleDiff(nh, vh) < 35.0 and not isHighwayAt(nx, ny, nz) then
                local cx, cy, cz = curbFromNode(nx, ny, nz, nh)
                local ahead = (cx - pos.x) * fx + (cy - pos.y) * fy
                if ahead > 20.0 then
                    local pave = validCurb(cx, cy, cz, nh)
                    if pave then
                        return { x = cx, y = cy, z = cz, h = nh, pave = pave }
                    end
                end
            end
        end
        d = d + 8.0
    end
    return nil
end

local function findDropoffNear(ox, oy, oz)
    for attempt = 1, 20 do
        local ang = math.random() * math.pi * 2.0
        local dist = SERVICE.TRIP_MIN + math.random() * (SERVICE.TRIP_MAX - SERVICE.TRIP_MIN)
        if attempt > 12 then
            dist = dist * 0.5
        end
        local tx = ox + math.cos(ang) * dist
        local ty = oy + math.sin(ang) * dist
        local nx, ny, nz = getNthNode(tx, ty, oz, 0)
        if nx and not isHighwayAt(nx, ny, nz) then
            return nx, ny, nz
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

local function sphereVisible(x, y, z, r)
    if IsSphereVisible then
        return IsSphereVisible(x, y, z, r)
    end
    return false
end

local function doorForSeat(seat)
    return seat + 1 -- -1->0 FL, 0->1 FR, 1->2 RL, 2->3 RR
end

local function doorIsOpen(veh, door)
    return GetIsDoorValid(veh, door) and GetVehicleDoorAngleRatio(veh, door) > 0.05
end

-- Give the ped's own animation time to pull the door shut; only if it is
-- still open after that, swing it closed (animated, not instant).
local function ensureDoorShut(veh, door, naturalMs)
    if not DoesEntityExist(veh) or not GetIsDoorValid(veh, door) then
        return
    end
    local shut = waitUntil(function()
        return not DoesEntityExist(veh) or not doorIsOpen(veh, door)
    end, naturalMs, 100)
    if not shut and DoesEntityExist(veh) then
        SetVehicleDoorShut(veh, door, false)
        waitUntil(function()
            return not DoesEntityExist(veh) or not doorIsOpen(veh, door)
        end, 1500, 100)
    end
end

local function allDoorsShut(veh)
    for d = 0, 3 do
        if doorIsOpen(veh, d) then
            return false
        end
    end
    return true
end

local function pedInside(ped, veh)
    return DoesEntityExist(ped) and IsPedInVehicle(ped, veh, false)
        and not GetIsTaskActive(ped, TASK_ENTER_VEHICLE)
end

local function pedFullyOut(ped, veh)
    if not DoesEntityExist(ped) then
        return true
    end
    return not IsPedInVehicle(ped, veh, true) and not GetIsTaskActive(ped, TASK_EXIT_VEHICLE)
end

-- Walk to the sidewalk on the curb side, then wander like a normal pedestrian.
-- Never deleted here: once on the sidewalk the ped is handed back to the game
-- (no longer needed), which only culls peds when nobody can see them.
local function walkToSidewalkAndWander(ped, veh, fallback)
    if not DoesEntityExist(ped) then
        return
    end
    CreateThread(function()
        local p = GetEntityCoords(ped)
        local tx, ty, tz
        if veh and DoesEntityExist(veh) then
            local side = GetOffsetFromEntityInWorldCoords(veh, 4.5, 0.0, 0.0)
            tx, ty, tz = pavementNear(side.x, side.y, side.z, 12.0)
        end
        if not tx then
            tx, ty, tz = pavementNear(p.x, p.y, p.z, 15.0)
        end
        if not tx and fallback then
            tx, ty, tz = fallback.x, fallback.y, fallback.z
        end

        if tx then
            -- nudge along the sidewalk so two riders don't stack on one spot
            local a = math.random() * math.pi * 2.0
            local jx, jy, jz = pavementNear(tx + math.cos(a) * 1.5, ty + math.sin(a) * 1.5, tz, 3.0)
            if jx then
                tx, ty, tz = jx, jy, jz
            end
            TaskFollowNavMeshToCoord(ped, tx, ty, tz, 1.0, 20000, 0.6, false, 0.0)
            SetPedKeepTask(ped, true)
            waitUntil(function()
                if not DoesEntityExist(ped) then
                    return true
                end
                return #(GetEntityCoords(ped) - vector3(tx, ty, tz)) < 1.4
            end, 20000, 250)
        end

        if not DoesEntityExist(ped) then
            return
        end
        TaskWanderStandard(ped, 10.0, 10)
        SetPedKeepTask(ped, true)
        Wait(4000)
        if DoesEntityExist(ped) then
            SetBlockingOfNonTemporaryEvents(ped, false)
            SetPedCanBeTargetted(ped, true)
            SetPedAsNoLongerNeeded(ped)
        end
    end)
end

----------------------------------------------------------------
-- Ambient passengers / parked cleanup / anti-steal
----------------------------------------------------------------

local function maybeAddPassengers(veh)
    if passengerTried[veh] or serviceVehs[veh] then
        return
    end
    passengerTried[veh] = true

    if not ownsEntity(veh) then
        return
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
        createAmbientRearPassenger(veh, seats[i])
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
    if serviceVehs[veh] or getSvcState(veh) ~= SVC_NONE then
        emptySince[veh] = nil
        return false
    end
    if isPlayerDriven(veh) or vehicleHasAnyPed(veh) or GetEntitySpeed(veh) >= PARKED_SPEED then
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
    if not ownsEntity(veh) then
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
-- Service scene pieces
----------------------------------------------------------------

local function sceneAlive(scene)
    local veh, driver = scene.veh, scene.driver
    if not DoesEntityExist(veh) or not DoesEntityExist(driver) then
        return false
    end
    if IsEntityDead(driver) or GetPedInVehicleSeat(veh, -1) ~= driver then
        return false
    end
    if not ownsEntity(veh) then
        return false
    end
    if GetGameTimer() - scene.startedAt > SERVICE.SCENE_MAX_MS then
        return false
    end
    local pp = GetEntityCoords(PlayerPedId())
    if #(GetEntityCoords(veh) - pp) > SERVICE.RELEASE_DIST then
        return false
    end
    return true
end

local function keepServiceLook(scene)
    muteDriver(scene.driver)
    if getSvcState(scene.veh) ~= SVC_DOORS then
        lockKnoway(scene.veh)
    end
end

-- Hand the van back to normal traffic (never deleted in view mid-road).
local function finishScene(scene)
    if scene.finished then
        return
    end
    scene.finished = true
    local veh, driver = scene.veh, scene.driver

    for i = 1, #scene.riders do
        local ped = scene.riders[i]
        if DoesEntityExist(ped) then
            if veh and DoesEntityExist(veh) and IsPedInVehicle(ped, veh, true) then
                -- still riding (scene cut short): stays seated, despawns with the van
                if ownsEntity(ped) then
                    SetPedAsNoLongerNeeded(ped)
                end
            else
                walkToSidewalkAndWander(ped, veh, nil)
            end
        end
    end

    if veh and DoesEntityExist(veh) then
        setHazards(veh, false)
        SetVehicleHandbrake(veh, false)
        if ownsEntity(veh) then
            closeDoorsAfterNpc(veh)
            setSvcState(veh, SVC_NONE)
        end
        svcStateLocal[veh] = nil
        serviceVehs[veh] = nil
        passengerTried[veh] = true -- no ambient refill of a released service van
        if driver and DoesEntityExist(driver) and GetPedInVehicleSeat(veh, -1) == driver then
            TaskVehicleDriveWander(driver, veh, 15.0, STYLE_NORMAL)
            SetPedKeepTask(driver, true)
        end
        if ownsEntity(veh) then
            SetEntityAsNoLongerNeeded(veh)
        end
    end
    if driver and DoesEntityExist(driver) and ownsEntity(driver) then
        SetPedAsNoLongerNeeded(driver)
    end

    scenes[scene] = nil
    activeScenes = math.max(0, activeScenes - 1)
    lastServiceAt = GetGameTimer()
end

local function holdAtCurb(scene)
    SetVehicleHandbrake(scene.veh, true)
    TaskVehicleTempAction(scene.driver, scene.veh, 1, 600000) -- keep brake held
end

-- Hazards FIRST, then a smooth glide to the curb and a full stop.
-- No TaskVehiclePark, no SetVehicleForwardSpeed(0); speed is bled off at
-- ~2.5 m/s^2 max by lowering cruise speed in proportion to distance.
local function gentlePullOver(scene)
    local veh, driver = scene.veh, scene.driver

    local curb
    for tries = 1, 8 do
        if not sceneAlive(scene) then
            return nil
        end
        if findCurbAhead(veh) then
            -- safe city curb coming up: 1) hazards on FIRST, signal a moment,
            -- then pick the actual stop from where the van is now
            setHazards(veh, true)
            Wait(1500)
            curb = findCurbAhead(veh)
            if curb then
                break
            end
            setHazards(veh, false)
        end
        -- no safe city curb right here (highway / no sidewalk): keep driving
        keepServiceLook(scene)
        Wait(5000)
    end
    if not curb then
        return nil
    end

    local startSpeed = GetEntitySpeed(veh)
    local cruise = math.max(4.0, math.min(startSpeed, 11.0))
    TaskVehicleDriveToCoord(driver, veh, curb.x, curb.y, curb.z, cruise, 0, MODEL, STYLE_NORMAL, 1.5, 1.0)
    SetPedKeepTask(driver, true)

    local glide = false
    local deadline = GetGameTimer() + SERVICE.PULL_TIMEOUT_MS
    local slowSince = nil
    while GetGameTimer() < deadline do
        if not sceneAlive(scene) then
            return nil
        end
        keepServiceLook(scene)
        local pos = GetEntityCoords(veh)
        local d = #(pos - vector3(curb.x, curb.y, curb.z))
        local v = GetEntitySpeed(veh)

        if not glide and d < 22.0 then
            -- last stretch: ease straight onto the curb line
            glide = true
            TaskVehicleDriveToCoord(driver, veh, curb.x, curb.y, curb.z, math.max(2.0, math.min(v, 6.0)), 0, MODEL, STYLE_CURB, 1.5, 1.0)
            SetPedKeepTask(driver, true)
        end

        local target = math.max(1.0, math.min(d * 0.28, 11.0))
        cruise = math.max(target, v - SERVICE.MAX_DECEL_STEP)
        SetDriveTaskCruiseSpeed(driver, cruise)

        if d < 2.2 then
            break
        end
        if v < 0.3 then
            slowSince = slowSince or GetGameTimer()
            if d < 9.0 and GetGameTimer() - slowSince > 2500 then
                break -- blocked just short of the spot: that's our curb
            end
        else
            slowSince = nil
        end
        Wait(200)
    end

    -- crawling now; a light brake brings it to rest without a jolt
    if GetEntitySpeed(veh) > 1.2 then
        waitUntil(function()
            SetDriveTaskCruiseSpeed(driver, math.max(0.8, GetEntitySpeed(veh) - SERVICE.MAX_DECEL_STEP))
            return not DoesEntityExist(veh) or GetEntitySpeed(veh) <= 1.2
        end, 4000, 200)
    end
    TaskVehicleTempAction(driver, veh, 1, 4000)
    waitUntil(function()
        return not DoesEntityExist(veh) or GetEntitySpeed(veh) < 0.12
    end, 6000, 100)
    if not DoesEntityExist(veh) then
        return nil
    end
    holdAtCurb(scene)
    Wait(800) -- settled, fully stopped
    return curb
end

local function pullAwayFromCurb(scene)
    local veh = scene.veh
    closeDoorsAfterNpc(veh)
    Wait(700)
    setHazards(veh, false)
    SetVehicleIndicatorLights(veh, 1, true) -- left blinker to merge back in
    SetVehicleHandbrake(veh, false)
    Wait(1800)
    SetVehicleIndicatorLights(veh, 1, false)
end

local function spawnRiderOnSidewalk(curb)
    local model = randomPassengerModel()
    if not requestModel(model) then
        return nil
    end
    local fx, fy, rx, ry = fwdRight(curb.h)
    local best
    for attempt = 1, 10 do
        local along = (math.random(0, 1) == 0 and -1 or 1) * (10.0 + math.random() * 16.0)
        local qx = curb.pave.x + fx * along
        local qy = curb.pave.y + fy * along
        local px, py, pz = pavementNear(qx, qy, curb.pave.z, 8.0)
        if px and (px - curb.x) * rx + (py - curb.y) * ry > 0.5 then
            best = { px, py, pz }
            if not sphereVisible(px, py, pz + 1.0, 1.2) then
                break
            end
        end
    end
    if not best then
        best = { curb.pave.x, curb.pave.y, curb.pave.z }
    end
    local h = GetHeadingFromVector_2d(curb.x - best[1], curb.y - best[2])
    local ped = CreatePed(4, model, best[1], best[2], best[3], h, true, false)
    if ped == 0 or not DoesEntityExist(ped) then
        return nil
    end
    hardenRider(ped)
    return ped
end

-- Riders walk up and board with TaskEnterVehicle (they open the door, climb
-- in, pull it shut). Doors are unlocked for NPCs the whole time. Nobody is
-- ever warped into a seat; anyone who can't make it just walks off.
local function doPickup(scene, curb)
    local veh = scene.veh

    local count = math.random(1, 2)
    local seats = { 2, 1 } -- first rider uses the curb-side rear door
    local boarding = {}
    for i = 1, count do
        local ped = spawnRiderOnSidewalk(curb)
        if ped then
            boarding[#boarding + 1] = { ped = ped, seat = seats[i], lastTry = 0 }
            scene.riders[#scene.riders + 1] = ped
        end
    end
    if #boarding == 0 then
        return false
    end

    Wait(1200)
    openDoorsForNpc(veh)

    local deadline = GetGameTimer() + SERVICE.WAIT_TIMEOUT_MS
    while GetGameTimer() < deadline do
        if not sceneAlive(scene) then
            return false
        end
        openDoorsForNpc(veh) -- stay unlocked for NPCs during boarding
        muteDriver(scene.driver)
        setHazards(veh, true)

        local seated = 0
        local now = GetGameTimer()
        for i = 1, #boarding do
            local b = boarding[i]
            if pedInside(b.ped, veh) then
                seated = seated + 1
            elseif DoesEntityExist(b.ped) and not IsPedDeadOrDying(b.ped, true) then
                local entering = GetIsTaskActive(b.ped, TASK_ENTER_VEHICLE)
                    or GetVehiclePedIsTryingToEnter(b.ped) == veh
                    or IsPedInVehicle(b.ped, veh, true)
                if not entering and now - b.lastTry > SERVICE.REISSUE_ENTER_MS then
                    b.lastTry = now
                    -- flag 1 = resume if interrupted; walk speed; NO warp flag
                    TaskEnterVehicle(b.ped, veh, 30000, b.seat, 1.0, 1, 0)
                    SetPedKeepTask(b.ped, true)
                end
            end
        end
        local alive = 0
        for i = 1, #boarding do
            if DoesEntityExist(boarding[i].ped) and not IsPedDeadOrDying(boarding[i].ped, true) then
                alive = alive + 1
            end
        end
        if alive > 0 and seated >= alive then
            break
        end
        if alive == 0 then
            break
        end
        Wait(300)
    end

    -- Whoever is seated: wait for their door to be pulled shut.
    local anyAboard = false
    local stillOutside = {}
    for i = 1, #boarding do
        local b = boarding[i]
        if pedInside(b.ped, veh) then
            anyAboard = true
            ensureDoorShut(veh, doorForSeat(b.seat), 4000)
        elseif DoesEntityExist(b.ped) then
            stillOutside[#stillOutside + 1] = b.ped
        end
    end

    -- No-shows give up and walk back to the sidewalk.
    for i = 1, #stillOutside do
        local ped = stillOutside[i]
        ClearPedTasks(ped)
        walkToSidewalkAndWander(ped, veh, curb.pave)
        for j = #scene.riders, 1, -1 do
            if scene.riders[j] == ped then
                table.remove(scene.riders, j)
            end
        end
    end

    -- keep only riders actually aboard
    local aboard = {}
    for i = 1, #scene.riders do
        if pedInside(scene.riders[i], veh) then
            aboard[#aboard + 1] = scene.riders[i]
        end
    end
    scene.riders = aboard

    if DoesEntityExist(veh) then
        for d = 0, 3 do
            if doorIsOpen(veh, d) then
                ensureDoorShut(veh, d, 1500)
            end
        end
    end
    return anyAboard and #aboard > 0
end

-- Hazards -> gentle pull-over -> full stop -> unlock -> riders get out,
-- close their door, walk to the sidewalk -> lock -> drive off.
local function doDropoff(scene)
    local veh = scene.veh
    local curb = gentlePullOver(scene)
    if not curb then
        return false
    end

    Wait(1000) -- stopped a beat before doors open
    openDoorsForNpc(veh)

    local riders = {}
    for i = 1, #scene.riders do
        local ped = scene.riders[i]
        if DoesEntityExist(ped) and IsPedInVehicle(ped, veh, false) then
            local seat = nil
            for s = -1, 6 do
                if GetPedInVehicleSeat(veh, s) == ped then
                    seat = s
                    break
                end
            end
            riders[#riders + 1] = { ped = ped, seat = seat or 2, tries = 0, done = false }
        end
    end

    for i = 1, #riders do
        local r = riders[i]
        r.door = doorForSeat(r.seat)
        SetBlockingOfNonTemporaryEvents(r.ped, true)
        TaskLeaveVehicle(r.ped, veh, 0) -- 0 = normal exit (closes door behind)
        r.tries = 1
        r.lastTry = GetGameTimer()
        Wait(600)
    end

    local deadline = GetGameTimer() + SERVICE.EXIT_TIMEOUT_MS
    while GetGameTimer() < deadline do
        if not DoesEntityExist(veh) then
            break
        end
        openDoorsForNpc(veh) -- stay unlocked for NPCs during exit
        muteDriver(scene.driver)
        setHazards(veh, true)
        SetVehicleHandbrake(veh, true)

        local pending = 0
        for i = 1, #riders do
            local r = riders[i]
            if not r.done then
                if pedFullyOut(r.ped, veh) then
                    r.done = true
                    local ped, door = r.ped, r.door
                    CreateThread(function()
                        -- door first, then sidewalk
                        ensureDoorShut(veh, door, 3000)
                        walkToSidewalkAndWander(ped, veh, curb.pave)
                    end)
                else
                    pending = pending + 1
                    if IsPedInVehicle(r.ped, veh, false)
                        and not GetIsTaskActive(r.ped, TASK_EXIT_VEHICLE)
                        and GetGameTimer() - r.lastTry > 5000 and r.tries < 3 then
                        r.tries = r.tries + 1
                        r.lastTry = GetGameTimer()
                        TaskLeaveVehicle(r.ped, veh, 0)
                    end
                end
            end
        end
        if pending == 0 then
            break
        end
        Wait(250)
    end

    -- Don't move until every door is closed and riders are clear of the van.
    waitUntil(function()
        if not DoesEntityExist(veh) then
            return true
        end
        openDoorsForNpc(veh)
        if not allDoorsShut(veh) then
            return false
        end
        local vp = GetEntityCoords(veh)
        for i = 1, #riders do
            local ped = riders[i].ped
            if riders[i].done and DoesEntityExist(ped) and #(GetEntityCoords(ped) - vp) < 2.6 then
                return false
            end
        end
        return true
    end, 9000, 200)
    if DoesEntityExist(veh) then
        for d = 0, 3 do
            if doorIsOpen(veh, d) then
                ensureDoorShut(veh, d, 500)
            end
        end
    end

    -- riders who are out no longer belong to the van
    local left = {}
    for i = 1, #riders do
        if not riders[i].done then
            left[#left + 1] = riders[i].ped
        end
    end
    scene.riders = left

    if DoesEntityExist(veh) then
        pullAwayFromCurb(scene)
    end
    return true
end

local function driveTrip(scene, fromX, fromY, fromZ)
    local veh, driver = scene.veh, scene.driver
    local dx, dy, dz = findDropoffNear(fromX, fromY, fromZ)
    if not dx then
        TaskVehicleDriveWander(driver, veh, 16.0, STYLE_NORMAL)
        Wait(20000)
        return sceneAlive(scene)
    end
    TaskVehicleDriveToCoordLongrange(driver, veh, dx, dy, dz, 17.0, STYLE_NORMAL, 20.0)
    SetPedKeepTask(driver, true)

    local deadline = GetGameTimer() + SERVICE.TRIP_TIMEOUT_MS
    local bestDist, lastProgress = 1e9, GetGameTimer()
    while GetGameTimer() < deadline do
        if not sceneAlive(scene) then
            return false
        end
        keepServiceLook(scene)
        local d = #(GetEntityCoords(veh) - vector3(dx, dy, dz))
        if d <= SERVICE.DROP_BEGIN_DIST then
            return true
        end
        if d < bestDist - 5.0 then
            bestDist, lastProgress = d, GetGameTimer()
        elseif GetGameTimer() - lastProgress > 50000 then
            return true -- route stalled: drop off at the next safe curb
        end
        Wait(600)
    end
    return true
end

local function prepServiceVan(veh, driver)
    SetEntityAsMissionEntity(veh, true, true)
    SetEntityAsMissionEntity(driver, true, true)
    serviceVehs[veh] = true
    passengerTried[veh] = true
    setSvcState(veh, SVC_LOCKED)
    lockKnoway(veh)
    muteDriver(driver)
    SetBlockingOfNonTemporaryEvents(driver, true)
    SetPedFleeAttributes(driver, 0, false)
    SetPedCombatAttributes(driver, 46, true)
    SetPedCanBeDraggedOut(driver, false)
    SetDriverAbility(driver, 1.0)
    SetDriverAggressiveness(driver, 0.0)
    SetPedKeepTask(driver, true)
end

local function newScene(veh, driver)
    local scene = { veh = veh, driver = driver, riders = {}, startedAt = GetGameTimer() }
    scenes[scene] = true
    return scene
end

-- Full ride: pull over -> pickup -> trip -> drop-off -> back to traffic.
local function runPickupRide(scene)
    local curb = gentlePullOver(scene)
    if not curb then
        return
    end
    if not doPickup(scene, curb) then
        if sceneAlive(scene) then
            pullAwayFromCurb(scene) -- missed pickup, merge back into traffic
        end
        return
    end
    if not sceneAlive(scene) then
        return
    end
    pullAwayFromCurb(scene)
    if not driveTrip(scene, curb.x, curb.y, curb.z) then
        return
    end
    doDropoff(scene)
end

-- Book an ambient KnoWay that is already driving somewhere in traffic.
local function runAmbientBooking(veh, driver)
    activeScenes = activeScenes + 1
    lastServiceAt = GetGameTimer()
    prepServiceVan(veh, driver)
    local scene = newScene(veh, driver)

    for seat = 0, 6 do
        local ped = GetPedInVehicleSeat(veh, seat)
        if ped ~= 0 and DoesEntityExist(ped) and not isPlayerPed(ped) and ownsEntity(ped) then
            SetEntityAsMissionEntity(ped, true, true)
            hardenRider(ped)
            scene.riders[#scene.riders + 1] = ped
        end
    end

    if #scene.riders > 0 then
        -- already has riders: take them to their stop first
        TaskVehicleDriveWander(driver, veh, 16.0, STYLE_NORMAL)
        Wait(math.random(8000, 25000))
        if sceneAlive(scene) then
            doDropoff(scene)
        end
        if sceneAlive(scene) and math.random(1, 100) <= 50 then
            TaskVehicleDriveWander(driver, veh, 16.0, STYLE_NORMAL)
            Wait(math.random(10000, 30000))
            if sceneAlive(scene) then
                runPickupRide(scene)
            end
        end
    else
        runPickupRide(scene)
    end
    finishScene(scene)
end

-- Fresh van joins traffic out of sight, drives a bit, then does a ride.
local function runFreshRide(nx, ny, nz, nh)
    activeScenes = activeScenes + 1
    lastServiceAt = GetGameTimer()

    if not requestModel(MODEL) or not requestModel(DRIVER_MODEL) then
        activeScenes = math.max(0, activeScenes - 1)
        return
    end
    RequestCollisionAtCoord(nx, ny, nz)
    Wait(300)

    local _fx, _fy, rx, ry = fwdRight(nh)
    local sx, sy = nx + rx * 2.4, ny + ry * 2.4 -- right-hand lane for this heading
    local veh = CreateVehicle(MODEL, sx, sy, nz + 0.4, nh, true, false)
    if veh == 0 or not DoesEntityExist(veh) then
        activeScenes = math.max(0, activeScenes - 1)
        return
    end
    SetVehicleOnGroundProperly(veh)
    SetVehicleEngineOn(veh, true, true, false)
    SetVehicleNumberPlateText(veh, 'KNOWAY')
    SetEntityCanBeDamaged(veh, false)
    SetVehicleCanBeVisiblyDamaged(veh, false)

    local driver = CreatePedInsideVehicle(veh, 4, DRIVER_MODEL, -1, true, false)
    if driver == 0 or not DoesEntityExist(driver) then
        deleteEntitySafe(veh)
        activeScenes = math.max(0, activeScenes - 1)
        return
    end
    prepServiceVan(veh, driver)
    local scene = newScene(veh, driver)

    TaskVehicleDriveWander(driver, veh, 15.0, STYLE_NORMAL)
    Wait(math.random(10000, 25000))
    if sceneAlive(scene) then
        runPickupRide(scene)
    end
    finishScene(scene)
end

----------------------------------------------------------------
-- Choosing where a scene happens (anywhere in the streamed world)
----------------------------------------------------------------

local function countStreamedKnoway()
    local n = 0
    local vehicles = GetGamePool('CVehicle')
    for i = 1, #vehicles do
        if DoesEntityExist(vehicles[i]) and GetEntityModel(vehicles[i]) == MODEL then
            n = n + 1
        end
    end
    return n
end

local function findAmbientBookingCandidate()
    local list = {}
    local vehicles = GetGamePool('CVehicle')
    for i = 1, #vehicles do
        local veh = vehicles[i]
        if DoesEntityExist(veh) and GetEntityModel(veh) == MODEL
            and not serviceVehs[veh] and getSvcState(veh) == SVC_NONE
            and not IsEntityAMissionEntity(veh) and ownsEntity(veh) then
            local driver = GetPedInVehicleSeat(veh, -1)
            if driver ~= 0 and DoesEntityExist(driver) and not isPlayerPed(driver)
                and ownsEntity(driver) and GetEntitySpeed(veh) > 3.0 then
                local playerInside = false
                for s = 0, 6 do
                    local p = GetPedInVehicleSeat(veh, s)
                    if p ~= 0 and isPlayerPed(p) then
                        playerInside = true
                    end
                end
                local c = GetEntityCoords(veh)
                if not playerInside and not isHighwayAt(c.x, c.y, c.z) then
                    list[#list + 1] = { veh = veh, driver = driver }
                end
            end
        end
    end
    if #list == 0 then
        return nil
    end
    return list[math.random(1, #list)]
end

-- Pick a road node out in the world where traffic already flows (next to a
-- random ambient car), out of view, not highway. Falls back to any loaded
-- non-highway node in a random direction.
local function findFreshSpawnNode()
    local pp = GetEntityCoords(PlayerPedId())
    local cands = {}
    local vehicles = GetGamePool('CVehicle')
    for i = 1, #vehicles do
        local v = vehicles[i]
        if DoesEntityExist(v) and GetEntityModel(v) ~= MODEL then
            local d = GetPedInVehicleSeat(v, -1)
            if d ~= 0 and not isPlayerPed(d) then
                local c = GetEntityCoords(v)
                local dist = #(c - pp)
                if dist >= SERVICE.FRESH_MIN_DIST and dist <= SERVICE.FRESH_MAX_DIST then
                    cands[#cands + 1] = c
                end
            end
        end
    end

    local function tryAt(x, y, z)
        for n = 2, 7 do
            local nx, ny, nz, nh = getNthNode(x, y, z, n)
            if nx and not isHighwayAt(nx, ny, nz)
                and #(vector3(nx, ny, nz) - pp) >= SERVICE.FRESH_MIN_DIST * 0.8
                and not sphereVisible(nx, ny, nz + 1.0, 4.0)
                and not IsAnyVehicleNearPoint(nx, ny, nz, 7.0) then
                return nx, ny, nz, nh
            end
        end
        return nil
    end

    for attempt = 1, math.min(#cands, 8) do
        local c = table.remove(cands, math.random(1, #cands))
        local nx, ny, nz, nh = tryAt(c.x, c.y, c.z)
        if nx then
            return nx, ny, nz, nh
        end
    end
    for attempt = 1, 10 do
        local ang = math.random() * math.pi * 2.0
        local dist = SERVICE.FRESH_MIN_DIST + math.random() * (SERVICE.FRESH_MAX_DIST - SERVICE.FRESH_MIN_DIST)
        local nx, ny, nz, nh = tryAt(pp.x + math.cos(ang) * dist, pp.y + math.sin(ang) * dist, pp.z)
        if nx then
            return nx, ny, nz, nh
        end
    end
    return nil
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
        lastServiceAt = now - (SERVICE.COOLDOWN_MS // 2) -- soft backoff
        return
    end

    -- Prefer booking a KnoWay already out in traffic, wherever it is.
    local cand = findAmbientBookingCandidate()
    if cand then
        lastServiceAt = now
        CreateThread(function()
            runAmbientBooking(cand.veh, cand.driver)
        end)
        return
    end

    if countStreamedKnoway() >= SERVICE.MAX_KNOWAY_STREAMED then
        lastServiceAt = now
        return
    end
    local nx, ny, nz, nh = findFreshSpawnNode()
    lastServiceAt = now
    if not nx then
        return
    end
    CreateThread(function()
        runFreshRide(nx, ny, nz, nh)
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

                local st = getSvcState(veh)
                local driver = GetPedInVehicleSeat(veh, -1)
                local npcDriver = driver ~= 0 and DoesEntityExist(driver) and not isPlayerPed(driver)

                if st == SVC_DOORS then
                    -- NPCs boarding/exiting: leave doors unlocked, bar players only.
                    SetVehicleDoorsLockedForPlayer(veh, PlayerId(), true)
                    if npcDriver then
                        muteDriver(driver)
                    end
                elseif npcDriver then
                    muteDriver(driver)
                    lockKnoway(veh)
                    if st == SVC_NONE then
                        maybeAddPassengers(veh)
                    end
                elseif serviceVehs[veh] or st ~= SVC_NONE then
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
            if not DoesEntityExist(veh) then
                serviceVehs[veh] = nil
            end
        end
        for veh, _ in pairs(svcStateLocal) do
            if not DoesEntityExist(veh) then
                svcStateLocal[veh] = nil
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

-- Restarting the resource: remove this client's in-progress scene entities.
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then
        return
    end
    for scene, _ in pairs(scenes) do
        for i = 1, #scene.riders do
            if ownsEntity(scene.riders[i]) then
                deleteEntitySafe(scene.riders[i])
            end
        end
        if ownsEntity(scene.veh) then
            DecorSetInt(scene.veh, DECOR, SVC_NONE)
            deleteEntitySafe(scene.driver)
            deleteEntitySafe(scene.veh)
        end
    end
end)
