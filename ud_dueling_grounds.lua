-- XRCG // Dueling Grounds | place 94217045453265 | automatic blocking and dodging
--!nocheck
local previous = getgenv().UDDuelingGrounds
if previous and previous.Unload then previous.Unload() end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer
local GameManager = (require :: any)(ReplicatedStorage:WaitForChild("GameManager"))
local CharacterController = GameManager:GetController("CharacterController")
local PlayerCharacter = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PlayerCharacter")
local Requests = PlayerCharacter:WaitForChild("Request")
local Updates = PlayerCharacter:WaitForChild("Update")

local running = true
local blockEnabled = true
local dodgeEnabled = true
local remoteBlockEnabled = true
local parryEnabled = true
local parryChance = 100
local parryRandom = Random.new()
local parryRolls = setmetatable({}, { __mode = "k" })
local blockRequested = false
local lastBlockAttempt = 0
local lastRemoteBlock = 0
local lastDodgeAttempt = 0
local dodgeUntil = 0
local dodgeScheduleId = 0
local threatUntil = 0
local activeThreat = nil
local threatName = ""
local detectionRange = 30
local holdTime = 1.15
local connections = {}
local controller = {}
local lastStatus = ""
local observedActions = setmetatable({}, { __mode = "k" })
local hookedManager = nil
local originalImpactResolver = nil
local impactResolverWrapper = nil

local function bind(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(connections, connection)
	return connection
end

local screen = Instance.new("ScreenGui")
screen.Name = "XRCG_DuelingGrounds"
screen.ResetOnSpawn = false
screen.DisplayOrder = 45
screen.Parent = LocalPlayer:WaitForChild("PlayerGui")
local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Position = UDim2.fromOffset(18, 18)
panel.Size = UDim2.fromOffset(416, 182)
panel.BackgroundColor3 = Color3.fromRGB(10, 14, 24)
panel.BorderSizePixel = 0
panel.Active = true
panel.Draggable = true
panel.Parent = screen
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 7)
corner.Parent = panel
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(64, 112, 190)
stroke.Thickness = 1
stroke.Parent = panel
local title = Instance.new("TextLabel")
title.Position = UDim2.fromOffset(12, 7)
title.Size = UDim2.fromOffset(392, 22)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.Text = "XRCG // Dueling Grounds"
title.TextColor3 = Color3.fromRGB(225, 235, 255)
title.TextSize = 15
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel
local status = Instance.new("TextLabel")
status.Position = UDim2.fromOffset(12, 31)
status.Size = UDim2.fromOffset(392, 22)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.Text = "Scanning for incoming attacks"
status.TextColor3 = Color3.fromRGB(145, 165, 198)
status.TextSize = 13
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = panel

local function makeButton(text, x, y, width)
	local button = Instance.new("TextButton")
	button.Position = UDim2.fromOffset(x, y)
	button.Size = UDim2.fromOffset(width, 31)
	button.BackgroundColor3 = Color3.fromRGB(24, 34, 54)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamMedium
	button.Text = text
	button.TextColor3 = Color3.fromRGB(235, 240, 255)
	button.TextSize = 12
	button.AutoButtonColor = true
	button.Parent = panel
	local buttonCorner = Instance.new("UICorner")
	buttonCorner.CornerRadius = UDim.new(0, 5)
	buttonCorner.Parent = button
	return button
end
local blockButton = makeButton("Legit Block ON", 12, 61, 92)
local dodgeButton = makeButton("Dodge ON [G]", 112, 61, 92)
local remoteButton = makeButton("Inf Block ON", 212, 61, 92)
local parryButton = makeButton("Parry ON [P]", 312, 61, 92)
local rangeDown = makeButton("- range", 12, 101, 82)
local rangeLabel = makeButton("Range: 30", 112, 101, 182)
local rangeUp = makeButton("+ range", 312, 101, 92)
local chanceDown = makeButton("- parry", 12, 141, 92)
local chanceLabel = makeButton("Parry: 100%", 112, 141, 182)
local chanceUp = makeButton("+ parry", 312, 141, 92)
rangeLabel.AutoButtonColor = false
chanceLabel.AutoButtonColor = false

local function setStatus(text)
	if text == lastStatus then return end
	lastStatus = text
	status.Text = text
end

local function localHandler()
	return CharacterController:GetLocalCharacterHandler()
end

local function rootOf(model)
	return model and model:FindFirstChild("HumanoidRootPart")
end

local function living(model)
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	return humanoid and humanoid.Health > 0
end

local function distanceTo(model)
	local myRoot = rootOf(LocalPlayer.Character)
	local theirRoot = rootOf(model)
	if not myRoot or not theirRoot then return math.huge end
	return (theirRoot.Position - myRoot.Position).Magnitude
end

local function weaponReady()
	local character = LocalPlayer.Character
	local weapon = character and character:GetAttribute("EquippedWeapon")
	return weapon ~= nil and weapon ~= "" and weapon ~= "*"
end

local function isDodging()
	if os.clock() < dodgeUntil then return true end
	local handler = localHandler()
	return handler ~= nil and handler.IsDodging == true
end

local function restoreImpactResolver()
	if hookedManager and impactResolverWrapper
		and rawget(hookedManager, "_computeImpactResolution") == impactResolverWrapper then
		rawset(hookedManager, "_computeImpactResolution", originalImpactResolver)
	end
	hookedManager = nil
	originalImpactResolver = nil
	impactResolverWrapper = nil
end

local function installImpactResolver(handler)
	local manager = handler and handler.ActionManager
	if not manager or manager == hookedManager then return end
	restoreImpactResolver()
	local resolver = manager._computeImpactResolution
	if type(resolver) ~= "function" then return end
	hookedManager = manager
	originalImpactResolver = rawget(manager, "_computeImpactResolution")
	impactResolverWrapper = function(self, impact)
		local character = LocalPlayer.Character
		local currentHandler = self.CharacterHandler
		if (not remoteBlockEnabled and not parryEnabled) or type(impact) ~= "table" or not weaponReady()
			or not living(character) or character:GetAttribute("IsDead") == true then
			return resolver(self, impact)
		end
		local parryThisImpact = false
		if parryEnabled then
			local roll = parryRolls[impact]
			if roll == nil then
				roll = parryChance >= 100 or parryRandom:NextInteger(1, 100) <= parryChance
				parryRolls[impact] = roll
			end
			parryThisImpact = roll
		end
		if not remoteBlockEnabled and not parryThisImpact then return resolver(self, impact) end
		local dodging = os.clock() < dodgeUntil or currentHandler.IsDodging == true
		currentHandler.IsBlocking = not dodging and not parryThisImpact
		currentHandler.IsParrying = not dodging and parryThisImpact
		self._blockStrength = 1
		self._blockStrengthRecoverTime = 0
		if dodging then return resolver(self, impact) end

		local guarded = {}
		for key, value in pairs(impact) do guarded[key] = value end
		local results = {}
		for key, value in pairs(impact.impactResults or {}) do results[key] = value end
		if parryThisImpact then
			guarded.unparryable = false
			local parry = {}
			for key, value in pairs(results.Parry or results.Block or {}) do parry[key] = value end
			parry.healthDamage = 0
			parry.postureDamage = 0
			parry.postureDamageAttacker = parry.postureDamageAttacker or 26
			parry.willBreakPosture = false
			parry.staggerType = parry.staggerType or "Parry"
			results.Parry = parry
			guarded.impactResults = results
			return resolver(self, guarded)
		end

		guarded.unblockable = false
		guarded.unparryable = true
		local block = {}
		for key, value in pairs(results.Block or {}) do block[key] = value end
		block.healthDamage = 0
		block.postureDamage = 0
		block.blockStrengthDamage = 0
		block.strengthDamage = 0
		block.willBreakPosture = false
		results.Block = block
		guarded.impactResults = results
		return resolver(self, guarded)
	end
	rawset(manager, "_computeImpactResolution", impactResolverWrapper)
end

local function setBlocking(wanted)
	if blockRequested == wanted then return end
	if wanted and isDodging() then return end
	lastBlockAttempt = os.clock()
	local handler = localHandler()
	local actionManager = handler and handler.ActionManager
	if not actionManager then return end
	local ok = pcall(
		actionManager.SwitchBlock,
		actionManager,
		wanted,
		wanted and { blockStrength = 1 } or nil
	)
	if ok then blockRequested = wanted end
end

local function requestDodge(model)
	if not dodgeEnabled or not weaponReady() or not living(LocalPlayer.Character) then return false end
	local now = os.clock()
	if now - lastDodgeAttempt < 0.35 or isDodging() then return false end
	local handler = localHandler()
	local actionManager = handler and handler.ActionManager
	local myRoot = rootOf(LocalPlayer.Character)
	local theirRoot = rootOf(model)
	if not actionManager or not myRoot or not theirRoot or not actionManager:CanStartDodge() then return false end
	local direction = myRoot.Position - theirRoot.Position
	direction = Vector3.new(direction.X, 0, direction.Z)
	if direction.Magnitude < 0.05 then direction = -myRoot.CFrame.LookVector end
	direction = Vector3.new(direction.X, 0, direction.Z)
	if direction.Magnitude < 0.05 then return false end
	direction = direction.Unit
	lastDodgeAttempt = now
	if blockRequested then setBlocking(false) end
	if remoteBlockEnabled then Requests.ReleaseBlock:FireServer() end
	handler.IsBlocking = false
	handler.IsParrying = false
	local ok = pcall(actionManager.SwitchToAction, actionManager, "Dodge", {
		direction = direction,
		isReverse = true,
		dodgeStamina = actionManager._dodgeStamina or 1,
	})
	if not ok then return false end
	dodgeUntil = now + 0.3
	return true
end

local function hostile(model)
	local character = LocalPlayer.Character
	if not character or not model or model == character or model.Name == "Player_Client" then return false end
	if model:GetAttribute("UniqueCharacterId") == character:GetAttribute("UniqueCharacterId") then return false end
	local myMatch, theirMatch = character:GetAttribute("InMatch"), model:GetAttribute("InMatch")
	if myMatch and theirMatch and myMatch ~= theirMatch then return false end
	local myTeam, theirTeam = character:GetAttribute("TeamGroup"), model:GetAttribute("TeamGroup")
	if myTeam and theirTeam and myTeam == theirTeam then return false end
	return true
end

local function displayName(model)
	local handler = CharacterController:GetCharacterHandler(model)
	if handler and handler.Player then return handler.Player.DisplayName end
	return tostring(model:GetAttribute("NPCDisplayName") or model:GetAttribute("NPCUsername") or model.Name)
end

local function nearestThreat()
	local nearest, nearestDistance = nil, detectionRange
	for _, model in ipairs(workspace:GetChildren()) do
		if model:IsA("Model") and living(model) and hostile(model) then
			local distance = distanceTo(model)
			if distance < nearestDistance then
				nearest, nearestDistance = model, distance
			end
		end
	end
	return nearest, nearestDistance
end

local function dodgeDelay(module)
	if typeof(module) ~= "Instance" then return 0 end
	local ok, data = pcall(require, module)
	if not ok or type(data) ~= "table" then return 0 end
	local info = type(data.AttackInfo) == "table" and data.AttackInfo or data
	local impacts = info.impacts
	local markers = info.timeMarkers
	if type(impacts) ~= "table" or type(markers) ~= "table" then return 0 end
	local firstImpact = math.huge
	for _, impact in pairs(impacts) do
		if type(impact) == "table" and type(impact.markerTime) == "number" then
			firstImpact = math.min(firstImpact, impact.markerTime)
		end
	end
	if firstImpact == math.huge then return 0 end
	local speed = info.attackSpeedMultiplier or data.attackSpeedMultiplier or 1
	if type(speed) ~= "number" or speed <= 0 then speed = 1 end
	local predictionEnd = markers.predictionEnd or 0
	return math.max(0, (firstImpact - predictionEnd) / speed - 0.15)
end

local function threatFromModel(model, module, elapsed)
	if not running or not living(model) or not hostile(model) then return end
	local distance = distanceTo(model)
	if distance > detectionRange then return end
	activeThreat = model
	threatName = displayName(model)
	threatUntil = os.clock() + holdTime
	local dodged = false
	if dodgeEnabled and not parryEnabled and distance <= detectionRange then
		local delay = math.max(0, dodgeDelay(module) - (elapsed or 0))
		if delay <= 0.025 then
			dodged = requestDodge(model)
		else
			dodgeScheduleId += 1
			local scheduleId = dodgeScheduleId
			task.delay(delay, function()
				if running and dodgeScheduleId == scheduleId and activeThreat == model
					and living(model) and distanceTo(model) <= detectionRange then
					requestDodge(model)
				end
			end)
		end
	end
	if not dodged and blockEnabled and not remoteBlockEnabled then setBlocking(true) end
end

local function attackModule(module)
	local rawName = type(module) == "string" and module
		or (typeof(module) == "Instance" and module.Name or nil)
	if not rawName then return false end
	local name = string.lower(rawName)
	if string.find(name, "ready", 1, true)
		or string.find(name, "reaction", 1, true)
		or string.find(name, "impact", 1, true)
		or string.find(name, "cancel", 1, true) then
		return false
	end
	return string.find(name, "basicattack", 1, true) ~= nil
		or string.find(name, "criticalstrike", 1, true) ~= nil
		or string.find(name, "ultimate", 1, true) ~= nil
		or string.find(name, "attack", 1, true) ~= nil
end

local animationCaches = {}
local function attackAnimationModule(weapon, animationId)
	weapon = string.gsub(tostring(weapon or ""), "^%*", "")
	if weapon == "" then return nil end
	local cache = animationCaches[weapon]
	if not cache then
		cache = {}
		animationCaches[weapon] = cache
		local root = ReplicatedStorage.WeaponModulesShared:FindFirstChild(weapon)
		if root then
			for _, module in ipairs(root:GetDescendants()) do
				if module:IsA("ModuleScript") and attackModule(module) then
					local ok, data = pcall(require, module)
					local animation = ok and type(data) == "table" and data.animation or nil
					if typeof(animation) == "Instance" and animation:IsA("Animation") then
						cache[animation.AnimationId] = module
					end
				end
			end
		end
	end
	return cache[animationId]
end

local function pollEnemyActions()
	local character = LocalPlayer.Character
	if not character then return end
	for _, model in ipairs(workspace:GetChildren()) do
		if model:IsA("Model") and living(model) and hostile(model) and distanceTo(model) <= detectionRange then
			local ok, enemy = pcall(CharacterController.GetCharacterHandler, CharacterController, model)
			local animator = ok and enemy and not enemy.IsLocalPlayer and enemy.Animator or nil
			if animator then
				for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
					local animation = track.Animation
					local module = animation and attackAnimationModule(enemy.EquippedWeapon, animation.AnimationId) or nil
					local position = track.TimePosition
					local previousPosition = observedActions[track]
					if previousPosition ~= nil and position + 0.03 < previousPosition then previousPosition = nil end
					if module then
						if previousPosition == nil then threatFromModel(model, module, position) end
						observedActions[track] = position
					end
				end
			end
		end
	end
end

bind(Updates.SwitchToActionModule.OnClientEvent, function(model, module)
	if attackModule(module) then threatFromModel(model, module) end
end)
bind(Updates.SwitchToAction.OnClientEvent, function(model, action)
	if attackModule(action) then threatFromModel(model, action) end
end)

local function updateButtons()
	blockButton.Text = blockEnabled and "Legit Block ON" or "Legit Block OFF"
	dodgeButton.Text = dodgeEnabled and "Dodge ON [G]" or "Dodge OFF [G]"
	remoteButton.Text = remoteBlockEnabled and "Inf Block ON" or "Inf Block OFF"
	parryButton.Text = parryEnabled and "Parry ON [P]" or "Parry OFF [P]"
end

local function setBlockEnabled(value)
	blockEnabled = value
	updateButtons()
	if not blockEnabled then
		if not UserInputService:IsKeyDown(Enum.KeyCode.F) then setBlocking(false) end
	end
end

local function setDodgeEnabled(value)
	dodgeEnabled = value
	updateButtons()
end

local function setRemoteBlockEnabled(value)
	remoteBlockEnabled = value
	lastRemoteBlock = 0
	updateButtons()
	if remoteBlockEnabled then
		if blockRequested and not UserInputService:IsKeyDown(Enum.KeyCode.F) then setBlocking(false) end
	elseif not UserInputService:IsKeyDown(Enum.KeyCode.F) then
		Requests.ReleaseBlock:FireServer()
		local handler = localHandler()
		if handler and not handler.ActionManager.BlockAction then
			handler.IsBlocking = false
			handler.IsParrying = false
		end
	end
end

local function setParryEnabled(value)
	parryEnabled = value
	updateButtons()
	if not parryEnabled then
		local handler = localHandler()
		if handler and not handler.ActionManager.BlockAction then handler.IsParrying = false end
	end
end

blockButton.MouseButton1Click:Connect(function() setBlockEnabled(not blockEnabled) end)
dodgeButton.MouseButton1Click:Connect(function() setDodgeEnabled(not dodgeEnabled) end)
remoteButton.MouseButton1Click:Connect(function() setRemoteBlockEnabled(not remoteBlockEnabled) end)
parryButton.MouseButton1Click:Connect(function() setParryEnabled(not parryEnabled) end)
rangeDown.MouseButton1Click:Connect(function()
	detectionRange = math.max(8, detectionRange - 2)
	rangeLabel.Text = "Range: " .. detectionRange
end)
rangeUp.MouseButton1Click:Connect(function()
	detectionRange = math.min(80, detectionRange + 2)
	rangeLabel.Text = "Range: " .. detectionRange
end)
local function setParryChance(value)
	parryChance = math.clamp(value, 1, 100)
	chanceLabel.Text = string.format("Parry: %d%%", parryChance)
	parryRolls = setmetatable({}, { __mode = "k" })
end
chanceDown.MouseButton1Click:Connect(function() setParryChance(parryChance - 1) end)
chanceUp.MouseButton1Click:Connect(function() setParryChance(parryChance + 1) end)
bind(UserInputService.InputBegan, function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.End then
		setBlockEnabled(not blockEnabled)
	elseif input.KeyCode == Enum.KeyCode.G then
		setDodgeEnabled(not dodgeEnabled)
	elseif input.KeyCode == Enum.KeyCode.T then
		setRemoteBlockEnabled(not remoteBlockEnabled)
	elseif input.KeyCode == Enum.KeyCode.P then
		setParryEnabled(not parryEnabled)
	elseif input.KeyCode == Enum.KeyCode.RightShift then
		panel.Visible = not panel.Visible
	end
end)
bind(LocalPlayer.CharacterAdded, function()
	blockRequested = false
	lastRemoteBlock = 0
	lastDodgeAttempt = 0
	dodgeUntil = 0
	dodgeScheduleId += 1
	threatUntil = 0
	activeThreat = nil
end)

bind(RunService.Heartbeat, function()
	if not running then return end
	pollEnemyActions()
	local manuallyBlocking = UserInputService:IsKeyDown(Enum.KeyCode.F)
	local nearest, nearestDistance = nearestThreat()
	local now = os.clock()
	local activeDistance = activeThreat and distanceTo(activeThreat) or math.huge
	local attackIncoming = activeThreat and living(activeThreat) and hostile(activeThreat)
		and activeDistance <= detectionRange and now < threatUntil
	local closeCombat = blockEnabled and nearest and nearest:GetAttribute("InCombat") == true
		and nearestDistance <= math.min(16, detectionRange)
	local incoming = attackIncoming or closeCombat
	if not weaponReady() then incoming = false end
	local dodging = isDodging()
	local character = LocalPlayer.Character
	local remoteActive = remoteBlockEnabled and not dodging and weaponReady()
		and living(character) and character:GetAttribute("IsDead") ~= true
	local handler = localHandler()
	installImpactResolver(handler)
	if handler and remoteBlockEnabled then
		handler.ActionManager._blockStrength = 1
		handler.ActionManager._blockStrengthRecoverTime = 0
	end
	if remoteBlockEnabled and handler then
		if remoteActive then
			for _, model in ipairs({ character, handler.Model, handler.OriginalModel }) do
				local maxPosture = model and model:GetAttribute("MaxPosture")
				if maxPosture then model:SetAttribute("Posture", maxPosture) end
			end
			handler.IsBlocking = true
			if not handler.ActionManager.BlockAction then handler.IsParrying = false end
		elseif not blockRequested and not manuallyBlocking then
			handler.IsBlocking = false
		end
	end
	if remoteActive and now - lastRemoteBlock >= 0.1 then
		lastRemoteBlock = now
		Requests.StartBlock:FireServer({ blockStrength = 1, startTime = now })
	end
	if blockEnabled and incoming and not dodging and not remoteBlockEnabled and blockRequested and character
		and character:GetAttribute("IsBlocking") ~= true
		and character:GetAttribute("ClientIsBlocking") ~= true
		and now - lastBlockAttempt >= 0.3 then
		blockRequested = false
	end
	if blockEnabled and incoming and not dodging and not remoteBlockEnabled then
		setBlocking(true)
	elseif not manuallyBlocking then
		setBlocking(false)
	end
	if not blockEnabled and not dodgeEnabled and not remoteBlockEnabled and not parryEnabled then
		setStatus("Legit block, dodge, inf block and parry disabled")
		return
	end
	if manuallyBlocking then return end
	if dodging and activeThreat and not blockRequested then
		setStatus(string.format("DODGING %s  |  %.1f studs", threatName, activeDistance))
	elseif attackIncoming and parryEnabled and weaponReady() then
		if parryChance == 100 then
			setStatus(string.format("PERFECT PARRY %s  |  %.1f studs", threatName, activeDistance))
		else
			setStatus(string.format("PARRY %d%% %s  |  %.1f studs", parryChance, threatName, activeDistance))
		end
	elseif attackIncoming then
		setStatus(string.format(remoteActive and "INF BLOCK %s  |  %.1f studs" or "LEGIT BLOCK %s  |  %.1f studs", threatName, activeDistance))
	elseif closeCombat then
		setStatus(string.format(remoteActive and "INF BLOCK %s  |  close combat" or "LEGIT BLOCK %s  |  close combat", displayName(nearest)))
	elseif nearest then
		setStatus(string.format(remoteActive and "INF ARMED  |  %s %.1f studs" or "Watching %s  |  %.1f studs", displayName(nearest), nearestDistance))
	elseif remoteActive then
		setStatus("Inf block armed")
	else
		setStatus("Scanning for incoming attacks")
	end
end)

controller.Unload = function()
	if not running then return end
	running = false
	dodgeScheduleId += 1
	for _, connection in ipairs(connections) do
		if connection.Connected then connection:Disconnect() end
	end
	if blockRequested and not UserInputService:IsKeyDown(Enum.KeyCode.F) then setBlocking(false) end
	if (remoteBlockEnabled or parryEnabled) and not UserInputService:IsKeyDown(Enum.KeyCode.F) then
		Requests.ReleaseBlock:FireServer()
		local handler = localHandler()
		if handler and not handler.ActionManager.BlockAction then
			handler.IsBlocking = false
			handler.IsParrying = false
		end
	end
	blockRequested = false
	restoreImpactResolver()
	screen:Destroy()
	if getgenv().UDDuelingGrounds == controller then getgenv().UDDuelingGrounds = nil end
end
getgenv().UDDuelingGrounds = controller
print("[XRCG] Dueling Grounds loaded | End legit block | G dodge | T inf block | P perfect parry | RightShift hide")
