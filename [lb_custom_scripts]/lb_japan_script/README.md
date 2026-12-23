# PAKE Japan Teleport for Qbox/FiveM

## Features

- `/startjapan` teleports you to `13296.99, 10484.54, 90.37`.
- `/stopjapan` returns you to your previous position.
- `/tpjapan` is an alias for `/startjapan`.
- Your current vehicle travels with you when you are the driver.
- Works as a standalone FiveM resource and is compatible with Qbox.

## Installation

1. Extract `lb_japan_script` into your server `resources` folder.
2. Add this line to `server.cfg`:

```cfg
ensure lb_japan_script
```

3. Restart the server or run these commands in the server console:

```text
refresh
ensure lb_japan_script
```

## Important

The destination is far outside the normal GTA V map. You need a Japan map/MLO
resource installed at those coordinates; otherwise the player may see empty
space or fall through the map.
