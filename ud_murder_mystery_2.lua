-- UD // Murder Mystery 2 | place 142823291 | Obsidian UI
local previous = getgenv().UDMurderMystery2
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
local CoreGui = game:GetService("CoreGui")
local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

local running = true
local connections = {}
local roleObjects = {}
local coinObjects = {}
local gunObjects = nil
local snowflakes = {}
local snowElapsed = 0
local espFolder = Instance.new("Folder")
espFolder.Name = "UDMM2_ESP"
espFolder.Parent = CoreGui
local aimbotTargetPlayer = nil
local aimbotRenderName = "UDMM2_Aimbot"
local aimbotScreen = Instance.new("ScreenGui")
aimbotScreen.Name = "UDMM2_Aimbot"
aimbotScreen.IgnoreGuiInset = true
aimbotScreen.ResetOnSpawn = false
aimbotScreen.DisplayOrder = 40
aimbotScreen.Parent = CoreGui
local aimbotCircle = Instance.new("Frame")
aimbotCircle.AnchorPoint = Vector2.new(0.5, 0.5)
aimbotCircle.BackgroundTransparency = 1
aimbotCircle.Visible = false
aimbotCircle.Parent = aimbotScreen
local circleCorner = Instance.new("UICorner")
circleCorner.CornerRadius = UDim.new(1, 0)
circleCorner.Parent = aimbotCircle
local circleStroke = Instance.new("UIStroke")
circleStroke.Color = Color3.fromHex("ffffff")
circleStroke.Thickness = 1.5
circleStroke.Transparency = 0.2
circleStroke.Parent = aimbotCircle
local aimbotDot = Instance.new("Frame")
aimbotDot.AnchorPoint = Vector2.new(0.5, 0.5)
aimbotDot.Size = UDim2.fromOffset(6, 6)
aimbotDot.BackgroundColor3 = Color3.fromHex("ffffff")
aimbotDot.BorderSizePixel = 0
aimbotDot.Visible = false
aimbotDot.Parent = aimbotScreen
local dotCorner = Instance.new("UICorner")
dotCorner.CornerRadius = UDim.new(1, 0)
dotCorner.Parent = aimbotDot
local WeaponService
do
	local loaded, service = pcall(require, ReplicatedStorage:WaitForChild("ClientServices"):WaitForChild("WeaponService"))
	if loaded then WeaponService = service end
end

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
local function alive(player)
	local model = player.Character
	local hum = model and model:FindFirstChildOfClass("Humanoid")
	return model ~= nil and hum ~= nil and hum.Health > 0 and player:GetAttribute("Alive") ~= false
end
local function role(player)
	return tostring(player:GetAttribute("Role") or "Innocent")
end
local function roleColor(player)
	local name = role(player)
	if name == "Murderer" then return Color3.fromHex("ff4040") end
	if name == "Sheriff" then return Color3.fromHex("409cff") end
	if name == "Hero" then return Color3.fromHex("ffd740") end
	return Color3.fromHex("50dc64")
end
local function findRole(name, includeLocal)
	for _, player in ipairs(Players:GetPlayers()) do
		if (includeLocal or player ~= LocalPlayer) and role(player) == name and alive(player) then return player end
	end
	return nil
end
local function playerRoot(player)
	local model = player and player.Character
	return model and model:FindFirstChild("HumanoidRootPart")
end
local function teleport(cf)
	local hrp = root()
	if hrp and typeof(cf) == "CFrame" then
		hrp.CFrame = cf + Vector3.new(0, 3, 0)
		hrp.AssemblyLinearVelocity = Vector3.zero
	end
end
local function getMap()
	for _, model in ipairs(Workspace:GetChildren()) do
		if model:IsA("Model") and model:FindFirstChild("CoinContainer") then return model end
	end
	return nil
end
local function coinContainer()
	local map = getMap()
	return map and map:FindFirstChild("CoinContainer")
end
local function validCoin(coin)
	if not coin or not coin:IsA("BasePart") or not coin.Parent then return false end
	local visual = coin:FindFirstChild("CoinVisual")
	return visual ~= nil and visual:IsA("BasePart") and visual.Transparency < 1
end
local function nearestCoin(maxDistance)
	local hrp = root()
	local container = coinContainer()
	if not hrp or not container then return nil end
	local best, bestDistance = nil, math.huge
	for _, coin in ipairs(container:GetChildren()) do
		if validCoin(coin) then
			local distance = (coin.Position - hrp.Position).Magnitude
			if (not maxDistance or distance <= maxDistance) and distance < bestDistance then
				best, bestDistance = coin, distance
			end
		end
	end
	return best, bestDistance
end
local function availableCoins()
	local container = coinContainer()
	local count = 0
	if container then
		for _, coin in ipairs(container:GetChildren()) do if validCoin(coin) then count += 1 end end
	end
	return count
end
local function findDroppedGun()
	local map = getMap()
	if not map then return nil end
	local drop = map:FindFirstChild("GunDrop", true)
	if drop and drop:IsA("BasePart") then return drop end
	if drop and drop:IsA("Model") then return drop.PrimaryPart or drop:FindFirstChildWhichIsA("BasePart") end
	return nil
end
local function touch(part)
	local hrp = root()
	if hrp and part and part.Parent and firetouchinterest then
		firetouchinterest(hrp, part, 0)
		task.wait()
		firetouchinterest(hrp, part, 1)
	end
end
local function equipWeapon(name)
	local model = character()
	if not model then return nil end
	local equipped = model:FindFirstChild(name)
	if equipped and equipped:IsA("Tool") then return equipped end
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local hum = humanoid()
	if backpack and hum then
		for _, tool in ipairs(backpack:GetChildren()) do
			if tool:IsA("Tool") and (tool.Name == name or tool:HasTag("Weapon_" .. name)) then
				hum:EquipTool(tool)
				return tool
			end
		end
	end
	return nil
end
local function pressKey(key)
	VirtualInputManager:SendKeyEvent(true, key, false, game)
	task.wait(0.045)
	VirtualInputManager:SendKeyEvent(false, key, false, game)
end

local function aimbotCandidate(player)
	if player == LocalPlayer or not alive(player) then return false end
	local filter = val("AimbotTargetFilter", "Murderer only")
	local currentRole = role(player)
	if filter == "Murderer only" then return currentRole == "Murderer" end
	if filter == "Armed roles" then
		return currentRole == "Murderer" or currentRole == "Sheriff" or currentRole == "Hero"
	end
	return true
end
local function aimbotPart(player)
	if not aimbotCandidate(player) then return nil end
	local model = player.Character
	if not model then return nil end
	local partName = val("AimbotTargetPart", "Head")
	return model:FindFirstChild(partName) or model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart")
end
local function aimbotVisible(part)
	if on("AimbotWallCheck") == false then return true end
	if not Camera then return false end
	local origin = Camera.CFrame.Position
	local model = part:FindFirstAncestorOfClass("Model")
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignored = { Camera }
	local localCharacter = character()
	if localCharacter then table.insert(ignored, localCharacter) end
	params.FilterDescendantsInstances = ignored
	params.IgnoreWater = true
	local hit = Workspace:Raycast(origin, part.Position - origin, params)
	return hit == nil or (model ~= nil and hit.Instance:IsDescendantOf(model))
end
local function aimbotPoint(player)
	if not Camera then return nil end
	local part = aimbotPart(player)
	if not part then return nil end
	local hrp = root()
	if hrp and (part.Position - hrp.Position).Magnitude > val("AimbotRange", 600) then return nil end
	local point, onScreen = Camera:WorldToViewportPoint(part.Position)
	if not onScreen or point.Z <= 0 or not aimbotVisible(part) then return nil end
	local center = Camera.ViewportSize / 2
	local screenDistance = (Vector2.new(point.X, point.Y) - center).Magnitude
	if on("AimbotUseFOV") and screenDistance > val("AimbotFOVRadius", 220) then return nil end
	return { Player = player, Part = part, Point = point, Score = screenDistance }
end
local function aimbotActive()
	return on("Aimbot") and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
end
local function selectAimbotTarget()
	if not aimbotActive() then return nil end
	if on("AimbotSticky") and aimbotTargetPlayer then
		local current = aimbotPoint(aimbotTargetPlayer)
		if current and current.Score <= val("AimbotFOVRadius", 220) * 1.2 then return current end
	end
	local best = nil
	for _, player in ipairs(Players:GetPlayers()) do
		local candidate = aimbotPoint(player)
		if candidate and (not best or candidate.Score < best.Score) then best = candidate end
	end
	return best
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
	Title = "XRCG MM2",
	Footer = "Ultimate Domination | Live round data",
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
	Roles = Window:AddTab("Roles", "users"),
	Farming = Window:AddTab("Farming", "coins"),
	Combat = Window:AddTab("Combat", "swords"),
	Movement = Window:AddTab("Movement", "person-standing"),
	Visuals = Window:AddTab("Visuals", "eye"),
	Teleports = Window:AddTab("Teleports", "map-pin"),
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

local RoleBoard = box("Roles", "Left", "Live Round", "scan-eye")
local OwnRoleLabel = RoleBoard:AddLabel("Your role: " .. role(LocalPlayer), true)
local MurdererLabel = RoleBoard:AddLabel("Murderer: searching", true)
local SheriffLabel = RoleBoard:AddLabel("Sheriff: searching", true)
local RoundCoinLabel = RoleBoard:AddLabel("Coins available: 0", true)
toggle(RoleBoard, "RoleAlerts", "Notify when roles are assigned", true)
button(RoleBoard, "Copy current roles", function()
	local lines = {}
	for _, player in ipairs(Players:GetPlayers()) do
		table.insert(lines, string.format("%s (%s): %s%s", player.DisplayName, player.Name, role(player), alive(player) and "" or " [dead]"))
	end
	setclipboard(table.concat(lines, "\n"))
	notify("UD", "Current roles copied")
end)
local RoleESP = box("Visuals", "Left", "Player & Item ESP", "eye")
toggle(RoleESP, "RoleESP", "Enable player ESP", true)
toggle(RoleESP, "ESPHighlights", "Role-colored highlights", true)
toggle(RoleESP, "ESPNames", "Display names", true)
toggle(RoleESP, "ESPUsernames", "Original usernames", true)
toggle(RoleESP, "ESPRoles", "Role labels", true)
toggle(RoleESP, "ESPDistance", "Distance", true)
toggle(RoleESP, "ESPInnocents", "Show innocents", true)
toggle(RoleESP, "ESPHideDead", "Hide dead players", true)
slider(RoleESP, "ESPRange", "ESP range", 1800, 100, 4000, 0, " studs")
toggle(RoleESP, "CoinESP", "Coin ESP", true)
toggle(RoleESP, "GunESP", "Dropped gun ESP", true)

local FarmBox = box("Farming", "Left", "Coin Macro", "coins")
toggle(FarmBox, "AutoCoinFarm", "Enable auto coin farm")
FarmBox:AddDropdown("FarmMode", { Text = "Movement mode", Values = { "Walk", "Teleport" }, Default = 1 })
slider(FarmBox, "FarmDetectionRange", "Coin detection range", 600, 50, 2000, 0, " studs")
slider(FarmBox, "FarmCollectRange", "Collect contact range", 4, 2, 8, 1, " studs")
slider(FarmBox, "FarmDelay", "Delay after collection", 0.3, 0.1, 2, 2, " s")
toggle(FarmBox, "FarmPathfinding", "Walk around obstacles", true)
toggle(FarmBox, "AvoidMurderer", "Avoid the murderer", true)
slider(FarmBox, "MurdererSafeDistance", "Murderer safe distance", 45, 15, 150, 0, " studs")
FarmBox:AddLabel("Walk mode uses Humanoid movement and coin touch contact. Teleport mode moves to each visible coin and uses the same touch contact.", true)
local FarmStatus = FarmBox:AddLabel("Farm status: idle", true)
local EventFarm = box("Farming", "Right", "Dropped Gun", "crosshair")
button(EventFarm, "Teleport to dropped gun", function()
	local gun = findDroppedGun()
	if gun then teleport(gun.CFrame) else notify("UD", "No dropped gun is available") end
end)
button(EventFarm, "Grab dropped gun", function()
	local gun = findDroppedGun()
	if gun then teleport(gun.CFrame); touch(gun) else notify("UD", "No dropped gun is available") end
end)
button(EventFarm, "Teleport to nearest coin", function()
	local coin = nearestCoin()
	if coin then teleport(coin.CFrame) else notify("UD", "No visible coin is available") end
end)

local WeaponBox = box("Combat", "Left", "Normal Weapon Inputs", "swords")
toggle(WeaponBox, "AutoEquipWeapon", "Auto equip role weapon")
button(WeaponBox, "Equip knife", function() equipWeapon("Knife") end)
button(WeaponBox, "Equip gun", function() equipWeapon("Gun") end)
button(WeaponBox, "Activate equipped weapon", function()
	local model = character()
	local tool = model and model:FindFirstChildOfClass("Tool")
	if tool then pcall(function() tool:Activate() end) else notify("UD", "Equip a weapon first") end
end)
toggle(WeaponBox, "AutoKnifeSwing", "Auto knife swing")
slider(WeaponBox, "KnifeSwingInterval", "Knife swing interval", 0.48, 0.25, 2, 2, " s")
button(WeaponBox, "Activate equipped perk", function()
	local loaded, service = pcall(require, ReplicatedStorage:WaitForChild("ClientServices"):WaitForChild("PerkService"))
	if not loaded then notify("Perk", service); return end
	local ok, err = pcall(function() service:ActivatePerk() end)
	if not ok then notify("Perk", err) end
end)
local AimBox = box("Combat", "Right", "Aimbot", "crosshair")
toggle(AimBox, "Aimbot", "Enable aimbot (hold right mouse)", true)
AimBox:AddDropdown("AimbotTargetFilter", { Text = "Target filter", Values = { "Murderer only", "Armed roles", "Everyone" }, Default = 1 })
AimBox:AddDropdown("AimbotTargetPart", { Text = "Aim part", Values = { "Head", "UpperTorso", "HumanoidRootPart" }, Default = 1 })
slider(AimBox, "AimbotRange", "Maximum target range", 600, 50, 2000, 0, " studs")
toggle(AimBox, "AimbotUseFOV", "Limit targets to FOV circle", true)
slider(AimBox, "AimbotFOVRadius", "FOV radius", 220, 30, 900, 0, " px")
toggle(AimBox, "AimbotShowFOV", "Show FOV circle", true)
toggle(AimBox, "AimbotWallCheck", "Require visible target", true)
toggle(AimBox, "AimbotSticky", "Keep current target", true)
toggle(AimBox, "AimbotCameraLock", "Track target with camera", true)
slider(AimBox, "AimbotSmoothing", "Camera smoothing", 0.18, 0.02, 1, 2, "")
toggle(AimBox, "AimbotAutoFire", "Auto fire at locked target")
slider(AimBox, "AimbotFireInterval", "Auto fire interval", 0.45, 0.2, 2, 2, " s")
local AimbotTargetLabel = AimBox:AddLabel("Aimbot target: none", true)
AimBox:AddLabel("Arm the toggle once, then hold right mouse to lock and fire. The gun's own WeaponService receives the target CFrame; auto fire uses normal Tool:Activate input.", true)

local Movement = box("Movement", "Left", "Character", "person-standing")
toggle(Movement, "CustomSpeed", "Custom walk speed")
slider(Movement, "WalkSpeed", "Walk speed", 16, 16, 150, 0, "")
toggle(Movement, "CustomJump", "Custom jump power")
slider(Movement, "JumpPower", "Jump power", 50, 50, 200, 0, "")
toggle(Movement, "InfiniteJump", "Infinite jump")
toggle(Movement, "Noclip", "Noclip")
local FlyBox = box("Movement", "Right", "Flight", "feather")
toggle(FlyBox, "Fly", "Fly")
slider(FlyBox, "FlySpeed", "Fly speed", 70, 10, 250, 0, "")
FlyBox:AddLabel("F toggles Fly. Use W/A/S/D for horizontal movement, Space to rise, and LeftControl to descend.", true)

local Visuals = box("Visuals", "Left", "World", "sun")
toggle(Visuals, "Fullbright", "Fullbright")
toggle(Visuals, "NoFog", "No fog")
slider(Visuals, "FieldOfView", "Field of view", 70, 30, 120, 0, "°")
local Topbar = box("Visuals", "Right", "Interface", "snowflake")
toggle(Topbar, "SnowTopbar", "Christmas snowy top bar", true)

local PlayerTP = box("Teleports", "Left", "Players", "users")
local playerNames = {}
for _, player in ipairs(Players:GetPlayers()) do table.insert(playerNames, player.Name) end
PlayerTP:AddDropdown("TargetPlayer", { Text = "Player", Values = playerNames, Default = 1, Searchable = true })
button(PlayerTP, "Refresh player list", function()
	local names = {}
	for _, player in ipairs(Players:GetPlayers()) do table.insert(names, player.Name) end
	Options.TargetPlayer:SetValues(names)
end)
button(PlayerTP, "Teleport to player", function()
	local player = Players:FindFirstChild(tostring(val("TargetPlayer", "")))
	local hrp = playerRoot(player)
	if hrp then teleport(hrp.CFrame * CFrame.new(0, 0, 4)) end
end)
button(PlayerTP, "Teleport to murderer", function()
	local hrp = playerRoot(findRole("Murderer", false))
	if hrp then teleport(hrp.CFrame * CFrame.new(0, 0, 5)) else notify("UD", "No living murderer found") end
end)
button(PlayerTP, "Teleport to sheriff", function()
	local hrp = playerRoot(findRole("Sheriff", false))
	if hrp then teleport(hrp.CFrame * CFrame.new(0, 0, 5)) else notify("UD", "No living sheriff found") end
end)
local MapTP = box("Teleports", "Right", "Locations", "map-pin")
local savedWaypoint = nil
button(MapTP, "Save current position", function()
	local hrp = root()
	if hrp then savedWaypoint = hrp.CFrame; notify("UD", "Position saved") end
end)
button(MapTP, "Return to saved position", function()
	if savedWaypoint then teleport(savedWaypoint) end
end)
button(MapTP, "Teleport to lobby", function()
	local spawns = Workspace:FindFirstChild("Lobby") and Workspace.Lobby:FindFirstChild("Spawns")
	local part = spawns and spawns:FindFirstChildWhichIsA("BasePart", true)
	if part then teleport(part.CFrame) end
end)
button(MapTP, "Teleport to active map", function()
	local map = getMap()
	local spawns = map and map:FindFirstChild("Spawns")
	local part = spawns and spawns:FindFirstChildWhichIsA("BasePart", true)
	if part then teleport(part.CFrame) end
end)

local Misc = box("Misc", "Left", "Session", "settings-2")
toggle(Misc, "AntiAFK", "Anti AFK", true)
button(Misc, "Rejoin server", function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end, true)
button(Misc, "Server hop", function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end, true)
button(Misc, "FPS boost", function()
	for _, object in ipairs(Workspace:GetDescendants()) do
		if object:IsA("ParticleEmitter") or object:IsA("Trail") or object:IsA("Beam") then object.Enabled = false end
	end
	Lighting.GlobalShadows = false
	notify("UD", "FPS boost applied")
end)
local Panic = box("Misc", "Right", "Keybinds", "keyboard")
Panic:AddLabel("F — toggle Fly\nRightShift — menu", true)
button(Panic, "Panic: disable automation", function()
	for _, id in ipairs({ "AutoCoinFarm", "AutoKnifeSwing", "Aimbot", "AimbotAutoFire", "Fly", "Noclip" }) do
		if Toggles[id] then Toggles[id]:SetValue(false) end
	end
	local hum, hrp = humanoid(), root()
	if hum then hum.PlatformStand = false; hum:Move(Vector3.zero) end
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
ThemeManager:SetFolder("UDMurderMystery2")
SaveManager:SetFolder("UDMurderMystery2/" .. game.PlaceId)
ThemeManager:ApplyToTab(Tabs.Settings)
SaveManager:BuildConfigSection(Tabs.Settings)
SaveManager:LoadAutoloadConfig()

local originalMouseTarget, originalTargetPosition
local mouseTargetHook, targetPositionHook
if WeaponService then
	originalMouseTarget = WeaponService.GetMouseTargetCFrame
	originalTargetPosition = WeaponService.GetTargetPosition
	mouseTargetHook = function(self, ...)
		if running and aimbotActive() then
			local target = selectAimbotTarget()
			if target then return CFrame.new(target.Part.Position) end
		end
		return originalMouseTarget(self, ...)
	end
	targetPositionHook = function(self, ...)
		if running and aimbotActive() then
			local target = selectAimbotTarget()
			if target then return CFrame.new(target.Part.Position) end
		end
		return originalTargetPosition(self, ...)
	end
	WeaponService.GetMouseTargetCFrame = mouseTargetHook
	WeaponService.GetTargetPosition = targetPositionHook
end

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
	local rng = Random.new(142823)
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

local function removeRoleESP(player)
	local objects = roleObjects[player]
	if not objects then return end
	for _, object in pairs(objects) do if object and object.Parent then object:Destroy() end end
	roleObjects[player] = nil
end
local function updateRoleESP()
	local myRoot = root()
	for _, player in ipairs(Players:GetPlayers()) do
		if player == LocalPlayer then continue end
		local model = player.Character
		local head = model and model:FindFirstChild("Head")
		local hrp = model and model:FindFirstChild("HumanoidRootPart")
		local distance = myRoot and hrp and (myRoot.Position - hrp.Position).Magnitude or math.huge
		local isAlive = alive(player)
		local enabled = on("RoleESP") and head and distance <= val("ESPRange", 1800)
		if enabled and on("ESPHideDead") and not isAlive then enabled = false end
		if enabled and not on("ESPInnocents") and role(player) == "Innocent" then enabled = false end
		if not enabled then removeRoleESP(player); continue end
		local objects = roleObjects[player]
		if not objects then
			local highlight = Instance.new("Highlight")
			highlight.Name = "UD_Role"
			highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			highlight.FillTransparency = 0.76
			highlight.OutlineTransparency = 0
			highlight.Parent = espFolder
			local billboard = Instance.new("BillboardGui")
			billboard.Name = "UD_RoleTag"
			billboard.Size = UDim2.fromOffset(250, 76)
			billboard.StudsOffset = Vector3.new(0, 3.1, 0)
			billboard.AlwaysOnTop = true
			billboard.Parent = espFolder
			local text = Instance.new("TextLabel")
			text.Size = UDim2.fromScale(1, 1)
			text.BackgroundTransparency = 1
			text.Font = Enum.Font.GothamBold
			text.TextSize = 15
			text.TextStrokeTransparency = 0.2
			text.Parent = billboard
			objects = { Highlight = highlight, Billboard = billboard, Text = text }
			roleObjects[player] = objects
		end
		local color = roleColor(player)
		objects.Highlight.Adornee = model
		objects.Highlight.Enabled = on("ESPHighlights")
		objects.Highlight.FillColor = color
		objects.Highlight.OutlineColor = color
		objects.Billboard.Adornee = head
		objects.Billboard.MaxDistance = val("ESPRange", 1800)
		objects.Text.TextColor3 = color
		local lines = {}
		if on("ESPNames") then table.insert(lines, player.DisplayName) end
		if on("ESPUsernames") then table.insert(lines, "@" .. player.Name) end
		if on("ESPRoles") then table.insert(lines, role(player)) end
		if on("ESPDistance") then table.insert(lines, math.floor(distance) .. " studs") end
		if not isAlive then table.insert(lines, "DEAD") end
		objects.Text.Text = table.concat(lines, "\n")
	end
end
local function updateCoinESP()
	local container = coinContainer()
	local seen = {}
	if on("CoinESP") and container then
		local myRoot = root()
		for _, coin in ipairs(container:GetChildren()) do
			if validCoin(coin) then
				seen[coin] = true
				local objects = coinObjects[coin]
				if not objects then
					local billboard = Instance.new("BillboardGui")
					billboard.Name = "UD_Coin"
					billboard.Size = UDim2.fromOffset(100, 24)
					billboard.StudsOffset = Vector3.new(0, 2.2, 0)
					billboard.AlwaysOnTop = true
					billboard.MaxDistance = 600
					billboard.Parent = espFolder
					local text = Instance.new("TextLabel")
					text.Size = UDim2.fromScale(1, 1)
					text.BackgroundTransparency = 1
					text.Font = Enum.Font.GothamBold
					text.TextSize = 13
					text.TextColor3 = Color3.fromHex("ffffff")
					text.TextStrokeTransparency = 0.2
					text.Parent = billboard
					objects = { Billboard = billboard, Text = text }
					coinObjects[coin] = objects
				end
				objects.Billboard.Adornee = coin
				local distance = myRoot and (myRoot.Position - coin.Position).Magnitude or 0
				objects.Text.Text = "COIN\n" .. math.floor(distance) .. " studs"
			end
		end
	end
	for coin, objects in pairs(coinObjects) do
		if not seen[coin] then
			for _, object in pairs(objects) do if object and object.Parent then object:Destroy() end end
			coinObjects[coin] = nil
		end
	end
end
local function updateGunESP()
	local gun = on("GunESP") and findDroppedGun() or nil
	if gun and not gunObjects then
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "UD_GunDrop"
		billboard.Size = UDim2.fromOffset(170, 30)
		billboard.StudsOffset = Vector3.new(0, 3, 0)
		billboard.AlwaysOnTop = true
		billboard.Parent = espFolder
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.GothamBold
		text.TextSize = 15
		text.TextColor3 = Color3.fromHex("ffffff")
		text.TextStrokeTransparency = 0.2
		text.Text = "DROPPED GUN"
		text.Parent = billboard
		gunObjects = { Billboard = billboard }
	end
	if gunObjects then
		gunObjects.Billboard.Adornee = gun
		gunObjects.Billboard.Enabled = gun ~= nil
	end
end

local function watchRoles(player)
	bind(player:GetAttributeChangedSignal("Role"), function()
		if on("RoleAlerts") then
			local assigned = role(player)
			if assigned == "Murderer" or assigned == "Sheriff" or assigned == "Hero" then
				notify("Role assigned", player.DisplayName .. " is " .. assigned)
			end
		end
	end)
end
for _, player in ipairs(Players:GetPlayers()) do watchRoles(player) end
bind(Players.PlayerAdded, watchRoles)
bind(Players.PlayerRemoving, removeRoleESP)
bind(UserInputService.JumpRequest, function()
	if on("InfiniteJump") then
		local hum = humanoid()
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end)
bind(UserInputService.InputBegan, function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.F and Toggles.Fly then Toggles.Fly:SetValue(not on("Fly")) end
end)
bind(LocalPlayer.Idled, function()
	if on("AntiAFK") then pressKey(Enum.KeyCode.Space) end
end)

RunService:BindToRenderStep(aimbotRenderName, Enum.RenderPriority.Camera.Value + 1, function(dt)
	if not running then return end
	Camera = Workspace.CurrentCamera
	local target = selectAimbotTarget()
	aimbotTargetPlayer = target and target.Player or nil
	if Camera and target and on("AimbotCameraLock") then
		local smoothing = math.clamp(val("AimbotSmoothing", 0.18), 0.01, 1)
		local alpha = 1 - (1 - smoothing) ^ math.max(dt * 60, 0.01)
		Camera.CFrame = Camera.CFrame:Lerp(CFrame.lookAt(Camera.CFrame.Position, target.Part.Position), alpha)
	end
	if Camera then
		local center = Camera.ViewportSize / 2
		local radius = val("AimbotFOVRadius", 220)
		aimbotCircle.Visible = on("Aimbot") and on("AimbotShowFOV")
		aimbotCircle.Position = UDim2.fromOffset(center.X, center.Y)
		aimbotCircle.Size = UDim2.fromOffset(radius * 2, radius * 2)
		aimbotDot.Visible = target ~= nil
		if target then aimbotDot.Position = UDim2.fromOffset(target.Point.X, target.Point.Y) end
	else
		aimbotCircle.Visible = false
		aimbotDot.Visible = false
	end
end)

bind(RunService.RenderStepped, function(dt)
	if not running then return end
	Camera = Workspace.CurrentCamera
	local model, hum, hrp = character(), humanoid(), root()
	if hum then
		hum.UseJumpPower = true
		if on("CustomSpeed") then hum.WalkSpeed = val("WalkSpeed", 16) end
		if on("CustomJump") then hum.JumpPower = val("JumpPower", 50) end
	end
	if model and on("Noclip") then
		for _, part in ipairs(model:GetDescendants()) do if part:IsA("BasePart") then part.CanCollide = false end end
	end
	if hrp and hum then
		if on("Fly") then
			hum.PlatformStand = true
			local direction = Vector3.zero
			if UserInputService:IsKeyDown(Enum.KeyCode.W) then direction += Camera.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.S) then direction -= Camera.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.A) then direction -= Camera.CFrame.RightVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.D) then direction += Camera.CFrame.RightVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.Space) then direction += Vector3.yAxis end
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then direction -= Vector3.yAxis end
			hrp.AssemblyLinearVelocity = direction.Magnitude > 0 and direction.Unit * val("FlySpeed", 70) or Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		elseif hum.PlatformStand then
			hum.PlatformStand = false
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

local function computePath(hrp, destination)
	local path = PathfindingService:CreatePath({ AgentRadius = 2.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
	local ok, result = pcall(function()
		path:ComputeAsync(hrp.Position, destination.Position)
		if path.Status ~= Enum.PathStatus.Success then return nil end
		return path:GetWaypoints()
	end)
	if ok then return result end
	return nil
end

task.spawn(function()
	local farmActive = false
	local targetCoin = nil
	local waypoints = {}
	local waypointIndex = 1
	local waypointStarted = 0
	local repathAt = 0
	local nextCollection = 0
	while running and not Library.Unloaded do
		local now = os.clock()
		if on("AutoCoinFarm") then
			if not farmActive then
				farmActive = true
				targetCoin = nil
				waypoints = {}
				repathAt = 0
				if Toggles.Fly then Toggles.Fly:SetValue(false) end
			end
			local hum, hrp = humanoid(), root()
			if hum and hrp and hum.Health > 0 and LocalPlayer:GetAttribute("Alive") ~= false then
				local murderer = on("AvoidMurderer") and role(LocalPlayer) ~= "Murderer" and findRole("Murderer", false) or nil
				local murdererRoot = playerRoot(murderer)
				local threatDistance = murdererRoot and (murdererRoot.Position - hrp.Position).Magnitude or math.huge
				if murdererRoot and threatDistance < val("MurdererSafeDistance", 45) then
					local away = hrp.Position - murdererRoot.Position
					away = Vector3.new(away.X, 0, away.Z)
					if away.Magnitude < 0.1 then away = Vector3.xAxis end
					hum:MoveTo(hrp.Position + away.Unit * 35)
					FarmStatus:SetText("Farm status: avoiding murderer")
				elseif now < nextCollection then
					hum:Move(Vector3.zero)
				else
					local detectionRange = val("FarmDetectionRange", 600)
					if not validCoin(targetCoin) or (targetCoin.Position - hrp.Position).Magnitude > detectionRange then
						targetCoin = nearestCoin(detectionRange)
						waypoints = {}
						repathAt = 0
					end
					if not targetCoin then
						hum:Move(Vector3.zero)
						FarmStatus:SetText("Farm status: waiting for coins")
					else
						local distance = (targetCoin.Position - hrp.Position).Magnitude
						if distance <= val("FarmCollectRange", 4) then
							hum:Move(Vector3.zero)
							touch(targetCoin)
							targetCoin = nil
							waypoints = {}
							nextCollection = now + val("FarmDelay", 0.3)
						elseif val("FarmMode", "Walk") == "Teleport" then
							teleport(targetCoin.CFrame)
							touch(targetCoin)
							targetCoin = nil
							waypoints = {}
							nextCollection = now + val("FarmDelay", 0.3)
						else
							FarmStatus:SetText("Farm status: walking to coin [" .. math.floor(distance) .. " studs]")
							local movingToWaypoint = false
							if on("FarmPathfinding") then
								if now >= repathAt then
									waypoints = computePath(hrp, targetCoin) or {}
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
							if not movingToWaypoint then hum:MoveTo(targetCoin.Position) end
						end
					end
				end
			end
		elseif farmActive then
			farmActive = false
			targetCoin = nil
			waypoints = {}
			FarmStatus:SetText("Farm status: idle")
			local hum = humanoid()
			if hum then hum:Move(Vector3.zero) end
		end
		task.wait(0.05)
	end
end)

local lastKnifeSwing = 0
local lastAimbotShot = 0
task.spawn(function()
	while running and not Library.Unloaded do
		if on("AutoEquipWeapon") and alive(LocalPlayer) then
			local currentRole = role(LocalPlayer)
			if currentRole == "Murderer" then equipWeapon("Knife")
			elseif currentRole == "Sheriff" or currentRole == "Hero" then equipWeapon("Gun") end
		end
		if on("AutoKnifeSwing") and role(LocalPlayer) == "Murderer" and os.clock() - lastKnifeSwing >= val("KnifeSwingInterval", 0.48) then
			lastKnifeSwing = os.clock()
			local tool = equipWeapon("Knife")
			if tool then pcall(function() tool:Activate() end) end
		end
		if aimbotActive() and on("AimbotAutoFire") and os.clock() - lastAimbotShot >= val("AimbotFireInterval", 0.45) then
			local target = selectAimbotTarget()
			if target then
				local tool = equipWeapon("Gun")
				if tool then
					lastAimbotShot = os.clock()
					pcall(function() tool:Activate() end)
				end
			end
		end
		task.wait(0.1)
	end
end)

task.spawn(function()
	while running and not Library.Unloaded do
		updateRoleESP()
		updateCoinESP()
		updateGunESP()
		OwnRoleLabel:SetText("Your role: " .. role(LocalPlayer))
		local murderer = findRole("Murderer", true)
		local sheriff = findRole("Sheriff", true) or findRole("Hero", true)
		MurdererLabel:SetText("Murderer: " .. (murderer and murderer.DisplayName or "not assigned / dead"))
		SheriffLabel:SetText("Sheriff: " .. (sheriff and sheriff.DisplayName or "not assigned / dead"))
		AimbotTargetLabel:SetText("Aimbot target: " .. (aimbotTargetPlayer and aimbotTargetPlayer.DisplayName or "none"))
		RoundCoinLabel:SetText("Coins available: " .. tostring(availableCoins()))
		task.wait(0.25)
	end
end)

local function unload()
	if not running then return end
	running = false
	RunService:UnbindFromRenderStep(aimbotRenderName)
	if WeaponService then
		if originalMouseTarget and WeaponService.GetMouseTargetCFrame == mouseTargetHook then
			WeaponService.GetMouseTargetCFrame = originalMouseTarget
		end
		if originalTargetPosition and WeaponService.GetTargetPosition == targetPositionHook then
			WeaponService.GetTargetPosition = originalTargetPosition
		end
	end
	for _, connection in ipairs(connections) do if connection.Connected then connection:Disconnect() end end
	if espFolder and espFolder.Parent then espFolder:Destroy() end
	if aimbotScreen and aimbotScreen.Parent then aimbotScreen:Destroy() end
	roleObjects = {}
	coinObjects = {}
	gunObjects = nil
	local hum, hrp = humanoid(), root()
	if hum then hum.PlatformStand = false; hum:Move(Vector3.zero) end
	if hrp then hrp.AssemblyLinearVelocity = Vector3.zero end
end
Library:OnUnload(unload)
getgenv().UDMurderMystery2 = { Unload = function() Library:Unload() end }
notify("UD loaded", role(LocalPlayer) .. " | RightShift opens the menu")
print("[UD] Murder Mystery 2 hub loaded for " .. LocalPlayer.Name)
