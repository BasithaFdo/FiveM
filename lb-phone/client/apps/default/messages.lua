local INTERACTION_ACTIONS = { "sendMessage", "createGroup", "renameGroup" }

function ExtractMemberNumbers(members)
    local numbers = {}
    for i = 1, #members do
        numbers[i] = members[i].number
    end
    return numbers
end

function DecodeAttachments(data)
    if data.attachments then
        if #data.attachments == 0 then
            data.attachments = nil
        else
            data.attachments = json.encode(data.attachments)
        end
    end
end

function BuildRecentMessagesTable(rawMessages)
    local conversations = {}

    local function findConversationIndex(channelId)
        for i = 1, #conversations do
            if conversations[i].id == channelId then
                return i
            end
        end
        return false
    end

    -- First pass: build conversation entries
    for _, msg in ipairs(rawMessages) do
        local idx = findConversationIndex(msg.channel_id)
        if not idx then
            if msg.is_group then
                local entry = {
                    id        = msg.channel_id,
                    lastMessage = msg.last_message,
                    timestamp = msg.last_message_timestamp,
                    name      = msg.name,
                    isGroup   = true,
                    avatar    = msg.photo,
                    members   = { { isOwner = msg.is_owner, number = msg.phone_number } },
                }
                conversations[#conversations + 1] = entry
            elseif msg.phone_number ~= currentPhone then
                local entry = {
                    id          = msg.channel_id,
                    lastMessage = msg.last_message,
                    timestamp   = msg.last_message_timestamp,
                    number      = msg.phone_number,
                    isGroup     = false,
                }
                conversations[#conversations + 1] = entry
            end
        else
            if msg.is_group then
                local members = conversations[idx].members
                members[#members + 1] = { isOwner = msg.is_owner, number = msg.phone_number }
            end
        end
    end

    -- Second pass: apply deleted/unread flags from the current player's own rows
    for _, msg in ipairs(rawMessages) do
        local idx = findConversationIndex(msg.channel_id)
        if idx and msg.phone_number == currentPhone then
            conversations[idx].deleted = msg.deleted
            conversations[idx].unread  = msg.unread > 0
        end
    end

    return conversations
end

function DecodeMessageAttachmentsAndReply(messages)
    for _, msg in ipairs(messages) do
        if msg.attachments then
            msg.attachments = json.decode(msg.attachments)
        end
        if msg.reply_message then
            msg.reply = {
                id         = msg.reply_to,
                sender     = msg.reply_sender,
                message    = msg.reply_message,
                attachment = msg.reply_attachment,
            }
            msg.reply_to        = nil
            msg.reply_sender    = nil
            msg.reply_message   = nil
            msg.reply_attachment = nil
        end
    end
end

RegisterNUICallback("Messages", function(data, cb)
    if not currentPhone then return end

    local action = data.action
    debugprint("Messages:" .. (action or ""))

    if table.contains(INTERACTION_ACTIONS, action) then
        if not CanInteract() then
            return cb(false)
        end
    end

    DecodeAttachments(data)

    if action == "sendMessage" then
        TriggerServerEvent("phone:messages:messageSent", data.number, data.content, data.attachments)
        TriggerCallback("messages:sendMessage", cb, data.number, data.content, data.attachments, data.replyTo, data.id)

    elseif action == "createGroup" then
        TriggerCallback("messages:createGroup", cb, ExtractMemberNumbers(data.members), data.content, data.attachments)

    elseif action == "renameGroup" then
        TriggerCallback("messages:renameGroup", cb, data.id, data.name)

    elseif action == "setGroupAvatar" then
        TriggerCallback("messages:setGroupPhoto", cb, data.id, data.avatar)

    elseif action == "removeGroupAvatar" then
        TriggerCallback("messages:setGroupPhoto", cb, data.id)

    elseif action == "getRecentMessages" then
        local rawMessages = AwaitCallback("messages:getRecentMessages")
        cb(BuildRecentMessagesTable(rawMessages))

    elseif action == "getMessages" then
        TriggerCallback("messages:getMessages", function(messages)
            DecodeMessageAttachmentsAndReply(messages)
            cb(messages)
        end, data.id, data.lastId)

    elseif action == "deleteMessage" then
        if Config.DeleteMessages then
            TriggerCallback("messages:deleteMessage", cb, data.id, data.channel)
        end

    elseif action == "addMember" then
        TriggerCallback("messages:addMember", cb, data.id, data.number)

    elseif action == "removeMember" then
        TriggerCallback("messages:removeMember", cb, data.id, data.number)

    elseif action == "leaveGroup" then
        TriggerCallback("messages:leaveGroup", cb, data.id)

    elseif action == "markRead" then
        TriggerCallback("messages:markRead", cb, data.id)

    elseif action == "deleteConversations" then
        TriggerCallback("messages:deleteConversations", cb, data.channels)

    elseif action == "toggleReaction" then
        TriggerCallback("messages:toggleReaction", cb, data.messageId, data.reaction, data.toggle)
    end
end)

RegisterNetEvent("phone:messages:newMessage")
AddEventHandler("phone:messages:newMessage", function(channelId, messageId, sender, content, rawAttachments, replyData)
    local attachments = {}
    if rawAttachments then
        attachments = json.decode(rawAttachments) or {}
    end

    local reply = nil
    if replyData then
        reply = {
            sender     = replyData.sender,
            message    = replyData.content,
            attachment = replyData.attachments ~= nil,
        }
    end

    SendNUIAction("messages:newMessage", {
        channelId   = channelId,
        messageId   = messageId,
        sender      = sender,
        content     = content,
        attachments = attachments,
        reply       = reply,
    })
end)

RegisterNetEvent("phone:messages:messageDeleted")
AddEventHandler("phone:messages:messageDeleted", function(channelId, messageId, isLastMessage)
    SendNUIAction("messages:messageDeleted", {
        channelId     = channelId,
        messageId     = messageId,
        isLastMessage = isLastMessage,
    })
end)

RegisterNetEvent("phone:messages:renameGroup")
AddEventHandler("phone:messages:renameGroup", function(channelId, name)
    SendNUIAction("messages:renameGroup", { channelId = channelId, name = name })
end)

RegisterNetEvent("phone:messages:setGroupPhoto")
AddEventHandler("phone:messages:setGroupPhoto", function(channelId, avatar)
    SendNUIAction("messages:setGroupAvatar", { channelId = channelId, avatar = avatar })
end)

RegisterNetEvent("phone:messages:memberAdded")
AddEventHandler("phone:messages:memberAdded", function(channelId, number)
    SendNUIAction("messages:addMember", { channelId = channelId, number = number })
end)

RegisterNetEvent("phone:messages:memberRemoved")
AddEventHandler("phone:messages:memberRemoved", function(channelId, number)
    SendNUIAction("messages:removeMember", { channelId = channelId, number = number })
end)

RegisterNetEvent("phone:messages:ownerChanged")
AddEventHandler("phone:messages:ownerChanged", function(channelId, number)
    SendNUIAction("messages:changeOwner", { channelId = channelId, number = number })
end)

RegisterNetEvent("phone:messages:newChannel")
AddEventHandler("phone:messages:newChannel", function(channelData)
    SendNUIAction("messages:newChannel", channelData)
end)

RegisterNetEvent("phone:messages:toggleReaction")
AddEventHandler("phone:messages:toggleReaction", function(reactionData)
    SendNUIAction("messages:toggleReaction", reactionData)
end)
