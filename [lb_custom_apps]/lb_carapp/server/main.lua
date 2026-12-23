local tableName = Config.TableName or 'carapp_vehicles'

local function dbReady()
    return GetResourceState('oxmysql') == 'started'
end

CreateThread(function()
    while not dbReady() do
        Wait(250)
    end
    exports.oxmysql:query_async(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `brand` VARCHAR(80) NOT NULL,
            `model` VARCHAR(80) NOT NULL,
            `label` VARCHAR(120) NOT NULL,
            `category` VARCHAR(60) NOT NULL DEFAULT 'custom',
            `price` INT NOT NULL DEFAULT 0,
            `active` TINYINT(1) NOT NULL DEFAULT 1,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            UNIQUE KEY `uq_carapp_vehicles_model` (`model`),
            KEY `idx_carapp_vehicles_active` (`active`),
            KEY `idx_carapp_vehicles_brand` (`brand`)
        )
    ]]):format(tableName))
end)

local function dbQuery(query, params)
    if not dbReady() then
        print('[carapp] oxmysql is not started. Start oxmysql before carapp.')
        return {}
    end

    return exports.oxmysql:query_async(query, params or {}) or {}
end

local function dbScalar(query, params)
    if not dbReady() then
        print('[carapp] oxmysql is not started. Start oxmysql before carapp.')
        return nil
    end

    return exports.oxmysql:scalar_async(query, params or {})
end

local function dbInsert(query, params)
    if not dbReady() then
        print('[carapp] oxmysql is not started. Start oxmysql before carapp.')
        return nil
    end

    return exports.oxmysql:insert_async(query, params or {})
end

local function dbUpdate(query, params)
    if not dbReady() then
        print('[carapp] oxmysql is not started. Start oxmysql before carapp.')
        return 0
    end

    return exports.oxmysql:update_async(query, params or {})
end

local function GeneratePlate()
    local plate = ''
    local chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'

    for _ = 1, 8 do
        local rand = math.random(1, #chars)
        plate = plate .. string.sub(chars, rand, rand)
    end

    return plate
end

local function trim(value)
    return tostring(value or ''):gsub('^%s+', ''):gsub('%s+$', '')
end

local function cleanVehicle(data, editing)
    data = type(data) == 'table' and data or {}
    local brand = trim(data.brand):upper()
    local model = trim(data.model)
    local label = trim(data.label)
    local category = trim(data.category)
    local price = tonumber(data.price) or Config.DefaultPrice or 0

    if brand == '' or label == '' or (not editing and model == '') then
        return nil, editing and 'Brand and display name are required.' or 'Brand, model and display name are required.'
    end

    if not editing and not model:match('^[%w_%-]+$') then
        return nil, 'Model name can use only letters, numbers, underscore and dash.'
    end

    if (#brand > 80 or #label > 120 or #category > 60 or (not editing and #model > 80)) then
        return nil, 'One or more vehicle fields are too long.'
    end

    if price < 0 or price > 2147483647 or price ~= price then
        return nil, 'Enter a price between 0 and 2147483647.'
    end

    return {
        brand = brand,
        model = model,
        label = label,
        category = category ~= '' and category or 'custom',
        price = math.floor(price),
    }
end

local function resolveResourceName(model)
    local target = model
    if type(Config.ResourceOverrides) == 'table' and type(Config.ResourceOverrides[model]) == 'string' and Config.ResourceOverrides[model] ~= '' then
        target = Config.ResourceOverrides[model]
    end
    if type(target) ~= 'string' or target == '' then
        return ''
    end
    if GetResourceState(target) ~= 'missing' then
        return target
    end
    local lowerTarget = target:lower()
    local total = GetNumResources()
    for i = 0, total - 1 do
        local name = GetResourceByFindIndex(i)
        if type(name) == 'string' and name:lower() == lowerTarget then
            return name
        end
    end
    return target
end

local function getVehicles()
    local rows = dbQuery(('SELECT id, brand, model, label, category, price FROM `%s` WHERE active = 1 ORDER BY brand, label'):format(tableName))
    for _, row in ipairs(rows) do
        local resName = resolveResourceName(row.model)
        local state = (type(resName) == 'string' and resName ~= '') and GetResourceState(resName) or 'missing'
        row.resourceName = resName
        row.resourceState = state
        row.started = (state == 'started' or state == 'starting')
    end
    return rows
end

RegisterNetEvent('lb_carapp:server:RequestVehicles', function()
    local src = source
    TriggerClientEvent('lb_carapp:client:ReceiveVehicles', src, getVehicles())
end)

RegisterNetEvent('lb_carapp:server:AddVehicle', function(data)
    local src = source

    if Config.AdminOnlyAdd and not IsPlayerAceAllowed(source, 'carapp.admin') then
        TriggerClientEvent('lb_carapp:client:AddVehicleResult', src, { success = false, message = 'No permission to add vehicles.' })
        return
    end

    local vehicle, errorMessage = cleanVehicle(data or {})
    if not vehicle then
        TriggerClientEvent('lb_carapp:client:AddVehicleResult', src, { success = false, message = errorMessage })
        return
    end

    local exists = dbScalar(('SELECT id FROM `%s` WHERE model = ? LIMIT 1'):format(tableName), { vehicle.model })
    if exists then
        dbUpdate(
            ('UPDATE `%s` SET brand = ?, label = ?, category = ?, price = ?, active = 1 WHERE model = ?'):format(tableName),
            { vehicle.brand, vehicle.label, vehicle.category, vehicle.price, vehicle.model }
        )
    else
        dbInsert(
            ('INSERT INTO `%s` (brand, model, label, category, price, active) VALUES (?, ?, ?, ?, ?, 1)'):format(tableName),
            { vehicle.brand, vehicle.model, vehicle.label, vehicle.category, vehicle.price }
        )
    end

    TriggerClientEvent('lb_carapp:client:AddVehicleResult', src, { success = true, message = exists and 'Vehicle updated.' or 'Vehicle added.' })
    TriggerClientEvent('lb_carapp:client:ReceiveVehicles', src, getVehicles())
end)

RegisterNetEvent('lb_carapp:server:EditVehicle', function(data)
    local src = source

    local function reply(success, message)
        TriggerClientEvent('lb_carapp:client:EditVehicleResult', src, { success = success, message = message })
    end

    if Config.AdminOnlyAdd and not IsPlayerAceAllowed(src, 'carapp.admin') then
        reply(false, 'No permission to edit vehicles.')
        return
    end

    local id = type(data) == 'table' and tonumber(data.id)
    if not id or id < 1 or id > 2147483647 or id % 1 ~= 0 then
        reply(false, 'Invalid vehicle selection.')
        return
    end

    local vehicle, errorMessage = cleanVehicle(data, true)
    if not vehicle then
        reply(false, errorMessage)
        return
    end

    local ok, vehicles = pcall(function()
        if not dbReady() then return nil end

        local affected = dbUpdate(
            ('UPDATE `%s` SET brand = ?, label = ?, category = ?, price = ? WHERE id = ? AND active = 1'):format(tableName),
            { vehicle.brand, vehicle.label, vehicle.category, vehicle.price, id }
        )

        local current = getVehicles()
        if affected > 0 then return current end

        -- A submission with identical values can report zero changed rows.
        for _, row in ipairs(current) do
            if tonumber(row.id) == id and row.brand == vehicle.brand and row.label == vehicle.label
                and row.category == vehicle.category and tonumber(row.price) == vehicle.price then
                return current
            end
        end
    end)

    if not ok or not vehicles then
        reply(false, 'Unable to save this vehicle. Refresh the showroom and try again.')
        return
    end

    TriggerClientEvent('lb_carapp:client:ReceiveVehicles', src, vehicles)
    reply(true, 'Vehicle updated.')
end)

RegisterNetEvent('lb_carapp:server:GiveKeys', function(netId)
    local src = source
    local vehicle = NetworkGetEntityFromNetworkId(netId)

    if GetResourceState('qbx_vehiclekeys') == 'started' then
        exports.qbx_vehiclekeys:GiveKeys(src, vehicle, true)
    end
end)

RegisterNetEvent('lb_carapp:server:SpawnTestVehicle', function(model)
    local src = source
    local vehicleModel = trim(model)

    local exists = dbScalar(('SELECT id FROM `%s` WHERE model = ? AND active = 1 LIMIT 1'):format(tableName), { vehicleModel })
    if not exists then
        TriggerClientEvent('ox_lib:notify', src, {
            type = 'error',
            description = 'This vehicle is not registered in the car database.'
        })
        return
    end

    local plate = 'TEST' .. string.sub(GeneratePlate(), 1, 4)
    TriggerClientEvent('lb_carapp:client:SpawnBoughtVehicle', src, vehicleModel, plate)
end)

RegisterNetEvent('lb_carapp:server:StartVehicleResource', function(model)
    local src = source

    local function reply(success, message, alreadyStarted)
        TriggerClientEvent('lb_carapp:client:StartResourceResult', src, {
            success = success,
            message = message,
            alreadyStarted = alreadyStarted == true,
            model = model,
        })
    end

    if Config.AdminOnlyStart and not IsPlayerAceAllowed(src, 'carapp.admin') then
        reply(false, 'No permission to start vehicle resources.')
        return
    end

    local vehicleModel = trim(model)
    if vehicleModel == '' or not vehicleModel:match('^[%w_%-]+$') then
        reply(false, 'Invalid vehicle resource name.')
        return
    end

    local resName = resolveResourceName(vehicleModel)
    local state = GetResourceState(resName)
    if state == 'started' or state == 'starting' then
        TriggerClientEvent('lb_carapp:client:ReceiveVehicles', src, getVehicles())
        reply(true, ('%s is already running.'):format(resName), true)
        return
    end

    if state == 'missing' or state == 'unknown' then
        pcall(ExecuteCommand, 'refresh')
        Wait(200)
        state = GetResourceState(resName)
    end

    if state == 'missing' or state == 'unknown' then
        TriggerClientEvent('lb_carapp:client:ReceiveVehicles', src, getVehicles())
        reply(false, ('Resource "%s" not found on server.'):format(resName))
        return
    end

    local okCall, started = pcall(StartResource, resName)
    if not okCall or not started then
        pcall(ExecuteCommand, ('ensure %s'):format(resName))
        Wait(200)
        local afterState = GetResourceState(resName)
        started = (afterState == 'started' or afterState == 'starting')
    end

    TriggerClientEvent('lb_carapp:client:ReceiveVehicles', src, getVehicles())
    if started then
        reply(true, ('Started %s.'):format(resName))
    else
        reply(false, ('Could not start "%s". Add ACE: add_ace resource.lb_carapp command.start allow'):format(resName))
    end
end)
