-- ─── State ───────────────────────────────────────────────────────────────────
InExportCall        = false
local isVideoCall   = false   -- L0_1: whether the current/pending call is a video call
local isInCall      = false   -- L1_1: true while connected to any call
local activeCallId  = nil     -- L2_1: voice channel/call ID for the active call
local customCallData = nil    -- L4_1: active custom-number call handler table
local callStartTime  = 0      -- L5_1: GetGameTimer() value when the custom call was placed
local customCallAnswered = false -- L6_1: true once the callee has accepted the custom call

local customNumbers  = {}     -- L3_1: static custom numbers  { [numberString] = handlerTable }
local dynamicNumbers = {}     -- L7_1: dynamic custom numbers { [id] = { isValid, customNumber, resource } }
local dynamicNumberCounter = 0 -- L8_1: auto-increment ID for dynamic numbers

-- Tears down an active custom call, logs its duration, and resets all state.
function EndCustomCall_Internal()
    debugprint("EndCustomCall triggered")

    if customCallData then
        local duration = math.floor((GetGameTimer() - callStartTime) / 1000 + 0.5)
        debugprint("Custom call to", customCallData.number, "ended after", duration, "seconds", "answered:", customCallAnswered)
        TriggerServerEvent("phone:logCall", customCallData.number, duration)
    end

    isInCall         = false
    customCallData   = nil
    activeCallId     = nil
    callStartTime    = 0
    customCallAnswered = false

    SetPhoneAction("default")
    SendNUIAction("call:endCall")

    if not phoneOpen then
        PlayCloseAnim()
    end
end

-- Resolves a dialled number against static + dynamic custom numbers.
-- Returns true and sets global state when a match is found; false otherwise.
function ResolveCustomNumber(dialledNumber)
    local handler = customNumbers[dialledNumber]

    if not handler then
        for id, entry in pairs(dynamicNumbers) do
            local ok, result = pcall(function() return entry.isValid(dialledNumber) end)
            if ok and result then
                handler = entry.customNumber
                break
            elseif not ok then
                -- ⚠️ Dynamic validator threw an error – fetch the resource name via native for the log.
                local resourceName = Citizen.InvokeNative(3607903178, nil, 0, Citizen.ResultAsString())
                print(string.format(
                    "\n^1SCRIPT ERROR: Dynamic number validator (id %i, by resource '%s') failed: %s^7\n%s",
                    id,
                    entry.resource,
                    result or "",
                    resourceName or ""
                ))
            end
        end
    end

    if not handler then
        return false
    end

    local sessionId = "CUSTOM_NUMBER_" .. math.random(9999999)

    isInCall             = true
    activeCallId         = sessionId
    customCallData       = handler
    callStartTime        = GetGameTimer()
    customCallAnswered   = false

    Citizen.CreateThreadNow(function()
        local callContext = {
            id     = sessionId,
            number = dialledNumber,
        }

        function callContext.accept()
            if not customCallAnswered and activeCallId == sessionId then
                customCallAnswered = true
                SetPhoneAction("call")
                SendNUIAction("call:connected")
            end
        end

        function callContext.deny()
            if activeCallId == sessionId then
                EndCustomCall_Internal()
            end
        end

        function callContext.setName(name)
            if activeCallId == sessionId then
                SendNUIAction("call:setContactData", { name = name })
            end
        end

        function callContext.hasEnded()
            return activeCallId ~= sessionId
        end

        handler.onCall(callContext)
    end)

    return true
end

-- Forwards in-call events (end, mute/unmute, keypad presses, custom actions)
-- to the active custom-number handler.
function DispatchCustomCallAction(action)
    if not customCallData then return end

    if action == "end" then
        if customCallData.onEnd then
            Citizen.CreateThreadNow(customCallData.onEnd)
        end
        EndCustomCall_Internal()
        return
    end

    if action:find("keypad_") then
        if not customCallData.onKeypad then return end
        local key = action:sub(8)
        if not key then return end
        Citizen.CreateThreadNow(function() customCallData.onKeypad(key) end)
        return
    end

    if customCallData.onAction then
        customCallData.onAction(action)
    end
end

RegisterNUICallback("Phone", function(data, cb)
    if not currentPhone then return end

    local action = data.action
    debugprint("Phone:" .. (action or ""))

    if action == "getContacts" then
        TriggerCallback("getContacts", function(contacts)
            if Config.Companies.Enabled then
                for job, company in pairs(Config.Companies.Contacts) do
                    contacts[#contacts + 1] = {
                        firstname = company.name,
                        avatar    = company.photo,
                        company   = job,
                    }
                end
            end
            cb(contacts)
        end)

    elseif action == "toggleFavourite" then
        TriggerCallback("toggleFavourite", cb, data.number, data.favourite)

    elseif action == "toggleBlock" then
        TriggerCallback("toggleBlock", cb, data.number, data.blocked)

    elseif action == "removeContact" then
        TriggerCallback("removeContact", cb, data.number)

    elseif action == "updateContact" then
        TriggerCallback("updateContact", cb, data.data)

    elseif action == "saveContact" then
        TriggerCallback("saveContact", cb, data.data)

    elseif action == "getRecent" then
        TriggerCallback("getRecentCalls", cb, data.missed == true, data.lastId)

    elseif action == "getBlockedNumbers" then
        TriggerCallback("getBlockedNumbers", function(rows)
            local numbers = {}
            for i, row in pairs(rows) do
                numbers[i] = row.number
            end
            cb(numbers)
        end)

    elseif action == "toggleMute" then
        if not activeCallId then
            return cb(false)
        end
        if customCallData then
            DispatchCustomCallAction(data.toggle and "mute" or "unmute")
            return cb(data.toggle)
        end
        SetCallMuted(data.toggle, activeCallId)
        cb(data.toggle)

    elseif action == "toggleSpeaker" then
        if not activeCallId then
            return cb(false)
        end
        if customCallData then
            DispatchCustomCallAction(data.toggle and "enable_speaker" or "disable_speaker")
            return cb(data.toggle)
        end
        TriggerServerEvent("phone:phone:toggleSpeaker", data.toggle)
        ToggleSpeaker(data.toggle)
        cb(data.toggle)

    elseif action == "sendVoicemail" then
        TriggerCallback("sendVoicemail", cb, data.data)

    elseif action == "getVoiceMails" then
        TriggerCallback("getRecentVoicemails", cb, data.page)

    elseif action == "deleteVoiceMail" then
        TriggerCallback("deleteVoiceMail", cb, data.id)

    elseif action == "keypad" then
        cb("ok")
        if customCallData then
            DispatchCustomCallAction("keypad_" .. data.key)
        end

    elseif action == "call" then
        -- Company call validation
        if data.company then
            if not Config.Companies.Enabled or data.videoCall then
                return cb(false)
            end
            local companyContact = Config.Companies.Contacts[data.company]
            if not companyContact then
                local isService = false
                for _, service in ipairs(Config.Companies.Services) do
                    if service.job == data.company then
                        isService = true
                        break
                    end
                end
                if not isService then
                    return cb(false)
                end
            end
        end

        isVideoCall = data.videoCall
        local result = AwaitCallback("call", data)

        if result == "unknown_number" then
            if ResolveCustomNumber(data.number) then
                return cb("CUSTOM_NUMBER")
            end
            SendNUIAction("call:userUnavailable")
            return cb(false)
        end

        return cb(result)

    elseif action == "answerCall" then
        if IsInCall() then
            debugprint("answerCall: Already in call")
            return
        end
        if IsLive() then
            debugprint("answerCall: Ending live")
            TriggerCallback("instagram:endLive")
        elseif IsWatchingLive() then
            debugprint("answerCall: Leaving live")
            SendNUIAction("instagram:liveEnded", IsWatchingLive())
        end
        debugprint("Answering call", data.callId)
        TriggerServerEvent("phone:sound:stopSound")
        TriggerCallback("answerCall", cb, data.callId)
        cb("ok")

    elseif action == "endCall" then
        EndCall()
        cb("ok")

    elseif action == "flipCamera" then
        ToggleSelfieCam(not IsSelfieCam())

    elseif action == "requestVideoCall" then
        TriggerCallback("requestVideoCall", cb, data.callId, data.peerId)

    elseif action == "answerVideoRequest" then
        TriggerCallback("answerVideoRequest", cb, data.callId, data.accept)
        if data.accept then
            isVideoCall = true
            EnableWalkableCam()
        end

    elseif action == "stopVideoCall" then
        TriggerCallback("stopVideoCall", cb, data.callId)

    elseif action == "stopRingtone" then
        StopPhoneSound()
    end
end)

function EndCall()
    TriggerServerEvent("phone:sound:stopSound")
    TriggerServerEvent("phone:endCall")
    if customCallData then
        DispatchCustomCallAction("end")
    end
end

RegisterNetEvent("phone:phone:setCall")
AddEventHandler("phone:phone:setCall", function(callData)
    if not HasPhoneItem(currentPhone) then
        debugprint("no phone, not showing call")
        return
    end
    if phoneDisabled then
        debugprint("phone is disabled, not showing call")
        return
    end
    if IsPhoneDead() then
        debugprint("phone is dead, not showing call")
        return
    end
    if customCallData or isInCall then
        debugprint("in a (custom?) call", tostring(customCallData), tostring(isInCall))
        return
    end
    if GetServiceBars() == 0 then
        if not (callData.company and Config.Companies.AllowNoService) then
            debugprint("no service, not showing call")
            return
        end
    end
    if IsPedDeadOrDying(PlayerPedId(), false) then
        debugprint("player is dead, not showing call")
        return
    end
    if CanOpenPhone and not CanOpenPhone() then
        debugprint("can't open phone, not showing call")
        return
    end

    isVideoCall = callData.videoCall

    -- Determine per-contact ringtone override
    local ringtoneOverride = nil
    if not callData.hideCallerId
        and settings and settings.sound and settings.sound.ringtones
        and callData.number
        and settings.sound.ringtones[callData.number]
    then
        ringtoneOverride = settings.sound.ringtones[callData.number]
    end

    PlayPhoneSound("ringtone", ringtoneOverride)
    SendNUIAction("incomingCall", callData)
end)

RegisterNetEvent("phone:phone:enableExportCall")
AddEventHandler("phone:phone:enableExportCall", function()
    InExportCall = true
end)

RegisterNetEvent("phone:phone:connectCall")
AddEventHandler("phone:phone:connectCall", function(callId, isOutgoing)
    debugprint("phone:phone:connectCall", callId, isOutgoing)
    isInCall     = true
    activeCallId = callId
    AddToCall(callId)
    if isOutgoing then return end
    StopPhoneSound()
    SetPhoneAction("call")
    SendNUIAction("call:connected")
    if isVideoCall then
        EnableWalkableCam()
    end
end)

RegisterNetEvent("phone:phone:endCall")
AddEventHandler("phone:phone:endCall", function()
    debugprint("phone:phone:endCall")
    local wasInCall = isInCall
    isInCall    = false
    isVideoCall = false
    SetPhoneAction("default")
    DisableWalkableCam()
    if not phoneOpen and wasInCall then
        debugprint("close anim")
        PlayCloseAnim()
    end
    StopPhoneSound()
    RemoveFromCall(activeCallId)
    activeCallId  = nil
    InExportCall  = false
    TriggerServerEvent("phone:sound:stopSound")
    SendNUIAction("call:endCall")
end)

RegisterNetEvent("phone:phone:userUnavailable")
AddEventHandler("phone:phone:userUnavailable", function()
    debugprint("phone:phone:userUnavailable")
    SendNUIAction("call:userUnavailable")
end)

RegisterNetEvent("phone:phone:userBusy")
AddEventHandler("phone:phone:userBusy", function()
    debugprint("phone:phone:userBusy")
    SendNUIAction("call:userBusy")
end)

RegisterNetEvent("phone:phone:videoRequested")
AddEventHandler("phone:phone:videoRequested", function(data)
    debugprint("phone:phone:videoRequested", data)
    SendNUIAction("call:videoRequested", data)
end)

RegisterNetEvent("phone:phone:videoRequestAnswered")
AddEventHandler("phone:phone:videoRequestAnswered", function(accepted)
    debugprint("phone:phone:videoRequestAnswered", accepted)
    SendNUIAction("call:videoRequestAnswered", accepted)
    if accepted then
        isVideoCall = true
        EnableWalkableCam()
    end
end)

RegisterNetEvent("phone:phone:stopVideoCall")
AddEventHandler("phone:phone:stopVideoCall", function()
    debugprint("phone:phone:stopVideoCall")
    SendNUIAction("call:stopVideoCall")
    isVideoCall = false
    DisableWalkableCam()
end)

RegisterNetEvent("phone:phone:contactAdded")
AddEventHandler("phone:phone:contactAdded", function(contact)
    debugprint("phone:phone:contactAdded", contact)
    SendNUIAction("phone:contactAdded", contact)
end)

function IsInCall()
    return isInCall
end

exports("IsInCall", IsInCall)

exports("AddContact", function(contact)
    assert(type(contact) == "table",         "contact must be a table")
    assert(type(contact.number) == "string", "contact.number must be a string")
    assert(type(contact.firstname) == "string", "contact.firstname must be a string")

    local saved = AwaitCallback("saveContact", contact)
    if saved then
        SendNUIAction("phone:contactAdded", contact)
    end
    return saved
end)

exports("UpdateContact", function(contact)
    assert(type(contact) == "table",            "contact must be a table")
    assert(type(contact.number) == "string",    "contact.number must be a string")
    assert(type(contact.firstname) == "string", "contact.firstname must be a string")

    local updated = table.clone(contact)
    updated.oldNumber = updated.oldNumber or updated.number

    TriggerCallback("updateContact", nil, updated)
    SendNUIAction("phone:contactUpdated", contact)
    return true
end)

exports("RemoveContact", function(phoneNumber)
    assert(type(phoneNumber) == "string", "phoneNumber must be a string")
    TriggerCallback("removeContact", nil, phoneNumber)
    SendNUIAction("phone:contactRemoved", phoneNumber)
    return true
end)

function CreateCall(options)
    assert(type(options) == "table", "options must be a table")
    assert(options.number or options.company, "options must contain either a number or company")

    if not currentPhone then
        return debugprint("no phone")
    end

    -- Apply caller-ID setting from player settings if not explicitly set
    if options.hideNumber == nil then
        if settings and settings.phone and settings.phone.showCallerId == false then
            options.hideNumber = true
        end
    end

    if options.company then
        if not Config.Companies.Enabled then
            return debugprint("company calls are disabled in config")
        end

        local found     = false
        local companyLabel = options.company
        local companyContact = Config.Companies.Contacts[options.company]

        if companyContact then
            companyLabel = companyContact.name
            found = true
        else
            for _, service in ipairs(Config.Companies.Services) do
                if service.job == options.company then
                    found = true
                    companyLabel = service.name
                    break
                end
            end
        end

        if not found then
            return debugprint("invalid company")
        end

        debugprint("CreateCall: company", options)
        SendNUIAction("call", {
            company      = options.company,
            companylabel = companyLabel,
            hideCallerId = options.hideNumber == true,
        })
    else
        debugprint("CreateCall: number", options)
        SendNUIAction("call", {
            number       = options.number,
            videoCall    = options.videoCall == true,
            hideCallerId = options.hideNumber == true,
        })
    end
end

exports("CreateCall", CreateCall)

exports("CreateCustomNumber", function(number, handlerData)
    local callerResource = GetInvokingResource()
    assert(type(number) == "string",              "number must be a string")
    assert(type(handlerData) == "table",          "data must be a table")
    assert(type(handlerData.onCall) == "function","data.onCall must be a function")

    if customNumbers[number] then
        return false, "Number already exists"
    end

    customNumbers[number] = {
        resource  = callerResource,
        number    = number,
        onCall    = handlerData.onCall,
        onEnd     = handlerData.onEnd,
        onAction  = handlerData.onAction,
        onKeypad  = handlerData.onKeypad,
    }
    return true
end)

exports("RemoveCustomNumber", function(number)
    local callerResource = GetInvokingResource()
    assert(type(number) == "string", "number must be a string")

    if not customNumbers[number] then
        return false, "Number does not exist"
    end
    if customNumbers[number].resource ~= callerResource then
        return false, "Number was not created by " .. callerResource
    end

    customNumbers[number] = nil
    return true
end)

exports("EndCustomCall", function()
    if customCallData then
        EndCustomCall_Internal()
        return true
    end
    return false
end)

exports("CreateDynamicCustomNumber", function(validator, handlerData)
    local callerResource = GetInvokingResource()
    assert(type(validator) == "function",         "validator must be a function")
    assert(type(handlerData) == "table",          "data must be a table")
    assert(type(handlerData.onCall) == "function","data.onCall must be a function")

    dynamicNumberCounter = dynamicNumberCounter + 1
    local id = dynamicNumberCounter

    dynamicNumbers[id] = {
        isValid      = validator,
        customNumber = handlerData,
        resource     = callerResource,
    }
    return id
end)

exports("RemoveDynamicCustomNumber", function(id)
    local callerResource = GetInvokingResource()
    assert(type(id) == "number", "id must be a number")

    local entry = dynamicNumbers[id]
    if not entry then
        return false, "Dynamic number does not exist"
    end
    if entry.resource ~= callerResource then
        return false, "Dynamic number was not created by " .. callerResource
    end

    dynamicNumbers[id] = nil
    return true
end)

AddEventHandler("onResourceStop", function(resourceName)
    if resourceName == GetCurrentResourceName() then return end

    for number, entry in pairs(customNumbers) do
        if entry.resource == resourceName then
            debugprint("Removed custom number", number, "due to resource stopping")
            if customCallData == entry then
                DispatchCustomCallAction("end")
            end
            customNumbers[number] = nil
        end
    end

    for id, entry in pairs(dynamicNumbers) do
        if entry.resource == resourceName then
            debugprint("Removed dynamic custom number id", id, "due to resource stopping")
            dynamicNumbers[id] = nil
        end
    end
end)
