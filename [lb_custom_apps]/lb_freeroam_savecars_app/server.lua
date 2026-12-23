local prefix = 'lb_freeroam_savecars:'
local activeVehicles = {}
local busy = {}
local catalogTable = Config.CatalogTable
assert(catalogTable:match('^[%w_]+$'), 'Invalid CarApp catalog table name')

local function character(source)
    return (exports.qbx_core:GetPlayer(source) or {}).PlayerData
end

local function register(action, handler)
    lib.callback.register(prefix .. action, function(source, ...)
        if Config.RequireAce and not IsPlayerAceAllowed(source, 'freeroam.modcars') then
            return false, 'You do not have access to modified car presets.'
        end

        local player = character(source)
        local citizenid = player and player.citizenid
        if not citizenid then return false, 'Load your Qbox character first.' end
        if busy[citizenid] then return false, 'Wait for your current vehicle request to finish.' end

        busy[citizenid] = true
        local ok, result, message = pcall(handler, source, citizenid, ...)
        busy[citizenid] = nil
        if not ok then
            print(('[freeroam_savecars] %s failed: %s'):format(action, tostring(result)))
            return false, 'Vehicle request failed. Check the server console.'
        end
        return result or false, message
    end)
end

local scalarKeys = {
    'paintType1', 'paintType2', 'pearlescentColor', 'interiorColor',
    'dashboardColor', 'wheelColor', 'wheels', 'wheelSize', 'wheelWidth',
    'plateIndex', 'windowTint', 'xenonColor', 'livery', 'roofLivery', 'bulletProofTyres',
    'driftTyres'
}

local function scalar(value)
    if type(value) == 'boolean' then return value end
    if type(value) == 'number' and value >= -10000 and value <= 10000 then return value end
end

local function copyArray(value, count, kind)
    if type(value) ~= 'table' then return end
    local result = {}
    for i = 1, count do
        local item = value[i]
        if type(item) ~= kind then return end
        if kind == 'number' and not (item >= 0 and item <= 255 and item % 1 == 0) then return end
        result[i] = item
    end
    return result
end

local function cleanProperties(props)
    local result = {}
    for _, key in ipairs(scalarKeys) do
        result[key] = scalar(props[key])
    end
    for key, value in pairs(props) do
        if type(key) == 'string' and #key <= 32 and key:match('^mod[%w]+$') then
            result[key] = scalar(value)
        end
    end
    for _, key in ipairs({ 'color1', 'color2' }) do
        if type(props[key]) == 'number' then
            result[key] = scalar(props[key])
        else
            result[key] = copyArray(props[key], 3, 'number')
        end
    end
    result.neonEnabled = copyArray(props.neonEnabled, 4, 'boolean')
    result.neonColor = copyArray(props.neonColor, 3, 'number')
    result.tyreSmokeColor = copyArray(props.tyreSmokeColor, 3, 'number')
    if type(props.extras) == 'table' then
        result.extras = {}
        for i = 0, 20 do
            local key = tostring(i)
            local value = props.extras[key] or props.extras[i]
            if value == 0 or value == 1 then result.extras[key] = value end
        end
    end
    return result
end

local function activeVehicle(citizenid)
    local entry = activeVehicles[citizenid]
    if not entry then return end
    local vehicle = NetworkGetEntityFromNetworkId(entry.netId)
    if vehicle == entry.entity and DoesEntityExist(vehicle)
        and Entity(vehicle).state.freeroamPresetToken == entry.token then
        return vehicle
    end
    activeVehicles[citizenid] = nil
end

register('save', function(source, citizenid, netId, name, props)
    if type(name) ~= 'string' or #name > 48 or not name:match('^[%w _%-]+$')
        or not name:match('%w') then
        return nil, 'Use up to 48 letters, numbers, spaces, dashes or underscores.'
    end
    name = name:match('^%s*(.-)%s*$')

    if type(netId) ~= 'number' or netId < 1 or netId > 65535 or netId % 1 ~= 0
        or type(props) ~= 'table' then
        return nil, 'Invalid vehicle or modification data.'
    end
    local ped = GetPlayerPed(source)
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if ped == 0 or vehicle == 0 or GetEntityType(vehicle) ~= 2
        or GetVehiclePedIsIn(ped, false) ~= vehicle
        or GetPedInVehicleSeat(vehicle, -1) ~= ped then
        return nil, 'Sit in the driver seat before saving.'
    end

    local plate = GetVehicleNumberPlateText(vehicle) or ''
    if not plate:match('^TEST[%w][%w][%w][%w]%s*$') and vehicle ~= activeVehicle(citizenid) then
        return nil, 'Spawn a vehicle from the LB Car App or Save Cars first.'
    end
    local hash = GetEntityModel(vehicle) & 0xFFFFFFFF
    local catalog = MySQL.query.await(('SELECT model FROM `%s` WHERE active = 1'):format(catalogTable))
    local model
    for _, row in ipairs(catalog) do
        if (joaat(row.model) & 0xFFFFFFFF) == hash then
            model = row.model
            break
        end
    end
    if not model then return nil, 'This model is unavailable in the CarApp catalog.' end

    local existing = MySQL.scalar.await(
        'SELECT id FROM freeroam_modcar_presets WHERE citizenid = ? AND name = ?', { citizenid, name })
    if not existing and MySQL.scalar.await(
        'SELECT COUNT(*) FROM freeroam_modcar_presets WHERE citizenid = ?', { citizenid }) >= Config.MaxPresets then
        return nil, ('You have reached %d presets. Reuse a preset name to update it.'):format(Config.MaxPresets)
    end

    local encoded = json.encode(cleanProperties(props))
    if #encoded > 8192 then return nil, 'The modification data is too large.' end
    MySQL.update.await([[
        INSERT INTO freeroam_modcar_presets (citizenid, name, model, properties)
        VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE model = VALUES(model), properties = VALUES(properties), updated_at = CURRENT_TIMESTAMP
    ]], { citizenid, name, model, encoded })
    return true, ('Saved "%s". Select it in Saved builds to load it.'):format(name)
end)

register('list', function(_, citizenid)
    return MySQL.query.await([[
        SELECT id, name, model FROM freeroam_modcar_presets
        WHERE citizenid = ? ORDER BY updated_at DESC, id DESC
    ]], { citizenid })
end)

register('delete', function(_, citizenid, id)
    if type(id) ~= 'number' or id < 1 or id > 4294967295 or id % 1 ~= 0 then
        return nil, 'Invalid preset.'
    end
    local deleted = MySQL.update.await('DELETE FROM freeroam_modcar_presets WHERE id = ? AND citizenid = ?', { id, citizenid })
    if not deleted or deleted == 0 then return nil, 'Saved build not found.' end
    return true, 'Saved build deleted.'
end)

register('spawn', function(source, citizenid, id)
    if type(id) ~= 'number' or id < 1 or id > 4294967295 or id % 1 ~= 0 then
        return nil, 'Invalid preset.'
    end
    if activeVehicle(citizenid) then
        return nil, 'Store your loaded car before loading another saved vehicle.'
    end

    local row = MySQL.single.await([[
        SELECT name, model, properties FROM freeroam_modcar_presets WHERE id = ? AND citizenid = ?
    ]], { id, citizenid })
    if not row then return nil, 'Preset not found.' end
    local modelActive = MySQL.scalar.await(
        ('SELECT 1 FROM `%s` WHERE model = ? AND active = 1 LIMIT 1'):format(catalogTable), { row.model })
    if not modelActive then return nil, 'This model is no longer active in CarApp.' end

    local player = character(source)
    local ped = GetPlayerPed(source)
    if not player or player.citizenid ~= citizenid or ped == 0 then return end
    if GetVehiclePedIsIn(ped, false) ~= 0 then return nil, 'Exit your current vehicle first.' end

    local props = cleanProperties(json.decode(row.properties))
    props.plate = ('MOD%05d'):format(math.random(0, 99999))
    local netId, vehicle = qbx.spawnVehicle({
        model = row.model,
        spawnSource = ped,
        warp = true,
        props = props,
        bucket = GetPlayerRoutingBucket(source)
    })
    if not netId or not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then
        return nil, 'Could not spawn this model. Check that its resource is running.'
    end

    player = character(source)
    if not player or player.citizenid ~= citizenid then
        DeleteEntity(vehicle)
        return
    end

    local token = ('%s:%s:%s'):format(netId, GetGameTimer(), math.random(1, 1000000000))
    Entity(vehicle).state:set('freeroamPresetToken', token, false)
    activeVehicles[citizenid] = { netId = netId, entity = vehicle, token = token }
    exports.qbx_vehiclekeys:GiveKeys(source, vehicle)
    return true, ('Loaded "%s".'):format(row.name)
end)

register('store', function(_, citizenid)
    local vehicle = activeVehicle(citizenid)
    if not vehicle then return nil, 'You have no active vehicle to store.' end
    for _, ped in ipairs(GetAllPeds()) do
        if GetVehiclePedIsIn(ped, false) == vehicle then
            return nil, 'Everyone must exit the vehicle before you store it.'
        end
    end
    DeleteEntity(vehicle)
    if DoesEntityExist(vehicle) then return nil, 'Could not store the vehicle. Try again.' end
    activeVehicles[citizenid] = nil
    return true, 'Vehicle stored. Your last saved modifications are still available.'
end)
