local lastActionAt = {}

local function hasJobPermission(src)
    if not Config.UseQboxJobs or GetResourceState('qbx_core') ~= 'started' then
        return false
    end

    local ok, player = pcall(function()
        return exports.qbx_core:GetPlayer(src)
    end)
    local job = ok and player and player.PlayerData and player.PlayerData.job
    if not job or not job.name then return false end

    local minimumGrade = Config.AllowedJobs[job.name]
    local grade = job.grade and (job.grade.level or job.grade) or 0
    return minimumGrade ~= nil and (tonumber(grade) or 0) >= minimumGrade
end

local function isAllowed(src)
    if src == 0 then return true end
    if IsPlayerAceAllowed(src, Config.PermissionAce) then return true end
    if Config.AcceptLegacyAce and IsPlayerAceAllowed(src, 'pake.adminmenu') then return true end

    for group in pairs(Config.AdminGroups) do
        if IsPlayerAceAllowed(src, group) or IsPlayerAceAllowed(src, ('group.%s'):format(group)) then
            return true
        end
    end

    return hasJobPermission(src)
end

local function response(ok, message, data)
    return { ok = ok, message = message, data = data }
end

local function rateLimited(src)
    local now = GetGameTimer()
    local previous = lastActionAt[src] or 0
    lastActionAt[src] = now
    return now - previous < 175
end

local function findWeapon(item)
    if type(item) ~= 'string' then return nil end
    for _, weapon in ipairs(Config.Weapons) do
        if weapon.item == item then return weapon end
    end
end

local function inventoryAdd(src, item, count)
    local success, result = pcall(function()
        return exports.ox_inventory:AddItem(src, item, count)
    end)
    return success and result ~= false
end

local function validWeather(weather)
    if type(weather) ~= 'string' then return false end
    for _, allowed in ipairs(Config.WeatherTypes) do
        if weather == allowed then return true end
    end
    return false
end

lib.callback.register('lb_freeroam_admin_app:server:isAllowed', function(src)
    return isAllowed(src)
end)

lib.callback.register('lb_freeroam_admin_app:server:bootstrap', function(src)
    if not isAllowed(src) then return response(false, 'You do not have permission.') end

    local resources = {}
    for _, name in ipairs({ 'ox_inventory', 'lb_zombie_script', 'lb_carapp', 'lb_freeroam_info_app' }) do
        resources[name] = GetResourceState(name)
    end

    return response(true, nil, {
        playerName = GetPlayerName(src) or 'Administrator',
        vehicles = Config.QuickVehicles,
        weather = Config.WeatherTypes,
        peds = Config.AddonPeds,
        restorePed = Config.RestorePedModel,
        weapons = Config.Weapons,
        launchers = Config.Launchers,
        resources = resources
    })
end)

lib.callback.register('lb_freeroam_admin_app:server:action', function(src, action, payload)
    if not isAllowed(src) then return response(false, 'You do not have permission.') end
    if type(action) ~= 'string' or #action > 40 then return response(false, 'Invalid action.') end
    if rateLimited(src) then return response(false, 'Please wait a moment.') end
    payload = type(payload) == 'table' and payload or {}

    if action == 'authorize' then
        return response(true)
    end

    if action == 'setWeather' then
        if not validWeather(payload.weather) then return response(false, 'Invalid weather type.') end
        TriggerClientEvent('lb_freeroam_admin_app:client:setWeather', -1, payload.weather)
        return response(true, ('Weather changed to %s.'):format(payload.weather))
    end

    if action == 'setTime' then
        local hour, minute = tonumber(payload.hour), tonumber(payload.minute)
        if not hour or not minute or hour % 1 ~= 0 or minute % 1 ~= 0 or hour < 0 or hour > 23 or minute < 0 or minute > 59 then
            return response(false, 'Enter a valid 24-hour time.')
        end
        TriggerClientEvent('lb_freeroam_admin_app:client:setTime', -1, hour, minute)
        return response(true, ('Time changed to %02d:%02d.'):format(hour, minute))
    end

    if action == 'revive' then
        local target = tonumber(payload.target)
        if not target or not GetPlayerName(target) then return response(false, 'No nearby player found.') end

        local adminPed, targetPed = GetPlayerPed(src), GetPlayerPed(target)
        if adminPed == 0 or targetPed == 0 then return response(false, 'Player entity is unavailable.') end
        local adminCoords, targetCoords = GetEntityCoords(adminPed), GetEntityCoords(targetPed)
        if #(adminCoords - targetCoords) > 7.5 then return response(false, 'That player is too far away.') end

        TriggerClientEvent('hospital:client:Revive', target)
        TriggerClientEvent('qbx_medical:client:playerRevived', target)
        return response(true, ('Revive sent to %s.'):format(GetPlayerName(target)))
    end

    if action == 'giveWeapon' then
        if GetResourceState('ox_inventory') ~= 'started' then return response(false, 'ox_inventory is not running.') end
        local weapon = findWeapon(payload.item)
        if not weapon then return response(false, 'Unknown weapon.') end
        if not inventoryAdd(src, weapon.item, 1) then return response(false, 'Could not add the weapon. Check inventory space and item configuration.') end
        if weapon.ammo then inventoryAdd(src, weapon.ammo, Config.DefaultAmmo) end
        return response(true, ('Added %s.'):format(weapon.label))
    end

    if action == 'giveAllWeapons' then
        if GetResourceState('ox_inventory') ~= 'started' then return response(false, 'ox_inventory is not running.') end
        local added = 0
        for _, weapon in ipairs(Config.Weapons) do
            if inventoryAdd(src, weapon.item, 1) then
                added = added + 1
                if weapon.ammo then inventoryAdd(src, weapon.ammo, Config.DefaultAmmo) end
            end
        end
        return response(added > 0, ('Added %d of %d configured weapons.'):format(added, #Config.Weapons))
    end

    if action == 'zombiesStart' or action == 'zombiesStop' then
        if GetResourceState('lb_zombie_script') ~= 'started' then return response(false, 'lb_zombie_script is not running.') end
        ExecuteCommand(action == 'zombiesStart' and 'startzombie' or 'stopzombie')
        return response(true, action == 'zombiesStart' and 'Zombie event started.' or 'Zombie event stopped.')
    end

    return response(false, 'Unsupported action.')
end)

AddEventHandler('playerDropped', function()
    lastActionAt[source] = nil
end)

RegisterNetEvent('lb_freeroam_admin_app:server:giveVehicleKeys', function(netId)
    local src = source
    if not isAllowed(src) or GetResourceState('qbx_vehiclekeys') ~= 'started' then return end
    if type(netId) ~= 'number' or netId < 1 or netId % 1 ~= 0 then return end

    CreateThread(function()
        local deadline = GetGameTimer() + 2000
        local vehicle = NetworkGetEntityFromNetworkId(netId)
        while vehicle == 0 and GetGameTimer() < deadline do
            Wait(50)
            vehicle = NetworkGetEntityFromNetworkId(netId)
        end
        if vehicle == 0 or GetEntityType(vehicle) ~= 2 then return end

        local ped = GetPlayerPed(src)
        if ped == 0 or GetPedInVehicleSeat(vehicle, -1) ~= ped then return end
        pcall(function() exports.qbx_vehiclekeys:GiveKeys(src, vehicle) end)
    end)
end)
