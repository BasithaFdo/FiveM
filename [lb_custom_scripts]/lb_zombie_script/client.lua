local active = false
local zombies = {}
local zombieGroup = nil

local function notify(message, kind)
    if GetResourceState('ox_lib') == 'started' and lib then
        lib.notify({ title = 'PAKE Zombies', description = message, type = kind or 'inform' })
    else
        BeginTextCommandThefeedPost('STRING')
        AddTextComponentSubstringPlayerName(message)
        EndTextCommandThefeedPostTicker(false, false)
    end
end

RegisterNetEvent('pake_zombies:notify', notify)

local function loadModel(model)
    if not IsModelInCdimage(model) or not IsModelValid(model) then return false end
    RequestModel(model)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < timeout do Wait(25) end
    return HasModelLoaded(model)
end

local function getGroundSpawn(origin)
    local angle = math.random() * math.pi * 2.0
    local radius = Config.SpawnRadiusMin + math.random() * (Config.SpawnRadiusMax - Config.SpawnRadiusMin)
    local x = origin.x + math.cos(angle) * radius
    local y = origin.y + math.sin(angle) * radius
    local z = origin.z + 45.0
    local found, groundZ = GetGroundZFor_3dCoord(x, y, z, false)
    return vector3(x, y, found and groundZ or origin.z)
end

local function configureZombie(ped)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityMaxHealth(ped, Config.ZombieHealth)
    SetEntityHealth(ped, Config.ZombieHealth)
    SetPedArmour(ped, Config.ZombieArmour)
    SetPedRelationshipGroupHash(ped, zombieGroup)
    SetPedCanRagdoll(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 5, true)
    SetPedCombatAttributes(ped, 46, true)
    SetPedCombatAbility(ped, 2)
    SetPedCombatRange(ped, 2)
    SetPedSeeingRange(ped, Config.AttackRadius)
    SetPedHearingRange(ped, Config.AttackRadius)
    SetPedAlertness(ped, 3)
    SetPedPathCanUseClimbovers(ped, true)
    SetPedPathCanUseLadders(ped, true)
    SetPedMoveRateOverride(ped, Config.MoveRate)
    SetPedSuffersCriticalHits(ped, false)
    SetPedCanEvasiveDive(ped, false)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetPedKeepTask(ped, true)
    ApplyPedDamagePack(ped, 'BigHitByVehicle', 0.0, 1.0)
end

local function spawnZombie()
    local playerPed = PlayerPedId()
    if IsEntityDead(playerPed) then return end

    local model = Config.Models[math.random(#Config.Models)]
    if not loadModel(model) then return end

    local pos = getGroundSpawn(GetEntityCoords(playerPed))
    local ped = CreatePed(4, model, pos.x, pos.y, pos.z, math.random(0, 359) + 0.0, false, false)
    SetModelAsNoLongerNeeded(model)
    if not DoesEntityExist(ped) then return end

    configureZombie(ped)
    TaskCombatPed(ped, playerPed, 0, 16)
    zombies[#zombies + 1] = ped
end

local function removeAllZombies()
    for i = #zombies, 1, -1 do
        local ped = zombies[i]
        if DoesEntityExist(ped) then DeleteEntity(ped) end
        table.remove(zombies, i)
    end
end

CreateThread(function()
    AddRelationshipGroup('PAKE_ZOMBIE')
    zombieGroup = GetHashKey('PAKE_ZOMBIE')
    SetRelationshipBetweenGroups(5, zombieGroup, GetHashKey('PLAYER'))
    SetRelationshipBetweenGroups(5, GetHashKey('PLAYER'), zombieGroup)
    TriggerServerEvent('pake_zombies:requestState')
end)

RegisterNetEvent('pake_zombies:setState', function(state)
    active = state
    if active then
        notify('Zombie attack started! Stay alive!', 'error')
    else
        removeAllZombies()
        notify('Zombie attack stopped.', 'success')
    end
end)

CreateThread(function()
    while true do
        if not active then
            Wait(1000)
        else
            local playerPed = PlayerPedId()
            local playerPos = GetEntityCoords(playerPed)

            for i = #zombies, 1, -1 do
                local ped = zombies[i]
                if not DoesEntityExist(ped) or IsEntityDead(ped) or #(GetEntityCoords(ped) - playerPos) > Config.DespawnDistance then
                    if DoesEntityExist(ped) then DeleteEntity(ped) end
                    table.remove(zombies, i)
                elseif not IsEntityDead(playerPed) and #(GetEntityCoords(ped) - playerPos) <= Config.AttackRadius then
                    if GetScriptTaskStatus(ped, `SCRIPT_TASK_COMBAT`) == 7 then
                        TaskCombatPed(ped, playerPed, 0, 16)
                    end
                else
                    ClearPedTasks(ped)
                end
            end

            if not IsEntityDead(playerPed) and #zombies < Config.MaxZombiesPerPlayer then
                spawnZombie()
                Wait(Config.RespawnDelayMs)
            else
                Wait(500)
            end
        end
    end
end)

CreateThread(function()
    while true do
        if active then
            SetPlayerMeleeWeaponDamageModifier(PlayerId(), 1.0)
            for _, ped in ipairs(zombies) do
                if DoesEntityExist(ped) and not IsEntityDead(ped) then
                    SetPedCanSwitchWeapon(ped, false)
                end
            end
            Wait(1000)
        else
            Wait(1500)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then removeAllZombies() end
end)

