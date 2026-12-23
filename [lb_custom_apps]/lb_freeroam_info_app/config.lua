Config = {
    serverName = 'FreeRoam FiveM',
    welcomeTitle = 'Welcome to FreeRoam Heaven',
    mode = 'Free-for-all',
    welcomeDelay = 2000,
    bannerDuration = 10000,
    reminderInterval = 10 * 60 * 1000,
    reminderDuration = 4000,
    help = 'Want to become an admin? Everyone is welcome to apply.',

    -- category: groups commands into tabs in the menu
    -- icon:     any emoji shown on the command row
    -- accent:   optional hex colour for that row (defaults to the theme colour)
    -- image:    optional HTTPS image URL displayed on the phone's command card
    commands = {
        { name = '/shop',       description = 'Server shop',             category = 'General', icon = '🛒' },
        { name = '/carapp',     description = 'Vehicle app',             category = 'General', icon = '🚗' },
        { name = '/crosshair',  description = 'Customize crosshair (F6)', category = 'General', icon = '🎯' },
        { name = '/sling_weapon', description = 'Open the Weapon Sling panel and adjust your back sling.', category = 'General' },
        { name = 'I', description = 'Open the Clothing menu.', category = 'Keybinds', keybind = true },
        { name = 'Y', description = 'Open Vehicle Controls.', category = 'Keybinds', keybind = true },
        { name = 'F6', description = 'Open Crosshair Settings.', category = 'Keybinds', keybind = true },
        { name = 'F5', description = 'Open the FreeRoam Animation menu. If Freerunning is enabled, use Caps Lock + Left Alt for its toggle.', category = 'Keybinds', keybind = true },
        { name = 'X', description = 'Cancel the current emote.', category = 'Keybinds', keybind = true },
        { name = 'T / Enter / Esc', description = 'Open chat / send a message / close chat.', category = 'Keybinds', keybind = true },
        { name = 'Caps Lock + Left Alt / F5', description = 'Toggle Freerunning. Turn it off to use normal aim and fire controls.', category = 'Freerunning', keybind = true },
        { name = 'Tap Space', description = 'Jump on flat ground or climb near an obstacle.', category = 'Freerunning', keybind = true },
        { name = 'Space + W / A / D / S', description = 'Front flip, side flip, gainer or cork.', category = 'Freerunning', keybind = true },
        { name = 'Hold Left Mouse', description = 'Vault, climb or wallrun near an obstacle. Add E for a tic-tac by a side wall.', category = 'Freerunning', keybind = true },
        { name = 'Hold Right Mouse', description = 'High tricks. This takes over the aim input in Freerunning mode.', category = 'Freerunning', keybind = true },
        { name = 'E / C / R', description = 'Wall flip or extra momentum / slide or press landing / roll when landing.', category = 'Freerunning', keybind = true },
        { name = 'F, then R / Space / X', description = 'Start a tricking combo. Continue with fly, back full or backstep.', category = 'Freerunning', keybind = true },
        { name = 'Space + E / Space + Left Mouse', description = 'Accuracy move / trick variations. Add a trick direction for variations.', category = 'Freerunning', keybind = true },
        { name = 'While hanging: Space / R / F / E / Shift / G', description = 'Jump / backflip / front flip / cast away / climb / let go.', category = 'Freerunning', keybind = true },
        { name = 'Q / G', description = 'Slow motion when enabled / temporary speed boost.', category = 'Freerunning', keybind = true },
        { name = '/pvpstart',   description = 'Start PvP',               category = 'Events',  icon = '⚔️' },
        { name = '/pvpstop',    description = 'Stop PvP',                category = 'Events',  icon = '⚔️' },
        { name = '/startjapan', description = 'Start the Japan event',   category = 'Events',  icon = '🏁' },
        { name = '/stopjapan',  description = 'Stop the Japan event',    category = 'Events',  icon = '🛑', accent = '#ff5d73' },
        { name = '/caradmin',   description = 'Vehicle administration',  category = 'Admin',   icon = '🔧', accent = '#ffb84d' },
        { name = '/freeroam',      description = 'Admin menu',              category = 'Admin',   icon = '🛡️', accent = '#ffb84d' }
    }
}
