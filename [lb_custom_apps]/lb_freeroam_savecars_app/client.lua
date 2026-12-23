local resource = GetCurrentResourceName()
local hosts = { 'lb-phone', 'lb-tablet' }

local function registerApp(host)
    if GetResourceState(host) ~= 'started' then return end
    local tablet = host == 'lb-tablet'
    local ok, added, reason = pcall(function()
        return exports[host]:AddCustomApp({
            identifier = resource,
            name = 'Save Cars',
            description = 'Save, load and manage your vehicle builds.',
            defaultApp = true,
            ui = tablet and 'phone/index.html' or resource .. '/phone/index.html',
            icon = tablet and 'phone/icon.svg' or ('https://cfx-nui-%s/phone/icon.svg'):format(resource)
        })
    end)
    if not ok or (not added and reason ~= 'APP_ALREADY_EXISTS' and reason ~= 'App already exists') then
        print(('[%s] Could not register with %s: %s'):format(resource, host, tostring(ok and reason or added)))
    end
end

SetTimeout(1500, function()
    for _, host in ipairs(hosts) do registerApp(host) end
end)

AddEventHandler('onClientResourceStart', function(host)
    if host == 'lb-phone' or host == 'lb-tablet' then
        SetTimeout(1500, function() registerApp(host) end)
    end
end)

AddEventHandler('onClientResourceStop', function(stopped)
    if stopped ~= resource then return end
    for _, host in ipairs(hosts) do
        if GetResourceState(host) == 'started' then
            pcall(function() exports[host]:RemoveCustomApp(resource) end)
        end
    end
end)

RegisterNUICallback('playerApp', function(data, cb)
    if type(data) ~= 'table' then cb({ ok = false }); return end
    local ok, value, message = pcall(function()
                    if data.action == 'list' or data.action == 'store' then
                return lib.callback.await('lb_freeroam_savecars:' .. data.action, false)
            end
            if (data.action == 'spawn' or data.action == 'delete') and tonumber(data.id) then
                return lib.callback.await('lb_freeroam_savecars:' .. data.action, false, tonumber(data.id))
            end
            if data.action == 'save' and type(data.name) == 'string' and #data.name <= 48 then
                local ped = PlayerPedId()
                local car = GetVehiclePedIsIn(ped, false)
                if car == 0 or GetPedInVehicleSeat(car, -1) ~= ped or not NetworkGetEntityIsNetworked(car) then
                    return false, 'Sit in the driver seat of a Car Catalog vehicle.'
                end
                return lib.callback.await('lb_freeroam_savecars:save', false, NetworkGetNetworkIdFromEntity(car), data.name, lib.getVehicleProperties(car))
            end
        return false, 'Action unavailable.'
    end)
    cb({ ok = ok and value ~= false and value ~= nil, data = ok and value or nil, message = ok and (message or '') or 'Request failed.' })
end)

