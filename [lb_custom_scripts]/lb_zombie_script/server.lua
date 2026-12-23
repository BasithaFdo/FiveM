local zombieEventActive = false

local function canControl(source)
    return source == 0 or IsPlayerAceAllowed(source, Config.AcePermission)
end

RegisterCommand('startzombie', function(source)
    if not canControl(source) then
        TriggerClientEvent('pake_zombies:notify', source, 'You do not have permission.', 'error')
        return
    end

    if zombieEventActive then
        if source > 0 then
            TriggerClientEvent('pake_zombies:notify', source, 'Zombie event is already running.', 'error')
        end
        return
    end

    zombieEventActive = true
    TriggerClientEvent('pake_zombies:setState', -1, true)
    print('[lb_zombie_script] Zombie event started.')
end, false)

RegisterCommand('stopzombie', function(source)
    if not canControl(source) then
        TriggerClientEvent('pake_zombies:notify', source, 'You do not have permission.', 'error')
        return
    end

    zombieEventActive = false
    TriggerClientEvent('pake_zombies:setState', -1, false)
    print('[lb_zombie_script] Zombie event stopped and zombies removed.')
end, false)

RegisterNetEvent('pake_zombies:requestState', function()
    TriggerClientEvent('pake_zombies:setState', source, zombieEventActive)
end)

