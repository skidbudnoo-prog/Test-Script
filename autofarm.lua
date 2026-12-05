

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then return end

pcall(function()
    local thrown = workspace:FindFirstChild("Thrown")
    if thrown then thrown:Destroy() end
end)

pcall(function()
    local resources = ReplicatedStorage:FindFirstChild("Resources")
    if resources then resources:Destroy() end
end)

local SharedEnv = (typeof(getgenv) == "function" and getgenv()) or _G

if SharedEnv.KillCaps == nil then
    SharedEnv.KillCaps = 0
end

if SharedEnv.AutoExecute == nil then
    SharedEnv.AutoExecute = true
end

local settings = {
    country = SharedEnv.SetCountry or "United States",
    webhookUrl = SharedEnv.FarmWebhookUrl or ""
}

SharedEnv.SetCountry = settings.country

local KillCaps = math.max(0, math.floor(tonumber(SharedEnv.KillCaps) or 0))

local function CleanUsername(value)
    if typeof(value) ~= "string" then return nil end
    value = value:match("^%s*(.-)%s*$")
    return value ~= "" and value or nil
end

local MainAccount = CleanUsername(SharedEnv.MainAccount) or ""
local AltAccounts = {}
local SeenAccounts = {}

if typeof(SharedEnv.AltAccounts) == "table" then
    for _, username in pairs(SharedEnv.AltAccounts) do
        local cleaned = CleanUsername(username)

        if cleaned and not SeenAccounts[cleaned:lower()] then
            SeenAccounts[cleaned:lower()] = true
            table.insert(AltAccounts, cleaned)
        end
    end
end

local Config = {
    MainPosition = Vector3.new(286, 440, 474),
    AltPosition = Vector3.new(285, 440, 470),
    DisableAltCollisions = true,
    AutoEmoteAndSwitch = true,
    AutoScriptURL = "https://raw.githubusercontent.com/REES-oss/Loaders/refs/heads/main/auto.luau",
    KillCounter = true,
    PositionCheckInterval = 0.5,
    SkillKey = Enum.KeyCode.Four,
    MobileSkillName = "Jet Dive",
    MobileButtonSearchTimeout = 8,
    SkillWaitBeforeReset = 2.9,
    CycleWaitAfterMainSpawn = 3.2,
    KeyPressDuration = 0.12,
}

local IsMobile = UserInputService.TouchEnabled
    and not UserInputService.KeyboardEnabled

local function FindPlayer(username)
    if not username or username == "" then return nil end

    for _, player in ipairs(Players:GetPlayers()) do
        if player.Name:lower() == username:lower() then
            return player
        end
    end

    return nil
end

local IsMain = MainAccount ~= ""
    and LocalPlayer.Name:lower() == MainAccount:lower()

local IsAlt = false

for _, username in ipairs(AltAccounts) do
    if LocalPlayer.Name:lower() == username:lower() then
        IsAlt = true
        break
    end
end

if not IsMain and not IsAlt then
    warn("[FARM] ACCOUNT IS NOT CONFIGURED")
    return
end

if IsMain and #AltAccounts == 0 then
    warn("[FARM] NO ALT ACCOUNTS CONFIGURED")
    return
end

local AssignedPosition = IsMain and Config.MainPosition or Config.AltPosition

local Character
local Humanoid
local RootPart
local CharacterReady = false
local CharacterGeneration = 0
local CollisionConnection

local FarmedKills = 0
local AltDeathCount = 0
local FarmOverlayLabel = nil
local CountedDeathHumanoids = {}

local function UpdateFarmDisplay()
    if not FarmOverlayLabel then return end

    if IsMain then
        FarmOverlayLabel.Text = "FARMED KILLS: " .. tostring(FarmedKills)
    elseif IsAlt then
        FarmOverlayLabel.Text = "SKIBIDI ALT"
    end
end

local function GetCharacterComponents()
    local char = LocalPlayer.Character
    if not char then return nil end

    local humanoid = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")

    if not humanoid or not root or humanoid.Health <= 0 then
        return nil
    end

    return char, humanoid, root
end

local function WaitForLocalCharacter(timeout)
    local started = os.clock()

    repeat
        local char, humanoid, root = GetCharacterComponents()

        if char and humanoid and root then
            Character = char
            Humanoid = humanoid
            RootPart = root
            CharacterReady = true
            return true
        end

        RunService.Heartbeat:Wait()
    until os.clock() - started >= (timeout or 30)

    return false
end

local function RequestLocalReset()
    local char, humanoid = GetCharacterComponents()
    if not char or not humanoid then return false end

    local success = pcall(function()
        humanoid.Health = 0
    end)

    return success
end

local function NormalizeSkillText(value)
    if typeof(value) ~= "string" then
        return ""
    end

    value = value:lower()
    value = value:gsub("%s+", " ")
    value = value:match("^%s*(.-)%s*$")

    return value
end

local function IsGuiVisible(guiObject)
    local current = guiObject

    while current and current ~= game do
        if current:IsA("GuiObject") and not current.Visible then
            return false
        end

        current = current.Parent
    end

    return true
end

local function FindJetDiveButton()
    local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not playerGui then return nil end

    local targetName = NormalizeSkillText(Config.MobileSkillName)

    for _, object in ipairs(playerGui:GetDescendants()) do
        if object:IsA("GuiButton") then
            local buttonText = ""

            if object:IsA("TextButton") then
                buttonText = NormalizeSkillText(object.Text)
            end

            if buttonText == targetName then
                if IsGuiVisible(object) and object.Active then
                    return object
                end
            end

            for _, child in ipairs(object:GetDescendants()) do
                if child:IsA("TextLabel") or child:IsA("TextButton") then
                    local childText = NormalizeSkillText(child.Text)

                    if childText == targetName then
                        if IsGuiVisible(object) and object.Active then
                            return object
                        end
                    end
                end
            end
        end
    end

    return nil
end

local function ActivateMobileSkill4()
    if not IsMobile then return false end

    local started = os.clock()
    local button

    repeat
        if not GetCharacterComponents() then
            return false
        end

        button = FindJetDiveButton()

        if button then break end

        task.wait(0.1)
    until os.clock() - started >= Config.MobileButtonSearchTimeout

    if not button then
        warn("[FARM] MOBILE JET DIVE BUTTON WAS NOT FOUND")
        return false
    end

    local success, err = pcall(function()
        button:Activate()
    end)

    if not success then
        warn("[FARM] MOBILE JET DIVE ACTIVATION FAILED:", err)
        return false
    end

    return true
end

local function PressSkill4()
    if not IsMain then return false end

    local char, humanoid = GetCharacterComponents()
    if not char or not humanoid then return false end

    if IsMobile then
        return ActivateMobileSkill4()
    end

    local success, err = pcall(function()
        local VirtualInputManager = game:GetService("VirtualInputManager")

        VirtualInputManager:SendKeyEvent(
            true,
            Config.SkillKey,
            false,
            game
        )

        task.wait(Config.KeyPressDuration)

        VirtualInputManager:SendKeyEvent(
            false,
            Config.SkillKey,
            false,
            game
        )
    end)

    if not success then
        warn("[FARM] PC SKILL 4 INPUT FAILED:", err)
        return false
    end

    return true
end

local function DisableCollisions(char)
    if not IsAlt or not Config.DisableAltCollisions then return end

    if CollisionConnection then
        CollisionConnection:Disconnect()
        CollisionConnection = nil
    end

    local function ApplyCollision(part)
        if part:IsA("BasePart") then
            part.CanCollide = false
        end
    end

    for _, descendant in ipairs(char:GetDescendants()) do
        ApplyCollision(descendant)
    end

    CollisionConnection = char.DescendantAdded:Connect(ApplyCollision)
end

local MainCycleBusy = false
local MainCycleTriggered = false
local MainCycleReady = false
local MainCycleCharacter = nil

local function StartMainCycle()
    if not IsMain or MainCycleBusy or MainCycleTriggered then return end

    MainCycleBusy = true
    MainCycleTriggered = true

    task.spawn(function()
        if not WaitForLocalCharacter(30) then
            MainCycleBusy = false
            MainCycleTriggered = false
            return
        end

        while not MainCycleReady do
            if not GetCharacterComponents() then
                MainCycleBusy = false
                return
            end

            RunService.Heartbeat:Wait()
        end

        local mainCharacter = LocalPlayer.Character
        MainCycleCharacter = mainCharacter

        local skillActivated = PressSkill4()

        if skillActivated then
            task.wait(Config.SkillWaitBeforeReset)

            if LocalPlayer.Character == mainCharacter
                and GetCharacterComponents()
            then
                RequestLocalReset()
            end
        else
            MainCycleTriggered = false
        end

        MainCycleBusy = false
    end)
end

local function PrepareMainCycle(char)
    MainCycleReady = false
    MainCycleTriggered = false
    MainCycleCharacter = nil

    task.spawn(function()
        local started = os.clock()

        repeat
            local current, humanoid, root = GetCharacterComponents()

            if current == char and humanoid and root then
                break
            end

            RunService.Heartbeat:Wait()
        until os.clock() - started >= 30

        if LocalPlayer.Character ~= char or not GetCharacterComponents() then
            return
        end

        task.wait(Config.CycleWaitAfterMainSpawn)

        if LocalPlayer.Character == char and GetCharacterComponents() then
            MainCycleReady = true
        end
    end)
end

local WatchedAltCharacters = {}

local function IsConfiguredAlt(player)
    for _, username in ipairs(AltAccounts) do
        if player.Name:lower() == username:lower() then
            return true
        end
    end

    return false
end

local function WatchAltCharacter(player, char)
    if not IsMain or not IsConfiguredAlt(player) then return end
    if WatchedAltCharacters[char] then return end

    WatchedAltCharacters[char] = true

    task.spawn(function()
        local started = os.clock()
        local humanoid

        repeat
            humanoid = char:FindFirstChildOfClass("Humanoid")
            if humanoid then break end
            RunService.Heartbeat:Wait()
        until os.clock() - started >= 20

        if not humanoid then return end

        local triggered = false

        local function CheckHealth()
            if triggered or humanoid.Health > 0 then return end

            triggered = true
            StartMainCycle()
        end

        humanoid.HealthChanged:Connect(CheckHealth)
        humanoid.Died:Connect(CheckHealth)

        CheckHealth()
    end)
end

local BoundAltPlayers = {}

local function BindAltPlayer(player)
    if not IsMain or not IsConfiguredAlt(player) then return end
    if BoundAltPlayers[player] then return end

    BoundAltPlayers[player] = true

    player.CharacterAdded:Connect(function(char)
        WatchAltCharacter(player, char)
    end)

    if player.Character then
        WatchAltCharacter(player, player.Character)
    end
end

local LastScheduledMainCharacter = nil
local AltResetScheduled = false
local BoundMainPlayer = nil

local function ScheduleAltCycle(mainCharacter)
    if not IsAlt or not mainCharacter then return end
    if LastScheduledMainCharacter == mainCharacter then return end

    LastScheduledMainCharacter = mainCharacter
    AltResetScheduled = true

    task.spawn(function()
        local mainPlayer = FindPlayer(MainAccount)

        if not mainPlayer then
            AltResetScheduled = false
            return
        end

        local started = os.clock()

        repeat
            if mainPlayer.Character ~= mainCharacter then
                AltResetScheduled = false
                return
            end

            local char, humanoid, root = GetCharacterComponents()
            if char and humanoid and root then break end

            RunService.Heartbeat:Wait()
        until os.clock() - started >= 30

        if mainPlayer.Character ~= mainCharacter then
            AltResetScheduled = false
            return
        end

        task.wait(Config.CycleWaitAfterMainSpawn)

        if not AltResetScheduled then return end

        if mainPlayer.Character ~= mainCharacter
            or not GetCharacterComponents()
        then
            AltResetScheduled = false
            return
        end

        RequestLocalReset()
        AltResetScheduled = false
    end)
end

local function BindMainPlayer(player)
    if not IsAlt or not player then return end
    if player.Name:lower() ~= MainAccount:lower() then return end
    if BoundMainPlayer == player then return end

    BoundMainPlayer = player

    player.CharacterAdded:Connect(function(char)
        ScheduleAltCycle(char)
    end)

    if player.Character then
        ScheduleAltCycle(player.Character)
    end
end

local function HandleCharacterSpawn(char)
    CharacterGeneration += 1
    local generation = CharacterGeneration

    CharacterReady = false
    Character = char
    Humanoid = nil
    RootPart = nil

    if CollisionConnection then
        CollisionConnection:Disconnect()
        CollisionConnection = nil
    end

    task.spawn(function()
        local started = os.clock()

        repeat
            if generation ~= CharacterGeneration then return end

            local current, humanoid, root = GetCharacterComponents()

            if current == char and humanoid and root then
                Character = current
                Humanoid = humanoid
                RootPart = root
                CharacterReady = true

                if IsAlt then
                    DisableCollisions(char)

                    if not CountedDeathHumanoids[humanoid] then
                        CountedDeathHumanoids[humanoid] = true

                        humanoid.Died:Connect(function()
                            AltDeathCount += 1
                            UpdateFarmDisplay()
                        end)
                    end
                end

                RootPart.CFrame = CFrame.new(AssignedPosition)

                if IsMain then
                    PrepareMainCycle(char)
                end

                return
            end

            RunService.Heartbeat:Wait()
        until os.clock() - started >= 30
    end)
end

LocalPlayer.CharacterAdded:Connect(HandleCharacterSpawn)

LocalPlayer.CharacterRemoving:Connect(function()
    CharacterGeneration += 1
    CharacterReady = false
    Character = nil
    Humanoid = nil
    RootPart = nil

    if CollisionConnection then
        CollisionConnection:Disconnect()
        CollisionConnection = nil
    end
end)

if LocalPlayer.Character then
    HandleCharacterSpawn(LocalPlayer.Character)
end

if IsMain then
    for _, player in ipairs(Players:GetPlayers()) do
        BindAltPlayer(player)
    end

    Players.PlayerAdded:Connect(BindAltPlayer)

    Players.PlayerRemoving:Connect(function(player)
        BoundAltPlayers[player] = nil
    end)
end

if IsAlt then
    local main = FindPlayer(MainAccount)

    if main then
        BindMainPlayer(main)
    end

    Players.PlayerAdded:Connect(function(player)
        if player.Name:lower() == MainAccount:lower() then
            BindMainPlayer(player)
        end
    end)
end

if Config.KillCounter then
    task.spawn(function()
        local playerGui = LocalPlayer:WaitForChild("PlayerGui")

        local oldOverlay = playerGui:FindFirstChild("FarmOverlay")
        if oldOverlay then oldOverlay:Destroy() end

        local oldCounter = playerGui:FindFirstChild("FarmKillCounter")
        if oldCounter then oldCounter:Destroy() end

        local oldInfo = playerGui:FindFirstChild("FarmInfo")
        if oldInfo then oldInfo:Destroy() end

        local gui = Instance.new("ScreenGui")
        gui.Name = "FarmOverlay"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 10000
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        gui.Parent = playerGui

        local background = Instance.new("Frame")
        background.Name = "Background"
        background.Size = UDim2.fromScale(1, 1)
        background.Position = UDim2.fromScale(0, 0)
        background.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        background.BackgroundTransparency = 0
        background.BorderSizePixel = 0
        background.Active = false
        background.Selectable = false
        background.Parent = gui

        local label = Instance.new("TextLabel")
        label.Name = "FarmStatus"
        label.AnchorPoint = Vector2.new(0.5, 0.5)
        label.Position = UDim2.fromScale(0.5, 0.5)
        label.Size = UDim2.new(0.9, 0, 0, 70)
        label.BackgroundTransparency = 1
        label.BorderSizePixel = 0
        label.TextColor3 = Color3.fromRGB(255, 255, 255)
        label.TextStrokeTransparency = 1
        label.TextSize = 32
        label.TextScaled = true
        label.Font = Enum.Font.GothamBold
        label.TextXAlignment = Enum.TextXAlignment.Center
        label.TextYAlignment = Enum.TextYAlignment.Center
        label.Parent = background

        local textConstraint = Instance.new("UITextSizeConstraint")
        textConstraint.MinTextSize = 18
        textConstraint.MaxTextSize = 36
        textConstraint.Parent = label

        FarmOverlayLabel = label
        UpdateFarmDisplay()

        local credits = Instance.new("TextLabel")
        credits.Name = "Credits"
        credits.AnchorPoint = Vector2.new(0, 1)
        credits.Position = UDim2.new(0, 12, 1, -12)
        credits.Size = UDim2.new(0.95, 0, 0, 42)
        credits.BackgroundTransparency = 1
        credits.BorderSizePixel = 0
        credits.Text = "DISCORD.GG/MCJGKXRHGP\nCREDITS TO REVENANG FOR ANTI BAN SCRIPT"
        credits.TextColor3 = Color3.fromRGB(255, 255, 255)
        credits.TextSize = 13
        credits.Font = Enum.Font.GothamMedium
        credits.TextXAlignment = Enum.TextXAlignment.Left
        credits.TextYAlignment = Enum.TextYAlignment.Bottom
        credits.Parent = background
    end)
end

if (IsMain or IsAlt) and (Config.KillCounter or KillCaps > 0) then
    task.spawn(function()
        local mainPlayer
        local kills

        repeat
            mainPlayer = IsMain and LocalPlayer or FindPlayer(MainAccount)

            if mainPlayer then
                local stats = mainPlayer:FindFirstChild("leaderstats")
                kills = stats and stats:FindFirstChild("Kills")
            end

            if not kills then
                task.wait(0.2)
            end
        until kills

        local startingKills = kills.Value

        if IsMain then
            FarmedKills = 0
            UpdateFarmDisplay()
        end

        local capTriggered = false

        local function UpdateCounter()
            local currentFarmedKills = math.max(0, kills.Value - startingKills)

            if IsMain and Config.KillCounter then
                FarmedKills = currentFarmedKills
                UpdateFarmDisplay()
            end

            if KillCaps > 0 and not capTriggered and currentFarmedKills >= KillCaps then
                capTriggered = true
                LocalPlayer:Kick("KILLCAP REACHED!")
            end
        end

        kills:GetPropertyChangedSignal("Value"):Connect(UpdateCounter)
        UpdateCounter()
    end)
end

if Config.AutoEmoteAndSwitch then
    task.spawn(function()
        pcall(function()
            local source = game:HttpGet(Config.AutoScriptURL)

            if not source or source == "" then
                error("AUTO SCRIPT SOURCE IS EMPTY")
            end

            local loaded = loadstring(source)

            if not loaded then
                error("COULD NOT COMPILE AUTO SCRIPT")
            end

            loaded()
        end)
    end)
end

task.spawn(function()
    while true do
        if CharacterReady
            and Character == LocalPlayer.Character
            and Humanoid
            and RootPart
            and Humanoid.Health > 0
            and IsAlt
        then
            if (RootPart.Position - AssignedPosition).Magnitude > 2 then
                RootPart.CFrame = CFrame.new(AssignedPosition)
            end
        end

        task.wait(Config.PositionCheckInterval)
    end
end)

-- AUTOMATIC COUNTRY SERVER HOP

local AutoExecuteURL = "https://raw.githubusercontent.com/skidbudnoo-prog/Test-Script/refs/heads/main/autofarm.lua"

local function QueueAutoExecute()
    if not SharedEnv.AutoExecute then
        return true
    end

    local queueFunction =
        queue_on_teleport
        or queueonteleport
        or (syn and syn.queue_on_teleport)

    if not queueFunction then
        warn("[FARM] TELEPORT QUEUE NOT AVAILABLE")
        return false
    end

    local code = 'loadstring(game:HttpGet("'
        .. AutoExecuteURL
        .. '"))()'

    local success, err = pcall(function()
        queueFunction(code)
    end)

    if not success then
        warn("[FARM] AUTOEXECUTE QUEUE FAILED:", err)
        return false
    end

    return true
end

local function GetCountryServer()
    local ranked = ReplicatedStorage:WaitForChild("Ranked")
    local browser = ranked:WaitForChild("GetServerBrowserData")

    local request = {
        QueryV2 = true,
        Page = 1,

        Filters = {
            Countries = {
                [settings.country] = true
            },
            Tags = {},
            HideFull = true,
            HideTagged = false,
            FriendsOnly = false,
            HidePassword = false,
        },

        limit = 60,
        Category = "Server List",
        Region = settings.country,

        Sort = {
            Keys = {
                { By = "kills", Dir = "low" }
            }
        },

        Search = "",
        notFull = false,
    }

    local response = browser:InvokeServer(request)

    if typeof(response) ~= "table"
        or typeof(response.servers) ~= "table"
    then
        warn("[FARM] INVALID SERVER BROWSER RESPONSE")
        return nil
    end

    local available = {}

    for _, server in ipairs(response.servers) do
        local players = tonumber(server.players)

        if players
            and players >= 10
            and players <= 13
            and server.id
            and server.id ~= game.JobId
        then
            table.insert(available, server)
        end
    end

    if #available == 0 then
        return nil
    end

    return available[math.random(1, #available)]
end

local function HopServer()
    local success, server = pcall(GetCountryServer)

    if not success then
        warn("[FARM] SERVER SEARCH FAILED:", server)
        return
    end

    if not server then
        warn("[FARM] NO ELIGIBLE COUNTRY SERVERS FOUND")
        return
    end

    SharedEnv.SetCountry = settings.country

    local handler = ReplicatedStorage
        :WaitForChild("Ranked")
        :WaitForChild("CustomServerHandler")

    local queued = QueueAutoExecute()

    if SharedEnv.AutoExecute and not queued then
        warn("[FARM] AUTOEXECUTE COULD NOT BE QUEUED")
    end

    local joined, result = pcall(function()
        return handler:InvokeServer({
            Action = "JoinServer",
            JobId = server.id,
            ServerCode = server.serverCode or "",
            JoinCode = server.joinCode or "",
            Password = nil,
        })
    end)

    if not joined then
        warn("[FARM] SERVER JOIN FAILED:", result)
    end
end

task.spawn(function()
    while true do
        task.wait(300)
        HopServer()
    end
end)
