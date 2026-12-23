local framework_name = nil
local ESX = nil
local QBCore = nil
local using_ox_inventory = false
local catalog_items = {}
local items_by_id = {}

local function is_weapon_item(item_id)
    return type(item_id) == "string" and item_id:sub(1, 7):upper() == "WEAPON_"
end

local function infer_category(raw_id, raw_def)
    local lower = raw_id:lower()
    if is_weapon_item(raw_id) or (type(raw_def) == "table" and raw_def.weapon == true) then
        return "weapons", "🔫"
    end
    if lower:find("^ammo") or lower:find("ammo") or lower:find("bullet") or lower:find("^at_") or lower:find("clip") or lower:find("magazine") then
        return "ammo", "🎯"
    end
    if lower:find("water") or lower:find("cola") or lower:find("sprunk") or lower:find("coffee") or lower:find("tea")
        or lower:find("juice") or lower:find("milk") or lower:find("beer") or lower:find("wine") or lower:find("vodka")
        or lower:find("whiskey") or lower:find("soda") or lower:find("drink")
    then
        return "drinks", "🥤"
    end
    if lower:find("burger") or lower:find("sandwich") or lower:find("bread") or lower:find("pizza") or lower:find("taco")
        or lower:find("donut") or lower:find("chip") or lower:find("choc") or lower:find("candy") or lower:find("snack")
        or lower:find("food") or lower:find("steak") or lower:find("apple") or lower:find("banana")
    then
        return "food", "🍔"
    end
    if lower:find("bandage") or lower:find("med") or lower:find("firstaid") or lower:find("pain") or lower:find("armour")
        or lower:find("armor") or lower:find("phone") or lower:find("radio") or lower:find("lockpick") or lower:find("repair")
        or lower:find("lighter") or lower:find("toolkit") or lower:find("vest")
    then
        return "tools", "🧰"
    end
    return "other", "📦"
end

local function build_item_entry(raw_id, raw_def, image_base_url)
    if type(raw_id) ~= "string" or raw_id == "" then
        return nil
    end
    if Config.BlacklistedItems and Config.BlacklistedItems[raw_id] then
        return nil
    end
    if not Config.IncludeWeapons and is_weapon_item(raw_id) then
        return nil
    end

    local override = Config.ItemOverrides and Config.ItemOverrides[raw_id] or nil
    if override and override.hidden == true then
        return nil
    end

    local raw_price = type(raw_def) == "table" and tonumber(raw_def.price) or nil
    local price = (override and tonumber(override.price))
        or (raw_price and raw_price > 0 and raw_price)
        or Config.DefaultItemPrice

    local label = (override and override.name)
        or (type(raw_def) == "table" and (raw_def.label or raw_def.name))
        or raw_id

    local description = (override and override.description)
        or (type(raw_def) == "table" and type(raw_def.description) == "string" and raw_def.description)
        or ""

    local inferred_cat, inferred_emoji = infer_category(raw_id, raw_def)
    local category = (override and override.category) or inferred_cat
    local emoji = (override and override.emoji) or inferred_emoji

    local image = nil
    if image_base_url then
        local img_file = (type(raw_def) == "table" and type(raw_def.image) == "string" and raw_def.image ~= "")
            and raw_def.image
            or (raw_id .. ".png")
        image = image_base_url .. img_file
    end

    return {
        id = raw_id,
        name = tostring(label),
        category = category,
        price = math.max(1, math.floor(price)),
        description = description,
        emoji = emoji,
        image = image,
    }
end

local function build_server_catalog()
    local list = {}
    local lookup = {}

    if Config.DynamicCatalog then
        local source_items = nil
        local image_base_url = nil

        if using_ox_inventory then
            local ok, ox_items = pcall(function()
                return exports.ox_inventory:Items()
            end)
            if ok and type(ox_items) == "table" and next(ox_items) ~= nil then
                source_items = ox_items
                image_base_url = "https://cfx-nui-ox_inventory/web/images/"
            end
        end

        if not source_items and QBCore and QBCore.Shared and type(QBCore.Shared.Items) == "table" then
            source_items = QBCore.Shared.Items
            if GetResourceState("qb-inventory") == "started" then
                image_base_url = "https://cfx-nui-qb-inventory/html/images/"
            elseif GetResourceState("lj-inventory") == "started" then
                image_base_url = "https://cfx-nui-lj-inventory/html/images/"
            elseif GetResourceState("qs-inventory") == "started" then
                image_base_url = "https://cfx-nui-qs-inventory/html/images/"
            end
        end

        if not source_items and ESX and type(ESX.Items) == "table" and next(ESX.Items) ~= nil then
            source_items = ESX.Items
        end

        if source_items then
            for item_id, item_def in pairs(source_items) do
                local entry = build_item_entry(item_id, item_def, image_base_url)
                if entry then
                    list[#list + 1] = entry
                    lookup[entry.id] = entry
                end
            end
        end
    end

    if #list == 0 then
        for _, item in ipairs(Config.Items) do
            list[#list + 1] = item
            lookup[item.id] = item
        end
    else
        table.sort(list, function(a, b)
            local a_over = Config.ItemOverrides and Config.ItemOverrides[a.id] ~= nil
            local b_over = Config.ItemOverrides and Config.ItemOverrides[b.id] ~= nil
            if a_over ~= b_over then
                return a_over
            end
            return a.name:lower() < b.name:lower()
        end)
    end

    catalog_items = list
    items_by_id = lookup
end

CreateThread(function()
    if GetResourceState("es_extended") == "started" then
        framework_name = "esx"
        ESX = exports["es_extended"]:getSharedObject()
    elseif GetResourceState("qbx_core") == "started" then
        framework_name = "qbox"
    elseif GetResourceState("qb-core") == "started" then
        framework_name = "qb"
        QBCore = exports["qb-core"]:GetCoreObject()
    end

    using_ox_inventory = GetResourceState("ox_inventory") == "started"
    Wait(250)
    build_server_catalog()
end)

local function get_player(src)
    if framework_name == "esx" and ESX then
        return ESX.GetPlayerFromId(src)
    elseif framework_name == "qbox" then
        return exports.qbx_core:GetPlayer(src)
    elseif framework_name == "qb" and QBCore then
        return QBCore.Functions.GetPlayer(src)
    end
    return nil
end

local function get_balances(player)
    if not player then
        return { bank = 0, cash = 0 }
    end

    if framework_name == "esx" then
        local bank_account = player.getAccount("bank")
        return {
            bank = bank_account and math.floor(bank_account.money or 0) or 0,
            cash = math.floor(player.getMoney() or 0),
        }
    end

    local money = player.PlayerData and player.PlayerData.money or {}
    return {
        bank = math.floor(money.bank or 0),
        cash = math.floor(money.cash or 0),
    }
end

local function remove_money(player, method, amount)
    if framework_name == "esx" then
        if method == "bank" then
            local account = player.getAccount("bank")
            if not account or (account.money or 0) < amount then
                return false
            end
            player.removeAccountMoney("bank", amount)
            return true
        else
            if (player.getMoney() or 0) < amount then
                return false
            end
            player.removeMoney(amount)
            return true
        end
    end

    local money = player.PlayerData and player.PlayerData.money or {}
    if (money[method] or 0) < amount then
        return false
    end
    return player.Functions.RemoveMoney(method, amount, "247-shop-purchase") == true
end

local function add_money(player, method, amount)
    if framework_name == "esx" then
        if method == "bank" then
            player.addAccountMoney("bank", amount)
        else
            player.addMoney(amount)
        end
        return
    end
    player.Functions.AddMoney(method, amount, "247-shop-refund")
end

local function can_carry(src, player, item_id, quantity)
    if using_ox_inventory then
        return exports.ox_inventory:CanCarryItem(src, item_id, quantity) == true
    end
    if framework_name == "esx" and player and player.canCarryItem then
        return player.canCarryItem(item_id, quantity) == true
    end
    return true
end

local function give_item(src, player, item_id, quantity)
    if using_ox_inventory then
        local success = exports.ox_inventory:AddItem(src, item_id, quantity)
        return success == true
    end
    if framework_name == "esx" then
        player.addInventoryItem(item_id, quantity)
        return true
    end
    return player.Functions.AddItem(item_id, quantity) == true
end

local function remove_item(src, player, item_id, quantity)
    if using_ox_inventory then
        exports.ox_inventory:RemoveItem(src, item_id, quantity)
        return
    end
    if framework_name == "esx" then
        player.removeInventoryItem(item_id, quantity)
        return
    end
    player.Functions.RemoveItem(item_id, quantity)
end

RegisterNetEvent("lb_shop:server:getBalances", function()
    local src = source
    local player = get_player(src)
    TriggerClientEvent("lb_shop:client:balances", src, get_balances(player))
end)

RegisterNetEvent("lb_shop:server:getCatalog", function()
    local src = source
    if #catalog_items == 0 then
        build_server_catalog()
    end
    local player = get_player(src)
    TriggerClientEvent("lb_shop:client:catalog", src, {
        items = catalog_items,
        balances = get_balances(player),
    })
end)

RegisterNetEvent("lb_shop:server:checkout", function(payload)
    local src = source
    local player = get_player(src)
    if not player then
        TriggerClientEvent("lb_shop:client:checkoutResult", src, {
            success = false,
            error = "Player framework data unavailable.",
            balances = { bank = 0, cash = 0 },
        })
        return
    end

    if type(payload) ~= "table" or type(payload.items) ~= "table" or #payload.items == 0 then
        TriggerClientEvent("lb_shop:client:checkoutResult", src, {
            success = false,
            error = "Your cart is empty.",
            balances = get_balances(player),
        })
        return
    end

    local method = payload.paymentMethod == "cash" and "cash" or "bank"
    if (method == "cash" and not Config.AllowCashPayment) or (method == "bank" and not Config.AllowBankPayment) then
        TriggerClientEvent("lb_shop:client:checkoutResult", src, {
            success = false,
            error = "Selected payment method is disabled.",
            balances = get_balances(player),
        })
        return
    end

    local merged = {}
    local order_list = {}
    local total = 0

    for _, entry in ipairs(payload.items) do
        if type(entry) ~= "table" or type(entry.id) ~= "string" then
            TriggerClientEvent("lb_shop:client:checkoutResult", src, {
                success = false,
                error = "Invalid item in cart.",
                balances = get_balances(player),
            })
            return
        end

        local item_def = items_by_id[entry.id]
        local qty = math.floor(tonumber(entry.quantity) or 0)
        if not item_def or qty < 1 or qty > Config.MaxCartQuantityPerItem then
            TriggerClientEvent("lb_shop:client:checkoutResult", src, {
                success = false,
                error = "Invalid item or quantity.",
                balances = get_balances(player),
            })
            return
        end

        if not merged[item_def.id] then
            merged[item_def.id] = { item = item_def, quantity = qty }
            order_list[#order_list + 1] = merged[item_def.id]
        else
            local new_qty = merged[item_def.id].quantity + qty
            if new_qty > Config.MaxCartQuantityPerItem then
                TriggerClientEvent("lb_shop:client:checkoutResult", src, {
                    success = false,
                    error = ("Maximum %d per item."):format(Config.MaxCartQuantityPerItem),
                    balances = get_balances(player),
                })
                return
            end
            merged[item_def.id].quantity = new_qty
        end
    end

    for _, line in ipairs(order_list) do
        total = total + (line.item.price * line.quantity)
        if not can_carry(src, player, line.item.id, line.quantity) then
            TriggerClientEvent("lb_shop:client:checkoutResult", src, {
                success = false,
                error = ("Not enough inventory space for %s."):format(line.item.name),
                balances = get_balances(player),
            })
            return
        end
    end

    if not remove_money(player, method, total) then
        TriggerClientEvent("lb_shop:client:checkoutResult", src, {
            success = false,
            error = ("Insufficient %s balance."):format(method),
            balances = get_balances(player),
        })
        return
    end

    local added = {}
    for _, line in ipairs(order_list) do
        if not give_item(src, player, line.item.id, line.quantity) then
            for _, rollback_line in ipairs(added) do
                remove_item(src, player, rollback_line.item.id, rollback_line.quantity)
            end
            add_money(player, method, total)
            TriggerClientEvent("lb_shop:client:checkoutResult", src, {
                success = false,
                error = ("Could not add %s to your inventory."):format(line.item.name),
                balances = get_balances(player),
            })
            return
        end
        added[#added + 1] = line
    end

    TriggerClientEvent("lb_shop:client:checkoutResult", src, {
        success = true,
        total = total,
        paymentMethod = method,
        itemCount = #order_list,
        balances = get_balances(player),
    })
end)
