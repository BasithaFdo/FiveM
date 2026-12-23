local previewVehicle = nil
local previewCam = nil
local previewing = false
local spawnInProgress = false
local lastSpawnAt = 0
local cachedVehicles = {}
local pendingVehicleCallbacks = {}

local function sendToPhoneApp(action, data)
    if GetResourceState('lb-tablet') == 'started' then
        pcall(function() exports['lb-tablet']:SendCustomAppMessage('lb-carapp', 'sky-phone-app:message', { action = action, data = data }) end)
    end
    if GetResourceState('lb-phone') ~= 'started' then return end
    pcall(function()
        exports['lb-phone']:SendCustomAppMessage('lb-carapp', {
            type = 'sky-phone-app:message',
            payload = {
                action = action,
                data = data,
            },
        })
    end)
end

local function notifyPhone(title, text, sound)
    if GetResourceState('lb-phone') ~= 'started' then
        return
    end
    pcall(function()
        exports['lb-phone']:SendNotification({
            app = 'lb-carapp',
            title = title,
            content = text,
        })
    end)
end

local function destroyPreviewCamera()
    if previewCam then
        RenderScriptCams(false, true, 450, true, true)
        DestroyCam(previewCam, false)
        previewCam = nil
    end
end

local function deletePreviewVehicle()
    destroyPreviewCamera()

    if previewVehicle and DoesEntityExist(previewVehicle) then
        DeleteEntity(previewVehicle)
    end

    previewVehicle = nil
    previewing = false
end

local function registerCarApp(host)
    if GetResourceState(host) ~= 'started' then
        return
    end

    

    local ok, success, err = pcall(function()
        return exports[host]:AddCustomApp({
            identifier = 'lb-carapp',
            name = 'Showroom',
            description = 'Browse, preview, add, edit, and spawn vehicles.',
            developer = 'Motors Network',
            defaultApp = true,
            ui = host == "lb-tablet" and "html/index.html" or "lb_carapp/html/index.html",
            icon = host == "lb-tablet" and "html/icon.svg" or "nui://lb_carapp/html/icon.svg",
            onOpen = function()
                TriggerServerEvent('lb_carapp:server:RequestVehicles')
                if #cachedVehicles > 0 then
                    SetTimeout(250, function()
                        sendToPhoneApp('setVehicles', { vehicles = cachedVehicles })
                    end)
                end
            end,
            onClose = function()
                deletePreviewVehicle()
            end,
        })
    end)

    if ok and (success or err == "APP_ALREADY_EXISTS") then
        return true
    end
    if ok and err then
        print(('[carapp] Failed to register LB Phone app: %s'):format(tostring(err)))
    end
    return false
end

local function ensureCarAppRegistered(host)
    CreateThread(function()
        for _ = 1, 15 do
            if registerCarApp(host) then
                return
            end
            Wait(1000)
        end
    end)
end

AddEventHandler('onClientResourceStart', function(res)
    if res == "lb-phone" or res == "lb-tablet" then
        Wait(500)
        ensureCarAppRegistered(res)
    end
end)

CreateThread(function()
    Wait(1000)
    ensureCarAppRegistered("lb-phone")
    ensureCarAppRegistered("lb-tablet")
end)

RegisterCommand('lbcarapp', function()
    if GetResourceState('lb-phone') ~= 'started' then
        return
    end
    pcall(function()
        if not exports['lb-phone']:IsOpen() then
            exports['lb-phone']:ToggleOpen(true)
        end
    end)
end, false)

local function enrichVehiclesWithClientState(vehicles)
    local list = type(vehicles) == 'table' and vehicles or {}
    for _, car in ipairs(list) do
        if type(car) == 'table' and not car.started and type(car.model) == 'string' and car.model ~= '' then
            local hash = GetHashKey(car.model)
            if IsModelInCdimage(hash) and IsModelAVehicle(hash) then
                car.started = true
                car.resourceState = 'started'
            end
        end
    end
    return list
end

RegisterNetEvent('lb_carapp:client:ReceiveVehicles', function(vehicles)
    cachedVehicles = enrichVehiclesWithClientState(vehicles)

    local callbacks = pendingVehicleCallbacks
    pendingVehicleCallbacks = {}
    for _, cb in ipairs(callbacks) do
        cb({ ok = true, vehicles = cachedVehicles })
    end

    sendToPhoneApp('setVehicles', { vehicles = cachedVehicles })
end)

RegisterNetEvent('lb_carapp:client:AddVehicleResult', function(result)
    local payload = result or { success = false, message = 'Vehicle save failed.' }
    sendToPhoneApp('addVehicleResult', { result = payload })
    if payload.success then
        notifyPhone('Showroom', payload.message or 'Vehicle saved.', 'chime')
    end
end)

RegisterNetEvent('lb_carapp:client:EditVehicleResult', function(result)
    local payload = result or { success = false, message = 'Vehicle update failed.' }
    sendToPhoneApp('editVehicleResult', { result = payload })
    if payload.success then
        notifyPhone('Showroom', payload.message or 'Vehicle updated.', 'chime')
    end
end)

RegisterNetEvent('lb_carapp:client:StartResourceResult', function(result)
    local payload = result or { success = false, message = 'Failed to start resource.' }
    sendToPhoneApp('startResourceResult', { result = payload })
    if payload.success and not payload.alreadyStarted then
        notifyPhone('Showroom', payload.message or 'Vehicle resource started.', 'chime')
    end
end)

RegisterNUICallback('getCars', function(_, cb)
    local resolved = false
    local function finish(payload)
        if not resolved then
            resolved = true
            cb(payload)
        end
    end

    pendingVehicleCallbacks[#pendingVehicleCallbacks + 1] = finish
    TriggerServerEvent('lb_carapp:server:RequestVehicles')

    SetTimeout(4000, function()
        if not resolved then
            finish({ ok = true, vehicles = cachedVehicles })
        end
    end)
end)

RegisterNUICallback('refreshCars', function(_, cb)
    TriggerServerEvent('lb_carapp:server:RequestVehicles')
    cb({ ok = true })
end)

RegisterNUICallback('addCar', function(data, cb)
    TriggerServerEvent('lb_carapp:server:AddVehicle', data)
    cb({ ok = true })
end)

RegisterNUICallback('editCar', function(data, cb)
    TriggerServerEvent('lb_carapp:server:EditVehicle', data)
    cb({ ok = true })
end)

RegisterNUICallback('startCarResource', function(data, cb)
    local model = type(data) == 'table' and data.model or nil
    if type(model) ~= 'string' or model == '' then
        cb({ ok = false, message = 'Invalid model.' })
        return
    end
    TriggerServerEvent('lb_carapp:server:StartVehicleResource', model)
    cb({ ok = true })
end)

RegisterNUICallback('spawnCar', function(data, cb)
    local now = GetGameTimer()
    if spawnInProgress or (now - lastSpawnAt) < 1500 then
        cb({ ok = false, message = 'Spawn already in progress.' })
        return
    end

    deletePreviewVehicle()
    local model = type(data) == 'table' and data.model or nil
    if type(model) ~= 'string' or model == '' then
        cb({ ok = false, message = 'Invalid vehicle model.' })
        return
    end

    spawnInProgress = true
    lastSpawnAt = now
    TriggerServerEvent('lb_carapp:server:SpawnTestVehicle', model)
    pcall(function()
        if GetResourceState('lb-tablet') == 'started' and exports['lb-tablet']:IsOpen() then
            exports['lb-tablet']:ToggleOpen(false)
        elseif GetResourceState('lb-phone') == 'started' then
            exports['lb-phone']:ToggleOpen(false)
        end
    end)
    SetTimeout(1500, function()
        spawnInProgress = false
    end)
    cb({ ok = true })
end)

RegisterNUICallback('closePreview', function(_, cb)
    deletePreviewVehicle()
    sendToPhoneApp('previewMode', { active = false })
    cb({ ok = true })
end)

RegisterNUICallback('previewCar', function(data, cb)
    local model = type(data) == 'table' and data.model or ''
    local hash = GetHashKey(model)

    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
        cb({ success = false, message = 'Invalid vehicle model.' })
        return
    end

    deletePreviewVehicle()
    previewing = true

    RequestModel(hash)
    while not HasModelLoaded(hash) do
        Wait(10)
    end

    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local forward = GetEntityForwardVector(ped)
    local heading = GetEntityHeading(ped)
    local spawnCoords = vector3(coords.x + forward.x * 6.5, coords.y + forward.y * 6.5, coords.z)

    sendToPhoneApp('previewMode', { active = true })

    previewVehicle = CreateVehicle(hash, spawnCoords.x, spawnCoords.y, spawnCoords.z, heading + 180.0, false, true)
    SetEntityAsMissionEntity(previewVehicle, true, true)
    SetVehicleOnGroundProperly(previewVehicle)
    SetVehicleDirtLevel(previewVehicle, 0.0)
    SetVehicleDoorsLocked(previewVehicle, 2)
    SetVehicleEngineOn(previewVehicle, true, true, false)
    FreezeEntityPosition(previewVehicle, true)
    SetEntityCollision(previewVehicle, true, true)
    SetModelAsNoLongerNeeded(hash)

    local vehCoords = GetEntityCoords(previewVehicle)
    previewCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(previewCam, vehCoords.x + forward.x * -5.5, vehCoords.y + forward.y * -5.5, vehCoords.z + 2.2)
    PointCamAtEntity(previewCam, previewVehicle, 0.0, 0.0, 0.35, true)
    SetCamFov(previewCam, 48.0)
    RenderScriptCams(true, true, 450, true, true)

    CreateThread(function()
        while previewing and previewVehicle and DoesEntityExist(previewVehicle) do
            SetEntityHeading(previewVehicle, GetEntityHeading(previewVehicle) + 0.18)
            Wait(0)
        end
    end)

    cb({ success = true, message = 'Preview started.' })
end)

RegisterNetEvent('lb_carapp:client:SpawnBoughtVehicle', function(model, plate)
    local hash = GetHashKey(model)

    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
        spawnInProgress = false
        print(('Invalid vehicle model: %s'):format(model))
        return
    end

    RequestModel(hash)
    while not HasModelLoaded(hash) do
        Wait(10)
    end

    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    local vehicle = CreateVehicle(hash, coords.x, coords.y, coords.z, heading, true, false)

    SetModelAsNoLongerNeeded(hash)
    SetVehicleModKit(vehicle, 0)
    SetVehicleNumberPlateText(vehicle, plate)
    TaskWarpPedIntoVehicle(ped, vehicle, -1)
    SetVehicleEngineOn(vehicle, true, true, false)

    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    TriggerServerEvent('lb_carapp:server:GiveKeys', netId)

    if GetResourceState('qbx_vehiclekeys') ~= 'started' and GetResourceState('qb-vehiclekeys') == 'started' then
        TriggerEvent('vehiclekeys:client:SetOwner', plate)
    end

    spawnInProgress = false
end)
