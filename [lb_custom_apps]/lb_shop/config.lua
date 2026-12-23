Config = {}

Config.App = {
    Id = "shop-247",
    Name = {
        en = "24/7 Shop",
        de = "24/7 Markt",
    },
    Description = {
        en = "Order items, weapons, ammo, and essentials from 24/7.",
        de = "Bestelle Items, Waffen, Munition und Alltagsartikel.",
    },
    Developer = "24/7 Supermarkets",
    Category = "shopping",
    DefaultInstalled = true,
    Removable = true,
    GridOrder = 45,
    IconBackground = "#0f766e",
}

Config.Currency = "$"
Config.DefaultPaymentMethod = "bank" -- "bank" or "cash"
Config.AllowCashPayment = true
Config.AllowBankPayment = true
Config.MaxCartQuantityPerItem = 9999

-- Dynamic server catalog: automatically loads all items from ox_inventory / QBCore / Qbox / ESX
Config.DynamicCatalog = true
Config.DefaultItemPrice = 50 -- Fallback price for server items without a custom price below
Config.IncludeWeapons = true -- Include WEAPON_* items in the shop

-- Items excluded from the dynamic shop catalog
Config.BlacklistedItems = {
    money = true,
    black_money = true,
    cash = true,
    markedbills = true,
}

Config.Categories = {
    { id = "all", label = "All" },
    { id = "weapons", label = "Weapons" },
    { id = "ammo", label = "Ammo & Mods" },
    { id = "tuning", label = "Car Tuning" },
    { id = "drinks", label = "Drinks" },
    { id = "food", label = "Food" },
    { id = "tools", label = "Essentials" },
    { id = "other", label = "Other" },
}

-- Custom prices, categories, or descriptions for specific item IDs.
-- Any other item on the server is still automatically listed and auto-categorized.
Config.ItemOverrides = {
    water = { price = 5, category = "drinks", emoji = "💧", description = "500ml chilled bottled water" },
    sprunk = { price = 8, category = "drinks", emoji = "🥤", description = "Refreshing lemon-lime soda" },
    ecola = { price = 8, category = "drinks", emoji = "🥫", description = "Classic ice-cold cola" },
    coffee = { price = 12, category = "drinks", emoji = "☕", description = "Freshly brewed 24/7 roast" },
    sandwich = { price = 18, category = "food", emoji = "🥪", description = "Fresh turkey & cheese sandwich" },
    burger = { price = 24, category = "food", emoji = "🍔", description = "Hot microwaveable burger" },
    donut = { price = 10, category = "food", emoji = "🍩", description = "Sweet sugar-glazed donut" },
    chips = { price = 9, category = "food", emoji = "🍟", description = "Crispy potato chips" },
    chocolate = { price = 7, category = "food", emoji = "🍫", description = "Rich chocolate candy bar" },
    bandage = { price = 35, category = "tools", emoji = "🩹", description = "Sterile adhesive bandage pack" },
    lighter = { price = 15, category = "tools", emoji = "🔥", description = "Refillable utility lighter" },
    phone = { price = 450, category = "tools", emoji = "📱", description = "Backup smartphone handset" },
    popsbangs_antilag_kit = { price = 1500, category = "tuning", emoji = "🔥" },
    popsbangs_antilag_remover = { price = 500, category = "tuning", emoji = "🔧" },
    popsbangs_valve_control = { price = 750, category = "tuning", emoji = "🎛️" },
    popsbangs_exhaust_stock = { price = 600, category = "tuning", emoji = "💨" },
    popsbangs_exhaust_cobalt = { price = 900, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_cyan = { price = 900, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_turquoise = { price = 900, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_emerald = { price = 900, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_lime = { price = 900, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_ruby = { price = 950, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_orange = { price = 950, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_yellow = { price = 950, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_gold = { price = 1200, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_copper = { price = 1000, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_amethyst = { price = 1100, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_magenta = { price = 1100, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_pearl = { price = 1200, category = "tuning", emoji = "🔥" },
    popsbangs_exhaust_black = { price = 1200, category = "tuning", emoji = "💨" },
}

-- Fallback list if DynamicCatalog is disabled or no framework/inventory is detected
Config.Items = {
    { id = "water", name = "Spring Water", category = "drinks", price = 5, description = "500ml chilled bottled water", emoji = "💧" },
    { id = "sprunk", name = "Sprunk", category = "drinks", price = 8, description = "Refreshing lemon-lime soda", emoji = "🥤" },
    { id = "ecola", name = "eCola", category = "drinks", price = 8, description = "Classic ice-cold cola", emoji = "🥫" },
    { id = "sandwich", name = "Club Sandwich", category = "food", price = 18, description = "Fresh turkey & cheese sandwich", emoji = "🥪" },
    { id = "burger", name = "Bleeder Burger", category = "food", price = 24, description = "Hot microwaveable burger", emoji = "🍔" },
    { id = "bandage", name = "First Aid Bandage", category = "tools", price = 35, description = "Sterile adhesive bandage pack", emoji = "🩹" },
}
