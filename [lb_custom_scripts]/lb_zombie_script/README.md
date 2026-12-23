# PAKE Zombies for Qbox

Admin-controlled zombie attack event. Each player gets a local group of aggressive zombies. Zombies only chase that player's nearby ped, and dead/despawned zombies are replaced while the event is active.

## Install

1. Copy `lb_zombie_script` into your server `resources` folder.
2. Add these lines to `server.cfg`:

```cfg
ensure lb_zombie_script
add_ace group.admin pake.zombies allow
```

3. Restart the server or run `refresh` and `ensure lb_zombie_script` in the server console.

## Commands

- `/startzombie` — starts the zombie event for all online players.
- `/stopzombie` — stops the event and deletes spawned zombies.

The commands work from server console or for players with the `pake.zombies` ACE permission.

## Configuration

Edit `config.lua` to change zombie count, health, armour, attack distance, movement speed, models, spawn distance, and respawn delay.

Note: GTA/FiveM does not provide a direct per-NPC melee damage multiplier. Hard difficulty is created with high health, armour, combat ability, movement speed, and multiple attackers.
