Config = {}

Config.App = {
    key = 'FreeRoamAdmin',
    name = 'FreeRoam Admin',
    defaultApp = true,
    game = false
}

Config.PermissionAce = 'pake.adminapp'
Config.AcceptLegacyAce = true

Config.AdminGroups = {
    admin = true,
    god = true,
    mod = true
}

Config.UseQboxJobs = true
Config.AllowedJobs = {
    police = 4,
    ambulance = 4
}

Config.VehicleSpawnDistance = 5.0
Config.RestorePedModel = 'mp_m_freemode_01'
Config.Japan = vector4(13296.99, 10484.54, 90.37, 39.69)

Config.QuickVehicles = {
    { label = 'Sultan RS', model = 'sultanrs' },
    { label = 'Elegy', model = 'elegy' },
    { label = 'Police Cruiser', model = 'police' },
    { label = 'Baller', model = 'baller' }
}

Config.WeatherTypes = {
    'EXTRASUNNY',
    'CLEAR',
    'CLOUDS',
    'OVERCAST',
    'RAIN',
    'THUNDER',
    'FOGGY',
    'XMAS',
    'SNOWLIGHT'
}

Config.AddonPeds = {
    '2019_FFH',
    'AdvWarfareMarine',
    'a_m_y_runner_01',
    'Beavis',
    'BlackPanther',
    'Butthead',
    'Calamardo',
    'CrossBones',
    'DarthVader',
    'Deadpool',
    'FreddyKrueger',
    'Ghillie',
    'Goku',
    'hansolo',
    'Homer',
    'Jason',
    'Kermit',
    'KyloRen',
    'Leatherface',
    'Lisa',
    'MMyers',
    'Nc_Pepe',
    'Patrick',
    'RENAME',
    'RobocopV2',
    'Shrek',
    'Skeleton',
    'SlenderMan',
    's_m_y_swat_01',
    'Sonic',
    'StormTrooper',
    'STR_OptimusPrimeBIG',
    't600',
    'thanos_gotg',
    'ThePredator',
    'Thor_IW',
    'WarMachinemk3',
    'wick2',
    'WMmk2',
    'yondu',
    'Phantom67'
}

Config.DefaultAmmo = 120
Config.Weapons = {
    { item = 'WEAPON_ARSKELGMSHOP', label = 'ICED Skeleton AR', ammo = 'ammo-rifle' },
    { item = 'WEAPON_ICEDAK15SBRGMSHOP', label = 'ICED AR15 SBR', ammo = 'ammo-rifle' },
    { item = 'WEAPON_ICEDARP762GMSHOP', label = 'ICED ARP 762', ammo = 'ammo-rifle2' },
    { item = 'WEAPON_ICEDBULLPUPGMSHOP', label = 'ICED Bullpup', ammo = 'ammo-rifle' },
    { item = 'WEAPON_ICEDPITGMSHOP', label = 'ICED Pitviper', ammo = 'ammo-9' },
    { item = 'WEAPON_ICEDSBRGMSHOP', label = 'ICED SBR', ammo = 'ammo-rifle' },
    { item = 'WEAPON_ICEDTIRGMSHOP', label = 'ICED DTIR', ammo = 'ammo-rifle' },
    { item = 'WEAPON_SUBXDGMSHOP', label = 'SUB XD', ammo = 'ammo-9' },
    { item = 'WEAPON_UMP45ROSEGMSHOP', label = 'Rose Gold UMP45', ammo = 'ammo-45' }
}

Config.Launchers = {
    { id = 'japan', label = 'Japan', description = 'Travel to Japan', command = 'startjapan', resource = 'lb_japan_script' }
}
