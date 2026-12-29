
-- NUEE HUB | SERVER V-TEST 30

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

--------------------------------------------------
-- WEBHOOK CONFIG
--------------------------------------------------

local WEBHOOK_URLS = {
    "PASTE_DISCORD_WEBHOOK_1_HERE",
    -- "PASTE_DISCORD_WEBHOOK_2_HERE",
    -- "PASTE_DISCORD_WEBHOOK_3_HERE",
}

local WEBHOOK_TESTER_USER_IDS = {
    -- [123456789] = true,
}

--------------------------------------------------
-- REMOTE
--------------------------------------------------

local remote = ReplicatedStorage:FindFirstChild("NUEE_PlayerRemote")

if remote and not remote:IsA("RemoteFunction") then
    remote:Destroy()
    remote = nil
end

if not remote then
    remote = Instance.new("RemoteFunction")
    remote.Name = "NUEE_PlayerRemote"
    remote.Parent = ReplicatedStorage
end

--------------------------------------------------
-- PLAYER DATA
--------------------------------------------------

local originalStats = {}
local webhookCooldown = {}
local applyCooldown = {}

local function getHumanoid(player)
    local character = player.Character
    if not character then return nil end

    return character:FindFirstChildOfClass("Humanoid")
end

local function getOriginal(player, humanoid)
    local saved = originalStats[player.UserId]

    if not saved or saved.character ~= humanoid.Parent then
        saved = {
            character = humanoid.Parent,
            walkSpeed = humanoid.WalkSpeed,
            jumpPower = humanoid.JumpPower,
            jumpHeight = humanoid.JumpHeight,
            useJumpPower = humanoid.UseJumpPower
        }

        originalStats[player.UserId] = saved
    end

    return saved
end

local function restorePlayer(player, humanoid)
    local saved = getOriginal(player, humanoid)

    humanoid.WalkSpeed = saved.walkSpeed
    humanoid.UseJumpPower = saved.useJumpPower
    humanoid.JumpPower = saved.jumpPower
    humanoid.JumpHeight = saved.jumpHeight
end

local function cacheCharacter(player, character)
    local humanoid = character:WaitForChild("Humanoid", 10)

    if humanoid then
        getOriginal(player, humanoid)
    end
end

Players.PlayerAdded:Connect(function(player)
    player.CharacterAdded:Connect(function(character)
        cacheCharacter(player, character)
    end)

    if player.Character then
        task.spawn(cacheCharacter, player, player.Character)
    end
end)

for _, player in ipairs(Players:GetPlayers()) do
    if player.Character then
        task.spawn(cacheCharacter, player, player.Character)
    end
end

Players.PlayerRemoving:Connect(function(player)
    originalStats[player.UserId] = nil
    webhookCooldown[player.UserId] = nil
    applyCooldown[player.UserId] = nil
end)

--------------------------------------------------
-- WEBHOOK
--------------------------------------------------

local function canTestWebhook(player)
    if game.CreatorType == Enum.CreatorType.User
        and player.UserId == game.CreatorId then
        return true
    end

    return WEBHOOK_TESTER_USER_IDS[player.UserId] == true
end

local function isValidWebhook(url)
    if typeof(url) ~= "string" or url:find("PASTE_") then
        return false
    end

    return url:match("^https://discord%.com/api/webhooks/")
        or url:match("^https://discordapp%.com/api/webhooks/")
end

local function testAllWebhooks(player)
    if not canTestWebhook(player) then
        return {
            ok = false,
            message = "Tidak memiliki izin."
        }
    end

    local now = os.clock()
    local last = webhookCooldown[player.UserId] or 0

    if now - last < 15 then
        return {
            ok = false,
            message = "Tunggu sebelum mengetes lagi."
        }
    end

    webhookCooldown[player.UserId] = now

    local validURLs = {}

    for index, url in ipairs(WEBHOOK_URLS) do
        if index > 10 then break end

        if isValidWebhook(url) then
            table.insert(validURLs, url)
        end
    end

    if #validURLs == 0 then
        return {
            ok = false,
            message = "Belum ada webhook valid."
        }
    end

    -- NAMA PENGIRIM DISCORD
    local payload = HttpService:JSONEncode({
        username = "NUEE WEBHOOK",
        content = "NUEE HUB | Webhook test berhasil."
    })

    local successCount = 0

    for _, url in ipairs(validURLs) do
        local success = pcall(function()
            HttpService:PostAsync(
                url,
                payload,
                Enum.HttpContentType.ApplicationJson,
                false
            )
        end)

        if success then
            successCount += 1
        end
    end

    return {
        ok = successCount > 0,
        message = "Berhasil: "
            .. successCount .. "/" .. #validURLs .. " webhook."
    }
end

--------------------------------------------------
-- REMOTE ACTIONS
--------------------------------------------------

remote.OnServerInvoke = function(player, action, data)

    if action == "GetProfile" then
        local humanoid = getHumanoid(player)

        local result = {
            ok = true,
            username = player.Name,
            displayName = player.DisplayName,
            userId = player.UserId,
            accountAge = player.AccountAge
        }

        if humanoid then
            getOriginal(player, humanoid)

            result.health = humanoid.Health
            result.maxHealth = humanoid.MaxHealth
            result.walkSpeed = humanoid.WalkSpeed
            result.jumpPower = humanoid.JumpPower
            result.jumpHeight = humanoid.JumpHeight
            result.useJumpPower = humanoid.UseJumpPower
        end

        return result
    end

    if action == "ApplyPlayer" then
        local now = os.clock()
        local last = applyCooldown[player.UserId] or 0

        if now - last < 0.2 then
            return {
                ok = false,
                message = "Tunggu sebentar."
            }
        end

        applyCooldown[player.UserId] = now

        if typeof(data) ~= "table" then
            return {ok = false, message = "Data tidak valid."}
        end

        local humanoid = getHumanoid(player)

        if not humanoid then
            return {ok = false, message = "Karakter belum tersedia."}
        end

        local speedEnabled = data.speedEnabled == true
        local jumpEnabled = data.jumpEnabled == true

        local walkSpeed = tonumber(data.walkSpeed)
        local jumpPower = tonumber(data.jumpPower)

        if speedEnabled then
            if not walkSpeed or walkSpeed ~= walkSpeed
                or walkSpeed < 0 or walkSpeed > 100 then
                return {ok = false, message = "WalkSpeed harus 0-100."}
            end
        end

        if jumpEnabled then
            if not jumpPower or jumpPower ~= jumpPower
                or jumpPower < 0 or jumpPower > 150 then
                return {ok = false, message = "JumpPower harus 0-150."}
            end
        end

        local saved = getOriginal(player, humanoid)

        humanoid.WalkSpeed = speedEnabled
            and walkSpeed or saved.walkSpeed

        if jumpEnabled then
            humanoid.UseJumpPower = true
            humanoid.JumpPower = jumpPower
        else
            humanoid.UseJumpPower = saved.useJumpPower
            humanoid.JumpPower = saved.jumpPower
            humanoid.JumpHeight = saved.jumpHeight
        end

        return {
            ok = true,
            message = "Pengaturan player diterapkan."
        }
    end

    if action == "ResetPlayer" then
        local humanoid = getHumanoid(player)

        if not humanoid then
            return {ok = false, message = "Karakter belum tersedia."}
        end

        restorePlayer(player, humanoid)

        return {
            ok = true,
            message = "Statistik dikembalikan."
        }
    end

    if action == "TestWebhook" then
        return testAllWebhooks(player)
    end

    return {
        ok = false,
        message = "Aksi tidak dikenal."
    }
end

print("NUEE SERVER V-TEST 30 READY")
