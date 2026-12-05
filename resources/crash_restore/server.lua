-- crash_restore | CODE 0
-- One snapshot per license. /restore puts that snapshot back.
-- The latest snapshot for each license is also written to snapshots.json so a restart keeps it.

local MAX_AGE = 2 * 60 * 60
local GRACE_SECONDS = 180
local MIN_INTERVAL = 12
local MIN_DISCONNECT = 2

local snapshots = {}
local graceUntil = {}
local lastSaveAt = {}
local greeted = {}

local function getLicense(src)
    if type(src) ~= 'number' or src <= 0 then return nil end

    if GetPlayerIdentifierByType then
        local license = GetPlayerIdentifierByType(src, 'license')
        if license and license ~= '' then return license end
        local license2 = GetPlayerIdentifierByType(src, 'license2')
        if license2 and license2 ~= '' then return license2 end
    end

    local count = GetNumPlayerIdentifiers(src) or 0
    for i = 0, count - 1 do
        local id = GetPlayerIdentifier(src, i)
        if id and id:sub(1, 8) == 'license:' then
            return id
        end
    end

    return nil
end

local function finite(n)
    return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge
end

local function intIn(n, min, max)
    if not finite(n) then return nil end
    n = math.floor(n)
    if n < min or n > max then return nil end
    return n
end

-- Joaat values show up as signed or unsigned 32-bit integers.
local function hash(n)
    if not finite(n) then return nil end
    n = math.floor(n)
    if n == 0 or n < -2147483648 or n > 4294967295 then return nil end
    return n
end

local function isFresh(snap, now)
    return snap ~= nil and type(snap.savedAt) == 'number' and (now - snap.savedAt) <= MAX_AGE
end

local SNAPSHOT_FILE = 'snapshots.json'

local function persistSnapshots()
    local now = os.time()
    local kept = {}
    local stale = {}
    for license, snap in pairs(snapshots) do
        if type(license) == 'string' and isFresh(snap, now) and type(snap.data) == 'table' then
            kept[license] = {
                savedAt = snap.savedAt,
                data = snap.data,
            }
        else
            stale[#stale + 1] = license
        end
    end
    for i = 1, #stale do
        snapshots[stale[i]] = nil
    end

    local ok, encoded = pcall(json.encode, kept)
    if not ok or type(encoded) ~= 'string' then
        print('crash_restore: could not encode snapshots')
        return
    end

    local resource = GetCurrentResourceName()
    if SaveResourceFile(resource, SNAPSHOT_FILE, encoded, #encoded) then
        return
    end

    local path = GetResourcePath(resource)
    if type(path) ~= 'string' or path == '' then
        print('crash_restore: could not write snapshots.json')
        return
    end

    local tmp = path .. '/' .. SNAPSHOT_FILE .. '.tmp'
    local final = path .. '/' .. SNAPSHOT_FILE
    local file = io.open(tmp, 'w')
    if not file then
        print('crash_restore: could not write snapshots.json')
        return
    end
    file:write(encoded)
    file:close()
    os.remove(final)
    if not os.rename(tmp, final) then
        print('crash_restore: could not write snapshots.json')
    end
end

local function rgb(value)
    if type(value) ~= 'table' then return nil end
    local r = intIn(value.r or value[1], 0, 255)
    local g = intIn(value.g or value[2], 0, 255)
    local b = intIn(value.b or value[3], 0, 255)
    if not r or not g or not b then return nil end
    return { r = r, g = g, b = b }
end

local function sanitizeVehicle(value, fallbackX, fallbackY, fallbackZ, fallbackHeading)
    if type(value) ~= 'table' then return nil end

    local model = hash(value.model)
    if not model then return nil end

    local x = tonumber(value.x) or fallbackX
    local y = tonumber(value.y) or fallbackY
    local z = tonumber(value.z) or fallbackZ
    if not finite(x) or not finite(y) or not finite(z)
        or math.abs(x) > 20000 or math.abs(y) > 20000 or z < -2000 or z > 8000 then
        x, y, z = fallbackX, fallbackY, fallbackZ
    end

    local heading = tonumber(value.heading) or fallbackHeading
    if not finite(heading) then heading = fallbackHeading end
    heading = heading % 360.0

    local plate = value.plate
    if type(plate) ~= 'string' then
        plate = ''
    else
        plate = plate:sub(1, 8)
    end

    local mods = {}
    local seenMods = {}
    if type(value.mods) == 'table' then
        for _, mod in ipairs(value.mods) do
            if type(mod) == 'table' then
                local id = intIn(mod.id, 0, 49)
                local index = intIn(mod.mod, 0, 500)
                if id and index and not seenMods[id] then
                    seenMods[id] = true
                    mods[#mods + 1] = {
                        id = id,
                        mod = index,
                        variation = mod.variation == true,
                    }
                end
            end
        end
    end

    local extras = {}
    local seenExtras = {}
    if type(value.extras) == 'table' then
        for _, extra in ipairs(value.extras) do
            if type(extra) == 'table' then
                local id = intIn(extra.id, 0, 20)
                if id and not seenExtras[id] then
                    seenExtras[id] = true
                    extras[#extras + 1] = {
                        id = id,
                        on = extra.on == true,
                    }
                end
            end
        end
    end

    local neon = nil
    if type(value.neon) == 'table' then
        neon = {
            value.neon[1] == true,
            value.neon[2] == true,
            value.neon[3] == true,
            value.neon[4] == true,
        }
    end

    return {
        model = model,
        x = x,
        y = y,
        z = z,
        heading = heading,
        plate = plate,
        plateIndex = intIn(value.plateIndex or 0, 0, 20) or 0,
        primary = intIn(value.primary or 0, 0, 255) or 0,
        secondary = intIn(value.secondary or 0, 0, 255) or 0,
        pearl = intIn(value.pearl or 0, 0, 255) or 0,
        wheelColor = intIn(value.wheelColor or 0, 0, 255) or 0,
        paintType1 = intIn(value.paintType1 or 0, 0, 10) or 0,
        paintType2 = intIn(value.paintType2 or 0, 0, 10) or 0,
        customPrimary = rgb(value.customPrimary),
        customSecondary = rgb(value.customSecondary),
        wheelType = intIn(value.wheelType or 0, 0, 20) or 0,
        windowTint = intIn(value.windowTint or 0, -1, 6) or 0,
        neon = neon,
        neonColor = rgb(value.neonColor),
        tyreSmoke = rgb(value.tyreSmoke),
        tyreSmokeOn = value.tyreSmokeOn == true,
        turbo = value.turbo == true,
        xenon = value.xenon == true,
        xenonColor = intIn(value.xenonColor or -1, -1, 20),
        livery = intIn(value.livery or -1, -1, 200),
        roofLivery = intIn(value.roofLivery or -1, -1, 200),
        interior = intIn(value.interior or 0, 0, 255),
        dashboard = intIn(value.dashboard or 0, 0, 255),
        mods = mods,
        extras = extras,
    }
end

local function unitFloat(n)
    n = tonumber(n)
    if not finite(n) then return nil end
    if n < 0.0 then return 0.0 end
    if n > 1.0 then return 1.0 end
    return n
end

local function faceFloat(n)
    n = tonumber(n)
    if not finite(n) then return 0.0 end
    if n < -1.0 then return -1.0 end
    if n > 1.0 then return 1.0 end
    return n
end

local function sanitizeHeadBlend(value)
    if type(value) ~= 'table' then return nil end
    local shapeFirst = intIn(value.shapeFirst, 0, 45)
    local shapeSecond = intIn(value.shapeSecond, 0, 45)
    local shapeThird = intIn(value.shapeThird or 0, 0, 45)
    local skinFirst = intIn(value.skinFirst, 0, 45)
    local skinSecond = intIn(value.skinSecond, 0, 45)
    local skinThird = intIn(value.skinThird or 0, 0, 45)
    local shapeMix = unitFloat(value.shapeMix)
    local skinMix = unitFloat(value.skinMix)
    local thirdMix = unitFloat(value.thirdMix or 0)
    if not shapeFirst or not shapeSecond or not shapeThird
        or not skinFirst or not skinSecond or not skinThird
        or not shapeMix or not skinMix or not thirdMix then
        return nil
    end
    return {
        shapeFirst = shapeFirst,
        shapeSecond = shapeSecond,
        shapeThird = shapeThird,
        skinFirst = skinFirst,
        skinSecond = skinSecond,
        skinThird = skinThird,
        shapeMix = shapeMix,
        skinMix = skinMix,
        thirdMix = thirdMix,
    }
end

local function sanitizeFeatures(value)
    if type(value) ~= 'table' then return nil end
    local out = {}
    for i = 1, 20 do
        out[i] = faceFloat(value[i])
    end
    return out
end

local function sanitizeOverlays(value)
    if type(value) ~= 'table' then return nil end
    local out = {}
    local seen = {}
    for _, ov in ipairs(value) do
        if type(ov) == 'table' then
            local id = intIn(ov.id, 0, 12)
            if id and not seen[id] then
                seen[id] = true
                out[#out + 1] = {
                    id = id,
                    style = intIn(ov.style or 0, 0, 255) or 0,
                    opacity = unitFloat(ov.opacity or 0) or 0.0,
                    color = intIn(ov.color or 0, 0, 63) or 0,
                    secondColor = intIn(ov.secondColor or 0, 0, 63) or 0,
                    colorType = intIn(ov.colorType or 0, 0, 2) or 0,
                }
            end
        end
    end
    if #out == 0 then return nil end
    return out
end

local function sanitizeHair(value)
    if type(value) ~= 'table' then return nil end
    local style = intIn(value.style, 0, 2000)
    local texture = intIn(value.texture or 0, 0, 2000) or 0
    local color = intIn(value.color, 0, 63)
    local highlight = intIn(value.highlight, 0, 63)
    if not style or not color or not highlight then return nil end
    return {
        style = style,
        texture = texture,
        color = color,
        highlight = highlight,
    }
end

local function sanitize(data)
    if type(data) ~= 'table' then return nil end

    local model = hash(data.model)
    if not model then return nil end

    local coords = data.coords
    if type(coords) ~= 'table' then return nil end
    local x, y, z = tonumber(coords.x), tonumber(coords.y), tonumber(coords.z)
    if not finite(x) or not finite(y) or not finite(z) then return nil end
    if math.abs(x) > 20000 or math.abs(y) > 20000 or z < -2000 or z > 8000 then return nil end

    local heading = tonumber(data.heading) or 0.0
    if not finite(heading) then heading = 0.0 end
    heading = heading % 360.0

    local components = {}
    local seenComponents = {}
    if type(data.components) == 'table' then
        for _, comp in ipairs(data.components) do
            if type(comp) == 'table' then
                local id = intIn(comp.id, 0, 11)
                local drawable = intIn(comp.drawable, 0, 2000)
                local texture = intIn(comp.texture, 0, 2000) or 0
                local palette = intIn(comp.palette or 0, 0, 10) or 0
                if id and drawable and not seenComponents[id] then
                    seenComponents[id] = true
                    components[#components + 1] = {
                        id = id,
                        drawable = drawable,
                        texture = texture,
                        palette = palette,
                    }
                end
            end
        end
    end

    local props = {}
    local seenProps = {}
    if type(data.props) == 'table' then
        for _, prop in ipairs(data.props) do
            if type(prop) == 'table' then
                local id = intIn(prop.id, 0, 7)
                local drawable = intIn(prop.drawable, -1, 2000)
                local texture = intIn(prop.texture or 0, 0, 2000) or 0
                if id and drawable and not seenProps[id] then
                    seenProps[id] = true
                    props[#props + 1] = {
                        id = id,
                        drawable = drawable,
                        texture = texture,
                    }
                end
            end
        end
    end

    local weapons = {}
    if type(data.weapons) == 'table' then
        for _, weapon in ipairs(data.weapons) do
            if #weapons >= 64 then break end
            if type(weapon) == 'table' then
                local weaponHash = hash(weapon.hash)
                local ammo = intIn(weapon.ammo or 0, 0, 250000)
                local tint = intIn(weapon.tint or 0, 0, 31) or 0
                if weaponHash and ammo then
                    local comps = {}
                    if type(weapon.components) == 'table' then
                        for _, componentHash in ipairs(weapon.components) do
                            if #comps >= 16 then break end
                            local cleaned = hash(componentHash)
                            if cleaned then
                                comps[#comps + 1] = cleaned
                            end
                        end
                    end
                    weapons[#weapons + 1] = {
                        hash = weaponHash,
                        ammo = ammo,
                        tint = tint,
                        components = comps,
                    }
                end
            end
        end
    end

    local selected = nil
    if data.selected ~= nil then
        selected = hash(data.selected)
    end

    local radio = nil
    if data.radio ~= nil then
        radio = intIn(data.radio, 1, 99999)
    end

    local eyeColor = nil
    if data.eyeColor ~= nil then
        eyeColor = intIn(data.eyeColor, 0, 31)
    end

    return {
        model = model,
        coords = { x = x, y = y, z = z },
        heading = heading,
        components = components,
        props = props,
        headBlend = sanitizeHeadBlend(data.headBlend),
        faceFeatures = sanitizeFeatures(data.faceFeatures),
        overlays = sanitizeOverlays(data.overlays),
        hair = sanitizeHair(data.hair),
        eyeColor = eyeColor,
        weapons = weapons,
        selected = selected,
        radio = radio,
        vehicle = sanitizeVehicle(data.vehicle, x, y, z, heading),
    }
end

local function tooSoon(src, kind)
    local now = os.time()
    local previous = lastSaveAt[src]
    local gap = kind == 'disconnect' and MIN_DISCONNECT or MIN_INTERVAL
    if previous and (now - previous) < gap then
        return true
    end
    lastSaveAt[src] = now
    return false
end

local function beginSession(src, license, now)
    if greeted[src] then return end
    greeted[src] = true

    local snap = snapshots[license]
    if isFresh(snap, now) then
        graceUntil[license] = now + GRACE_SECONDS
        return
    end

    if snap then
        snapshots[license] = nil
        persistSnapshots()
    end
    graceUntil[license] = nil
end

local function storeSnapshot(src, payload, kind)
    if type(src) ~= 'number' or src <= 0 then return end
    if not GetPlayerName(src) then return end

    local license = getLicense(src)
    if not license then return end

    local now = os.time()
    local existing = snapshots[license]
    if existing and not isFresh(existing, now) then
        snapshots[license] = nil
        persistSnapshots()
    end

    -- Arm the rejoin hold on the first contact, even if the hello event was early.
    -- While the hold is up, spawn-in autosaves cannot replace the crash snapshot.
    beginSession(src, license, now)
    if graceUntil[license] and now < graceUntil[license] then
        return
    end

    if tooSoon(src, kind) then return end

    local cleaned = sanitize(payload)
    if not cleaned then return end

    snapshots[license] = {
        savedAt = now,
        data = cleaned,
    }
    persistSnapshots()
end

RegisterNetEvent('crash_restore:hello', function()
    local src = source
    if type(src) ~= 'number' or src <= 0 then return end
    if not GetPlayerName(src) then return end

    local license = getLicense(src)
    if not license then return end

    beginSession(src, license, os.time())
end)

RegisterNetEvent('crash_restore:save', function(payload, kind)
    if kind ~= 'disconnect' then kind = 'interval' end
    storeSnapshot(source, payload, kind)
end)

local function pushRestore(src)
    if type(src) ~= 'number' or src <= 0 then return end

    local license = getLicense(src)
    local snap = license and snapshots[license] or nil
    local now = os.time()

    if snap and not isFresh(snap, now) then
        snapshots[license] = nil
        persistSnapshots()
        snap = nil
    end

    if not snap then
        TriggerClientEvent('crash_restore:none', src)
        return
    end

    TriggerClientEvent('crash_restore:apply', src, snap.data)
end

RegisterNetEvent('crash_restore:request', function()
    pushRestore(source)
end)

RegisterCommand('restore', function(src)
    if src == 0 then
        print('crash_restore: /restore is a player command')
        return
    end
    pushRestore(src)
end, false)

-- Chat drops a no-argument command unless the player types a trailing space.
-- /restore and the word restore still restore, with nothing after the word.
local function isRestoreChat(message)
    if type(message) ~= 'string' then return false end
    local text = message:match('^%s*(.-)%s*$')
    if not text then return false end
    text = text:lower()
    return text == '/restore' or text == 'restore'
end

AddEventHandler('chatMessage', function(src, _author, message)
    if not isRestoreChat(message) then return end
    CancelEvent()
    if type(src) == 'number' and src > 0 then
        pushRestore(src)
    end
end)

AddEventHandler('playerDropped', function()
    -- The license snapshot stays. This is the copy /restore reads after they rejoin.
    greeted[source] = nil
    lastSaveAt[source] = nil
end)

local function loadSnapshots()
    local raw = LoadResourceFile(GetCurrentResourceName(), SNAPSHOT_FILE)
    if type(raw) ~= 'string' or raw == '' then
        local path = GetResourcePath(GetCurrentResourceName())
        if type(path) == 'string' and path ~= '' then
            local file = io.open(path .. '/' .. SNAPSHOT_FILE, 'r')
            if file then
                raw = file:read('*a')
                file:close()
            end
        end
    end
    if type(raw) ~= 'string' or raw == '' then
        print('crash_restore: no snapshot file yet')
        return
    end

    local ok, decoded = pcall(json.decode, raw)
    if not ok or type(decoded) ~= 'table' then
        print('crash_restore: snapshot file unreadable')
        return
    end

    local now = os.time()
    local loaded = 0
    for license, snap in pairs(decoded) do
        if type(license) == 'string' and type(snap) == 'table' and type(snap.savedAt) == 'number' and type(snap.data) == 'table' and isFresh(snap, now) then
            local cleaned = sanitize(snap.data)
            if cleaned then
                snapshots[license] = {
                    savedAt = snap.savedAt,
                    data = cleaned,
                }
                loaded = loaded + 1
            end
        end
    end
    print(('crash_restore: loaded %d snapshot(s)'):format(loaded))
end


loadSnapshots()
print('crash_restore: started')
