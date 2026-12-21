-- UD // Slap Battles | place 6403373529 | Obsidian UI
local previous = getgenv().UDSlapBattles
if previous and previous.Unload then previous.Unload() end

local repo = "https://raw.githubusercontent.com/deividcomsono/Obsidian/main/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()
local ThemeManager = loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))()
local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()
local Options, Toggles = Library.Options, Library.Toggles

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TeleportService = game:GetService("TeleportService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GeneralHit = ReplicatedStorage:WaitForChild("GeneralHit")
local FrameworkHit = Remotes:WaitForChild("Framework_OnHit")
local Arena = Workspace:WaitForChild("Arena")
local Lobby = Workspace:WaitForChild("Lobby")
local MainGrass = Arena:WaitForChild("main island"):WaitForChild("Grass")

local running = true
local connections = {}
local espObjects = {}
local hitCount, lastHit, lastAbilityE, lastAbilityR, lastCollect = 0, 0, 0, 0, 0
local lastSafe = MainGrass.CFrame + Vector3.new(0, 5, 0)
local savedWaypoint = nil
local snowflakes = {}
local snowElapsed = 0

local function bind(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(connections, connection)
	return connection
end
local function on(id)
	local toggle = Toggles[id]
	return toggle and toggle.Value or false
end
local function val(id, fallback)
	local option = Options[id]
	local value = option and option.Value
	return if value == nil then fallback else value
end
local function notify(title, description)
	Library:Notify({ Title = title, Description = tostring(description), Time = 3 })
end
local function character()
	return LocalPlayer.Character
end
local function humanoid()
	local model = character()
	return model and model:FindFirstChildOfClass("Humanoid")
end
local function root()
	local model = character()
	return model and model:FindFirstChild("HumanoidRootPart")
end
local function equippedGlove()
	local stats = LocalPlayer:FindFirstChild("leaderstats")
	local glove = stats and stats:FindFirstChild("Glove")
	return glove and glove.Value or "Unknown"
end
local function slapCount()
	local stats = LocalPlayer:FindFirstChild("leaderstats")
	local slaps = stats and stats:FindFirstChild("Slaps")
	return slaps and slaps.Value or 0
end
local function teleport(cf)
	local hrp = root()
	if hrp and typeof(cf) == "CFrame" then
		lastSafe = cf
		hrp.CFrame = cf + Vector3.new(0, 3, 0)
	end
end
local function modelCFrame(model)
	if not model then return nil end
	if model:IsA("BasePart") then return model.CFrame end
	if model:IsA("Model") then return model:GetPivot() end
	return nil
end
local function targetPlayer()
	local selected = val("TargetPlayer", nil)
	if typeof(selected) == "Instance" and selected:IsA("Player") then return selected end
	if selected then return Players:FindFirstChild(tostring(selected)) end
	return nil
end
local function validTarget(player, maxDistance)
	if player == LocalPlayer then return nil end
	local model = player.Character
	local hrp = model and model:FindFirstChild("HumanoidRootPart")
	local hum = model and model:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 then return nil end
	if on("IgnoreRocks") and model:FindFirstChild("rock") then return nil end
	local arenaFlag = model:FindFirstChild("isInArena")
	if arenaFlag and arenaFlag.Value == false then return nil end
	local myRoot = root()
	if not myRoot then return nil end
	local distance = (hrp.Position - myRoot.Position).Magnitude
	if maxDistance and distance > maxDistance then return nil end
	return { Player = player, Character = model, Root = hrp, Humanoid = hum, Distance = distance }
end
local function nearestTarget(maxDistance)
	local best
	for _, player in ipairs(Players:GetPlayers()) do
		local target = validTarget(player, maxDistance)
		if target and (not best or target.Distance < best.Distance) then best = target end
	end
	return best
end
local function fireHit(target)
	if not target or not target.Root or not target.Root.Parent then return false end
	local remote = val("HitRemote", "GeneralHit") == "Framework_OnHit" and FrameworkHit or GeneralHit
	local ok = pcall(function() remote:FireServer(target.Root) end)
	if ok then hitCount += 1 end
	return ok
end
local function slapNearest()
	local target = nearestTarget(val("SlapRange", 24))
	if target then fireHit(target) else notify("UD", "No arena target inside slap range") end
end
local function pressKey(key)
	VirtualInputManager:SendKeyEvent(true, key, false, game)
	task.wait(0.045)
	VirtualInputManager:SendKeyEvent(false, key, false, game)
end
local function swingEquippedTool()
	local model = character()
	local tool = model and model:FindFirstChildOfClass("Tool")
	if tool then pcall(function() tool:Activate() end) end
end

local function getXRCGIcon()
	local fallback = 95816097006870
	if type(getcustomasset) ~= "function" then return fallback end
	local file = "xrcg_icon.png"
	local loaded, asset = pcall(getcustomasset, file)
	if loaded then return asset end
	if type(writefile) ~= "function" then return fallback end
	local fetched, data = pcall(game.HttpGet, game, "https://raw.githubusercontent.com/archlnx324-collab/PatronsScripts/main/" .. file, true)
	if fetched and type(data) == "string" and #data > 1000 then
		pcall(writefile, file, data)
		local retry, retryAsset = pcall(getcustomasset, file)
		if retry then return retryAsset end
	end
	return fallback
end

local Window = Library:CreateWindow({
	Title = "XRCG SB",
	Footer = "Ultimate Domination | Riftshot ready",
	Icon = getXRCGIcon(),
	NotifySide = "Right",
	AutoShow = true,
	Center = true,
	Size = UDim2.fromOffset(650, 410),
	Resizable = true,
})
for key, color in pairs({
	FontColor = Color3.fromHex("ffffff"),
	MainColor = Color3.fromHex("141414"),
	AccentColor = Color3.fromHex("ffffff"),
	BackgroundColor = Color3.fromHex("050505"),
	OutlineColor = Color3.fromHex("747474"),
}) do Library.Scheme[key] = color end
Library:UpdateColorsUsingRegistry()

local ProfileCard = Instance.new("Frame")
ProfileCard.Name = "UDProfileCard"
ProfileCard.AnchorPoint = Vector2.new(0, 1)
ProfileCard.Position = UDim2.new(0, 12, 1, -34)
ProfileCard.Size = UDim2.fromOffset(176, 48)
ProfileCard.BackgroundColor3 = Color3.fromHex("090909")
ProfileCard.BackgroundTransparency = 0.08
ProfileCard.BorderSizePixel = 0
ProfileCard.ZIndex = 30
ProfileCard.Parent = Window.MainFrame
local profileCorner = Instance.new("UICorner")
profileCorner.CornerRadius = UDim.new(0, 12)
profileCorner.Parent = ProfileCard
local profileStroke = Instance.new("UIStroke")
profileStroke.Color = Color3.fromHex("3d3d3d")
profileStroke.Thickness = 1
profileStroke.Parent = ProfileCard

local Avatar = Instance.new("ImageLabel")
Avatar.Name = "Avatar"
Avatar.Position = UDim2.fromOffset(8, 8)
Avatar.Size = UDim2.fromOffset(32, 32)
Avatar.BackgroundColor3 = Color3.fromHex("191919")
Avatar.BorderSizePixel = 0
Avatar.Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150"
Avatar.ScaleType = Enum.ScaleType.Crop
Avatar.ZIndex = 31
Avatar.Parent = ProfileCard
local avatarCorner = Instance.new("UICorner")
avatarCorner.CornerRadius = UDim.new(1, 0)
avatarCorner.Parent = Avatar

local DisplayName = Instance.new("TextLabel")
DisplayName.Name = "DisplayName"
DisplayName.Position = UDim2.fromOffset(48, 7)
DisplayName.Size = UDim2.new(1, -56, 0, 18)
DisplayName.BackgroundTransparency = 1
DisplayName.Font = Enum.Font.GothamMedium
DisplayName.Text = LocalPlayer.DisplayName
DisplayName.TextColor3 = Color3.fromHex("f5f5f5")
DisplayName.TextSize = 13
DisplayName.TextTruncate = Enum.TextTruncate.AtEnd
DisplayName.TextXAlignment = Enum.TextXAlignment.Left
DisplayName.ZIndex = 31
DisplayName.Parent = ProfileCard

local Username = Instance.new("TextLabel")
Username.Name = "Username"
Username.Position = UDim2.fromOffset(48, 25)
Username.Size = UDim2.new(1, -56, 0, 15)
Username.BackgroundTransparency = 1
Username.Font = Enum.Font.Gotham
Username.Text = LocalPlayer.Name
Username.TextColor3 = Color3.fromHex("777777")
Username.TextSize = 11
Username.TextTruncate = Enum.TextTruncate.AtEnd
Username.TextXAlignment = Enum.TextXAlignment.Left
Username.ZIndex = 31
Username.Parent = ProfileCard

local Tabs = {
	Combat = Window:AddTab("Combat", "swords"),
	Movement = Window:AddTab("Movement", "person-standing"),
	Visuals = Window:AddTab("Visuals", "eye"),
	Teleports = Window:AddTab("Teleports", "map-pin"),
	Farming = Window:AddTab("Farming", "refresh-cw"),
	Misc = Window:AddTab("Misc", "wrench"),
	Settings = Window:AddTab("Settings", "settings"),
}
local tabNames = {}
for name in pairs(Tabs) do tabNames[name] = true end
for _, descendant in ipairs(Window.MainFrame:GetDescendants()) do
	if descendant:IsA("TextButton") and descendant.Size.Y.Offset == 40 then
		for _, child in ipairs(descendant:GetDescendants()) do
			if child:IsA("TextLabel") and tabNames[child.Text] then
				descendant.Size = UDim2.new(1, 0, 0, 32)
				break
			end
		end
	end
end
local function box(tab, side, name, icon)
	return Tabs[tab]:AddGroupbox({ Side = side, Name = name, IconName = icon })
end
local function toggle(group, id, text, default)
	return group:AddToggle(id, { Text = text, Default = default or false })
end
local function slider(group, id, text, default, min, max, rounding, suffix)
	return group:AddSlider(id, { Text = text, Default = default, Min = min, Max = max, Rounding = rounding or 0, Suffix = suffix or "" })
end
local function button(group, text, callback, doubleClick)
	return group:AddButton({ Text = text, Func = callback, DoubleClick = doubleClick or false })
end

local Aura = box("Combat", "Left", "Slap Engine", "hand")
toggle(Aura, "SlapAura", "Slap aura")
slider(Aura, "SlapRange", "Aura range", 24, 5, 100, 0, " studs")
slider(Aura, "SlapInterval", "Aura interval", 0.18, 0.05, 2, 2, " s")
slider(Aura, "AuraTargets", "Targets per pulse", 3, 1, 15, 0)
Aura:AddDropdown("HitRemote", {
	Text = "Hit remote",
	Values = { "GeneralHit", "Framework_OnHit" },
	Default = "GeneralHit",
	Tooltip = "GeneralHit covers standard gloves. Framework_OnHit covers framework-based gloves.",
})
toggle(Aura, "IgnoreRocks", "Ignore rock characters", true)
toggle(Aura, "AutoSwing", "Auto swing equipped glove")
slider(Aura, "SwingInterval", "Swing interval", 0.3, 0.05, 2, 2, " s")
button(Aura, "Slap nearest once", slapNearest)
button(Aura, "Slap everyone once", function()
	local sent = 0
	for _, player in ipairs(Players:GetPlayers()) do
		local target = validTarget(player, nil)
		if target and sent < 40 then
			fireHit(target)
			sent += 1
		end
	end
	notify("UD", "Sent " .. sent .. " hit calls")
end)

local Abilities = box("Combat", "Right", "Ability Automation", "zap")
toggle(Abilities, "AutoAbilityE", "Auto ability [E]")
slider(Abilities, "AbilityEInterval", "E retry interval", 1, 0.1, 15, 1, " s")
toggle(Abilities, "AutoAbilityR", "Auto ability [R]")
slider(Abilities, "AbilityRInterval", "R retry interval", 1.5, 0.1, 20, 1, " s")
button(Abilities, "Use E ability", function() pressKey(Enum.KeyCode.E) end)
button(Abilities, "Use R ability", function() pressKey(Enum.KeyCode.R) end)
Abilities:AddLabel("Riftshot uses the live client input route, so both arrow abilities follow the equipped glove's own implementation.", true)
local CombatStats = box("Combat", "Right", "Live Telemetry", "chart-no-axes-column-increasing")
local GloveLabel = CombatStats:AddLabel("Glove: ...", true)
local SlapsLabel = CombatStats:AddLabel("Slaps: ...", true)
local HitsLabel = CombatStats:AddLabel("Hits sent: 0", true)
local TargetLabel = CombatStats:AddLabel("Nearest: ...", true)

local Movement = box("Movement", "Left", "Locomotion", "gauge")
toggle(Movement, "CustomSpeed", "Custom walk speed")
slider(Movement, "WalkSpeed", "Walk speed", 20, 0, 250, 0)
toggle(Movement, "CustomJump", "Custom jump power")
slider(Movement, "JumpPower", "Jump power", 50, 0, 300, 0)
toggle(Movement, "InfiniteJump", "Infinite jump")
toggle(Movement, "Fly", "Fly")
slider(Movement, "FlySpeed", "Fly speed", 75, 10, 350, 0)
toggle(Movement, "Noclip", "Noclip")
Movement:AddLabel("Fly key"):AddKeyPicker("FlyKey", { Default = "F", Text = "Fly", Mode = "Toggle", SyncToggleState = false })
Options.FlyKey:OnClick(function() Toggles.Fly:SetValue(not Toggles.Fly.Value) end)

local Protection = box("Movement", "Right", "Recovery & Stability", "shield")
toggle(Protection, "AntiRagdoll", "Anti ragdoll", true)
toggle(Protection, "AntiKnockback", "Anti knockback")
slider(Protection, "MaxVelocity", "Maximum horizontal velocity", 48, 20, 200, 0)
toggle(Protection, "AntiVoid", "Anti void / death-plane recovery", true)
toggle(Protection, "ClickTeleport", "Ctrl + click teleport")
button(Protection, "Save safe position", function()
	local hrp = root()
	if hrp then savedWaypoint = hrp.CFrame; notify("UD", "Safe position saved") end
end)
button(Protection, "Return to safe position", function()
	if savedWaypoint then teleport(savedWaypoint) else teleport(lastSafe) end
end)

local ESP = box("Visuals", "Left", "Player ESP", "scan-eye")
toggle(ESP, "PlayerESP", "Enable player ESP", true)
toggle(ESP, "ESPHighlights", "White highlights", true)
toggle(ESP, "ESPNames", "Display names", true)
toggle(ESP, "ESPUsernames", "Original usernames", true)
toggle(ESP, "ESPDistance", "Distance", true)
toggle(ESP, "ESPGloves", "Equipped glove", true)
slider(ESP, "ESPRange", "ESP range", 1800, 50, 10000, 0, " studs")
local WorldVisuals = box("Visuals", "Right", "World", "sun")
toggle(WorldVisuals, "Fullbright", "Fullbright")
toggle(WorldVisuals, "NoFog", "Remove fog")
slider(WorldVisuals, "FieldOfView", "Camera FOV", 70, 30, 120, 0, "°")
toggle(WorldVisuals, "SnowTopbar", "Christmas snow top bar", true)

local Locations = box("Teleports", "Left", "Islands & Landmarks", "map")
local locationList = {
	{ "Main island", function() return MainGrass.CFrame end },
	{ "Lobby", function() return modelCFrame(Lobby:FindFirstChild("SpawnLocation")) end },
	{ "Default island", function() return modelCFrame(Arena:FindFirstChild("default island")) end },
	{ "Slapple / island 1", function() return modelCFrame(Arena:FindFirstChild("island1")) end },
	{ "Island 2", function() return modelCFrame(Arena:FindFirstChild("island2")) end },
	{ "Island 3", function() return modelCFrame(Arena:FindFirstChild("island3")) end },
	{ "Moai / island 4", function() return modelCFrame(Arena:FindFirstChild("island4")) end },
	{ "Island 5", function() return modelCFrame(Arena:FindFirstChild("island5")) end },
	{ "Fort", function() return modelCFrame(Arena:FindFirstChild("Fort")) end },
	{ "Cube of Death", function() return modelCFrame(Arena:FindFirstChild("CubeOfDeathArea")) end },
}
for _, location in ipairs(locationList) do
	button(Locations, location[1], function()
		local cf = location[2]()
		if cf then teleport(cf) else notify("UD", "Landmark is not loaded") end
	end)
end
local PlayerTeleport = box("Teleports", "Right", "Players", "users")
PlayerTeleport:AddDropdown("TargetPlayer", { Text = "Target player", SpecialType = "Player", ExcludeLocalPlayer = true })
button(PlayerTeleport, "Teleport to target", function()
	local player = targetPlayer()
	local hrp = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if hrp then teleport(hrp.CFrame + Vector3.new(0, 0, 4)) end
end)
button(PlayerTeleport, "Spectate target", function()
	local player = targetPlayer()
	local hum = player and player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then Camera.CameraSubject = hum end
end)
button(PlayerTeleport, "Stop spectating", function()
	local hum = humanoid()
	if hum then Camera.CameraSubject = hum end
end)
local GloveStands = box("Teleports", "Right", "Glove Stands", "hand")
local gloveNames = {}
for _, item in ipairs(Lobby:GetChildren()) do
	if item:IsA("BasePart") and not string.find(item.Name, "Teleport", 1, true) and item.Name ~= "SpawnLocation" then
		table.insert(gloveNames, item.Name)
	end
end
table.sort(gloveNames)
GloveStands:AddDropdown("GloveStand", { Text = "Glove stand", Values = gloveNames, Default = 1, Searchable = true })
button(GloveStands, "Teleport to glove stand", function()
	local stand = Lobby:FindFirstChild(val("GloveStand", "Default"))
	if stand and stand:IsA("BasePart") then teleport(stand.CFrame + Vector3.new(0, 0, 4)) end
end)
button(GloveStands, "Touch selected glove stand", function()
	local stand = Lobby:FindFirstChild(val("GloveStand", "Default"))
	local hrp = root()
	if stand and hrp and firetouchinterest then
		firetouchinterest(hrp, stand, 0)
		task.wait()
		firetouchinterest(hrp, stand, 1)
	end
end)

local Automation = box("Farming", "Left", "Seasonal Farming", "candy-cane")
toggle(Automation, "AutoCandy", "Auto collect candy corn")
slider(Automation, "CandyRadius", "Collection radius", 35, 5, 250, 0, " studs")
slider(Automation, "CandyInterval", "Collection interval", 0.25, 0.05, 2, 2, " s")
button(Automation, "Teleport to nearest candy", function()
	local hrp = root()
	local best, bestDistance = nil, math.huge
	local folder = Workspace:FindFirstChild("CandyCorns")
	if hrp and folder then
		for _, part in ipairs(folder:GetDescendants()) do
			if part:IsA("BasePart") then
				local distance = (part.Position - hrp.Position).Magnitude
				if distance < bestDistance then best, bestDistance = part, distance end
			end
		end
	end
	if best then teleport(best.CFrame) else notify("UD", "No candy is currently loaded") end
end)
local FarmCombat = box("Farming", "Right", "Auto Target + Manual Slaps", "refresh-cw")
toggle(FarmCombat, "AutoFarm", "Enable auto farm")
slider(FarmCombat, "FarmDetectionRange", "Target detection range", 750, 50, 3000, 0, " studs")
slider(FarmCombat, "FarmSlapRange", "Walk close before slapping", 7, 4, 12, 1, " studs")
slider(FarmCombat, "FarmMinDelay", "Minimum slap delay", 0.38, 0.2, 2, 2, " s")
slider(FarmCombat, "FarmMaxDelay", "Maximum slap delay", 0.72, 0.25, 3, 2, " s")
toggle(FarmCombat, "FarmFaceTarget", "Face target when slapping", true)
toggle(FarmCombat, "FarmPathfinding", "Walk around obstacles", true)
FarmCombat:AddLabel("Finds a player, walks your character over, then activates your glove with a randomized delay. Auto Farm never calls GeneralHit or Framework_OnHit directly.", true)
FarmCombat:AddLabel("Starting Auto Farm turns off Slap Aura, Auto Swing, and Fly so they cannot overlap its normal movement and glove input.", true)

local Misc = box("Misc", "Left", "Session", "settings-2")
toggle(Misc, "AntiAFK", "Anti AFK", true)
button(Misc, "Rejoin server", function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end, true)
button(Misc, "Server hop", function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end, true)
button(Misc, "Copy player list", function()
	local names = {}
	for _, player in ipairs(Players:GetPlayers()) do table.insert(names, player.Name .. " [" .. player.UserId .. "]") end
	setclipboard(table.concat(names, "\n"))
	notify("UD", "Player list copied")
end)
button(Misc, "FPS boost", function()
	for _, object in ipairs(Workspace:GetDescendants()) do
		if object:IsA("ParticleEmitter") or object:IsA("Trail") or object:IsA("Beam") then object.Enabled = false end
	end
	Lighting.GlobalShadows = false
	notify("UD", "FPS boost applied")
end)
local Info = box("Misc", "Right", "Keybinds", "keyboard")
Info:AddLabel("F — toggle fly\nRightShift — menu\nCtrl + click — teleport when enabled\nE / R — equipped glove abilities", true)
button(Info, "Panic: disable automation", function()
	for _, id in ipairs({ "SlapAura", "AutoSwing", "AutoAbilityE", "AutoAbilityR", "AutoFarm", "Fly", "Noclip", "AutoCandy" }) do
		if Toggles[id] then Toggles[id]:SetValue(false) end
	end
	local hum, hrp = humanoid(), root()
	if hum then hum.PlatformStand = false end
	if hrp then hrp.AssemblyLinearVelocity = Vector3.zero end
end)

local Menu = box("Settings", "Left", "Menu", "settings")
Menu:AddLabel("Menu key"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "Menu keybind" })
Library.ToggleKeybind = Options.MenuKeybind
button(Menu, "Unload UD", function() Library:Unload() end, true)
ThemeManager.BuiltInThemes["UD Frost"] = { 30, {
	FontColor = "edf8ff", MainColor = "132433", AccentColor = "56ccf2",
	BackgroundColor = "07111d", OutlineColor = "b8e7f5", BackgroundImage = "",
} }
ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
ThemeManager:SetFolder("UDSlapBattles")
SaveManager:SetFolder("UDSlapBattles/" .. game.PlaceId)
ThemeManager:ApplyToTab(Tabs.Settings)
SaveManager:BuildConfigSection(Tabs.Settings)
SaveManager:LoadAutoloadConfig()

-- Snow is clipped to the Obsidian title bar and stays behind its controls.
local topBar
for _, child in ipairs(Window.MainFrame:GetChildren()) do
	if child:IsA("Frame") and child.Size.X.Scale == 1 and child.Size.Y.Offset == 48 then topBar = child; break end
end
local snowCanvas
if topBar then
	topBar.ClipsDescendants = true
	for _, child in ipairs(topBar:GetChildren()) do if child:IsA("GuiObject") then child.ZIndex = 5 end end
	snowCanvas = Instance.new("Frame")
	snowCanvas.Name = "UDSnow"
	snowCanvas.Size = UDim2.fromScale(1, 1)
	snowCanvas.BackgroundColor3 = Color3.fromHex("080808")
	snowCanvas.BackgroundTransparency = 0.2
	snowCanvas.BorderSizePixel = 0
	snowCanvas.ClipsDescendants = true
	snowCanvas.ZIndex = 0
	snowCanvas.Parent = topBar
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.fromHex("101010"), Color3.fromHex("555555"))
	gradient.Transparency = NumberSequence.new(0.05, 0.55)
	gradient.Rotation = 90
	gradient.Parent = snowCanvas
	for index = 1, 16 do
		local drift = Instance.new("Frame")
		drift.AnchorPoint = Vector2.new(0.5, 1)
		drift.Position = UDim2.new((index - 1) / 15, 0, 1, 3)
		drift.Size = UDim2.fromOffset(38 + index % 4 * 7, 6 + index % 3 * 3)
		drift.BackgroundColor3 = Color3.fromHex("f5f5f5")
		drift.BackgroundTransparency = 0.08
		drift.BorderSizePixel = 0
		drift.ZIndex = 2
		drift.Parent = snowCanvas
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = drift
	end
	local rng = Random.new(640337)
	for index = 1, 48 do
		local size = rng:NextInteger(10, 20)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.Size = UDim2.fromOffset(size, size)
		label.Text = index % 4 == 0 and "❄" or "•"
		label.TextColor3 = Color3.fromHex("ffffff")
		label.TextSize = size
		label.TextTransparency = rng:NextNumber(0.05, 0.35)
		label.ZIndex = 2
		label.Parent = snowCanvas
		snowflakes[index] = { Label = label, X = rng:NextNumber(0, 700), Y = rng:NextNumber(-50, 48), Speed = rng:NextNumber(20, 55), Phase = rng:NextNumber(0, 6.28) }
	end
end

local function removeESP(player)
	local objects = espObjects[player]
	if not objects then return end
	for _, object in pairs(objects) do if object and object.Parent then object:Destroy() end end
	espObjects[player] = nil
end
local function updateESP()
	local myRoot = root()
	for _, player in ipairs(Players:GetPlayers()) do
		if player == LocalPlayer then continue end
		local model = player.Character
		local hum = model and model:FindFirstChildOfClass("Humanoid")
		local hrp = model and model:FindFirstChild("HumanoidRootPart")
		local distance = myRoot and hrp and (myRoot.Position - hrp.Position).Magnitude or math.huge
		local enabled = on("PlayerESP") and hum and hrp and hum.Health > 0 and distance <= val("ESPRange", 1800)
		if not enabled then removeESP(player); continue end
		local objects = espObjects[player]
		if not objects then
			local highlight = Instance.new("Highlight")
			highlight.Name = "UD_ESP"
			highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			highlight.FillTransparency = 0.72
			highlight.OutlineTransparency = 0
			highlight.Parent = model
			local billboard = Instance.new("BillboardGui")
			billboard.Name = "UD_Nametag"
			billboard.Size = UDim2.fromOffset(240, 72)
			billboard.StudsOffset = Vector3.new(0, 3.2, 0)
			billboard.AlwaysOnTop = true
			billboard.MaxDistance = val("ESPRange", 1800)
			billboard.Parent = hrp
			local text = Instance.new("TextLabel")
			text.Size = UDim2.fromScale(1, 1)
			text.BackgroundTransparency = 1
			text.Font = Enum.Font.GothamBold
			text.TextSize = 15
			text.TextStrokeTransparency = 0.25
			text.Parent = billboard
			objects = { Highlight = highlight, Billboard = billboard, Text = text }
			espObjects[player] = objects
		end
		objects.Highlight.Adornee = model
		objects.Highlight.Enabled = on("ESPHighlights")
		objects.Highlight.FillColor = Color3.fromHex("ffffff")
		objects.Highlight.OutlineColor = Color3.fromHex("ffffff")
		objects.Text.TextColor3 = Color3.fromHex("ffffff")
		local lines = {}
		if on("ESPNames") then table.insert(lines, player.DisplayName) end
		if on("ESPUsernames") then table.insert(lines, "@" .. player.Name) end
		if on("ESPDistance") then table.insert(lines, math.floor(distance) .. " studs") end
		if on("ESPGloves") then
			local stats = player:FindFirstChild("leaderstats")
			local glove = stats and stats:FindFirstChild("Glove")
			if glove then table.insert(lines, glove.Value) end
		end
		objects.Text.Text = table.concat(lines, "\n")
	end
end

bind(UserInputService.JumpRequest, function()
	if on("InfiniteJump") then
		local hum = humanoid()
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end)
bind(UserInputService.InputBegan, function(input, processed)
	if processed or not on("ClickTeleport") or input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
		local mouse = LocalPlayer:GetMouse()
		if mouse.Hit then teleport(mouse.Hit) end
	end
end)
bind(LocalPlayer.Idled, function()
	if on("AntiAFK") then pressKey(Enum.KeyCode.Space) end
end)
bind(Players.PlayerRemoving, removeESP)
bind(LocalPlayer.CharacterAdded, function()
	task.wait(1)
	lastSafe = MainGrass.CFrame + Vector3.new(0, 5, 0)
end)

bind(RunService.RenderStepped, function(dt)
	if not running then return end
	Camera = Workspace.CurrentCamera
	local model, hum, hrp = character(), humanoid(), root()
	if hum then
		hum.UseJumpPower = true
		if on("CustomSpeed") then hum.WalkSpeed = val("WalkSpeed", 20) end
		if on("CustomJump") then hum.JumpPower = val("JumpPower", 50) end
		if on("AntiRagdoll") then
			hum.PlatformStand = false
			hum.Sit = false
			local ragdoll = model and model:FindFirstChild("Ragdolled")
			if ragdoll and ragdoll:IsA("BoolValue") then ragdoll.Value = false end
		end
	end
	if model and on("Noclip") then
		for _, part in ipairs(model:GetDescendants()) do if part:IsA("BasePart") then part.CanCollide = false end end
	end
	if hrp then
		if on("Fly") and hum then
			hum.PlatformStand = true
			local direction = Vector3.zero
			if UserInputService:IsKeyDown(Enum.KeyCode.W) then direction += Camera.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.S) then direction -= Camera.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.A) then direction -= Camera.CFrame.RightVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.D) then direction += Camera.CFrame.RightVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.Space) then direction += Vector3.yAxis end
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then direction -= Vector3.yAxis end
			hrp.AssemblyLinearVelocity = direction.Magnitude > 0 and direction.Unit * val("FlySpeed", 75) or Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		elseif hum and hum.PlatformStand and not on("AntiRagdoll") then hum.PlatformStand = false end
		if on("AntiKnockback") and not on("Fly") then
			local velocity = hrp.AssemblyLinearVelocity
			local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
			local maximum = val("MaxVelocity", 48)
			if horizontal.Magnitude > maximum then
				horizontal = horizontal.Unit * maximum
				hrp.AssemblyLinearVelocity = Vector3.new(horizontal.X, velocity.Y, horizontal.Z)
			end
			hrp.AssemblyAngularVelocity = Vector3.zero
		end
		local arenaFlag = model and model:FindFirstChild("isInArena")
		if arenaFlag and arenaFlag.Value and hrp.Position.Y > MainGrass.Position.Y - 25 and (hrp.Position - MainGrass.Position).Magnitude < 700 then
			if os.clock() % 0.5 < dt then lastSafe = hrp.CFrame end
		end
		if on("AntiVoid") and (hrp.Position.Y < -90 or (hrp.Position - MainGrass.Position).Magnitude > 1800) then
			hrp.CFrame = savedWaypoint or lastSafe or (MainGrass.CFrame + Vector3.new(0, 5, 0))
			hrp.AssemblyLinearVelocity = Vector3.zero
		end
	end
	Camera.FieldOfView = val("FieldOfView", 70)
	if on("Fullbright") then
		Lighting.Brightness = 2
		Lighting.Ambient = Color3.new(1, 1, 1)
		Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
	end
	if on("NoFog") then Lighting.FogEnd = 1e9 end
	if snowCanvas then
		snowCanvas.Visible = on("SnowTopbar") and Window.MainFrame.Visible
		if snowCanvas.Visible then
			snowElapsed += dt
			local width = math.max(topBar.AbsoluteSize.X, 1)
			for _, flake in ipairs(snowflakes) do
				flake.Y += flake.Speed * dt
				flake.X += math.sin(snowElapsed * 1.4 + flake.Phase) * dt * 9
				if flake.Y > 60 then flake.Y = -20; flake.X = math.random(0, math.floor(width)) end
				flake.Label.Position = UDim2.fromOffset(flake.X, flake.Y)
				flake.Label.Rotation = math.sin(snowElapsed + flake.Phase) * 18
			end
		end
	end
end)

local lastSwing = 0
local nextFarmAt = 0
local farmRandom = Random.new()
local function equipGlove()
	local model = character()
	if not model then return nil end
	local tool = model:FindFirstChildOfClass("Tool")
	if tool then return tool end
	local hum = humanoid()
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	tool = backpack and backpack:FindFirstChildOfClass("Tool")
	if tool and hum then
		hum:EquipTool(tool)
		return tool
	end
	return nil
end
local function computeFarmPath(hrp, targetRoot)
	local path = PathfindingService:CreatePath({
		AgentRadius = 2.5,
		AgentHeight = 5,
		AgentCanJump = true,
		WaypointSpacing = 4,
	})
	local ok, result = pcall(function()
		path:ComputeAsync(hrp.Position, targetRoot.Position)
		if path.Status ~= Enum.PathStatus.Success then return nil end
		return path:GetWaypoints()
	end)
	if ok then return result end
	return nil
end

task.spawn(function()
	while running and not Library.Unloaded do
		local now = os.clock()
		if on("SlapAura") and now - lastHit >= val("SlapInterval", 0.18) then
			lastHit = now
			local targets = {}
			for _, player in ipairs(Players:GetPlayers()) do
				local target = validTarget(player, val("SlapRange", 24))
				if target then table.insert(targets, target) end
			end
			table.sort(targets, function(a, b) return a.Distance < b.Distance end)
			for index = 1, math.min(val("AuraTargets", 3), #targets) do fireHit(targets[index]) end
		end
		if on("AutoSwing") and now - lastSwing >= val("SwingInterval", 0.3) then lastSwing = now; swingEquippedTool() end
		if on("AutoAbilityE") and now - lastAbilityE >= val("AbilityEInterval", 1) then lastAbilityE = now; task.spawn(pressKey, Enum.KeyCode.E) end
		if on("AutoAbilityR") and now - lastAbilityR >= val("AbilityRInterval", 1.5) then lastAbilityR = now; task.spawn(pressKey, Enum.KeyCode.R) end
		if on("AutoCandy") and now - lastCollect >= val("CandyInterval", 0.25) then
			lastCollect = now
			local hrp = root()
			local folder = Workspace:FindFirstChild("CandyCorns")
			if hrp and folder and firetouchinterest then
				for _, part in ipairs(folder:GetDescendants()) do
					if part:IsA("BasePart") and (part.Position - hrp.Position).Magnitude <= val("CandyRadius", 35) then
						firetouchinterest(hrp, part, 0)
						firetouchinterest(hrp, part, 1)
					end
				end
			end
		end
		task.wait(0.025)
	end
end)

-- Auto Farm uses normal Humanoid movement and Tool:Activate only. The equipped
-- glove's own scripts perform their normal swing and networking from that input.
task.spawn(function()
	local farmActive = false
	local farmTarget = nil
	local waypoints = {}
	local waypointIndex = 1
	local waypointStarted = 0
	local repathAt = 0
	local nextTargetScan = 0

	while running and not Library.Unloaded do
		local now = os.clock()
		if on("AutoFarm") then
			if not farmActive then
				farmActive = true
				farmTarget = nil
				waypoints = {}
				repathAt = 0
				nextFarmAt = now + farmRandom:NextNumber(0.15, 0.35)
				for _, id in ipairs({ "SlapAura", "AutoSwing", "Fly" }) do
					if Toggles[id] then Toggles[id]:SetValue(false) end
				end
			end

			local hum, hrp = humanoid(), root()
			if hum and hrp and hum.Health > 0 then
				local detectionRange = val("FarmDetectionRange", 750)
				if farmTarget and not validTarget(farmTarget, detectionRange) then
					farmTarget = nil
					waypoints = {}
					repathAt = 0
				end
				if not farmTarget and now >= nextTargetScan then
					local nearest = nearestTarget(detectionRange)
					farmTarget = nearest and nearest.Player or nil
					nextTargetScan = now + 0.3
					waypoints = {}
					repathAt = 0
				end

				local target = farmTarget and validTarget(farmTarget, detectionRange)
				if not target then
					hum:Move(Vector3.zero)
					waypoints = {}
				elseif target.Distance <= val("FarmSlapRange", 7) then
					hum:Move(Vector3.zero)
					waypoints = {}
					repathAt = 0
					local tool = equipGlove()
					if tool and now >= nextFarmAt then
						local minimum = math.max(0.05, val("FarmMinDelay", 0.38))
						local maximum = math.max(minimum, val("FarmMaxDelay", 0.72))
						nextFarmAt = now + farmRandom:NextNumber(minimum, maximum)
						if on("FarmFaceTarget") then
							local flat = Vector3.new(target.Root.Position.X, hrp.Position.Y, target.Root.Position.Z)
							if (flat - hrp.Position).Magnitude > 0.05 then
								hrp.CFrame = CFrame.lookAt(hrp.Position, flat)
							end
						end
						pcall(function() tool:Activate() end)
					end
				else
					nextFarmAt = math.max(nextFarmAt, now + 0.12)
					local movingToWaypoint = false
					if on("FarmPathfinding") then
						if now >= repathAt then
							waypoints = computeFarmPath(hrp, target.Root) or {}
							waypointIndex = math.min(2, #waypoints)
							waypointStarted = now
							repathAt = now + 0.85
						end
						local waypoint = waypoints[waypointIndex]
						if waypoint and ((hrp.Position - waypoint.Position).Magnitude < 4 or now - waypointStarted > 1.1) then
							waypointIndex += 1
							waypoint = waypoints[waypointIndex]
							waypointStarted = now
						end
						if waypoint then
							if waypoint.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
							hum:MoveTo(waypoint.Position)
							movingToWaypoint = true
						end
					end
					if not movingToWaypoint then hum:MoveTo(target.Root.Position) end
				end
			end
		elseif farmActive then
			farmActive = false
			farmTarget = nil
			waypoints = {}
			local hum = humanoid()
			if hum then hum:Move(Vector3.zero) end
		end
		task.wait(0.05)
	end
end)

task.spawn(function()
	while running and not Library.Unloaded do
		updateESP()
		GloveLabel:SetText("Glove: " .. equippedGlove())
		SlapsLabel:SetText("Slaps: " .. tostring(slapCount()))
		HitsLabel:SetText("Hits sent: " .. hitCount)
		local target = nearestTarget(nil)
		TargetLabel:SetText(target and string.format("Nearest: %s [%d studs]", target.Player.DisplayName, target.Distance) or "Nearest: none")
		task.wait(0.25)
	end
end)

local function unload()
	if not running then return end
	running = false
	for _, connection in ipairs(connections) do if connection.Connected then connection:Disconnect() end end
	for _, player in ipairs(Players:GetPlayers()) do removeESP(player) end
	local hum, hrp = humanoid(), root()
	if hum then hum.PlatformStand = false end
	if hrp then hrp.AssemblyLinearVelocity = Vector3.zero end
end
Library:OnUnload(unload)
getgenv().UDSlapBattles = { Unload = function() Library:Unload() end }
notify("UD loaded", equippedGlove() .. " equipped. RightShift opens the menu.")
print("[UD] Slap Battles hub loaded for " .. LocalPlayer.Name)
