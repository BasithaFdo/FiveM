local hosts = { "lb-phone", "lb-tablet" }
local registered = {}
local registrationEpoch = 0
local noclip = false
local noclipSpeed = 1.5
local vehicleGodmode = false
local godmodeVehicle = 0

local boostableVehicleClasses = {
    [0] = true,
    [1] = true,
    [2] = true,
    [3] = true,
    [4] = true,
    [5] = true,
    [6] = true,
    [7] = true,
    [9] = true,
    [11] = true,
    [12] = true,
    [17] = true,
    [18] = true,
    [19] = true,
    [20] = true,
    [22] = true
}

local function result(ok, message, data)
    return { ok = ok, message = message, data = data }
end

local function notify(message, kind)
    lib.notify({
        title = 'PAKE Admin',
        description = message,
        type = kind or 'inform'
    })
end

local function authorized()
    local reply = lib.callback.await('lb_freeroam_admin_app:server:action', false, 'authorize', {})
    return reply and reply.ok == true, reply
end

local function removeApp(host)
    if GetResourceState(host) == 'started' then
        pcall(function() exports[host]:RemoveCustomApp(Config.App.key) end)
    end
    registered[host] = nil
end

local function registerApps()
    registrationEpoch = registrationEpoch + 1
    local epoch = registrationEpoch
    local allowed = lib.callback.await('lb_freeroam_admin_app:server:isAllowed', false)
    if epoch ~= registrationEpoch then return end
    for _, host in ipairs(hosts) do
        if not allowed then
            removeApp(host)
        elseif GetResourceState(host) == 'started' and not registered[host] then
            local resource = GetCurrentResourceName()
            local tablet = host == 'lb-tablet'
            local ok, success, reason = pcall(function()
                return exports[host]:AddCustomApp({
                    identifier = Config.App.key,
                    name = Config.App.name,
                    description = 'FreeRoam server controls',
                    defaultApp = Config.App.defaultApp,
                    ui = tablet and 'ui/index.html' or resource .. '/ui/index.html',
                    icon = tablet and 'ui/icon.svg' or ('https://cfx-nui-%s/ui/icon.svg'):format(resource)
                })
            end)
            registered[host] = ok and (success == true or reason == 'APP_ALREADY_EXISTS')
        end
    end
end

SetTimeout(1500, registerApps)

AddEventHandler('onClientResourceStart', function(resource)
    if resource == 'lb-phone' or resource == 'lb-tablet' then
        registered[resource] = nil
        SetTimeout(1500, registerApps)
    end
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        for _, host in ipairs(hosts) do removeApp(host) end
    elseif resource == 'lb-phone' or resource == 'lb-tablet' then
        registered[resource] = nil
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    SetTimeout(1000, registerApps)
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function()
    SetTimeout(500, registerApps)
end)

RegisterNetEvent('qbx_core:client:playerLoggedOut', function()
    registrationEpoch = registrationEpoch + 1
    for _, host in ipairs(hosts) do removeApp(host) end
end)

local function requestModel(model, modelType)
    if type(model) ~= 'string' or #model < 1 or #model > 80 or not model:match('^[%w_%-]+$') then
        return nil, 'Invalid model name.'
    end

    local hash = joaat(model)
    local valid = IsModelInCdimage(hash)
    if modelType == 'vehicle' then valid = valid and IsModelAVehicle(hash) end
    if modelType == 'ped' then valid = valid and IsModelAPed(hash) end
    if not valid then return nil, ('Model not found: %s'):format(model) end

    RequestModel(hash)
    local deadline = GetGameTimer() + 10000
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(25) end
    if not HasModelLoaded(hash) then return nil, ('Timed out loading %s.'):format(model) end
    return hash
end

local function spawnVehicle(model)
    local hash, errorMessage = requestModel(model, 'vehicle')
    if not hash then return result(false, errorMessage) end

    local ped = PlayerPedId()
    local coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, Config.VehicleSpawnDistance, 0.0)
    local vehicle = CreateVehicle(hash, coords.x, coords.y, coords.z, GetEntityHeading(ped), true, false)
    SetModelAsNoLongerNeeded(hash)
    if vehicle == 0 then return result(false, 'The vehicle could not be created.') end

    SetVehicleOnGroundProperly(vehicle)
    SetPedIntoVehicle(ped, vehicle, -1)
    SetVehicleEngineOn(vehicle, true, true, false)
    local plate = GetVehicleNumberPlateText(vehicle)

    if GetResourceState('qbx_vehiclekeys') == 'started' then
        TriggerServerEvent('lb_freeroam_admin_app:server:giveVehicleKeys', NetworkGetNetworkIdFromEntity(vehicle))
    elseif GetResourceState('qb-vehiclekeys') == 'started' then
        TriggerEvent('vehiclekeys:client:SetOwner', plate)
    end

    return result(true, ('Spawned %s.'):format(model))
end

local function deleteVehicle()
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle == 0 then vehicle = lib.getClosestVehicle(GetEntityCoords(ped), 6.0, false) or 0 end
    if vehicle == 0 then return result(false, 'No vehicle within 6 meters.') end

    NetworkRequestControlOfEntity(vehicle)
    local deadline = GetGameTimer() + 1000
    while not NetworkHasControlOfEntity(vehicle) and GetGameTimer() < deadline do
        NetworkRequestControlOfEntity(vehicle)
        Wait(25)
    end
    SetEntityAsMissionEntity(vehicle, true, true)
    DeleteEntity(vehicle)
    return result(not DoesEntityExist(vehicle), DoesEntityExist(vehicle) and 'Could not delete that vehicle.' or 'Vehicle deleted.')
end

local function currentVehicle()
    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return 0 end
    return vehicle
end

local function multiplyVehicleHandling(vehicle, field, multiplier)
    local value = GetVehicleHandlingFloat(vehicle, 'CHandlingData', field)
    SetVehicleHandlingFloat(vehicle, 'CHandlingData', field, value * multiplier)
end

local function setMaximumVehicleMod(vehicle, modType)
    local count = GetNumVehicleMods(vehicle, modType)
    if count > 0 then SetVehicleMod(vehicle, modType, count - 1, false) end
end

local function isTxAdminBoosted(vehicle)
    local signature = GetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fInitialDriveMaxFlatVel')
    return math.abs(signature - 300.4012) < 0.01
end

local function boostVehicle()
    local vehicle = currentVehicle()
    if vehicle == 0 then return result(false, 'You are not currently in a vehicle.') end

    if not boostableVehicleClasses[GetVehicleClass(vehicle)] then
        return result(false, 'This vehicle class cannot use the txAdmin boost profile.')
    end

    if isTxAdminBoosted(vehicle) then
        return result(false, 'This vehicle is already boosted.')
    end

    SetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fInitialDriveMaxFlatVel', 300.4012)
    SetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fHandBrakeForce', 10.0)
    SetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fBrakeForce', 20.0)
    multiplyVehicleHandling(vehicle, 'fTractionCurveMin', 2.1)
    multiplyVehicleHandling(vehicle, 'fTractionCurveMax', 2.5)
    multiplyVehicleHandling(vehicle, 'fInitialDriveForce', 2.0)
    multiplyVehicleHandling(vehicle, 'fDriveInertia', 1.25)
    SetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fInitialDragCoeff', 10.0)
    SetVehicleHandlingVector(vehicle, 'CHandlingData', 'vecInertiaMultiplier', vector3(0.1, 0.1, 0.1))
    SetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fAntiRollBarForce', 0.0001)
    SetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fTractionLossMult', 0.00001)
    SetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fRollCentreHeightFront', 0.5)
    SetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fRollCentreHeightRear', 0.5)

    SetVehicleCanBreak(vehicle, false)
    SetVehicleEngineCanDegrade(vehicle, false)
    SetVehicleModKit(vehicle, 0)
    setMaximumVehicleMod(vehicle, 15)
    setMaximumVehicleMod(vehicle, 11)
    setMaximumVehicleMod(vehicle, 16)
    setMaximumVehicleMod(vehicle, 12)
    setMaximumVehicleMod(vehicle, 13)
    ToggleVehicleMod(vehicle, 18, true)
    SetVehicleNitroEnabled(vehicle, true)
    SetVehicleTurboPressure(vehicle, 100.0)
    EnableVehicleExhaustPops(vehicle, true)
    SetVehicleCheatPowerIncrease(vehicle, 1.8)

    return result(true, 'Vehicle boosted with the txAdmin performance profile.')
end

local function applyVehicleGodmode(vehicle, enabled)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return end

    SetEntityInvincible(vehicle, enabled)
    SetEntityCanBeDamaged(vehicle, not enabled)
    local keepBoostDurability = not enabled and isTxAdminBoosted(vehicle)
    SetVehicleCanBreak(vehicle, not enabled and not keepBoostDurability)
    SetVehicleEngineCanDegrade(vehicle, not enabled and not keepBoostDurability)
    SetVehicleTyresCanBurst(vehicle, not enabled)
    SetVehicleWheelsCanBreak(vehicle, not enabled)
    SetVehicleCanBeVisiblyDamaged(vehicle, not enabled)

    if enabled then
        SetVehicleFixed(vehicle)
        SetVehicleUndriveable(vehicle, false)
        SetVehicleEngineHealth(vehicle, 1000.0)
        SetVehicleBodyHealth(vehicle, 1000.0)
        SetVehiclePetrolTankHealth(vehicle, 1000.0)
        SetVehicleEngineOn(vehicle, true, true, false)
    end
end

local function toggleVehicleGodmode()
    if vehicleGodmode then
        vehicleGodmode = false
        applyVehicleGodmode(godmodeVehicle, false)
        godmodeVehicle = 0
        return result(true, 'Vehicle godmode disabled.', { enabled = false })
    end

    local vehicle = currentVehicle()
    if vehicle == 0 then return result(false, 'You are not currently in a vehicle.', { enabled = false }) end

    vehicleGodmode = true
    godmodeVehicle = vehicle
    applyVehicleGodmode(godmodeVehicle, true)
    return result(true, 'Vehicle godmode enabled.', { enabled = true })
end

CreateThread(function()
    while true do
        if not vehicleGodmode then
            Wait(500)
        else
            Wait(250)
            local vehicle = currentVehicle()
            if vehicle ~= godmodeVehicle then
                applyVehicleGodmode(godmodeVehicle, false)
                godmodeVehicle = vehicle
            end
            if godmodeVehicle ~= 0 then applyVehicleGodmode(godmodeVehicle, true) end
        end
    end
end)

local function setPlayerPed(model)
    local hash, errorMessage = requestModel(model, 'ped')
    if not hash then return result(false, errorMessage) end
    SetPlayerModel(PlayerId(), hash)
    SetPedDefaultComponentVariation(PlayerPedId())
    SetModelAsNoLongerNeeded(hash)
    return result(true, ('Ped changed to %s.'):format(model))
end

local function getClosestPlayer()
    local myPed, myCoords = PlayerPedId(), GetEntityCoords(PlayerPedId())
    local closest, distance
    for _, player in ipairs(GetActivePlayers()) do
        if GetPlayerPed(player) ~= myPed then
            local currentDistance = #(myCoords - GetEntityCoords(GetPlayerPed(player)))
            if not distance or currentDistance < distance then
                closest, distance = player, currentDistance
            end
        end
    end
    if closest and distance <= 7.5 then return GetPlayerServerId(closest) end
end

local function toggleNoclip()
    noclip = not noclip
    local ped = PlayerPedId()
    SetEntityInvincible(ped, noclip)
    SetEntityVisible(ped, not noclip, false)
    SetEntityCollision(ped, not noclip, not noclip)
    FreezeEntityPosition(ped, noclip)
    return result(true, noclip and 'Noclip enabled. Use WASD, Space, Ctrl and Shift.' or 'Noclip disabled.', { enabled = noclip })
end

CreateThread(function()
    while true do
        if not noclip then
            Wait(500)
        else
            Wait(0)
            local ped = PlayerPedId()
            local coords = GetEntityCoords(ped)
            local camRot = GetGameplayCamRot(2)
            local heading, pitch = math.rad(camRot.z), math.rad(camRot.x)
            local direction = vector3(-math.sin(heading) * math.cos(pitch), math.cos(heading) * math.cos(pitch), math.sin(pitch))
            noclipSpeed = IsControlPressed(0, 21) and 4.0 or 1.5
            if IsControlPressed(0, 32) then coords = coords + direction * noclipSpeed end
            if IsControlPressed(0, 33) then coords = coords - direction * noclipSpeed end
            if IsControlPressed(0, 22) then coords = coords + vector3(0.0, 0.0, noclipSpeed) end
            if IsControlPressed(0, 36) then coords = coords - vector3(0.0, 0.0, noclipSpeed) end
            SetEntityCoordsNoOffset(ped, coords.x, coords.y, coords.z, true, true, true)
            SetEntityHeading(ped, camRot.z)
        end
    end
end)


RegisterNetEvent('lb_freeroam_admin_app:client:setWeather', function(weather)
    ClearOverrideWeather()
    ClearWeatherTypePersist()
    SetWeatherTypePersist(weather)
    SetWeatherTypeNow(weather)
    SetWeatherTypeNowPersist(weather)
end)

RegisterNetEvent('lb_freeroam_admin_app:client:setTime', function(hour, minute)
    NetworkOverrideClockTime(hour, minute, 0)
end)

RegisterNUICallback('pakeAdmin:bootstrap', function(_, cb)
    local reply = lib.callback.await('lb_freeroam_admin_app:server:bootstrap', false)
    if reply and reply.data then
        reply.data.noclip = noclip
        reply.data.vehicleGodmode = vehicleGodmode
    end
    cb(reply or result(false, 'Server did not respond.'))
end)

RegisterNUICallback('pakeAdmin:action', function(request, cb)
    request = type(request) == 'table' and request or {}
    local action = request.action
    local payload = type(request.payload) == 'table' and request.payload or {}

    if action == 'setWeather' or action == 'setTime' or action == 'giveWeapon' or action == 'giveAllWeapons'
        or action == 'zombiesStart' or action == 'zombiesStop' then
        cb(lib.callback.await('lb_freeroam_admin_app:server:action', false, action, payload) or result(false, 'Server did not respond.'))
        return
    end

    if action == 'revive' then
        local target = getClosestPlayer()
        if not target then cb(result(false, 'No player within 7.5 meters.')); return end
        cb(lib.callback.await('lb_freeroam_admin_app:server:action', false, 'revive', { target = target }) or result(false, 'Server did not respond.'))
        return
    end

    local allowed, authReply = authorized()
    if not allowed then cb(authReply or result(false, 'Permission denied.')); return end

    if action == 'heal' then
        SetEntityHealth(PlayerPedId(), GetEntityMaxHealth(PlayerPedId()))
        cb(result(true, 'Health restored.'))
    elseif action == 'armor' then
        SetPedArmour(PlayerPedId(), 100)
        cb(result(true, 'Full armor applied.'))
    elseif action == 'noclip' then
        cb(toggleNoclip())
    elseif action == 'boostVehicle' then
        cb(boostVehicle())
    elseif action == 'vehicleGodmode' then
        cb(toggleVehicleGodmode())
    elseif action == 'spawnVehicle' then
        cb(spawnVehicle(payload.model))
    elseif action == 'deleteVehicle' then
        cb(deleteVehicle())
    elseif action == 'setPed' then
        cb(setPlayerPed(payload.model))
    elseif action == 'japanStart' or action == 'japanStop' then
        if GetResourceState('lb_japan_script') ~= 'started' then
            cb(result(false, 'Japan travel is unavailable.'))
            return
        end
        local ok, message = exports.lb_japan_script:Travel(action == 'japanStart')
        cb(result(ok, message))
    elseif action == 'launch' then
        local launcher
        for _, entry in ipairs(Config.Launchers) do
            if entry.id == payload.id then launcher = entry; break end
        end
        if not launcher then cb(result(false, 'Unknown launcher.')); return end
        if launcher.resource and GetResourceState(launcher.resource) ~= 'started' then
            cb(result(false, ('%s is not running.'):format(launcher.resource)))
            return
        end
        cb(result(true, ('Opened %s.'):format(launcher.label)))
        SetTimeout(100, function()
            for _, host in ipairs(hosts) do
                if GetResourceState(host) == 'started' then
                    pcall(function()
                        if exports[host]:IsOpen() then exports[host]:ToggleOpen(false) end
                    end)
                end
            end
            Wait(300)
            ExecuteCommand(launcher.command)
        end)
        return
    else
        cb(result(false, 'Unsupported action.'))
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if noclip then
        local ped = PlayerPedId()
        SetEntityInvincible(ped, false)
        SetEntityVisible(ped, true, false)
        SetEntityCollision(ped, true, true)
        FreezeEntityPosition(ped, false)
    end
    applyVehicleGodmode(godmodeVehicle, false)
end)
