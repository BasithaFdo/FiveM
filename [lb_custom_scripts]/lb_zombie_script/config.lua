Config = {}

-- Zombies created around each player while the event is active.
Config.MaxZombiesPerPlayer = 12
Config.SpawnRadiusMin = 28.0
Config.SpawnRadiusMax = 55.0
Config.DespawnDistance = 100.0
Config.RespawnDelayMs = 2500

-- Only players closer than this distance can be selected as targets.
Config.AttackRadius = 70.0

-- Hard zombie settings.
Config.ZombieHealth = 550
Config.ZombieArmour = 75
Config.MoveRate = 1.35

Config.Models = {
    `u_m_y_zombie_01`,
    `a_m_m_skidrow_01`,
    `a_m_o_tramp_01`,
    `a_m_m_hillbilly_01`,
    `a_f_m_tramp_01`
}

-- Add this permission in server.cfg:
-- add_ace group.admin pake.zombies allow
Config.AcePermission = 'pake.zombies'
