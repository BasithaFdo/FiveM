local numberToSource = {}
local settingsCache  = {}
local settingsDirty  = {}

-- sourceToNumber uses a metatable so writes trigger the numberChanged event
local _sourceToNumber = {}
local sourceToNumber  = setmetatable({}, {
    __index = _sourceToNumber,
    __newindex = function(_, playerSource, newNumber)
        local oldNumber = _sourceToNumber[playerSource]
        if newNumber == oldNumber then return end
        TriggerEvent("lb-phone:numberChanged", playerSource, newNumber, oldNumber)
        debugprint("sourceToNumber: " .. playerSource .. " changed from " .. tostring(oldNumber) .. " to " .. tostring(newNumber))
        _sourceToNumber[playerSource] = newNumber
    end,
})

local latestVersion = nil

--  UTILITY — GENERATION

-- Generates a random alphanumeric string of the given length (default 15)
function GenerateString(length)
    length = length or 15
    local result = ""
    for _ = 1, length do
        if math.random(1, 2) == 1 then
            -- Random letter a-z, randomly uppercased
            local char = string.char(math.random(97, 122))
            if math.random(1, 2) == 1 then
                char = char:upper()
            end
            result = result .. char
        else
            result = result .. math.random(1, 9)
        end
    end
    return result
end

-- Generates a unique ID that does not already exist in the given table/column
function GenerateId(tableName, columnName)
    local uniqueId = nil
    local candidate = nil
    while not uniqueId do
        candidate = GenerateString(5)
        local existing = MySQL.Sync.fetchScalar(
            "SELECT `" .. columnName .. "` FROM `" .. tableName .. "` WHERE `" .. columnName .. "` = @id",
            { ["@id"] = candidate }
        )
        uniqueId = (existing == nil)
        if not uniqueId then Wait(50) end
    end
    return candidate
end

-- Generates a phone number that does not already exist in phone_phones
function GeneratePhoneNumber()
    local prefixes  = Config.PhoneNumber.Prefixes
    local numLength = Config.PhoneNumber.Length
    local isUnique  = nil
    local candidate = nil

    while not isUnique do
        local digits = ""
        for _ = 1, numLength do
            digits = digits .. math.random(0, 9)
        end

        if #prefixes == 0 then
            candidate = digits
        else
            local prefix = prefixes[math.random(1, #prefixes)]
            candidate = prefix .. digits
        end

        local existing = MySQL.Sync.fetchScalar(
            "SELECT phone_number FROM phone_phones WHERE phone_number = @number",
            { ["@number"] = candidate }
        )
        isUnique = (existing == nil)
        if not isUnique then Wait(0) end
    end

    return candidate
end

--  LOOKUP HELPERS

function GetEquippedPhoneNumber(playerSource)
    return sourceToNumber[playerSource]
end

function GetSourceFromNumber(phoneNumber)
    if not phoneNumber then return false end
    return numberToSource[phoneNumber] or false
end
exports("GetSourceFromNumber", GetSourceFromNumber)

--  SETTINGS

function GetSettings(phoneNumber)
    return settingsCache[phoneNumber]
end
exports("GetSettings", GetSettings)

-- SetSettings(phoneNumber, settings)
-- Pass nil for settings to clear the cache entry.
-- If CacheSettings is enabled, clearing triggers a DB flush for that number.
function SetSettings(phoneNumber, settings)
    if not settings then
        if settingsDirty[phoneNumber] then
            settingsDirty[phoneNumber] = nil
            if Config.CacheSettings ~= false then
                debugprint("Updating settings in database for", phoneNumber)
                MySQL.update(
                    "UPDATE phone_phones SET settings = ? WHERE phone_number = ?",
                    { json.encode(settingsCache[phoneNumber]), phoneNumber }
                )
            end
        end
    end
    settingsCache[phoneNumber] = settings
end
SetSettings = SetSettings

-- Flushes all dirty settings entries to the database
function SaveAllSettings()
    if Config.CacheSettings == false then return end
    infoprint("info", "Saving all settings")
    for phoneNumber, settings in pairs(settingsCache) do
        if settingsDirty[phoneNumber] then
            MySQL.update(
                "UPDATE phone_phones SET settings = ? WHERE phone_number = ?",
                { json.encode(settings), phoneNumber }
            )
        else
            debugprint("Not saving settings for", phoneNumber, "because no changes were made")
        end
    end
end
SaveAllSettings = SaveAllSettings

--  FACTORY RESET

function PerformFactoryReset(phoneNumber)
    MySQL.update.await("DELETE FROM phone_logged_in_accounts WHERE phone_number = ?", { phoneNumber })

    local affected = MySQL.update.await(
        "UPDATE phone_phones SET is_setup = false, settings = NULL, pin = NULL, face_id = NULL WHERE phone_number = ?",
        { phoneNumber }
    )
    local success = affected > 0

    local playerSource = numberToSource[phoneNumber]
    if success and playerSource then
        TriggerEvent("lb-phone:factoryReset", playerSource, phoneNumber)
        TriggerClientEvent("phone:factoryReset", playerSource)
        SetSettings(phoneNumber, nil)
        numberToSource[phoneNumber] = nil
        sourceToNumber[playerSource] = nil
    end
end

RegisterNetEvent("phone:factoryReset", function()
    local playerSource = source
    local phoneNumber  = GetEquippedPhoneNumber(playerSource)
    if not phoneNumber then return end
    PerformFactoryReset(phoneNumber)
end)

exports("FactoryReset", PerformFactoryReset)

--  LEGACY CALLBACKS

-- "playerLoaded" — resolves the phone number for a connecting player
RegisterLegacyCallback("playerLoaded", function(playerSource, cb)
    local identifier = GetIdentifier(playerSource)
    if not identifier then
        debugprint("playerLoaded: no identifier for source", playerSource)
        return cb()
    end

    debugprint(GetPlayerName(playerSource), playerSource, identifier, "triggered phone:playerLoaded")

    local equippedNumber = GetEquippedPhoneNumber(playerSource)

    -- Non-unique phone mode: one number per identifier
    if not Config.Item.Unique then
        local phoneNumber = MySQL.scalar.await(
            "SELECT phone_number FROM phone_phones WHERE id = ?",
            { identifier }
        )
        if phoneNumber and HasPhoneItem(playerSource, phoneNumber) then
            numberToSource[phoneNumber]    = playerSource
            sourceToNumber[playerSource]   = phoneNumber
            MySQL.update(
                "UPDATE phone_phones SET last_seen = CURRENT_TIMESTAMP WHERE phone_number = ?",
                { phoneNumber }
            )
        end
        return cb(phoneNumber)
    end

    -- Unique phone mode: look up the last equipped phone by identifier
    local lastPhoneNumber = MySQL.scalar.await(
        "SELECT phone_number FROM phone_last_phone WHERE id = ?",
        { identifier }
    )
    debugprint("result from phone_last_phone: ", lastPhoneNumber)

    if lastPhoneNumber then
        debugprint("checking if " .. playerSource .. " has phone with metadata for last phone number equipped")
        if HasPhoneItem(playerSource, lastPhoneNumber) then
            debugprint(playerSource .. " has phone with metadata")
            numberToSource[lastPhoneNumber] = playerSource
            sourceToNumber[playerSource]    = lastPhoneNumber
            MySQL.update(
                "UPDATE phone_phones SET last_seen = CURRENT_TIMESTAMP WHERE phone_number = ?",
                { lastPhoneNumber }
            )
            return cb(lastPhoneNumber)
        end
        debugprint(playerSource .. " doesn't have phone with metadata for last phone number equipped")
        return cb()
    end

    -- No last phone record — check if they have an empty phone item
    debugprint("checking if " .. playerSource .. " has an empty phone")
    if not HasPhoneItem(playerSource) then
        debugprint(playerSource .. " does not have an empty phone")
        return cb()
    end

    -- They have an empty phone: check for a pre-unique-phone record
    debugprint(playerSource .. " does have an empty phone, checking if they have an existing phone from pre-unique phone")
    local unassignedNumber = MySQL.scalar.await(
        "SELECT phone_number FROM phone_phones WHERE id = ? AND assigned = FALSE",
        { identifier }
    )

    if unassignedNumber then
        local setOk = SetPhoneNumber(playerSource, unassignedNumber)
        if not setOk then
            debugprint(playerSource .. " does not have an existing phone from pre-unique phone, or failed to set number to item metadata")
            return cb()
        end

        debugprint(playerSource .. " does have an existing phone from pre-unique phone")
        MySQL.update(
            "UPDATE phone_phones SET assigned = TRUE, last_seen = CURRENT_TIMESTAMP WHERE phone_number = ?",
            { unassignedNumber }
        )
        MySQL.update(
            "INSERT INTO phone_last_phone (id, phone_number) VALUES (?, ?)",
            { identifier, unassignedNumber }
        )
        numberToSource[unassignedNumber] = playerSource
        sourceToNumber[playerSource]     = unassignedNumber
        return cb(unassignedNumber)
    end

    debugprint(playerSource .. " does not have an existing phone from pre-unique phone, or failed to set number to item metadata")
    return cb()
end)

-- "setLastPhone" — called when a player equips or unequips a phone
RegisterLegacyCallback("setLastPhone", function(playerSource, cb, newPhoneNumber)
    local identifier    = GetIdentifier(playerSource)
    local currentNumber = GetEquippedPhoneNumber(playerSource)

    debugprint(
        DebugPlayerName(playerSource), identifier,
        "triggered phone:setLastPhone. old number:", currentNumber,
        "new number:", newPhoneNumber
    )

    SaveBattery(playerSource)

    -- Unequipping (no new number)
    if not newPhoneNumber then
        if identifier then
            MySQL.update("DELETE FROM phone_last_phone WHERE id = ?", { identifier })
        end
        if currentNumber then
            numberToSource[currentNumber]  = nil
            sourceToNumber[playerSource]   = nil
            local playerState = Player(playerSource).state
            playerState.phoneOpen = false
            playerState.phoneName = nil
            if Config.PhoneNumberState ~= false then
                playerState.phoneNumber = nil
            end
            if GetSettings(currentNumber) then
                SetSettings(currentNumber, nil)
            end
        end
        return cb()
    end

    if not identifier then
        debugprint("setLastPhone: no identifier for source", playerSource)
        return cb()
    end

    -- Prevent stealing another player's active phone
    local currentHolder = numberToSource[newPhoneNumber]
    if currentHolder and currentHolder ~= playerSource then
        return cb()
    end

    -- Validate the phone exists in the database
    local exists = MySQL.scalar.await(
        "SELECT 1 FROM phone_phones WHERE phone_number = ?",
        { newPhoneNumber }
    )
    if not exists then
        infoprint("warning", GetPlayerName(playerSource) .. " | " .. playerSource ..
            " tried to use a phone with a number that doesn't exist. This usually happens when you delete the phone from phone_phones, without deleting the phone item from the player's inventory. Phone number: " .. newPhoneNumber)
        return cb()
    end

    MySQL.update.await(
        "INSERT INTO phone_last_phone (id, phone_number) VALUES (?, ?) ON DUPLICATE KEY UPDATE phone_number = ?",
        { identifier, newPhoneNumber, newPhoneNumber }
    )

    -- Clear old number mappings
    if currentNumber then
        numberToSource[currentNumber] = nil
        sourceToNumber[playerSource]  = nil
        if GetSettings(currentNumber) then
            SetSettings(currentNumber, nil)
        end
    end

    numberToSource[newPhoneNumber] = playerSource
    sourceToNumber[playerSource]   = newPhoneNumber
    cb()
end)

-- "generatePhoneNumber" — creates a new phone record and assigns the number
RegisterLegacyCallback("generatePhoneNumber", function(playerSource, cb)
    local identifier = GetIdentifier(playerSource)
    local recordId   = identifier

    debugprint(GetPlayerName(playerSource), playerSource, identifier, "wants to generate a phone number")

    if Config.Item.Unique then
        debugprint("unique phones enabled, checking if " .. GetPlayerName(playerSource) .. " has a phone item without a number assigned")
        if not HasPhoneItem(playerSource) then
            debugprint(GetPlayerName(playerSource) .. " does not have a phone item without a number assigned")
            return cb()
        end
        recordId = GenerateId("phone_phones", "id")
    else
        -- Non-unique mode: warn if number already exists
        local existingNumber = MySQL.scalar.await(
            "SELECT phone_number FROM phone_phones WHERE id = ?",
            { identifier }
        )
        if existingNumber then
            infoprint("warning", GetPlayerName(playerSource) ..
                " wants to generate a phone number, but they already have one. Please set Config.Debug to true, and send the full log in customer-support if this happens again.")
            numberToSource[existingNumber] = playerSource
            sourceToNumber[playerSource]   = existingNumber
            return cb(existingNumber)
        end
    end

    local newNumber = GeneratePhoneNumber()

    MySQL.update.await(
        "INSERT INTO phone_phones (id, owner_id, phone_number) VALUES (?, ?, ?)",
        { recordId, identifier, newNumber }
    )

    TriggerEvent("lb-phone:phoneNumberGenerated", playerSource, newNumber)

    if Config.Item.Unique then
        SetPhoneNumber(playerSource, newNumber)
        MySQL.update.await(
            "UPDATE phone_phones SET assigned = TRUE WHERE phone_number = ?",
            { newNumber }
        )
        MySQL.update.await(
            "INSERT INTO phone_last_phone (id, phone_number) VALUES (?, ?) ON DUPLICATE KEY UPDATE phone_number = ?",
            { GetIdentifier(playerSource), newNumber, newNumber }
        )
    end

    numberToSource[newNumber]    = playerSource
    sourceToNumber[playerSource] = newNumber
    cb(newNumber)
end)

-- "getPhone" — returns phone data for a given phone number (validates item ownership)
RegisterLegacyCallback("getPhone", function(playerSource, cb, phoneNumber)
    debugprint(GetPlayerName(playerSource), "triggered phone:getPhone. checking if they have an item")

    if not HasPhoneItem(playerSource, phoneNumber) then
        debugprint(GetPlayerName(playerSource), "does not have an item")
        return cb()
    end

    debugprint(GetPlayerName(playerSource), "has an item, getting phone data")

    local phoneData = MySQL.single.await(
        "SELECT owner_id, is_setup, settings, `name`, battery FROM phone_phones WHERE phone_number = ?",
        { phoneNumber }
    )

    if not phoneData then
        debugprint(GetPlayerName(playerSource), "does not have any phone data")
        return cb()
    end

    -- Resolve settings: prefer in-memory cache, fall back to DB JSON
    if phoneData.settings then
        local cached = GetSettings(phoneNumber)
        if not cached then
            cached = json.decode(phoneData.settings)
            SetSettings(phoneNumber, cached)
        end
        phoneData.settings = cached
    end

    Player(playerSource).state.phoneName = phoneData.name
    debugprint(GetPlayerName(playerSource), "has phone data")

    -- Auto-assign owner if missing (migration safety)
    if not phoneData.owner_id then
        local id = GetIdentifier(playerSource)
        debugprint(GetPlayerName(playerSource) .. "'s phone does not have an owner, setting owner to " .. id)
        MySQL.update(
            "UPDATE phone_phones SET owner_id = ? WHERE phone_number = ?",
            { id, phoneNumber }
        )
    end

    return cb(phoneData)
end)

-- "isAdmin" — proxies the framework's IsAdmin check
RegisterLegacyCallback("isAdmin", function(playerSource, cb)
    cb(IsAdmin(playerSource))
end)

-- "getCharacterName" — returns firstname/lastname for the player
RegisterLegacyCallback("getCharacterName", function(playerSource, cb)
    local firstname, lastname = GetCharacterName(playerSource)
    cb({ firstname = firstname, lastname = lastname })
end)

--  CALLBACKS

BaseCallback("setSettings", function(playerSource, phoneNumber, newSettings)
    debugprint(playerSource, "saving settings for phone number", phoneNumber)
    settingsDirty[phoneNumber] = true
    SetSettings(phoneNumber, newSettings)
    if Config.CacheSettings == false then
        MySQL.update(
            "UPDATE phone_phones SET settings = ? WHERE phone_number = ?",
            { json.encode(newSettings), phoneNumber }
        )
    end
end)

RegisterCallback("getLatestVersion", function()
    return latestVersion
end)

--  NET EVENTS

RegisterNetEvent("phone:setName", function(newName)
    local playerSource = source
    local phoneNumber  = GetEquippedPhoneNumber(playerSource)
    if not phoneNumber then
        debugprint("phone:setName: no phone number for source", playerSource)
        return
    end

    -- Apply name filter if configured; fall back to character name
    if Config.NameFilter then
        if not newName:match(Config.NameFilter) then
            local firstName, lastName = GetCharacterName(playerSource)
            infoprint("warning", "Player " .. GetPlayerName(playerSource) .. " tried to set an invalid phone name: " .. newName)
            newName = L("BACKEND.MISC.X_PHONE", { name = firstName, lastname = lastName })
        end
    end

    MySQL.Async.execute(
        "UPDATE phone_phones SET `name`=@name WHERE phone_number=@phoneNumber",
        { ["@phoneNumber"] = phoneNumber, ["@name"] = newName }
    )

    if Config.Item.Unique and SetItemName then
        SetItemName(playerSource, phoneNumber, newName)
    end

    local settings = GetSettings(phoneNumber)
    if settings then
        settings.name = newName
    end

    Player(playerSource).state.phoneName = newName
end)

RegisterNetEvent("phone:togglePhone", function(isOpen)
    local playerSource = source
    Player(playerSource).state.phoneOpen = isOpen

    local phoneNumber = GetEquippedPhoneNumber(playerSource)
    if not phoneNumber then
        debugprint("phone:togglePhone: no phone number for source", playerSource)
        return
    end

    if Config.PhoneNumberState ~= false then
        Player(playerSource).state.phoneNumber = phoneNumber
    end
end)

RegisterNetEvent("phone:toggleFlashlight", function(isOn)
    Player(source).state.flashlight = isOn
end)

RegisterNetEvent("phone:finishedSetup", function(settings)
    local playerSource = source
    local phoneNumber  = GetEquippedPhoneNumber(playerSource)
    if not phoneNumber then return end

    SetSettings(phoneNumber, settings)

    MySQL.update(
        "UPDATE phone_phones SET is_setup = true, settings = ? WHERE phone_number = ?",
        { json.encode(settings), phoneNumber }
    )

    if Config.AutoCreateEmail then
        GenerateEmailAccount(playerSource, phoneNumber)
    end
end)

--  LIFECYCLE EVENTS

AddEventHandler("playerDropped", function()
    local playerSource = source
    local phoneNumber  = GetEquippedPhoneNumber(playerSource)
    if not phoneNumber then return end

    Wait(1000)
    SetSettings(phoneNumber, nil)
    numberToSource[phoneNumber] = nil
    sourceToNumber[playerSource] = nil
end)

AddEventHandler("onResourceStop", function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    SaveAllSettings()
end)

AddEventHandler("txAdmin:events:serverShuttingDown", function()
    SaveAllSettings()
end)

--  VERSION CHECK

PerformHttpRequest("https://version.loaf-scripts.com/phone/version.json", function(statusCode, body, headers, err)
    if statusCode ~= 200 then
        debugprint("Failed to get latest script version")
        debugprint("Status:", statusCode)
        debugprint("Body:", body)
        debugprint("Headers:", headers)
        debugprint("Error:", err)
        return
    end
    latestVersion = json.decode(body).latest
end, "GET")
