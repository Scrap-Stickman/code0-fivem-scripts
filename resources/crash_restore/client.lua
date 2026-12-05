-- crash_restore | CODE 0
-- Collects a snapshot every 30s and once more on disconnect. /restore applies it.

local INTERVAL_MS = 30000

local WEAPON_NAMES = {
    'WEAPON_DAGGER', 'WEAPON_BAT', 'WEAPON_BOTTLE', 'WEAPON_CROWBAR', 'WEAPON_FLASHLIGHT',
    'WEAPON_GOLFCLUB', 'WEAPON_HAMMER', 'WEAPON_HATCHET', 'WEAPON_KNUCKLE', 'WEAPON_KNIFE',
    'WEAPON_MACHETE', 'WEAPON_SWITCHBLADE', 'WEAPON_NIGHTSTICK', 'WEAPON_WRENCH', 'WEAPON_BATTLEAXE',
    'WEAPON_POOLCUE', 'WEAPON_STONE_HATCHET', 'WEAPON_CANDYCANE', 'WEAPON_STUNROD',
    'WEAPON_PISTOL', 'WEAPON_PISTOL_MK2', 'WEAPON_COMBATPISTOL', 'WEAPON_APPISTOL', 'WEAPON_STUNGUN',
    'WEAPON_PISTOL50', 'WEAPON_SNSPISTOL', 'WEAPON_SNSPISTOL_MK2', 'WEAPON_HEAVYPISTOL',
    'WEAPON_VINTAGEPISTOL', 'WEAPON_FLAREGUN', 'WEAPON_MARKSMANPISTOL', 'WEAPON_REVOLVER',
    'WEAPON_REVOLVER_MK2', 'WEAPON_DOUBLEACTION', 'WEAPON_RAYPISTOL', 'WEAPON_CERAMICPISTOL',
    'WEAPON_NAVYREVOLVER', 'WEAPON_GADGETPISTOL', 'WEAPON_STUNGUN_MP', 'WEAPON_PISTOLXM3',
    'WEAPON_MICROSMG', 'WEAPON_SMG', 'WEAPON_SMG_MK2', 'WEAPON_ASSAULTSMG', 'WEAPON_COMBATPDW',
    'WEAPON_MACHINEPISTOL', 'WEAPON_MINISMG', 'WEAPON_RAYCARBINE', 'WEAPON_TECPISTOL',
    'WEAPON_PUMPSHOTGUN', 'WEAPON_PUMPSHOTGUN_MK2', 'WEAPON_SAWNOFFSHOTGUN', 'WEAPON_ASSAULTSHOTGUN',
    'WEAPON_BULLPUPSHOTGUN', 'WEAPON_MUSKET', 'WEAPON_HEAVYSHOTGUN', 'WEAPON_DBSHOTGUN',
    'WEAPON_AUTOSHOTGUN', 'WEAPON_COMBATSHOTGUN',
    'WEAPON_ASSAULTRIFLE', 'WEAPON_ASSAULTRIFLE_MK2', 'WEAPON_CARBINERIFLE', 'WEAPON_CARBINERIFLE_MK2',
    'WEAPON_ADVANCEDRIFLE', 'WEAPON_SPECIALCARBINE', 'WEAPON_SPECIALCARBINE_MK2', 'WEAPON_BULLPUPRIFLE',
    'WEAPON_BULLPUPRIFLE_MK2', 'WEAPON_COMPACTRIFLE', 'WEAPON_MILITARYRIFLE', 'WEAPON_HEAVYRIFLE',
    'WEAPON_TACTICALRIFLE', 'WEAPON_BATTLERIFLE',
    'WEAPON_MG', 'WEAPON_COMBATMG', 'WEAPON_COMBATMG_MK2', 'WEAPON_GUSENBERG',
    'WEAPON_SNIPERRIFLE', 'WEAPON_HEAVYSNIPER', 'WEAPON_HEAVYSNIPER_MK2', 'WEAPON_MARKSMANRIFLE',
    'WEAPON_MARKSMANRIFLE_MK2', 'WEAPON_PRECISIONRIFLE',
    'WEAPON_RPG', 'WEAPON_GRENADELAUNCHER', 'WEAPON_GRENADELAUNCHER_SMOKE', 'WEAPON_MINIGUN',
    'WEAPON_FIREWORK', 'WEAPON_RAILGUN', 'WEAPON_HOMINGLAUNCHER', 'WEAPON_COMPACTLAUNCHER',
    'WEAPON_RAYMINIGUN', 'WEAPON_EMPLAUNCHER', 'WEAPON_RAILGUNXM3',
    'WEAPON_GRENADE', 'WEAPON_BZGAS', 'WEAPON_MOLOTOV', 'WEAPON_STICKYBOMB', 'WEAPON_PROXMINE',
    'WEAPON_SNOWBALL', 'WEAPON_PIPEBOMB', 'WEAPON_BALL', 'WEAPON_SMOKEGRENADE', 'WEAPON_FLARE',
    'WEAPON_ACIDPACKAGE',
    'WEAPON_PETROLCAN', 'WEAPON_FIREEXTINGUISHER', 'WEAPON_HAZARDCAN', 'WEAPON_FERTILIZERCAN',
    'WEAPON_PARACHUTE',
}

local COMPONENT_NAMES = {
    'COMPONENT_PISTOL_CLIP_01', 'COMPONENT_PISTOL_CLIP_02',
    'COMPONENT_PISTOL_MK2_CLIP_01', 'COMPONENT_PISTOL_MK2_CLIP_02',
    'COMPONENT_COMBATPISTOL_CLIP_01', 'COMPONENT_COMBATPISTOL_CLIP_02',
    'COMPONENT_APPISTOL_CLIP_01', 'COMPONENT_APPISTOL_CLIP_02',
    'COMPONENT_PISTOL50_CLIP_01', 'COMPONENT_PISTOL50_CLIP_02',
    'COMPONENT_SNSPISTOL_CLIP_01', 'COMPONENT_SNSPISTOL_CLIP_02',
    'COMPONENT_SNSPISTOL_MK2_CLIP_01', 'COMPONENT_SNSPISTOL_MK2_CLIP_02',
    'COMPONENT_HEAVYPISTOL_CLIP_01', 'COMPONENT_HEAVYPISTOL_CLIP_02',
    'COMPONENT_VINTAGEPISTOL_CLIP_01', 'COMPONENT_VINTAGEPISTOL_CLIP_02',
    'COMPONENT_CERAMICPISTOL_CLIP_01', 'COMPONENT_CERAMICPISTOL_CLIP_02',
    'COMPONENT_REVOLVER_CLIP_01', 'COMPONENT_REVOLVER_MK2_CLIP_01',
    'COMPONENT_MACHINEPISTOL_CLIP_01', 'COMPONENT_MACHINEPISTOL_CLIP_02', 'COMPONENT_MACHINEPISTOL_CLIP_03',
    'COMPONENT_MICROSMG_CLIP_01', 'COMPONENT_MICROSMG_CLIP_02',
    'COMPONENT_SMG_CLIP_01', 'COMPONENT_SMG_CLIP_02', 'COMPONENT_SMG_CLIP_03',
    'COMPONENT_SMG_MK2_CLIP_01', 'COMPONENT_SMG_MK2_CLIP_02',
    'COMPONENT_ASSAULTSMG_CLIP_01', 'COMPONENT_ASSAULTSMG_CLIP_02',
    'COMPONENT_COMBATPDW_CLIP_01', 'COMPONENT_COMBATPDW_CLIP_02', 'COMPONENT_COMBATPDW_CLIP_03',
    'COMPONENT_MINISMG_CLIP_01', 'COMPONENT_MINISMG_CLIP_02',
    'COMPONENT_TECPISTOL_CLIP_01', 'COMPONENT_TECPISTOL_CLIP_02',
    'COMPONENT_PUMPSHOTGUN_CLIP_01',
    'COMPONENT_PUMPSHOTGUN_MK2_CLIP_01', 'COMPONENT_PUMPSHOTGUN_MK2_CLIP_02', 'COMPONENT_PUMPSHOTGUN_MK2_CLIP_INCENDIARY',
    'COMPONENT_SAWNOFFSHOTGUN_CLIP_01',
    'COMPONENT_ASSAULTSHOTGUN_CLIP_01', 'COMPONENT_ASSAULTSHOTGUN_CLIP_02',
    'COMPONENT_HEAVYSHOTGUN_CLIP_01', 'COMPONENT_HEAVYSHOTGUN_CLIP_02', 'COMPONENT_HEAVYSHOTGUN_CLIP_03',
    'COMPONENT_BULLPUPSHOTGUN_CLIP_01',
    'COMPONENT_ASSAULTRIFLE_CLIP_01', 'COMPONENT_ASSAULTRIFLE_CLIP_02', 'COMPONENT_ASSAULTRIFLE_CLIP_03',
    'COMPONENT_ASSAULTRIFLE_MK2_CLIP_01', 'COMPONENT_ASSAULTRIFLE_MK2_CLIP_02',
    'COMPONENT_CARBINERIFLE_CLIP_01', 'COMPONENT_CARBINERIFLE_CLIP_02', 'COMPONENT_CARBINERIFLE_CLIP_03',
    'COMPONENT_CARBINERIFLE_MK2_CLIP_01', 'COMPONENT_CARBINERIFLE_MK2_CLIP_02',
    'COMPONENT_ADVANCEDRIFLE_CLIP_01', 'COMPONENT_ADVANCEDRIFLE_CLIP_02',
    'COMPONENT_SPECIALCARBINE_CLIP_01', 'COMPONENT_SPECIALCARBINE_CLIP_02', 'COMPONENT_SPECIALCARBINE_CLIP_03',
    'COMPONENT_SPECIALCARBINE_MK2_CLIP_01', 'COMPONENT_SPECIALCARBINE_MK2_CLIP_02',
    'COMPONENT_BULLPUPRIFLE_CLIP_01', 'COMPONENT_BULLPUPRIFLE_CLIP_02',
    'COMPONENT_BULLPUPRIFLE_MK2_CLIP_01', 'COMPONENT_BULLPUPRIFLE_MK2_CLIP_02',
    'COMPONENT_COMPACTRIFLE_CLIP_01', 'COMPONENT_COMPACTRIFLE_CLIP_02', 'COMPONENT_COMPACTRIFLE_CLIP_03',
    'COMPONENT_MILITARYRIFLE_CLIP_01', 'COMPONENT_MILITARYRIFLE_CLIP_02',
    'COMPONENT_HEAVYRIFLE_CLIP_01', 'COMPONENT_HEAVYRIFLE_CLIP_02',
    'COMPONENT_TACTICALRIFLE_CLIP_01', 'COMPONENT_TACTICALRIFLE_CLIP_02',
    'COMPONENT_BATTLERIFLE_CLIP_01', 'COMPONENT_BATTLERIFLE_CLIP_02',
    'COMPONENT_MG_CLIP_01', 'COMPONENT_MG_CLIP_02',
    'COMPONENT_COMBATMG_CLIP_01', 'COMPONENT_COMBATMG_CLIP_02',
    'COMPONENT_COMBATMG_MK2_CLIP_01', 'COMPONENT_COMBATMG_MK2_CLIP_02',
    'COMPONENT_GUSENBERG_CLIP_01', 'COMPONENT_GUSENBERG_CLIP_02',
    'COMPONENT_SNIPERRIFLE_CLIP_01',
    'COMPONENT_HEAVYSNIPER_CLIP_01',
    'COMPONENT_HEAVYSNIPER_MK2_CLIP_01', 'COMPONENT_HEAVYSNIPER_MK2_CLIP_02',
    'COMPONENT_MARKSMANRIFLE_CLIP_01', 'COMPONENT_MARKSMANRIFLE_CLIP_02',
    'COMPONENT_MARKSMANRIFLE_MK2_CLIP_01', 'COMPONENT_MARKSMANRIFLE_MK2_CLIP_02',
    'COMPONENT_AT_PI_FLSH', 'COMPONENT_AT_PI_FLSH_02', 'COMPONENT_AT_PI_FLSH_03',
    'COMPONENT_AT_AR_FLSH',
    'COMPONENT_AT_PI_SUPP', 'COMPONENT_AT_PI_SUPP_02',
    'COMPONENT_AT_AR_SUPP', 'COMPONENT_AT_AR_SUPP_02',
    'COMPONENT_AT_SR_SUPP', 'COMPONENT_AT_SR_SUPP_03',
    'COMPONENT_AT_AR_AFGRIP', 'COMPONENT_AT_AR_AFGRIP_02',
    'COMPONENT_AT_SCOPE_MACRO', 'COMPONENT_AT_SCOPE_MACRO_02', 'COMPONENT_AT_SCOPE_MACRO_MK2',
    'COMPONENT_AT_SCOPE_SMALL', 'COMPONENT_AT_SCOPE_SMALL_02', 'COMPONENT_AT_SCOPE_SMALL_MK2',
    'COMPONENT_AT_SCOPE_MEDIUM', 'COMPONENT_AT_SCOPE_MEDIUM_MK2',
    'COMPONENT_AT_SCOPE_LARGE', 'COMPONENT_AT_SCOPE_LARGE_MK2',
    'COMPONENT_AT_SCOPE_LARGE_FIXED_ZOOM', 'COMPONENT_AT_SCOPE_LARGE_FIXED_ZOOM_MK2',
    'COMPONENT_AT_SCOPE_MAX', 'COMPONENT_AT_SCOPE_NV', 'COMPONENT_AT_SCOPE_THERMAL',
    'COMPONENT_AT_SIGHTS', 'COMPONENT_AT_SIGHTS_SMG',
    'COMPONENT_AT_PI_RAIL', 'COMPONENT_AT_PI_RAIL_02',
    'COMPONENT_AT_PI_COMP', 'COMPONENT_AT_PI_COMP_02', 'COMPONENT_AT_PI_COMP_03',
    'COMPONENT_AT_MUZZLE_01', 'COMPONENT_AT_MUZZLE_02', 'COMPONENT_AT_MUZZLE_03',
    'COMPONENT_AT_MUZZLE_04', 'COMPONENT_AT_MUZZLE_05', 'COMPONENT_AT_MUZZLE_06',
    'COMPONENT_AT_MUZZLE_07', 'COMPONENT_AT_MUZZLE_08', 'COMPONENT_AT_MUZZLE_09',
    'COMPONENT_AT_AR_BARREL_01', 'COMPONENT_AT_AR_BARREL_02',
    'COMPONENT_AT_BP_BARREL_01', 'COMPONENT_AT_BP_BARREL_02',
    'COMPONENT_AT_CR_BARREL_01', 'COMPONENT_AT_CR_BARREL_02',
    'COMPONENT_AT_MG_BARREL_01', 'COMPONENT_AT_MG_BARREL_02',
    'COMPONENT_AT_MRFL_BARREL_01', 'COMPONENT_AT_MRFL_BARREL_02',
    'COMPONENT_AT_SB_BARREL_01', 'COMPONENT_AT_SB_BARREL_02',
    'COMPONENT_AT_SC_BARREL_01', 'COMPONENT_AT_SC_BARREL_02',
    'COMPONENT_AT_SR_BARREL_01', 'COMPONENT_AT_SR_BARREL_02',
    'COMPONENT_PISTOL_VARMOD_LUXE', 'COMPONENT_COMBATPISTOL_VARMOD_LOWRIDER',
    'COMPONENT_APPISTOL_VARMOD_LUXE', 'COMPONENT_PISTOL50_VARMOD_LUXE',
    'COMPONENT_HEAVYPISTOL_VARMOD_LUXE', 'COMPONENT_SNSPISTOL_VARMOD_LOWRIDER',
    'COMPONENT_MICROSMG_VARMOD_LUXE', 'COMPONENT_SMG_VARMOD_LUXE',
    'COMPONENT_ASSAULTRIFLE_VARMOD_LUXE', 'COMPONENT_CARBINERIFLE_VARMOD_LUXE',
    'COMPONENT_ADVANCEDRIFLE_VARMOD_LUXE', 'COMPONENT_SPECIALCARBINE_VARMOD_LOWRIDER',
    'COMPONENT_BULLPUPRIFLE_VARMOD_LOW', 'COMPONENT_MG_VARMOD_LOWRIDER',
    'COMPONENT_COMBATMG_VARMOD_LOWRIDER', 'COMPONENT_SNIPERRIFLE_VARMOD_LUXE',
    'COMPONENT_PUMPSHOTGUN_VARMOD_LOWRIDER', 'COMPONENT_SAWNOFFSHOTGUN_VARMOD_LUXE',
    'COMPONENT_MARKSMANRIFLE_VARMOD_LUXE',
}

local CAMO_WEAPONS = {
    'PISTOL_MK2', 'SMG_MK2', 'PUMPSHOTGUN_MK2', 'ASSAULTRIFLE_MK2', 'CARBINERIFLE_MK2',
    'SPECIALCARBINE_MK2', 'BULLPUPRIFLE_MK2', 'COMBATMG_MK2', 'HEAVYSNIPER_MK2',
    'MARKSMANRIFLE_MK2', 'SNSPISTOL_MK2', 'REVOLVER_MK2',
}

local weaponHashes = {}
local componentHashes = {}

local function buildHashLists()
    for i = 1, #WEAPON_NAMES do
        weaponHashes[i] = joaat(WEAPON_NAMES[i])
    end

    for i = 1, #COMPONENT_NAMES do
        componentHashes[#componentHashes + 1] = joaat(COMPONENT_NAMES[i])
    end

    for i = 1, #CAMO_WEAPONS do
        local name = CAMO_WEAPONS[i]
        componentHashes[#componentHashes + 1] = joaat(('COMPONENT_%s_CAMO'):format(name))
        componentHashes[#componentHashes + 1] = joaat(('COMPONENT_%s_CAMO_IND_01'):format(name))
        for n = 2, 10 do
            componentHashes[#componentHashes + 1] = joaat(('COMPONENT_%s_CAMO_%02d'):format(name, n))
        end
    end
end

buildHashLists()

local function flag(value)
    return value == true or value == 1
end

local FREEMODE_MALE = joaat('mp_m_freemode_01')
local FREEMODE_FEMALE = joaat('mp_f_freemode_01')

local function isFreemodeModel(model)
    return model == FREEMODE_MALE or model == FREEMODE_FEMALE
end

local function clamp(n, lo, hi, fallback)
    n = tonumber(n)
    if n == nil or n ~= n or n == math.huge or n == -math.huge then
        return fallback
    end
    if n < lo then return lo end
    if n > hi then return hi end
    return n
end

-- First return is sometimes a boolean, sometimes shapeFirst. Accept both.
local function collectHeadBlend(ped)
    local ok, blend = pcall(function()
        local rets = { Citizen.InvokeNative(
            0x2746BD9D88C5C5D0, ped,
            Citizen.PointerValueIntInitialized(0),
            Citizen.PointerValueIntInitialized(0),
            Citizen.PointerValueIntInitialized(0),
            Citizen.PointerValueIntInitialized(0),
            Citizen.PointerValueIntInitialized(0),
            Citizen.PointerValueIntInitialized(0),
            Citizen.PointerValueFloatInitialized(0),
            Citizen.PointerValueFloatInitialized(0),
            Citizen.PointerValueFloatInitialized(0)
        ) }
        local base = 1
        if type(rets[1]) == 'boolean' then
            if rets[1] == false then return nil end
            base = 2
        end

        local function id(v)
            v = tonumber(v)
            if not v then return nil end
            v = math.floor(v)
            if v < 0 or v > 45 then return nil end
            return v
        end

        local shapeFirst = id(rets[base])
        local shapeSecond = id(rets[base + 1])
        local shapeThird = id(rets[base + 2] or 0)
        local skinFirst = id(rets[base + 3])
        local skinSecond = id(rets[base + 4])
        local skinThird = id(rets[base + 5] or 0)
        if not shapeFirst or not shapeSecond or not shapeThird
            or not skinFirst or not skinSecond or not skinThird then
            return nil
        end

        return {
            shapeFirst = shapeFirst,
            shapeSecond = shapeSecond,
            shapeThird = shapeThird,
            skinFirst = skinFirst,
            skinSecond = skinSecond,
            skinThird = skinThird,
            shapeMix = clamp(rets[base + 6], 0.0, 1.0, 0.0),
            skinMix = clamp(rets[base + 7], 0.0, 1.0, 0.0),
            thirdMix = clamp(rets[base + 8], 0.0, 1.0, 0.0),
        }
    end)
    if not ok then return nil end
    return blend
end

local function collectFaceFeatures(ped)
    local features = {}
    for i = 0, 19 do
        local scale = 0.0
        local ok, value = pcall(GetPedFaceFeature, ped, i)
        if ok then
            scale = clamp(value, -1.0, 1.0, 0.0)
        end
        features[#features + 1] = scale
    end
    return features
end

local function collectOverlays(ped)
    local overlays = {}
    for id = 0, 12 do
        local ok, retval, overlayValue, colourType, firstColour, secondColour, overlayOpacity = pcall(GetPedHeadOverlayData, ped, id)
        local style, opacity, color, second, colorType = 0, 0.0, 0, 0, 0
        if ok and retval then
            style = math.floor(tonumber(overlayValue) or 255)
            if style < 0 or style == 255 or style > 255 then
                style = 0
                opacity = 0.0
            else
                opacity = clamp(overlayOpacity, 0.0, 1.0, 0.0)
            end
            color = math.floor(clamp(firstColour, 0, 63, 0))
            second = math.floor(clamp(secondColour, 0, 63, 0))
            colorType = math.floor(clamp(colourType, 0, 2, 0))
            -- Beard, eyebrows, chest hair use hair colors. Makeup, blush, lipstick use makeup colors.
            if colorType == 0 and style > 0 then
                if id == 1 or id == 2 or id == 10 then
                    colorType = 1
                elseif id == 4 or id == 5 or id == 8 then
                    colorType = 2
                end
            end
        end
        overlays[#overlays + 1] = {
            id = id,
            style = style,
            opacity = opacity,
            color = color,
            secondColor = second,
            colorType = colorType,
        }
    end
    return overlays
end

local function collectHair(ped)
    local color, highlight = 0, 0
    pcall(function()
        color = GetPedHairColor(ped)
        highlight = GetPedHairHighlightColor(ped)
    end)
    return {
        style = GetPedDrawableVariation(ped, 2),
        texture = GetPedTextureVariation(ped, 2),
        color = math.floor(clamp(color, 0, 63, 0)),
        highlight = math.floor(clamp(highlight, 0, 63, 0)),
    }
end

local function collectEyeColor(ped)
    local eye = 0
    local ok, value = pcall(GetPedEyeColor, ped)
    if ok then
        eye = math.floor(clamp(value, 0, 31, 0))
    end
    return eye
end

local function waitForHeadBlend(ped)
    if type(HasPedHeadBlendFinished) ~= 'function' then
        Wait(50)
        return
    end
    local deadline = GetGameTimer() + 1000
    while GetGameTimer() < deadline do
        local ok, done = pcall(HasPedHeadBlendFinished, ped)
        if not ok or done then break end
        Wait(0)
    end
end

local function applyHeadBlend(ped, blend)
    SetPedHeadBlendData(
        ped,
        blend.shapeFirst, blend.shapeSecond, blend.shapeThird or 0,
        blend.skinFirst, blend.skinSecond, blend.skinThird or 0,
        (blend.shapeMix or 0.0) + 0.0,
        (blend.skinMix or 0.0) + 0.0,
        (blend.thirdMix or 0.0) + 0.0,
        false
    )
end

-- Parents 0/0 are male faces. A female freemode ped left on that default
-- looks like a male head on a female body.
local function defaultHeadBlend(model)
    if model == FREEMODE_FEMALE then
        return {
            shapeFirst = 45, shapeSecond = 21, shapeThird = 0,
            skinFirst = 21, skinSecond = 45, skinThird = 0,
            shapeMix = 0.5, skinMix = 0.5, thirdMix = 0.0,
        }
    end
    return {
        shapeFirst = 0, shapeSecond = 0, shapeThird = 0,
        skinFirst = 0, skinSecond = 0, skinThird = 0,
        shapeMix = 0.5, skinMix = 0.5, thirdMix = 0.0,
    }
end

local function chat(text, ok)
    TriggerEvent('chat:addMessage', {
        color = ok and { 224, 165, 58 } or { 214, 122, 112 },
        multiline = false,
        args = { 'Restore', text },
    })
end

local function collectWeapons(ped)
    local weapons = {}
    for i = 1, #weaponHashes do
        local weapon = weaponHashes[i]
        if HasPedGotWeapon(ped, weapon, false) then
            local components = {}
            for c = 1, #componentHashes do
                local component = componentHashes[c]
                if HasPedGotWeaponComponent(ped, weapon, component) then
                    components[#components + 1] = component
                end
            end
            local tint = GetPedWeaponTintIndex(ped, weapon)
            weapons[#weapons + 1] = {
                hash = weapon,
                ammo = GetAmmoInPedWeapon(ped, weapon) or 0,
                tint = tint or 0,
                components = components,
            }
        end
    end
    return weapons
end

local function collectVehicle(veh)
    local coords = GetEntityCoords(veh)
    local primary, secondary = GetVehicleColours(veh)
    local pearl, wheelColor = GetVehicleExtraColours(veh)
    local paintType1, _, _ = GetVehicleModColor_1(veh)
    local paintType2, _ = GetVehicleModColor_2(veh)

    local customPrimary, customSecondary
    if GetIsVehiclePrimaryColourCustom(veh) then
        local r, g, b = GetVehicleCustomPrimaryColour(veh)
        customPrimary = { r = r, g = g, b = b }
    end
    if GetIsVehicleSecondaryColourCustom(veh) then
        local r, g, b = GetVehicleCustomSecondaryColour(veh)
        customSecondary = { r = r, g = g, b = b }
    end

    local mods = {}
    for id = 0, 49 do
        local mod = GetVehicleMod(veh, id)
        if mod and mod >= 0 then
            mods[#mods + 1] = {
                id = id,
                mod = mod,
                variation = flag(GetVehicleModVariation(veh, id)),
            }
        end
    end

    local extras = {}
    for id = 0, 20 do
        if DoesExtraExist(veh, id) then
            extras[#extras + 1] = {
                id = id,
                on = flag(IsVehicleExtraTurnedOn(veh, id)),
            }
        end
    end

    local neon = {}
    for i = 0, 3 do
        neon[i + 1] = flag(IsVehicleNeonLightEnabled(veh, i))
    end
    local nr, ng, nb = GetVehicleNeonLightsColour(veh)
    local sr, sg, sb = GetVehicleTyreSmokeColor(veh)

    local xenonColor = GetVehicleXenonLightsColor(veh)
    if type(xenonColor) ~= 'number' then xenonColor = -1 end

    local plate = GetVehicleNumberPlateText(veh) or ''
    plate = plate:gsub('^%s*(.-)%s*$', '%1')

    return {
        model = GetEntityModel(veh),
        x = coords.x,
        y = coords.y,
        z = coords.z,
        heading = GetEntityHeading(veh),
        plate = plate,
        plateIndex = GetVehicleNumberPlateTextIndex(veh) or 0,
        primary = primary or 0,
        secondary = secondary or 0,
        pearl = pearl or 0,
        wheelColor = wheelColor or 0,
        paintType1 = paintType1 or 0,
        paintType2 = paintType2 or 0,
        customPrimary = customPrimary,
        customSecondary = customSecondary,
        wheelType = GetVehicleWheelType(veh) or 0,
        windowTint = GetVehicleWindowTint(veh) or 0,
        neon = neon,
        neonColor = { r = nr or 0, g = ng or 0, b = nb or 0 },
        tyreSmoke = { r = sr or 0, g = sg or 0, b = sb or 0 },
        tyreSmokeOn = flag(IsToggleModOn(veh, 20)),
        turbo = flag(IsToggleModOn(veh, 18)),
        xenon = flag(IsToggleModOn(veh, 22)),
        xenonColor = xenonColor,
        livery = GetVehicleLivery(veh) or -1,
        roofLivery = GetVehicleRoofLivery(veh) or -1,
        interior = GetVehicleInteriorColour(veh) or 0,
        dashboard = GetVehicleDashboardColour(veh) or 0,
        mods = mods,
        extras = extras,
    }
end

local function buildSnapshot()
    local ped = PlayerPedId()
    if ped == 0 or not DoesEntityExist(ped) then return nil end

    local coords = GetEntityCoords(ped)
    local components = {}
    for id = 0, 11 do
        components[#components + 1] = {
            id = id,
            drawable = GetPedDrawableVariation(ped, id),
            texture = GetPedTextureVariation(ped, id),
            palette = GetPedPaletteVariation(ped, id),
        }
    end

    local props = {}
    for id = 0, 7 do
        props[#props + 1] = {
            id = id,
            drawable = GetPedPropIndex(ped, id),
            texture = GetPedPropTextureIndex(ped, id),
        }
    end

    local vehicle = nil
    if IsPedInAnyVehicle(ped, false) then
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and DoesEntityExist(veh) then
            vehicle = collectVehicle(veh)
        end
    end

    local radio = nil
    local channel = LocalPlayer.state.radioChannel
    if type(channel) == 'number' and channel > 0 then
        radio = math.floor(channel)
    end

    local model = GetEntityModel(ped)
    local headBlend, faceFeatures, overlays, hair, eyeColor
    if isFreemodeModel(model) then
        headBlend = collectHeadBlend(ped)
        faceFeatures = collectFaceFeatures(ped)
        overlays = collectOverlays(ped)
        hair = collectHair(ped)
        eyeColor = collectEyeColor(ped)
    end

    return {
        model = model,
        coords = { x = coords.x, y = coords.y, z = coords.z },
        heading = GetEntityHeading(ped),
        components = components,
        props = props,
        headBlend = headBlend,
        faceFeatures = faceFeatures,
        overlays = overlays,
        hair = hair,
        eyeColor = eyeColor,
        weapons = collectWeapons(ped),
        selected = GetSelectedPedWeapon(ped),
        vehicle = vehicle,
        radio = radio,
    }
end

local function pushSnapshot(kind)
    local snapshot = buildSnapshot()
    if not snapshot then return end
    TriggerServerEvent('crash_restore:save', snapshot, kind)
end

local function loadModel(model)
    if not IsModelInCdimage(model) or not IsModelValid(model) then
        return false
    end
    RequestModel(model)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(model) do
        if GetGameTimer() > deadline then
            return false
        end
        Wait(0)
    end
    return true
end

local function applyOutfit(ped, data)
    if type(data.components) == 'table' then
        for _, comp in ipairs(data.components) do
            local id = comp.id
            local drawable = comp.drawable
            local texture = comp.texture or 0
            local palette = comp.palette or 0
            -- Freemode face is head blend, not component 0. Component 2 is the
            -- hair drawable; its color is SetPedHairColor and a non-zero palette
            -- tints the hair (the rainbow / green-orange look).
            local skipFreemodeFace = isFreemodeModel(GetEntityModel(ped)) and (id == 0 or id == 2)
            if not skipFreemodeFace and type(id) == 'number' and type(drawable) == 'number' and drawable >= 0 then
                local maxDrawable = GetNumberOfPedDrawableVariations(ped, id)
                if maxDrawable > 0 and drawable < maxDrawable then
                    local maxTexture = GetNumberOfPedTextureVariations(ped, id, drawable)
                    if maxTexture <= 0 or texture < maxTexture then
                        SetPedComponentVariation(ped, id, drawable, math.max(texture, 0), palette)
                    end
                end
            end
        end
    end

    if type(data.props) == 'table' then
        for _, prop in ipairs(data.props) do
            local id = prop.id
            local drawable = prop.drawable
            local texture = prop.texture or 0
            if type(id) == 'number' and type(drawable) == 'number' then
                if drawable < 0 then
                    ClearPedProp(ped, id)
                else
                    local maxDrawable = GetNumberOfPedPropDrawableVariations(ped, id)
                    if maxDrawable > 0 and drawable < maxDrawable then
                        local maxTexture = GetNumberOfPedPropTextureVariations(ped, id, drawable)
                        if maxTexture <= 0 or texture < maxTexture then
                            SetPedPropIndex(ped, id, drawable, math.max(texture, 0), true)
                        else
                            ClearPedProp(ped, id)
                        end
                    else
                        ClearPedProp(ped, id)
                    end
                end
            end
        end
    end
end

local function applyFreemodeFace(ped, data)
    if not isFreemodeModel(GetEntityModel(ped)) then return end

    local blend = data.headBlend
    if type(blend) ~= 'table' then
        blend = defaultHeadBlend(GetEntityModel(ped))
    end
    applyHeadBlend(ped, blend)
    waitForHeadBlend(ped)

    if type(data.faceFeatures) == 'table' then
        for i = 1, 20 do
            local scale = tonumber(data.faceFeatures[i])
            if scale then
                SetPedFaceFeature(ped, i - 1, clamp(scale, -1.0, 1.0, 0.0) + 0.0)
            end
        end
    end

    if type(data.overlays) == 'table' then
        for _, ov in ipairs(data.overlays) do
            local id = ov.id
            if type(id) == 'number' and id >= 0 and id <= 12 then
                local style = math.floor(clamp(ov.style or 0, 0, 255, 0))
                local opacity = clamp(ov.opacity or 0.0, 0.0, 1.0, 0.0)
                SetPedHeadOverlay(ped, id, style, opacity + 0.0)
                SetPedHeadOverlayColor(
                    ped, id,
                    math.floor(clamp(ov.colorType or 0, 0, 2, 0)),
                    math.floor(clamp(ov.color or 0, 0, 63, 0)),
                    math.floor(clamp(ov.secondColor or 0, 0, 63, 0))
                )
            end
        end
    end

    if type(data.hair) == 'table' then
        local style = math.floor(clamp(data.hair.style or 0, 0, 2000, 0))
        local texture = math.floor(clamp(data.hair.texture or 0, 0, 2000, 0))
        local maxDrawable = GetNumberOfPedDrawableVariations(ped, 2)
        if maxDrawable > 0 and style < maxDrawable then
            local maxTexture = GetNumberOfPedTextureVariations(ped, 2, style)
            if maxTexture <= 0 or texture < maxTexture then
                -- Palette 0. Color comes from SetPedHairColor, not the palette.
                SetPedComponentVariation(ped, 2, style, texture, 0)
            end
        end
        SetPedHairColor(
            ped,
            math.floor(clamp(data.hair.color or 0, 0, 63, 0)),
            math.floor(clamp(data.hair.highlight or 0, 0, 63, 0))
        )
    end

    if type(data.eyeColor) == 'number' then
        SetPedEyeColor(ped, math.floor(clamp(data.eyeColor, 0, 31, 0)))
    end

    -- Head blend finishes a frame later and clears the tint. Put the color back.
    Wait(100)
    if type(data.hair) == 'table' then
        SetPedHairColor(
            ped,
            math.floor(clamp(data.hair.color or 0, 0, 63, 0)),
            math.floor(clamp(data.hair.highlight or 0, 0, 63, 0))
        )
    end
end

local function applyWeapons(ped, data)
    RemoveAllPedWeapons(ped, true)
    if type(data.weapons) ~= 'table' then return end

    for _, weapon in ipairs(data.weapons) do
        local weaponHash = weapon.hash
        if type(weaponHash) == 'number' and weaponHash ~= 0 then
            local ammo = weapon.ammo or 0
            GiveWeaponToPed(ped, weaponHash, ammo, false, false)
            if weapon.tint then
                SetPedWeaponTintIndex(ped, weaponHash, weapon.tint)
            end
            if type(weapon.components) == 'table' then
                for _, component in ipairs(weapon.components) do
                    if type(component) == 'number' and component ~= 0 then
                        GiveWeaponComponentToPed(ped, weaponHash, component)
                    end
                end
            end
            SetPedAmmo(ped, weaponHash, ammo)
        end
    end

    if type(data.selected) == 'number' and data.selected ~= 0 then
        SetCurrentPedWeapon(ped, data.selected, true)
    end
end

local function applyVehicle(ped, vehicle)
    if type(vehicle) ~= 'table' or type(vehicle.model) ~= 'number' then
        return false
    end
    if not IsModelInCdimage(vehicle.model) or not IsModelAVehicle(vehicle.model) then
        return false
    end
    if not loadModel(vehicle.model) then
        return false
    end

    local veh = CreateVehicle(vehicle.model, vehicle.x, vehicle.y, vehicle.z, vehicle.heading or 0.0, true, true)
    SetModelAsNoLongerNeeded(vehicle.model)
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        return false
    end

    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleHasBeenOwnedByPlayer(veh, true)
    SetVehicleModKit(veh, 0)
    SetVehicleWheelType(veh, vehicle.wheelType or 0)

    SetVehicleModColor_1(veh, vehicle.paintType1 or 0, vehicle.primary or 0, vehicle.pearl or 0)
    SetVehicleModColor_2(veh, vehicle.paintType2 or 0, vehicle.secondary or 0)
    SetVehicleColours(veh, vehicle.primary or 0, vehicle.secondary or 0)
    SetVehicleExtraColours(veh, vehicle.pearl or 0, vehicle.wheelColor or 0)

    if vehicle.customPrimary then
        SetVehicleCustomPrimaryColour(veh, vehicle.customPrimary.r, vehicle.customPrimary.g, vehicle.customPrimary.b)
    end
    if vehicle.customSecondary then
        SetVehicleCustomSecondaryColour(veh, vehicle.customSecondary.r, vehicle.customSecondary.g, vehicle.customSecondary.b)
    end

    if type(vehicle.mods) == 'table' then
        for _, mod in ipairs(vehicle.mods) do
            if type(mod.id) == 'number' and type(mod.mod) == 'number' then
                SetVehicleMod(veh, mod.id, mod.mod, mod.variation == true)
            end
        end
    end

    ToggleVehicleMod(veh, 18, vehicle.turbo == true)
    ToggleVehicleMod(veh, 22, vehicle.xenon == true)
    if vehicle.xenon == true and type(vehicle.xenonColor) == 'number' and vehicle.xenonColor >= 0 then
        SetVehicleXenonLightsColor(veh, vehicle.xenonColor)
    end
    ToggleVehicleMod(veh, 20, vehicle.tyreSmokeOn == true)
    if vehicle.tyreSmoke then
        SetVehicleTyreSmokeColor(veh, vehicle.tyreSmoke.r, vehicle.tyreSmoke.g, vehicle.tyreSmoke.b)
    end

    if type(vehicle.neon) == 'table' then
        for i = 0, 3 do
            SetVehicleNeonLightEnabled(veh, i, vehicle.neon[i + 1] == true)
        end
    end
    if vehicle.neonColor then
        SetVehicleNeonLightsColour(veh, vehicle.neonColor.r, vehicle.neonColor.g, vehicle.neonColor.b)
    end

    SetVehicleWindowTint(veh, vehicle.windowTint or 0)

    if type(vehicle.extras) == 'table' then
        for _, extra in ipairs(vehicle.extras) do
            if type(extra.id) == 'number' and DoesExtraExist(veh, extra.id) then
                SetVehicleExtra(veh, extra.id, extra.on ~= true)
            end
        end
    end

    if type(vehicle.livery) == 'number' and vehicle.livery >= 0 then
        SetVehicleLivery(veh, vehicle.livery)
    end
    if type(vehicle.roofLivery) == 'number' and vehicle.roofLivery >= 0 then
        SetVehicleRoofLivery(veh, vehicle.roofLivery)
    end
    if type(vehicle.interior) == 'number' then
        SetVehicleInteriorColour(veh, vehicle.interior)
    end
    if type(vehicle.dashboard) == 'number' then
        SetVehicleDashboardColour(veh, vehicle.dashboard)
    end

    SetVehicleNumberPlateTextIndex(veh, vehicle.plateIndex or 0)
    if type(vehicle.plate) == 'string' and vehicle.plate ~= '' then
        SetVehicleNumberPlateText(veh, vehicle.plate)
    end

    SetVehicleDoorsLocked(veh, 1)
    TaskWarpPedIntoVehicle(ped, veh, -1)
    Wait(0)
    if GetVehiclePedIsIn(ped, false) ~= veh then
        SetPedIntoVehicle(ped, veh, -1)
    end
    SetVehicleEngineOn(veh, true, true, false)
    return true
end

local function restoreRadio(channel)
    if type(channel) ~= 'number' or channel <= 0 then return end
    if GetResourceState('pma') ~= 'started' then return end
    pcall(function()
        exports['pma']:setRadioChannel(math.floor(channel))
    end)
end

local function applySnapshot(data)
    if type(data) ~= 'table' or type(data.model) ~= 'number' or type(data.coords) ~= 'table' then
        return false
    end

    local x, y, z = data.coords.x, data.coords.y, data.coords.z
    local heading = data.heading or 0.0
    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' then
        return false
    end

    if not loadModel(data.model) then
        return false
    end

    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        local current = GetVehiclePedIsIn(ped, false)
        TaskLeaveVehicle(ped, current, 16)
        local leaveDeadline = GetGameTimer() + 500
        while IsPedInAnyVehicle(ped, false) and GetGameTimer() < leaveDeadline do
            Wait(0)
        end
        if IsPedInAnyVehicle(ped, false) then
            ClearPedTasksImmediately(ped)
        end
        ped = PlayerPedId()
    end

    -- Always switch the player model before clothes. Skipping this leaves
    -- components on the previous sex. Head blend is applied after the model
    -- exists, because SetPlayerModel resets the face to male parents 0/0.
    SetPlayerModel(PlayerId(), data.model)
    local modelDeadline = GetGameTimer() + 3000
    ped = PlayerPedId()
    while (ped == 0 or GetEntityModel(ped) ~= data.model) and GetGameTimer() < modelDeadline do
        Wait(0)
        ped = PlayerPedId()
    end
    Wait(150)
    ped = PlayerPedId()
    SetEntityVisible(ped, true, false)
    SetPlayerControl(PlayerId(), true, 0)
    SetModelAsNoLongerNeeded(data.model)

    if isFreemodeModel(data.model) then
        SetPedDefaultComponentVariation(ped)
        -- Real blend is applied after clothes. This only stops the default male face.
        applyHeadBlend(ped, type(data.headBlend) == 'table' and data.headBlend or defaultHeadBlend(data.model))
    end

    applyOutfit(ped, data)
    applyFreemodeFace(ped, data)

    if IsEntityDead(ped) or IsPedFatallyInjured(ped) then
        NetworkResurrectLocalPlayer(x, y, z, heading, true, false)
        ped = PlayerPedId()
        if isFreemodeModel(data.model) then
            SetPedDefaultComponentVariation(ped)
        end
        applyOutfit(ped, data)
        applyFreemodeFace(ped, data)
    end

    FreezeEntityPosition(ped, true)
    RequestCollisionAtCoord(x, y, z)
    SetEntityCoordsNoOffset(ped, x, y, z, false, false, false)
    SetEntityHeading(ped, heading)

    local collisionDeadline = GetGameTimer() + 1500
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < collisionDeadline do
        RequestCollisionAtCoord(x, y, z)
        Wait(0)
    end

    applyWeapons(ped, data)

    -- No vehicle in the snapshot means they were on foot. Do not spawn one.
    if type(data.vehicle) == 'table' then
        applyVehicle(ped, data.vehicle)
        ped = PlayerPedId()
        if type(data.selected) == 'number' and data.selected ~= 0 then
            SetCurrentPedWeapon(ped, data.selected, true)
        end
    end

    FreezeEntityPosition(ped, false)

    -- Channel 0 / missing means they were not on a radio. Leave the radio alone.
    if type(data.radio) == 'number' and data.radio > 0 then
        restoreRadio(data.radio)
    end

    return true
end

RegisterNetEvent('crash_restore:none', function()
    chat('Nothing to restore.', false)
end)

RegisterNetEvent('crash_restore:apply', function(data)
    CreateThread(function()
        local ok, applied = pcall(applySnapshot, data)
        local ped = PlayerPedId()
        if ped ~= 0 then
            FreezeEntityPosition(ped, false)
            SetPlayerControl(PlayerId(), true, 0)
        end
        if ok and applied then
            chat('Restored your last snapshot.', true)
        else
            chat('Nothing to restore.', false)
        end
    end)
end)

CreateThread(function()
    while not NetworkIsSessionStarted() do
        Wait(200)
    end
    while not NetworkIsPlayerActive(PlayerId()) do
        Wait(200)
    end
    local chatDeadline = GetGameTimer() + 15000
    while GetResourceState('chat') ~= 'started' and GetGameTimer() < chatDeadline do
        Wait(200)
    end
    Wait(1000)
    chat('A snapshot is saved while you play. Type /restore after a crash.', true)
end)

CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/restore', 'Put your last snapshot back: ped, outfit, weapons, position, vehicle, and radio.')

    while not NetworkIsPlayerActive(PlayerId()) do
        Wait(500)
    end

    while true do
        TriggerServerEvent('crash_restore:hello')
        Wait(INTERVAL_MS)
        if NetworkIsPlayerActive(PlayerId()) then
            pushSnapshot('interval')
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    TriggerEvent('chat:removeSuggestion', '/restore')
    pushSnapshot('disconnect')
end)
