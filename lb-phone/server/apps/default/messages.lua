-- ============================================================
--  lb-phone | messages.lua (server)

--  HELPERS

function FindDirectChannelId(senderNumber, recipientNumber)
    return MySQL.scalar.await([[
        SELECT c.id FROM phone_message_channels c
        WHERE c.is_group = 0
            AND EXISTS (SELECT TRUE FROM phone_message_members m WHERE m.channel_id = c.id AND m.phone_number = ?)
            AND EXISTS (SELECT TRUE FROM phone_message_members m WHERE m.channel_id = c.id AND m.phone_number = ?)
    ]], { senderNumber, recipientNumber })
end

function CurrentTimestampMs()
    return os.time() * 1000
end

function AssertString(value, argIndex)
    assert(type(value) == "string", "Expected string for argument " .. argIndex .. ", got " .. type(value))
end

function AssertNumber(value, argIndex)
    assert(type(value) == "number", "Expected number for argument " .. argIndex .. ", got " .. type(value))
end

function AssertTable(value, argIndex)
    assert(type(value) == "table", "Expected table for argument " .. argIndex .. ", got " .. type(value))
end

function AssertFunction(value, argIndex)
    assert(type(value) == "function", "Expected function for argument " .. argIndex .. ", got " .. type(value))
end

--  SEND MESSAGE (core logic)

-- SendMessage(senderNumber, recipientNumber, content, attachments, callback, channelId, replyToId)
-- ⚠️ recipientNumber is nil for group messages (channelId is provided instead)
function SendMessage(senderNumber, recipientNumber, content, attachments, callback, channelId, replyToId)
    -- Validate: need at least one of recipientNumber or channelId, and always need senderNumber
    if not (channelId or recipientNumber) or not senderNumber then
        return
    end

    -- Validate: need content or attachments
    if not content then
        local hasAttachments = attachments and #attachments ~= 0
        if not hasAttachments then
            debugprint("No message or attachments provided")
            return
        end
    end

    -- Normalize empty content string to nil
    if content and #content == 0 then
        content = nil
        if not attachments or #attachments == 0 then
            debugprint("No attachments provided")
            return
        end
    end

    -- Block check (direct messages only)
    if recipientNumber then
        local isBlocked = MySQL.scalar.await([[
            SELECT 1 FROM phone_phone_blocked_numbers
            WHERE (phone_number = ? AND blocked_number = ?)
                OR (phone_number = ? AND blocked_number = ?)
        ]], { senderNumber, recipientNumber, recipientNumber, senderNumber })

        if isBlocked then
            debugprint("Message blocked between " .. senderNumber .. " and " .. recipientNumber)
            return
        end
    end

    -- Resolve or create channel
    if not channelId then
        channelId = FindDirectChannelId(senderNumber, recipientNumber)
    end

    local senderSource = GetSourceFromNumber(senderNumber)

    if not channelId then
        -- Create a new direct channel
        channelId = MySQL.insert.await("INSERT INTO phone_message_channels (is_group) VALUES (0)")

        MySQL.update.await(
            "INSERT INTO phone_message_members (channel_id, phone_number) VALUES (?, ?), (?, ?)",
            { channelId, senderNumber, channelId, recipientNumber }
        )

        local recipientSource = GetSourceFromNumber(recipientNumber)

        if senderSource then
            TriggerClientEvent("phone:messages:newChannel", senderSource, {
                id          = channelId,
                lastMessage = content,
                timestamp   = CurrentTimestampMs(),
                number      = recipientNumber,
                isGroup     = false,
                unread      = false,
            })
        end

        if recipientSource then
            TriggerClientEvent("phone:messages:newChannel", recipientSource, {
                id          = channelId,
                lastMessage = content,
                timestamp   = CurrentTimestampMs(),
                number      = senderNumber,
                isGroup     = false,
                unread      = true,
            })
        end
    end

    -- Activity log
    if senderSource and recipientNumber then
        Log("Messages", senderSource, "info",
            L("BACKEND.LOGS.MESSAGE_TITLE"),
            L("BACKEND.LOGS.NEW_MESSAGE", {
                sender    = FormatNumber(senderNumber),
                recipient = FormatNumber(recipientNumber),
                message   = content or "Attachment",
            })
        )
    end

    -- Encode attachments table to JSON if needed
    if type(attachments) == "table" then
        attachments = json.encode(attachments)
    end

    -- Validate reply target
    if replyToId then
        local replyMessage = MySQL.single.await(
            "SELECT id, content, sender, attachments FROM phone_message_messages WHERE id = ? AND channel_id = ?",
            { replyToId, channelId }
        )
        if not replyMessage then
            debugprint("Reply message with id", replyToId, "not found in channel", channelId)
            replyToId = nil
        end
    end

    -- Insert the message
    local messageId = MySQL.insert.await(
        "INSERT INTO phone_message_messages (channel_id, sender, content, attachments, reply_to) VALUES (@channelId, @sender, @content, @attachments, @reply_to)",
        {
            channelId   = channelId,
            sender      = senderNumber,
            content     = content,
            attachments = attachments,
            reply_to    = replyToId,
        }
    )

    if not messageId then
        if callback then callback(false) end
        return
    end

    -- Update channel last_message preview
    local lastMessagePreview = string.sub(content or "Attachment", 1, 50)
    MySQL.update("UPDATE phone_message_channels SET last_message = ? WHERE id = ?", { lastMessagePreview, channelId })

    -- Increment unread count for everyone except sender, reset deleted flag
    MySQL.update("UPDATE phone_message_members SET unread = unread + 1 WHERE channel_id = ? AND phone_number != ?", { channelId, senderNumber })
    MySQL.update("UPDATE phone_message_members SET deleted = 0 WHERE channel_id = ?", { channelId })

    -- Fetch other members to notify
    local otherMembers = MySQL.query.await(
        "SELECT phone_number FROM phone_message_members WHERE channel_id = ? AND phone_number != ?",
        { channelId, senderNumber }
    )

    -- Decode first attachment thumbnail (if attachments is JSON array)
    local thumbnail = nil
    if attachments then
        local decoded = json.decode(attachments)
        if decoded then
            thumbnail = decoded[1]
        end
    end

    -- Pack message payload for efficient client event dispatch
    local packedPayload = msgpack.pack_args(channelId, messageId, senderNumber, content, attachments, replyToId)
    local payloadSize   = #packedPayload

    for _, member in pairs(otherMembers) do
        local memberNumber = member.phone_number
        if memberNumber ~= senderNumber then
            local memberSource = GetSourceFromNumber(memberNumber)
            if memberSource then
                TriggerClientEventInternal("phone:messages:newMessage", memberSource, packedPayload, payloadSize)
            end

            -- Send push notification (skip system messages like call no-answer)
            if content ~= "<!CALL-NO-ANSWER!>" then
                local contact = GetContact(senderNumber, memberNumber)
                SendNotification(memberNumber, {
                    app       = "Messages",
                    title     = (contact and contact.name) or senderNumber,
                    content   = content,
                    thumbnail = thumbnail,
                    avatar    = contact and contact.avatar,
                    showAvatar = true,
                })
            end
        end
    end

    if callback then callback(channelId) end

    TriggerEvent("lb-phone:messages:messageSent", {
        channelId   = channelId,
        messageId   = messageId,
        sender      = senderNumber,
        recipient   = recipientNumber,
        message     = content,
        attachments = attachments,
    })

    return { channelId = channelId, messageId = messageId }
end

-- Export: global alias used by other scripts
SendMessage = SendMessage

--  EXPORTS

exports("SentMoney", function(senderNumber, recipientNumber, amount)
    AssertString(senderNumber, 1)
    AssertString(recipientNumber, 2)
    AssertNumber(amount, 3)
    local rounded = math.floor(amount + 0.5)
    SendMessage(senderNumber, recipientNumber, "<!SENT-PAYMENT-" .. rounded .. "!>")
end)

exports("SendCoords", function(senderNumber, recipientNumber, coords)
    AssertString(senderNumber, 1)
    AssertString(recipientNumber, 2)
    local coordType = type(coords)
    assert(
        coordType == "vector2" or coordType == "vector3" or coordType == "vector4",
        "Expected vector or table with x & y for argument 3, got " .. coordType
    )
    SendMessage(senderNumber, recipientNumber, "<!SENT-LOCATION-X=" .. coords.x .. "Y=" .. coords.y .. "!>")
end)

exports("SendMessage", function(senderNumber, recipientNumber, content, attachments, callback, channelId)
    AssertString(senderNumber, 1)
    AssertString(recipientNumber, 2)
    AssertString(content, 3)
    AssertTable(attachments, 4)
    AssertFunction(callback, 5)
    return SendMessage(senderNumber, recipientNumber, content, attachments, callback, channelId)
end)

--  CALLBACKS

BaseCallback("messages:sendMessage", function(source, phoneNumber, recipientNumber, content, attachments, replyToId, channelId)
    if ContainsBlacklistedWord(source, "Messages", content) then
        return false
    end
    return SendMessage(phoneNumber, recipientNumber, content, attachments, nil, channelId, replyToId)
end)

BaseCallback("messages:createGroup", function(source, ownerNumber, memberNumbers, initialMessage, attachments)
    local channelId = MySQL.insert.await("INSERT INTO phone_message_channels (is_group) VALUES (1)")
    if not channelId then return false end

    -- Add owner as member with ownership flag
    MySQL.update.await(
        "INSERT INTO phone_message_members (channel_id, phone_number, is_owner) VALUES (?, ?, 1)",
        { channelId, ownerNumber }
    )

    -- Build member list and insert each member
    local members = { { number = ownerNumber, isOwner = true } }

    for i, memberNumber in pairs(memberNumbers) do
        MySQL.update.await(
            "INSERT INTO phone_message_members (channel_id, phone_number, is_owner) VALUES (?, ?, 0)",
            { channelId, memberNumber }
        )
        members[i + 1] = { number = memberNumber, isOwner = false }
    end

    local channelData = {
        id          = channelId,
        lastMessage = initialMessage,
        timestamp   = CurrentTimestampMs(),
        name        = nil,
        isGroup     = true,
        members     = members,
        unread      = false,
    }

    -- Notify each member of the new group channel
    for _, memberNumber in pairs(memberNumbers) do
        local memberSource = GetSourceFromNumber(memberNumber)
        if memberSource then
            TriggerClientEvent("phone:messages:newChannel", memberSource, channelData)
        end
    end

    -- Notify the group creator
    TriggerClientEvent("phone:messages:newChannel", source, channelData)

    return SendMessage(ownerNumber, nil, initialMessage, attachments, nil, channelId)
end)

BaseCallback("messages:renameGroup", function(source, phoneNumber, channelId, newName)
    local affected = MySQL.update.await(
        "UPDATE phone_message_channels SET `name` = ? WHERE id = ? AND is_group = 1",
        { newName, channelId }
    )
    local success = affected > 0
    if success then
        TriggerClientEvent("phone:messages:renameGroup", -1, channelId, newName)
    end
    return success
end)

BaseCallback("messages:setGroupPhoto", function(source, phoneNumber, channelId, photoUrl)
    local affected = MySQL.update.await(
        "UPDATE phone_message_channels SET photo = ? WHERE id = ? AND is_group = 1",
        { photoUrl, channelId }
    )
    local success = affected > 0
    if success then
        TriggerClientEvent("phone:messages:setGroupPhoto", -1, channelId, photoUrl)
    end
    return success
end)

BaseCallback("messages:getRecentMessages", function(source, phoneNumber)
    return MySQL.query.await([[
        SELECT
            channel.id AS channel_id,
            channel.is_group,
            channel.`name`,
            channel.photo,
            channel.last_message,
            channel.last_message_timestamp,
            channel_member.phone_number,
            channel_member.is_owner,
            channel_member.unread,
            channel_member.deleted
        FROM
            phone_message_members target_member

        INNER JOIN phone_message_channels channel
            ON channel.id = target_member.channel_id

        INNER JOIN phone_message_members channel_member
            ON channel_member.channel_id = channel.id

        WHERE
            target_member.phone_number = ?

        ORDER BY
            channel.last_message_timestamp DESC
    ]], { phoneNumber })
end)

BaseCallback("messages:getMessages", function(source, phoneNumber, channelId, lastMessageId)
    local query = [[
        SELECT
            m.id,
            m.sender,
            m.content,
            m.attachments,
            m.`timestamp`,
            m.reply_to,
            reply_message.content AS reply_message,
            reply_message.attachments IS NOT NULL AS reply_attachment,
            reply_message.sender AS reply_sender

        FROM phone_message_messages m

        LEFT JOIN phone_message_messages reply_message
            ON reply_message.id = m.reply_to
            AND m.reply_to IS NOT NULL

        WHERE
            m.channel_id = @channelId
            AND EXISTS (SELECT TRUE FROM phone_message_members mem WHERE m.channel_id = @channelId AND mem.phone_number = @phoneNumber)
            {PAGINATION}

        ORDER BY m.id DESC
        LIMIT 25
    ]]

    -- Inject pagination clause when loading older messages
    query = query:gsub("{PAGINATION}", lastMessageId and "AND m.id < @lastId" or "")

    local messages = MySQL.query.await(query, {
        channelId   = channelId,
        phoneNumber = phoneNumber,
        lastId      = lastMessageId,
    })

    if #messages == 0 then return messages end

    -- Build index structures for attaching reactions
    local messageIds = {}
    local messageById = {}
    for i, msg in pairs(messages) do
        messageIds[i]       = msg.id
        messageById[msg.id] = msg
        msg.reactions       = {}
    end

    -- Fetch and attach reactions
    local reactions = MySQL.query.await([[
        SELECT
            message_id,
            reaction,
            COUNT(*) AS reactions,
            CAST(SUM(phone_number = ?) AS INT) AS reacted
        FROM phone_message_reactions
        WHERE message_id IN (?)
        GROUP BY message_id, reaction
    ]], { phoneNumber, messageIds })

    for _, row in pairs(reactions) do
        messageById[row.message_id].reactions[row.reaction] = {
            reactions = row.reactions,
            reacted   = row.reacted > 0,
        }
    end

    return messages
end)

BaseCallback("messages:deleteMessage", function(source, phoneNumber, messageId, channelId)
    if not Config.DeleteMessages then return false end

    -- Check if this is the most recent message (to update channel preview on delete)
    local latestMessageId = MySQL.scalar.await(
        "SELECT MAX(id) FROM phone_message_messages WHERE channel_id = ?",
        { channelId }
    )
    local isDeletingLatest = latestMessageId == messageId

    local affected = MySQL.update.await(
        "DELETE FROM phone_message_messages WHERE id = ? AND sender = ? AND channel_id = ?",
        { messageId, phoneNumber, channelId }
    )
    local success = affected > 0

    if success and isDeletingLatest then
        MySQL.update.await(
            "UPDATE phone_message_channels SET last_message = ? WHERE id = ?",
            { L("APPS.MESSAGES.MESSAGE_DELETED"), channelId }
        )
    end

    if success then
        TriggerClientEvent("phone:messages:messageDeleted", -1, channelId, messageId, isDeletingLatest)
    end

    return success
end)

BaseCallback("messages:addMember", function(source, phoneNumber, channelId, newMemberNumber)
    -- Enforce group member limit if configured
    if type(Config.GroupMessageMemberLimit) == "number" then
        local memberCount = MySQL.scalar.await(
            "SELECT COUNT(1) FROM phone_message_members WHERE channel_id = ?",
            { channelId }
        ) or 0

        if memberCount >= Config.GroupMessageMemberLimit then
            SendNotification(phoneNumber, {
                app        = "Messages",
                title      = L("APPS.MESSAGES.GROUP_MEMBER_LIMIT_NOTIFICATION.TITLE"),
                content    = L("APPS.MESSAGES.GROUP_MEMBER_LIMIT_NOTIFICATION.CONTENT", { limit = Config.GroupMessageMemberLimit }),
                showAvatar = false,
            })
            return false
        end
    end

    local affected = MySQL.update.await(
        "INSERT IGNORE INTO phone_message_members (channel_id, phone_number) VALUES (?, ?)",
        { channelId, newMemberNumber }
    )
    local success = affected > 0

    local newMemberSource = GetSourceFromNumber(newMemberNumber)

    if not success then return false end

    TriggerClientEvent("phone:messages:memberAdded", -1, channelId, newMemberNumber)

    if not newMemberSource then return true end

    -- Send the new member their channel data so it appears on their phone
    local members     = MySQL.Sync.fetchAll(
        "SELECT phone_number AS `number`, is_owner AS isOwner FROM phone_message_members WHERE channel_id = ?",
        { channelId }
    )
    local channelInfo = MySQL.single.await(
        "SELECT `name`, last_message, last_message_timestamp FROM phone_message_channels WHERE id = ?",
        { channelId }
    )

    if #members > 0 and channelInfo then
        TriggerClientEvent("phone:messages:newChannel", newMemberSource, {
            id          = channelId,
            lastMessage = channelInfo.last_message,
            timestamp   = channelInfo.last_message_timestamp,
            name        = channelInfo.name,
            isGroup     = true,
            members     = members,
            unread      = false,
        })
    end

    return true
end)

BaseCallback("messages:removeMember", function(source, requesterNumber, channelId, targetNumber)
    -- Verify requester is a member (and implicitly an owner via app-side checks)
    local isOwner = MySQL.scalar.await(
        "SELECT is_owner FROM phone_message_members WHERE channel_id = ? AND phone_number = ?",
        { channelId, requesterNumber }
    )
    if not isOwner then return false end

    local affected = MySQL.update.await(
        "DELETE FROM phone_message_members WHERE channel_id = ? AND phone_number = ?",
        { channelId, targetNumber }
    )
    local success = affected > 0

    if success then
        TriggerClientEvent("phone:messages:memberRemoved", -1, channelId, targetNumber)
    end

    return success
end)

BaseCallback("messages:leaveGroup", function(source, phoneNumber, channelId)
    local isOwner = MySQL.scalar.await(
        "SELECT is_owner FROM phone_message_members WHERE channel_id = ? AND phone_number = ?",
        { channelId, phoneNumber }
    )

    -- If leaving member is owner, transfer ownership to next member
    if isOwner then
        MySQL.update.await([[
            UPDATE phone_message_members m
            SET is_owner = TRUE
            WHERE m.channel_id = ?
            AND m.phone_number != ?
            LIMIT 1
        ]], { channelId, phoneNumber })

        local newOwner = MySQL.scalar.await(
            "SELECT phone_number FROM phone_message_members WHERE channel_id = ? AND is_owner = TRUE",
            { channelId }
        )
        TriggerClientEvent("phone:messages:ownerChanged", -1, channelId, newOwner)
    end

    local affected = MySQL.update.await(
        "DELETE FROM phone_message_members WHERE channel_id = ? AND phone_number = ?",
        { channelId, phoneNumber }
    )
    local memberLeft = affected > 0

    -- Count remaining members
    local remainingCount = MySQL.scalar.await(
        "SELECT COUNT(1) FROM phone_message_members WHERE channel_id = ?",
        { channelId }
    )
    local groupIsEmpty = remainingCount == 0

    if memberLeft then
        TriggerClientEvent("phone:messages:memberRemoved", -1, channelId, phoneNumber)
    end

    -- Clean up empty group
    if groupIsEmpty then
        MySQL.update.await("DELETE FROM phone_message_channels WHERE id = ?", { channelId })
        debugprint("Deleted group " .. channelId, "due to it being empty")
    end

    return memberLeft
end)

BaseCallback("messages:markRead", function(source, phoneNumber, channelId)
    MySQL.update.await(
        "UPDATE phone_message_members SET unread = 0 WHERE channel_id = ? AND phone_number = ?",
        { channelId, phoneNumber }
    )
    return true
end)

BaseCallback("messages:deleteConversations", function(source, phoneNumber, channelIds)
    if type(channelIds) ~= "table" then
        debugprint("expected table, got " .. type(channelIds))
        return false
    end
    MySQL.update.await(
        "UPDATE phone_message_members SET deleted = 1 WHERE channel_id IN (?) AND phone_number = ?",
        { channelIds, phoneNumber }
    )
    return true
end)

BaseCallback("messages:toggleReaction", function(source, phoneNumber, messageId, reaction, isAdding)
    local message = MySQL.single.await(
        "SELECT channel_id, sender FROM phone_message_messages WHERE id = ?",
        { messageId }
    )

    local channelId    = message and message.channel_id
    local messageSender = message and message.sender

    if not channelId or not messageSender then return false end

    if isAdding then
        MySQL.update.await(
            "INSERT INTO phone_message_reactions (message_id, reaction, phone_number) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE reaction = VALUES(reaction)",
            { messageId, reaction, phoneNumber }
        )
    else
        MySQL.update.await(
            "DELETE FROM phone_message_reactions WHERE message_id = ? AND phone_number = ?",
            { messageId, phoneNumber }
        )
    end

    -- Notify all channel members except the reactor
    local otherMembers = MySQL.query.await(
        "SELECT phone_number FROM phone_message_members WHERE channel_id = ? AND phone_number != ?",
        { channelId, phoneNumber }
    )

    local packedPayload = msgpack.pack_args({
        channelId = channelId,
        messageId = messageId,
        reaction  = reaction,
        toggle    = isAdding,
        reactor   = phoneNumber,
    })
    local payloadSize = #packedPayload

    for _, member in pairs(otherMembers) do
        local memberSource = GetSourceFromNumber(member.phone_number)
        if memberSource then
            TriggerClientEventInternal("phone:messages:toggleReaction", memberSource, packedPayload, payloadSize)
        end
    end

    -- Send push notification to original message sender (not if reacting to own message)
    if isAdding and messageSender ~= phoneNumber then
        local contact = GetContact(phoneNumber, messageSender)
        local reactorName = (contact and contact.name) or phoneNumber

        SendNotification(messageSender, {
            app        = "Messages",
            title      = L("APPS.MESSAGES.REACT_NOTIFICATION.TITLE"),
            content    = L("APPS.MESSAGES.REACT_NOTIFICATION.CONTENT", { name = reactorName, reaction = reaction }),
            avatar     = contact and contact.avatar,
            showAvatar = true,
        })
    end

    return true
end, false, { preventSpam = true })
