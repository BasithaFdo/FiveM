local japan = vector4(13296.99, 10484.54, 90.37, 39.69)
local returnLocation = nil

local function notify(message)
    TriggerEvent('chat:addMessage', {
        color = { 0, 170, 255 },
        args = { 'PAKE Japan', message }
    })
end

local function teleportEntity(entity, destination)
    DoScreenFadeOut(500)
    local deadline = GetGameTimer() + 1500
    while not IsScreenFadedOut() and GetGameTimer() < deadline do Wait(0) end

    FreezeEntityPosition(entity, true)
    RequestCollisionAtCoord(destination.x, destination.y, destination.z)
    SetEntityCoords(entity, destination.x, destination.y, destination.z, false, false, false, false)
    SetEntityHeading(entity, destination.w)

    local timeout = GetGameTimer() + 5000
    while not HasCollisionLoadedAroundEntity(entity) and GetGameTimer() < timeout do
        RequestCollisionAtCoord(destination.x, destination.y, destination.z)
        Wait(100)
    end

    FreezeEntityPosition(entity, false)
    DoScreenFadeIn(500)
end

-- Recovery point near Legion Square when the resource restarted in Japan.
local losSantos = vector4(215.76, -810.12, 30.73, 157.0)
local travelling = false

local function travel(outbound)
    if travelling then return false, 'Travel already in progress.' end
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle ~= 0 and GetPedInVehicleSeat(vehicle, -1) ~= ped then
        return false, 'You must be the driver to take this vehicle.'
    end
    local entity = vehicle ~= 0 and vehicle or ped
    local pos = GetEntityCoords(entity)
    local inJapan = (pos.x - japan.x)^2 + (pos.y - japan.y)^2 < 5000^2
    if outbound and (returnLocation or inJapan) then
        return false, 'Use /stopjapan to return first.'
    end
    if not outbound and not returnLocation and not inJapan then
        return false, 'No Japan trip to return from.'
    end

    local origin = vector4(pos.x, pos.y, pos.z, GetEntityHeading(entity))
    travelling = true
    local ok, err = pcall(teleportEntity, entity, outbound and japan or returnLocation or losSantos)
    travelling = false
    if not ok then
        if DoesEntityExist(entity) then FreezeEntityPosition(entity, false) end
        DoScreenFadeIn(400)
        print('[lb_japan_script] ' .. tostring(err))
        return false, 'Travel failed. Please try again.'
    end
    returnLocation = outbound and origin or nil
    return true, outbound and 'Welcome to Japan! Use /stopjapan to return.' or 'Return trip complete.'
end

exports('Travel', travel)
local function command(outbound)
    local _, message = travel(outbound)
    notify(message)
end
RegisterCommand('startjapan', function() command(true) end, false)
RegisterCommand('tpjapan', function() command(true) end, false)
RegisterCommand('stopjapan', function() command(false) end, false)
RegisterNetEvent('qbx_core:client:playerLoggedOut', function() returnLocation = nil end)
