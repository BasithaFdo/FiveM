# PAKE Car App

Modern Qbox car spawn app with database vehicle management.

## Install

1. Put the `carapp` folder in your server `resources` folder.
2. Import `carapp/sql/install.sql` into your FiveM MySQL database.
3. Add this to `server.cfg` after `oxmysql`, `ox_lib`, `qbx_core`, and `qbx_vehiclekeys`:

```cfg
ensure carapp
```

4. In game, use:

```text
/carapp
```

## Add New Cars

Open `/carapp`, click `Add vehicle`, enter:

- Brand: car brand, example `BMW`
- Spawn Model: exact vehicle spawn code, example `m3g80`
- Display Name: name shown in UI, example `BMW M3 G80`
- Category: optional, example `sports`
- Price: optional

The car is saved to the `carapp_vehicles` database table. No need to edit `config.lua` for cars.

## Edit Existing Cars

Click **Edit** on any vehicle card to change the brand, display name, category, or price. The spawn code stays locked. Saves update the existing vehicle in the database.

For an existing installation, keep your current database and configuration, replace the resource files, then run `restart carapp` in the server console. There is no SQL migration.

## Config

`config.lua` only keeps app settings:

```lua
Config.Command = 'carapp'
Config.TableName = 'carapp_vehicles'
Config.DefaultPrice = 0
Config.AdminOnlyAdd = false
```

Set `Config.AdminOnlyAdd = true` if you want only admins with `carapp.admin` ACE permission to add and edit cars. The default allows all players who can open the app to make changes.
