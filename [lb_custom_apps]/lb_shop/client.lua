local latest_balances = { bank = 0, cash = 0 }
local pending_catalog_callbacks = {}

local function build_meta_payload()
    return {
        currency = Config.Currency,
        defaultPaymentMethod = Config.DefaultPaymentMethod,
        allowCash = Config.AllowCashPayment,
        allowBank = Config.AllowBankPayment,
        maxQuantity = Config.MaxCartQuantityPerItem,
        categories = Config.Categories,
        balances = latest_balances,
    }
end

local function push_state_to_ui()
    if GetResourceState("lb-tablet") == "started" then
        pcall(function() exports["lb-tablet"]:SendCustomAppMessage(Config.App.Id, "sky-phone-app:message", { type = "shop:state", data = build_meta_payload() }) end)
    end
    if GetResourceState("lb-phone") ~= "started" then return end
    exports["lb-phone"]:SendCustomAppMessage(Config.App.Id, {
        type = "sky-phone-app:message",
        payload = {
            type = "shop:state",
            data = build_meta_payload(),
        },
    })
end

local function register_shop_app(host)
    if GetResourceState(host) ~= "started" then
        return
    end

    

    local function resolve_text(val, fallback)
        if type(val) == "table" then
            return tostring(val.en or val[1] or select(2, next(val)) or fallback)
        end
        if type(val) == "string" and val ~= "" then
            return val
        end
        return fallback
    end

    local ok, success, err = pcall(function()
        return exports[host]:AddCustomApp({
            identifier = Config.App.Id,
            name = resolve_text(Config.App.Name, "24/7 Shop"),
            description = resolve_text(Config.App.Description, "Order items from 24/7."),
            developer = Config.App.Developer,
            defaultApp = Config.App.DefaultInstalled ~= false,
            ui = host == "lb-tablet" and "ui/index.html" or "lb_shop/ui/index.html",
            icon = host == "lb-tablet" and "ui/icon.svg" or "nui://lb_shop/ui/icon.svg",
            onOpen = function()
                TriggerServerEvent("lb_shop:server:getBalances")
                SetTimeout(250, function()
                    pcall(push_state_to_ui)
                end)
            end,
        })
    end)

    if ok and (success or err == "APP_ALREADY_EXISTS") then
        return true
    end
    if ok and err then
        print(("[lb_shop] Failed to register custom app: %s"):format(tostring(err)))
    end
    return false
end

local function ensure_shop_registered(host)
    CreateThread(function()
        for _ = 1, 15 do
            if register_shop_app(host) then
                return
            end
            Wait(1000)
        end
    end)
end

AddEventHandler("onClientResourceStart", function(res)
    if res == "lb-phone" or res == "lb-tablet" then
        Wait(500)
        ensure_shop_registered(res)
    end
end)

CreateThread(function()
    Wait(1000)
    ensure_shop_registered("lb-phone")
    ensure_shop_registered("lb-tablet")
end)

RegisterNetEvent("lb_shop:client:balances", function(balances)
    if type(balances) == "table" then
        latest_balances = balances
        pcall(push_state_to_ui)
    end
end)

RegisterNetEvent("lb_shop:client:catalog", function(data)
    if type(data) == "table" and type(data.balances) == "table" then
        latest_balances = data.balances
    end

    local callbacks = pending_catalog_callbacks
    pending_catalog_callbacks = {}
    for _, cb in ipairs(callbacks) do
        cb({
            ok = true,
            items = type(data) == "table" and data.items or Config.Items,
            balances = latest_balances,
        })
    end
end)

RegisterNetEvent("lb_shop:client:checkoutResult", function(result)
    if type(result) == "table" and type(result.balances) == "table" then
        latest_balances = result.balances
    end

    if GetResourceState("lb-tablet") == "started" then
        pcall(function() exports["lb-tablet"]:SendCustomAppMessage(Config.App.Id, "sky-phone-app:message", { type = "shop:checkoutResult", data = result }) end)
    end

    pcall(function()
        exports["lb-phone"]:SendCustomAppMessage(Config.App.Id, {
            type = "sky-phone-app:message",
            payload = {
                type = "shop:checkoutResult",
                data = result,
            },
        })
    end)

    if type(result) == "table" and result.success then
        pcall(function()
            exports["lb-phone"]:SendNotification({
                app = Config.App.Id,
                title = "24/7 Shop",
                content = ("Order confirmed! Paid %s%s via %s."):format(
                    Config.Currency,
                    tostring(result.total or 0),
                    tostring(result.paymentMethod or "bank")
                ),
            })
        end)
    end
end)

RegisterNUICallback("shop:getData", function(_, cb)
    TriggerServerEvent("lb_shop:server:getBalances")
    cb({
        ok = true,
        data = build_meta_payload(),
    })
end)

RegisterNUICallback("shop:getCatalog", function(_, cb)
    local resolved = false
    local function finish(payload)
        if not resolved then
            resolved = true
            cb(payload)
        end
    end

    pending_catalog_callbacks[#pending_catalog_callbacks + 1] = finish
    TriggerServerEvent("lb_shop:server:getCatalog")

    SetTimeout(5000, function()
        if not resolved then
            finish({
                ok = true,
                items = Config.Items,
                balances = latest_balances,
            })
        end
    end)
end)

RegisterNUICallback("shop:checkout", function(data, cb)
    TriggerServerEvent("lb_shop:server:checkout", data)
    cb({ ok = true })
end)
