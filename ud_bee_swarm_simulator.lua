-- XRCG // Bee Swarm Simulator | place 1537690962 | native IMGUI
local previous = getgenv().UDBeeSwarmSimulator
if previous and previous.Unload then previous.Unload() end

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/archlnx324-collab/PatronsScripts/main/xrcg_imgui.lua"))()
local Options, Toggles = Library.Options, Library.Toggles

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")
local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local Events = ReplicatedStorage:WaitForChild("Events")
local function importLive(module)
	return require(module)
end
local ClientStatCache = importLive(ReplicatedStorage:WaitForChild("ClientStatCache"))
local Backpacks = importLive(ReplicatedStorage:WaitForChild("Backpacks"))
local Collectors = importLive(ReplicatedStorage:WaitForChild("Collectors"))
local Quests = importLive(ReplicatedStorage:WaitForChild("Quests"))
local NPCs = importLive(ReplicatedStorage:WaitForChild("NPCs"))
local ToyAPI = importLive(ReplicatedStorage:WaitForChild("Activatables"):WaitForChild("Toys"))
local PromoCodes = importLive(ReplicatedStorage:WaitForChild("PromoCodes"))
local FlowerZones = Workspace:WaitForChild("FlowerZones")
local HivePlatforms = Workspace:WaitForChild("HivePlatforms")
local Collectibles = Workspace:WaitForChild("Collectibles")

local running = true
local connections = {}
local tokenObjects, monsterObjects, playerObjects = {}, {}, {}
local leafParts = {}
local convertInProgress = false
local questCommandInProgress = false
local toyUseInProgress = false
local codeRedeemInProgress = false
local gearCommandInProgress = false
local lastStatus = "idle"
local lastQuestStatus = "idle"
local lastToyStatus = "idle"
local farmRevision = 0
local activeTravelTween
local nextQuestScan, nextToyScan = 0, 0
local toyRetry = {}
local nextSwing, nextMove, nextSprinkler, nextDodge = 0, 0, 0, 0
local nextPetalJump = 0
local trackedToken, trackedPetal = nil, nil
local dodgeSide = 1
local rng = Random.new()
local espFolder = Instance.new("Folder")
espFolder.Name = "XRCG_BSS_ESP"
espFolder.Parent = CoreGui
local FarmStatus, PollenLabel, HoneyLabel, HiveLabel, SessionLabel
local QuestStatus, QuestProgressLabel, ToyStatus, ToyCooldownLabel
local questDefinitions = {}
for _, definition in ipairs(Quests.GetAllQuests()) do
	if definition.Name then questDefinitions[definition.Name] = definition end
end
local sessionStarted = os.clock()
local sessionHoney = 0
local completedCycles = 0
local lastFarmError = ""
local originalLighting = {
	Brightness = Lighting.Brightness,
	ClockTime = Lighting.ClockTime,
	FogEnd = Lighting.FogEnd,
	FogStart = Lighting.FogStart,
	Ambient = Lighting.Ambient,
	OutdoorAmbient = Lighting.OutdoorAmbient,
	GlobalShadows = Lighting.GlobalShadows,
}
local originalFOV = Camera and Camera.FieldOfView or 70

local function bind(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(connections, connection)
	return connection
end
bind(Collectibles.ChildAdded, function() nextMove = 0 end)
bind(Collectibles.ChildRemoved, function() trackedToken = nil; nextMove = 0 end)
local Flowers = Workspace:WaitForChild("Flowers")
for _, flower in ipairs(Flowers:GetChildren()) do
	if flower:FindFirstChild("LeafBurst") then leafParts[flower] = true end
end
bind(Flowers.DescendantAdded, function(descendant)
	if descendant.Name == "LeafBurst" and descendant:IsA("ParticleEmitter") then
		local flower = descendant.Parent
		if flower and flower:IsA("BasePart") then leafParts[flower] = true end
	end
end)
bind(Flowers.DescendantRemoving, function(descendant)
	if descendant.Name == "LeafBurst" and descendant:IsA("ParticleEmitter") then
		local flower = descendant.Parent
		if flower then leafParts[flower] = nil end
	end
end)
local function on(id)
	local toggle = Toggles[id]
	return toggle and toggle.Value or false
end
local function automationEnabled()
	return on("AutoFarm") or (on("AutoProgression") and on("QuestFarm"))
end
local function automationBlocked()
	return questCommandInProgress or toyUseInProgress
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
local function stat(name, fallback)
	local ok, value = pcall(function() return ClientStatCache:Get(name) end)
	if ok and value ~= nil then return value end
	return fallback
end
local function pollenMeterValues()
	local gui = LocalPlayer:FindFirstChild("PlayerGui")
	local screen = gui and gui:FindFirstChild("ScreenGui")
	local hud = screen and screen:FindFirstChild("MeterHUD")
	local meter = hud and hud:FindFirstChild("PollenMeter")
	local bar = meter and meter:FindFirstChild("Bar")
	local textLabel = bar and bar:FindFirstChild("TextLabel")
	if not textLabel then return nil, nil end
	local currentText, capacityText = string.match(textLabel.Text, "([%d,%.]+)%s*/%s*([%d,%.]+)")
	local current = currentText and tonumber((string.gsub(currentText, ",", ""))) or nil
	local maximum = capacityText and tonumber((string.gsub(capacityText, ",", ""))) or nil
	return current, maximum
end
local function capacity()
	local _, maximum = pollenMeterValues()
	if maximum and maximum > 0 then return maximum end
	local equipped = stat("EquippedBackpack", "Pouch")
	local ok, value = pcall(function() return Backpacks.GetStat(equipped, "Capacity") end)
	return ok and tonumber(value) or 200
end
local function pollen()
	local current = pollenMeterValues()
	return current or tonumber(stat("Pollen", 0)) or 0
end
local function honey()
	return tonumber(stat("Honey", 0)) or 0
end
local function collectorCooldown()
	local equipped = stat("EquippedCollector", "Scooper")
	local ok, value = pcall(function() return Collectors.GetStat(equipped, "Cooldown") end)
	local cooldown = ok and tonumber(value) or nil
	return cooldown and math.clamp(cooldown, 0.1, 2) or val("ToolInterval", 0.8)
end
sessionHoney = honey()
local function setStatus(text)
	lastStatus = text
	if FarmStatus then FarmStatus:SetText("Farm status: " .. text) end
end
local function selectedZone()
	return FlowerZones:FindFirstChild(tostring(val("FarmField", "Sunflower Field")))
end
local function questCache()
	return stat("Quests", { Active = {}, Completed = {} })
end
local function activeQuest(name)
	for _, active in ipairs(questCache().Active or {}) do
		if active.Name == name then return active end
	end
	return nil
end
local function questProgress(definition, active)
	if not definition or not active then return {} end
	local cache = stat(nil, nil)
	local ok, result = pcall(Quests.GetProgression, active.StartValues, definition.Tasks, cache)
	return ok and type(result) == "table" and result or {}
end
local function questCanComplete(definition)
	if not definition or not activeQuest(definition.Name) then return false end
	local ok, result = pcall(Quests.CanComplete, Quests, definition.Name, stat(nil, nil))
	return ok and result == true
end
local function questRequirementsMet(definition)
	if not definition then return false end
	local ok, result = pcall(Quests.CheckRequirements, Quests, definition.Name, stat(nil, nil))
	return ok and result == true
end
local function questWasCompleted(definition)
	if not definition then return false end
	local ok, result = pcall(Quests.FlaggedComplete, Quests, definition.Name, stat(nil, nil))
	return ok and result == true
end
local function questZoneForTask(task)
	if not task then return nil end
	if task.Zone and FlowerZones:FindFirstChild(tostring(task.Zone)) then
		return FlowerZones[tostring(task.Zone)]
	end
	if task.MonsterType then
		local spawners = Workspace:FindFirstChild("MonsterSpawners")
		if spawners then
			for _, spawner in ipairs(spawners:GetChildren()) do
				local monsterType = spawner:FindFirstChild("MonsterType")
				local territory = spawner:FindFirstChild("Territory")
				if monsterType and territory and tostring(monsterType.Value) == tostring(task.MonsterType) then
					local zone = FlowerZones:FindFirstChild(tostring(territory.Value))
					if zone then return zone end
				end
			end
		end
	end
	return nil
end
local function questZoneForDefinition(definition, active)
	if not definition or not active then return nil end
	local progress = questProgress(definition, active)
	for index, task in ipairs(definition.Tasks or {}) do
		local values = progress[index]
		if not values or (tonumber(values[2]) or 0) < (tonumber(values[3]) or task.Amount or 1) then
			local zone = questZoneForTask(task)
			if zone then return zone end
		end
	end
	return nil
end
local function questFarmZone()
	if on("SelectedQuestOnly") then
		local name = tostring(val("SelectedQuest", "Lesson On Ladybugs"))
		local zone = questZoneForDefinition(questDefinitions[name], activeQuest(name))
		return zone or selectedZone()
	end
	for _, active in ipairs(questCache().Active or {}) do
		local zone = questZoneForDefinition(questDefinitions[active.Name], active)
		if zone then return zone end
	end
	return selectedZone()
end
local function questSummary()
	local lines = {}
	for _, active in ipairs(questCache().Active or {}) do
		local definition = questDefinitions[active.Name]
		if definition then
			table.insert(lines, definition.Name)
			local progress = questProgress(definition, active)
			for index, task in ipairs(definition.Tasks or {}) do
				local values = progress[index]
				local current = values and tonumber(values[2]) or 0
				local total = values and tonumber(values[3]) or tonumber(task.Amount) or 0
				table.insert(lines, string.format("  %d/%d: %.0f / %.0f", index, #(definition.Tasks or {}), current, total))
				if #lines >= 12 then break end
			end
		end
		if #lines >= 12 then break end
	end
	return #lines > 0 and table.concat(lines, "\n") or "No active quests"
end
local function npcPosition(name)
	local model = Workspace:FindFirstChild("NPCs") and Workspace.NPCs:FindFirstChild(name)
	if not model then return nil end
	local part = model:FindFirstChild("Circle") or model:FindFirstChild("Stand") or model:FindFirstChild("Platform")
	return part and part.Position or nil
end
local function commandForQuest(name)
	local definition = questDefinitions[name]
	if not definition or not definition.NPC then return nil end
	if questCanComplete(definition) then
		return { Kind = "complete", Name = definition.Name, NPC = definition.NPC }
	end
	if not activeQuest(name) and not questWasCompleted(definition) and questRequirementsMet(definition) then
		return { Kind = "accept", Name = definition.Name, NPC = definition.NPC }
	end
	return nil
end
local function nextQuestCommand()
	if on("SelectedQuestOnly") then
		return commandForQuest(tostring(val("SelectedQuest", "Lesson On Ladybugs")))
	end
	for _, active in ipairs(questCache().Active or {}) do
		local definition = questDefinitions[active.Name]
		if definition and definition.NPC and questCanComplete(definition) then
			return { Kind = "complete", Name = definition.Name, NPC = definition.NPC }
		end
	end
	local pending = 0
	for _, active in ipairs(questCache().Active or {}) do
		local definition = questDefinitions[active.Name]
		if definition and not questCanComplete(definition) then pending += 1 end
	end
	if pending >= 3 then return nil end
	local npcFolder = Workspace:FindFirstChild("NPCs")
	if not npcFolder then return nil end
	for _, model in ipairs(npcFolder:GetChildren()) do
		local ok, npc = pcall(NPCs.Get, model.Name)
		if ok and npc and npc.Events then
			for _, event in ipairs(npc.Events) do
				if event.Type == "Single Quest" and type(event.Quest) == "string" then
					local definition = questDefinitions[event.Quest]
					if definition and not definition.Hidden and not activeQuest(event.Quest)
						and not questWasCompleted(definition) and questRequirementsMet(definition) then
						return { Kind = "accept", Name = event.Quest, NPC = model.Name }
					end
				end
			end
		end
	end
	return nil
end
local function fieldContains(zone, position)
	if not zone or not position then return false end
	local point = zone.CFrame:PointToObjectSpace(position)
	return math.abs(point.X) <= zone.Size.X * 0.52
		and math.abs(point.Z) <= zone.Size.Z * 0.52
		and math.abs(point.Y) <= 24
end
local function findHive()
	for _, platform in ipairs(HivePlatforms:GetChildren()) do
		local reference = platform:FindFirstChild("PlayerRef", true)
		if reference and reference.Value == LocalPlayer then return platform end
	end
	return nil
end
local function hivePosition()
	local platform = findHive()
	if not platform then return nil end
	local part = platform:FindFirstChild("Circle", true) or platform:FindFirstChildWhichIsA("BasePart", true)
	return part and part.Position or nil
end
local function claimHive()
	local existing = findHive()
	if existing then return existing end
	local platforms = HivePlatforms:GetChildren()
	for index, platform in ipairs(platforms) do
		local reference = platform:FindFirstChild("PlayerRef", true)
		if reference and not reference.Value then
			Events.ClaimHive:FireServer(index)
			task.wait(0.8)
			return findHive()
		end
	end
	return nil
end
local function teleport(position)
	local hrp = root()
	if hrp and typeof(position) == "Vector3" then
		hrp.CFrame = CFrame.new(position + Vector3.new(0, 3, 0))
		hrp.AssemblyLinearVelocity = Vector3.zero
	end
end
local function closeToPosition(hrp, position)
	local offset = hrp.Position - position
	return Vector2.new(offset.X, offset.Z).Magnitude < 7 and math.abs(offset.Y) < 12
end
local function computePath(startPosition, endPosition)
	local path = PathfindingService:CreatePath({
		AgentRadius = 2,
		AgentHeight = 5,
		AgentCanJump = true,
		WaypointSpacing = 8,
	})
	local ok = pcall(function() path:ComputeAsync(startPosition, endPosition) end)
	if ok and path.Status == Enum.PathStatus.Success then return path end
	return nil
end
local function zoneAt(position)
	for _, zone in ipairs(FlowerZones:GetChildren()) do
		if zone:IsA("BasePart") and fieldContains(zone, position) then return zone end
	end
	return nil
end
local function fieldApproach(zone, fromPosition)
	local halfX, halfZ = zone.Size.X / 2, zone.Size.Z / 2
	if zone.Name == "Sunflower Field" then
		-- The east-south entrance joins the main road without crossing the
		-- Dandelion plot or climbing the decoration around the other exits.
		return zone.CFrame:PointToWorldSpace(Vector3.new(halfX + 10, 0, halfZ * 0.35))
	end
	local point = zone.CFrame:PointToObjectSpace(fromPosition)
	local x, z = point.X, point.Z
	if halfX - math.abs(x) < halfZ - math.abs(z) then
		x = (x >= 0 and 1 or -1) * (halfX + 10)
		z = math.clamp(z, -halfZ * 0.7, halfZ * 0.7)
	else
		z = (z >= 0 and 1 or -1) * (halfZ + 10)
		x = math.clamp(x, -halfX * 0.7, halfX * 0.7)
	end
	return zone.CFrame:PointToWorldSpace(Vector3.new(x, 0, z))
end
local function intentCurrent(revision)
	return running and (not revision or revision == farmRevision)
end
local function directMove(position, timeout, revision)
	local hum, hrp = humanoid(), root()
	if not hum or not hrp then return false end
	local started = os.clock()
	local lastProgress = started
	local bestDistance = (hrp.Position - position).Magnitude
	while intentCurrent(revision) and os.clock() - started < timeout do
		if closeToPosition(hrp, position) then return true end
		hum:MoveTo(position)
		local distance = (hrp.Position - position).Magnitude
		if distance < bestDistance - 0.75 then
			bestDistance = distance
			lastProgress = os.clock()
		elseif os.clock() - lastProgress > 2 then
			hum.Jump = true
			lastProgress = os.clock()
		end
		task.wait(0.05)
	end
	return intentCurrent(revision) and closeToPosition(hrp, position)
end
local function findRoute(startPosition, position, destinationZone, revision)
	local direct = computePath(startPosition, position)
	if direct then return direct end
	if not intentCurrent(revision) then return nil end
	if destinationZone then
		local approach = fieldApproach(destinationZone, startPosition)
		local path = computePath(startPosition, approach)
		if path then return path end
	end
	for _, radius in ipairs({ 12, 24, 36, 48 }) do
		for index = 0, 11 do
			if not intentCurrent(revision) then return nil end
			local angle = math.rad(index * 30)
			local candidate = position + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			local path = computePath(startPosition, candidate)
			if path then return path end
		end
	end
	return nil
end
local function smoothedRoute(waypoints)
	local model = character()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model, FlowerZones, Flowers, Collectibles }
	local points = {}
	local index = 1
	while index <= #waypoints do
		table.insert(points, waypoints[index])
		if index == #waypoints then break end
		local chosen = index + 1
		local finalCandidate = math.min(#waypoints, index + 24)
		for candidate = finalCandidate, index + 2, -1 do
			local from = waypoints[index].Position + Vector3.new(0, 2.5, 0)
			local to = waypoints[candidate].Position + Vector3.new(0, 2.5, 0)
			if math.abs(to.Y - from.Y) < 5 and not Workspace:Raycast(from, to - from, params) then
				chosen = candidate
				break
			end
		end
		index = chosen
	end
	return points
end
local function followPath(path, revision, smooth)
	local hum, hrp = humanoid(), root()
	if not hum or not hrp then return false end
	local waypoints = path:GetWaypoints()
	if smooth ~= false then waypoints = smoothedRoute(waypoints) end
	for index, waypoint in ipairs(waypoints) do
		if not intentCurrent(revision) or index > 96 then return false end
		if waypoint.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
		local started = os.clock()
		local timeout = math.clamp((hrp.Position - waypoint.Position).Magnitude / math.max(hum.WalkSpeed, 16) + 2, 3, 10)
		local tolerance = 4 + math.max(hum.WalkSpeed, 16) * 0.08
		while intentCurrent(revision) and os.clock() - started < timeout do
			local offset = hrp.Position - waypoint.Position
			if Vector2.new(offset.X, offset.Z).Magnitude <= tolerance and math.abs(offset.Y) < 6 then break end
			hum:MoveTo(waypoint.Position)
			task.wait(0.05)
		end
		if not intentCurrent(revision) then return false end
		if os.clock() - started >= timeout then
			hum.Jump = true
			return false
		end
	end
	return true
end
local function walkTo(position, revision)
	local hum, hrp = humanoid(), root()
	if not hum or not hrp or hum.Health <= 0 or not intentCurrent(revision) then return false end
	if closeToPosition(hrp, position) then return true end
	local startZone = zoneAt(hrp.Position)
	local destinationZone = zoneAt(position)
	if startZone and startZone == destinationZone then return directMove(position, 20, revision) end
	-- Flower tiles do not belong to the navigation mesh. Leave the plot by
	-- ordinary movement before asking PathfindingService for a road route.
	if startZone then
		local exitPosition = fieldApproach(startZone, hrp.Position)
		if not directMove(exitPosition, 20, revision) then return false end
	end
	for attempt = 1, 3 do
		if not intentCurrent(revision) then return false end
		local path = findRoute(hrp.Position, position, destinationZone, revision)
		if path then
			followPath(path, revision, attempt == 1)
			if closeToPosition(hrp, position) then return true end
		end
		if destinationZone then
			local approach = fieldApproach(destinationZone, hrp.Position)
			if directMove(approach, 8, revision) and closeToPosition(hrp, position) then return true end
		end
		task.wait(0.15)
	end
	return directMove(position, 10, revision)
end
local function tweenSegment(hrp, target, revision)
	local distance = (hrp.Position - target).Magnitude
	if distance < 0.5 then return true end
	local speed = math.max(val("TweenSpeed", 90), 20)
	local tween = TweenService:Create(hrp, TweenInfo.new(math.max(distance / speed, 0.08), Enum.EasingStyle.Linear), {
		CFrame = CFrame.new(target) * hrp.CFrame.Rotation,
	})
	activeTravelTween = tween
	local completed = false
	local connection = tween.Completed:Connect(function() completed = true end)
	tween:Play()
	while intentCurrent(revision) and not completed do task.wait(0.03) end
	connection:Disconnect()
	if not completed then tween:Cancel() end
	if activeTravelTween == tween then activeTravelTween = nil end
	return completed and intentCurrent(revision)
end
local function tweenTo(position, revision)
	local hum, hrp = humanoid(), root()
	if not hum or not hrp or hum.Health <= 0 or not intentCurrent(revision) then return false end
	local originalAnchored = hrp.Anchored
	local originalPlatformStand = hum.PlatformStand
	hum:Move(Vector3.zero)
	hum.PlatformStand = true
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.Anchored = true
	local start = hrp.Position
	local destination = position + Vector3.new(0, 3, 0)
	local succeeded
	if start.Y > destination.Y + 80 then
		-- A cancelled route can leave the character above its old cruise.
		-- Descend directly instead of adding another cruise layer.
		succeeded = tweenSegment(hrp, destination, revision)
	else
		local cruiseHeight = math.max(start.Y, destination.Y) + 28
		local ascent = Vector3.new(start.X, cruiseHeight, start.Z)
		local cruise = Vector3.new(destination.X, cruiseHeight, destination.Z)
		succeeded = tweenSegment(hrp, ascent, revision)
			and tweenSegment(hrp, cruise, revision)
			and tweenSegment(hrp, destination, revision)
	end
	if activeTravelTween then activeTravelTween:Cancel(); activeTravelTween = nil end
	hrp.Anchored = originalAnchored
	hum.PlatformStand = originalPlatformStand
	hrp.AssemblyLinearVelocity = Vector3.zero
	return succeeded and intentCurrent(revision)
end
local function travelTo(position, revision)
	if not position or not intentCurrent(revision) then return false end
	local hrp = root()
	if hrp and closeToPosition(hrp, position) then return true end
	local mode = val("FarmMode", "Walk")
	if mode == "Teleport" then
		teleport(position)
		return true
	end
	if mode == "Tween" then
		local startZone = hrp and zoneAt(hrp.Position) or nil
		if startZone and startZone == zoneAt(position) then return directMove(position, 20, revision) end
		return tweenTo(position, revision)
	end
	return walkTo(position, revision)
end
local function performQuestCommand(command)
	if not command or questCommandInProgress or toyUseInProgress then return false end
	local position = npcPosition(command.NPC)
	if not position then
		lastQuestStatus = "NPC unavailable: " .. tostring(command.NPC)
		return false
	end
	questCommandInProgress = true
	farmRevision += 1
	local revision = farmRevision
	lastQuestStatus = ((command.Kind == "complete" and "completing " or "accepting ") .. command.Name)
	if activeTravelTween then activeTravelTween:Cancel() end
	local arrived = travelTo(position, revision)
	if arrived and intentCurrent(revision) then
		local hum = humanoid()
		if hum then hum:Move(Vector3.zero) end
		task.wait(0.45)
		local eventName = command.Kind == "complete" and "CompleteQuest" or "GiveQuest"
		local event = Events:FindFirstChild(eventName)
		if event then event:FireServer(command.Name) end
		task.wait(1)
		lastQuestStatus = command.Kind == "complete" and ("turned in " .. command.Name) or ("accepted " .. command.Name)
	elseif intentCurrent(revision) then
		lastQuestStatus = "NPC route blocked: " .. command.NPC
	end
	local succeeded = arrived and intentCurrent(revision)
	questCommandInProgress = false
	farmRevision += 1
	nextMove, nextSwing = 0, 0
	nextQuestScan = os.clock() + 2
	return succeeded
end
local function toyRemaining(toy)
	if not toy then return math.huge end
	local times = stat("ToyTimes", {})
	local last = type(times) == "table" and tonumber(times[toy.Name]) or 0
	local cooldown = toy:FindFirstChild("Cooldown")
	if cooldown then return math.max(0, cooldown.Value - (math.floor(Workspace:GetServerTimeNow()) - (last or 0))) end
	return 0
end
local function useToy(name)
	if questCommandInProgress or toyUseInProgress or convertInProgress then return false end
	local toys = Workspace:FindFirstChild("Toys")
	local toy = toys and toys:FindFirstChild(tostring(name))
	local platform = toy and toy:FindFirstChild("Platform")
	if not toy or not platform or not toy:FindFirstChild("ServerEffect") then
		lastToyStatus = "toy unavailable"
		return false
	end
	local remaining = toyRemaining(toy)
	if remaining > 0 then
		lastToyStatus = string.format("%s ready in %ds", toy.Name, math.ceil(remaining))
		return false
	end
	toyUseInProgress = true
	farmRevision += 1
	local revision = farmRevision
	lastToyStatus = "travelling to " .. toy.Name
	if activeTravelTween then activeTravelTween:Cancel() end
	local arrived = travelTo(platform.Position, revision)
	if arrived and intentCurrent(revision) then
		task.wait(0.45)
		local text, _, disabled = ToyAPI.ButtonText(LocalPlayer, toy)
		if disabled then
			lastToyStatus = tostring(text)
			toyRetry[toy.Name] = os.clock() + 60
		else
			local ok, err = pcall(ToyAPI.ButtonEffect, LocalPlayer, toy)
			lastToyStatus = ok and ("used " .. toy.Name) or ("toy error: " .. tostring(err))
			toyRetry[toy.Name] = os.clock() + (ok and 20 or 60)
		end
	elseif intentCurrent(revision) then
		lastToyStatus = "toy route blocked: " .. toy.Name
		toyRetry[toy.Name] = os.clock() + 60
	end
	local succeeded = arrived and intentCurrent(revision)
	toyUseInProgress = false
	farmRevision += 1
	nextMove, nextSwing = 0, 0
	nextToyScan = os.clock() + 3
	return succeeded
end
local function nextAutomaticToy()
	if not (on("AutoDispensers") or on("AutoFieldBoosters") or on("AutoInstantConverters") or on("AutoWealthClock")) then return nil end
	local toys = Workspace:FindFirstChild("Toys")
	if not toys then return nil end
	local dispensers = {
		["Honey Dispenser"] = true, ["Treat Dispenser"] = true,
		["Blueberry Dispenser"] = true, ["Strawberry Dispenser"] = true,
		["Free Royal Jelly Dispenser"] = true, ["Free Ant Pass Dispenser"] = true,
	}
	for _, toy in ipairs(toys:GetChildren()) do
		local enabled = (on("AutoDispensers") and dispensers[toy.Name])
			or (on("AutoFieldBoosters") and string.find(toy.Name, "Field Booster", 1, true))
			or (on("AutoInstantConverters") and string.find(toy.Name, "Instant Converter", 1, true))
			or (on("AutoWealthClock") and toy.Name == "Wealth Clock")
		if enabled and toy:FindFirstChild("Platform") and toy:FindFirstChild("ServerEffect")
			and os.clock() >= (toyRetry[toy.Name] or 0) and toyRemaining(toy) <= 0 then
			return toy.Name
		end
	end
	return nil
end
local function convertNow(revision)
	if convertInProgress or not intentCurrent(revision) then return false end
	if pollen() <= 0.5 then
		setStatus("no pollen to convert")
		return false
	end
	local position = hivePosition()
	if not position then
		if on("AutoClaimHive") then claimHive() end
		position = hivePosition()
	end
	if not position then
		setStatus("no hive available")
		return false
	end
	convertInProgress = true
	setStatus("returning to hive")
	if not travelTo(position, revision) then
		convertInProgress = false
		if intentCurrent(revision) then setStatus("hive route blocked") end
		return false
	end
	local hum, hrp = humanoid(), root()
	if hum then hum:Move(Vector3.zero) end
	-- Let the server register the hive arrival before starting conversion.
	task.wait(1.2)
	if not intentCurrent(revision) then convertInProgress = false; return false end
	local originalAnchored = hrp and hrp.Anchored or false
	local originalPlatformStand = hum and hum.PlatformStand or false
	if hum then hum.PlatformStand = true; hum:Move(Vector3.zero) end
	if hrp then hrp.AssemblyLinearVelocity = Vector3.zero; hrp.Anchored = true end
	local startingPollen = pollen()
	Events.PlayerHiveCommand:FireServer("ToggleHoneyMaking")
	setStatus(string.format("converting %.0f pollen - locked at hive", startingPollen))
	local started = os.clock()
	local lastPollen, lastHoney = startingPollen, honey()
	local lastHoneyChange = started
	local sawProgress = false
	local emptySince = nil
	while running and (not revision or automationEnabled()) and os.clock() - started < 240 do
		task.wait(0.25)
		local now = os.clock()
		local currentPollen, currentHoney = pollen(), honey()
		if currentPollen < lastPollen - 0.05 or currentHoney > lastHoney + 0.05 then
			sawProgress = true
		end
		if currentHoney > lastHoney + 0.05 then lastHoneyChange = now end
		lastPollen, lastHoney = currentPollen, currentHoney
		setStatus(string.format("converting pollen - %.0f left", math.max(0, currentPollen)))
		if currentPollen <= 0.5 and sawProgress then
			emptySince = emptySince or now
			-- Pollen reaching zero and honey stopping are both required. This
			-- prevents a temporary cache zero from releasing the farm early.
			if now - emptySince >= 2 and now - lastHoneyChange >= 2 then break end
		else
			emptySince = nil
		end
		if not sawProgress and now - started >= 25 then
			setStatus("conversion did not start")
			break
		end
	end
	local completed = running and (not revision or automationEnabled()) and sawProgress and pollen() <= 0.5
	if completed then completedCycles += 1 end
	if hrp and hrp.Parent then hrp.Anchored = originalAnchored; hrp.AssemblyLinearVelocity = Vector3.zero end
	if hum and hum.Parent then hum.PlatformStand = originalPlatformStand; hum:Move(Vector3.zero) end
	convertInProgress = false
	setStatus(automationEnabled() and "farming" or "idle")
	return completed
end
local function setupStarterHive()
	local platform = claimHive()
	if not platform then notify("XRCG", "No free hive is available"); return end
	local eggs = stat("Eggs", {})
	if type(eggs) == "table" and (eggs.Basic or 0) > 0 then
		local ok, result = pcall(function()
			return Events.ConstructHiveCellFromEgg:InvokeServer(1, 1, "Basic", 1, false)
		end)
		notify("XRCG", ok and ("Starter egg result: " .. tostring(result)) or result)
	else
		notify("XRCG", "Hive claimed; no Basic egg to hatch")
	end
end
local function randomFieldPosition(zone)
	if not zone then return nil end
	local x = rng:NextNumber(-zone.Size.X * 0.36, zone.Size.X * 0.36)
	local z = rng:NextNumber(-zone.Size.Z * 0.36, zone.Size.Z * 0.36)
	return zone.CFrame:PointToWorldSpace(Vector3.new(x, 0, z))
end
local function nearestLeaf(zone)
	local hrp = root()
	if not hrp or not zone then return nil end
	local best, bestDistance = nil, math.huge
	for flower in pairs(leafParts) do
		if flower.Parent and flower:FindFirstChild("LeafBurst") and fieldContains(zone, flower.Position) then
			local distance = (flower.Position - hrp.Position).Magnitude
			if distance < bestDistance then
				best = flower
				bestDistance = distance
			end
		else
			leafParts[flower] = nil
		end
	end
	return best
end
local function nearestBloom(zone)
	local hrp = root()
	local folder = Workspace:FindFirstChild("Happenings") and Workspace.Happenings:FindFirstChild("PoppablePlants")
	if not hrp or not zone or not folder then return nil end
	local best, bestDistance = nil, math.huge
	for _, bloom in ipairs(folder:GetChildren()) do
		local core = bloom:FindFirstChild("CorePart")
		if core and fieldContains(zone, core.Position) then
			local distance = (core.Position - hrp.Position).Magnitude
			if distance < bestDistance then best = core; bestDistance = distance end
		end
	end
	return best
end
local function nearestPetal(zone)
	local hrp = root()
	local particles = Workspace:FindFirstChild("Particles")
	if not hrp or not zone or not particles then return nil end
	local best, bestDistance = nil, math.huge
	for _, petal in ipairs(particles:GetChildren()) do
		if petal.Name == "PetalPart" and petal:IsA("BasePart") and petal.CanTouch and fieldContains(zone, petal.Position) then
			local distance = (petal.Position - hrp.Position).Magnitude
			if distance < bestDistance then best = petal; bestDistance = distance end
		end
	end
	return best
end
local particleFolder = Workspace:FindFirstChild("Particles")
if particleFolder then
	bind(particleFolder.ChildAdded, function(child)
		if child.Name == "PetalPart" then nextMove = 0 end
	end)
	bind(particleFolder.ChildRemoved, function(child)
		if child == trackedPetal then trackedPetal = nil end
		if child.Name == "PetalPart" then nextMove = 0 end
	end)
end
local function nearestHappening(zone, folderName)
	local hrp = root()
	local folder = Workspace
	for name in string.gmatch(folderName, "[^/]+") do
		folder = folder and folder:FindFirstChild(name)
	end
	if not hrp or not zone or not folder then return nil end
	local best, bestDistance = nil, math.huge
	for _, model in ipairs(folder:GetChildren()) do
		local part = model:IsA("BasePart") and model or model:FindFirstChildWhichIsA("BasePart", true)
		if part and fieldContains(zone, part.Position) then
			local distance = (part.Position - hrp.Position).Magnitude
			if distance < bestDistance then best = part; bestDistance = distance end
		end
	end
	return best
end
local function nearestToken(zone, maximumDistance)
	local hrp = root()
	if not hrp or not zone then return nil end
	local best, bestDistance = nil, maximumDistance or math.huge
	local inspected = 0
	for _, token in ipairs(Collectibles:GetChildren()) do
		inspected += 1
		if inspected > 500 then break end
		local part = token:IsA("BasePart") and token or token:FindFirstChildWhichIsA("BasePart", true)
		if part and part.CanTouch and fieldContains(zone, part.Position) then
			local distance = (part.Position - hrp.Position).Magnitude
			if distance < bestDistance then
				best = part
				bestDistance = distance
			end
		end
	end
	return best
end
local function nearestThreat()
	local hrp = root()
	local monsters = Workspace:FindFirstChild("Monsters")
	if not hrp or not monsters then return nil end
	local best, bestDistance = nil, math.huge
	for _, monster in ipairs(monsters:GetChildren()) do
		local part = monster:FindFirstChild("HumanoidRootPart") or monster.PrimaryPart
		local hum = monster:FindFirstChildOfClass("Humanoid")
		local commandValue = monster:FindFirstChild("Command")
		local command = commandValue and string.lower(tostring(commandValue.Value)) or ""
		if part and hum and hum.Health > 0 and (string.find(command, "attack", 1, true) or string.find(command, "lunge", 1, true)) then
			local distance = (part.Position - hrp.Position).Magnitude
			local config = monster:FindFirstChild("Config")
			local radiusValue = config and config:FindFirstChild("AttackRadius")
			local attackRadius = radiusValue and tonumber(radiusValue.Value) or 6
			if distance <= val("DodgeRange", 40) + attackRadius and distance < bestDistance then
				best = { Model = monster, Part = part, Distance = distance, Radius = attackRadius, Command = command }
				bestDistance = distance
			end
		end
	end
	return best
end
local function dodgeDestination(zone, threat)
	local hrp = root()
	if not hrp or not threat then return nil end
	local away = hrp.Position - threat.Part.Position
	away = Vector3.new(away.X, 0, away.Z)
	if away.Magnitude < 0.5 then away = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z) end
	if away.Magnitude < 0.5 then away = Vector3.new(0, 0, -1) end
	away = away.Unit
	local tangent = Vector3.new(-away.Z, 0, away.X) * dodgeSide
	local distance = val("DodgeDistance", 18)
	local destination = hrp.Position + away * distance + tangent * (distance * 0.7)
	if zone then
		local point = zone.CFrame:PointToObjectSpace(destination)
		point = Vector3.new(
			math.clamp(point.X, -zone.Size.X * 0.44, zone.Size.X * 0.44),
			0,
			math.clamp(point.Z, -zone.Size.Z * 0.44, zone.Size.Z * 0.44)
		)
		destination = zone.CFrame:PointToWorldSpace(point)
	end
	return destination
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
	Title = "XRCG BSS",
	Footer = "XRCG | Bee Swarm Simulator",
	Icon = getXRCGIcon(),
	NotifySide = "Right",
	AutoShow = true,
	Center = true,
	Size = UDim2.fromOffset(820, 530),
	Resizable = true,
	Font = Enum.Font.Gotham,
	CornerRadius = 4,
})
for key, color in pairs({
	FontColor = Color3.fromHex("f4f8ff"),
	MainColor = Color3.fromHex("1b293b"),
	AccentColor = Color3.fromHex("3593ff"),
	BackgroundColor = Color3.fromHex("0d1624"),
	OutlineColor = Color3.fromHex("426486"),
}) do Library.Scheme[key] = color end
Library.Scheme.Font = Font.fromEnum(Enum.Font.Gotham)
Library:UpdateColorsUsingRegistry()

local ProfileCard = Instance.new("Frame")
ProfileCard.Name = "UDProfileCard"
ProfileCard.AnchorPoint = Vector2.new(0, 1)
ProfileCard.Position = UDim2.new(0, 12, 1, -34)
ProfileCard.Size = UDim2.fromOffset(176, 48)
ProfileCard.BackgroundColor3 = Color3.fromHex("111d2c")
ProfileCard.BackgroundTransparency = 0.08
ProfileCard.BorderSizePixel = 0
ProfileCard.ZIndex = 30
ProfileCard.Parent = Window.MainFrame
ProfileCard.Visible = false
local profileCorner = Instance.new("UICorner")
profileCorner.CornerRadius = UDim.new(0, 12)
profileCorner.Parent = ProfileCard
local profileStroke = Instance.new("UIStroke")
profileStroke.Color = Color3.fromHex("426486")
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
	Farming = Window:AddTab("Farming", "sprout"),
	Quest = Window:AddTab("Quest", "list-checks"),
	Toy = Window:AddTab("Toy", "joystick"),
	Hive = Window:AddTab("Hive", "hexagon"),
	Tokens = Window:AddTab("Tokens", "sparkles"),
	Visuals = Window:AddTab("Visuals", "eye"),
	Teleports = Window:AddTab("Teleports", "map-pin"),
	Settings = Window:AddTab("Settings", "settings"),
}
local tabNames = {}
for name in pairs(Tabs) do tabNames[name] = true end
for _, descendant in ipairs(Window.MainFrame:GetDescendants()) do
	if descendant:IsA("TextButton") and descendant.Size.Y.Offset == 40 then
		for _, child in ipairs(descendant:GetDescendants()) do
			if child:IsA("TextLabel") and tabNames[child.Text] then
				descendant.Size = UDim2.new(1, 0, 0, 38)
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

local fieldNames = {}
for _, zone in ipairs(FlowerZones:GetChildren()) do
	if zone:IsA("BasePart") and zone.Position.Magnitude < 5000 and not string.find(zone.Name, "Brick", 1, true) then
		table.insert(fieldNames, zone.Name)
	end
end
table.sort(fieldNames)

local FarmBox = box("Farming", "Left", "Pollen Automation", "sprout")
toggle(FarmBox, "AutoFarm", "Enable auto farm")
toggle(FarmBox, "AutoFarmLeaves", "Auto farm leaves", true)
toggle(FarmBox, "AutoFarmBlooms", "Auto farm blooms", true)
toggle(FarmBox, "AutoFarmPetals", "Auto collect petals", true)
toggle(FarmBox, "AutoFarmSprouts", "Auto farm sprouts", true)
toggle(FarmBox, "AutoFarmPuffshrooms", "Auto farm puffshrooms", true)
toggle(FarmBox, "TokenFarm", "Auto collect tokens", true)
FarmBox:AddDropdown("FarmField", { Text = "Field", Values = fieldNames, Default = table.find(fieldNames, "Sunflower Field") or 1, Searchable = true })
slider(FarmBox, "ToolInterval", "Fallback collector interval", 0.8, 0.2, 2, 2, " s")
slider(FarmBox, "MoveInterval", "Field movement interval", 2.5, 0.5, 8, 1, " s")
toggle(FarmBox, "AutoConvert", "Convert when backpack is full", true)
slider(FarmBox, "ConvertAt", "Convert capacity threshold", 95, 50, 100, 0, "%")
toggle(FarmBox, "AutoClaimHive", "Claim a free hive", true)
FarmStatus = FarmBox:AddLabel("Farm status: idle", true)
local function resetFarmMotion()
	farmRevision += 1
	nextMove, nextSwing, nextPetalJump = 0, 0, 0
	trackedToken, trackedPetal = nil, nil
	if activeTravelTween then activeTravelTween:Cancel() end
	local hum = humanoid()
	if hum then hum:Move(Vector3.zero) end
end
Toggles.AutoFarm:OnChanged(function()
	resetFarmMotion()
	setStatus(on("AutoFarm") and ("starting " .. tostring(val("FarmField", "Sunflower Field"))) or "idle")
end)
Options.FarmField:OnChanged(function()
	resetFarmMotion()
	if on("AutoFarm") then setStatus("switching to " .. tostring(val("FarmField", "Sunflower Field"))) end
end)
Toggles.AutoFarmLeaves:OnChanged(function() nextMove = 0 end)
Toggles.AutoFarmBlooms:OnChanged(function() nextMove = 0 end)
Toggles.AutoFarmPetals:OnChanged(function() nextMove = 0 end)
Toggles.AutoFarmSprouts:OnChanged(function() nextMove = 0 end)
Toggles.AutoFarmPuffshrooms:OnChanged(function() nextMove = 0 end)
Toggles.TokenFarm:OnChanged(function() nextMove = 0 end)
local FarmStats = box("Farming", "Right", "Live Backpack", "backpack")
PollenLabel = FarmStats:AddLabel("Pollen: 0 / 200", true)
HoneyLabel = FarmStats:AddLabel("Honey: 0", true)
HiveLabel = FarmStats:AddLabel("Hive: unclaimed", true)
SessionLabel = FarmStats:AddLabel("Session: 0 honey | 0 cycles", true)
button(FarmStats, "Go to selected field", function()
	local zone = selectedZone()
	if zone then travelTo(zone.Position) end
end)
button(FarmStats, "Panic: stop automation", function()
	resetFarmMotion()
	for _, id in ipairs({ "AutoFarm", "AutoProgression", "QuestFarm", "AutoDispensers", "AutoFieldBoosters", "AutoInstantConverters", "AutoWealthClock", "TokenFarm", "Fly" }) do
		if Toggles[id] then Toggles[id]:SetValue(false) end
	end
	local hum = humanoid()
	if hum then hum.PlatformStand = false; hum:Move(Vector3.zero) end
	setStatus("idle")
end)
local FarmSettings = box("Farming", "Right", "Farm Settings", "shield")
toggle(FarmSettings, "DodgeAttacks", "Dodge combat attacks", true)
slider(FarmSettings, "DodgeRange", "Attack detection range", 40, 15, 100, 0, " studs")
slider(FarmSettings, "DodgeDistance", "Dodge movement distance", 18, 8, 40, 0, " studs")
toggle(FarmSettings, "AutoSprinkler", "Place sprinkler while farming")
slider(FarmSettings, "SprinklerInterval", "Sprinkler retry interval", 35, 10, 120, 0, " s")
slider(FarmSettings, "TokenRange", "Token collection range", 120, 20, 500, 0, " studs")
FarmSettings:AddLabel("Dodging uses ordinary movement inside the selected field. Jumping triggers for close lunges.", true)

local questNames, questNameSet = {}, {}
local npcFolder = Workspace:FindFirstChild("NPCs")
if npcFolder then
	for _, model in ipairs(npcFolder:GetChildren()) do
		local ok, npc = pcall(NPCs.Get, model.Name)
		if ok and npc and npc.Events then
			for _, event in ipairs(npc.Events) do
				local definition = type(event.Quest) == "string" and questDefinitions[event.Quest] or nil
				if event.Type == "Single Quest" and definition and not definition.Hidden and not questNameSet[definition.Name] then
					questNameSet[definition.Name] = true
					table.insert(questNames, definition.Name)
				end
			end
		end
	end
end
table.sort(questNames)
local questNpcNames, questNpcSet = { "All NPCs" }, { ["All NPCs"] = true }
for _, name in ipairs(questNames) do
	local npcName = questDefinitions[name].NPC
	if npcName and not questNpcSet[npcName] then
		questNpcSet[npcName] = true
		table.insert(questNpcNames, npcName)
	end
end
table.sort(questNpcNames, function(a, b)
	if a == "All NPCs" then return true end
	if b == "All NPCs" then return false end
	return a < b
end)
local function filteredQuestNames(npcName)
	if npcName == "All NPCs" then return questNames end
	local names = {}
	for _, name in ipairs(questNames) do
		if questDefinitions[name].NPC == npcName then table.insert(names, name) end
	end
	return names
end
local QuestBox = box("Quest", "Left", "Quest Automation", "list-checks")
QuestBox:AddDropdown("SelectedQuestNPC", { Text = "Quest giver", Values = questNpcNames, Default = 1, Searchable = true })
QuestBox:AddDropdown("SelectedQuest", { Text = "Quest", Values = questNames, Default = math.max(1, table.find(questNames, "Lesson On Ladybugs") or 1), Searchable = true, MaxVisibleDropdownItems = 12 })
toggle(QuestBox, "SelectedQuestOnly", "Selected quest only", true)
toggle(QuestBox, "AutoProgression", "Auto accept + turn in")
toggle(QuestBox, "QuestFarm", "Farm quest objectives", true)
button(QuestBox, "Accept / turn in now", function()
	local name = tostring(val("SelectedQuest", "Lesson On Ladybugs"))
	local command = commandForQuest(name)
	if command then task.spawn(performQuestCommand, command)
	else
		local definition = questDefinitions[name]
		lastQuestStatus = activeQuest(name) and ("already active: " .. name)
			or (definition and questWasCompleted(definition)) and ("already completed: " .. name)
			or ("requirements not met: " .. name)
		notify("XRCG", lastQuestStatus)
	end
end)
QuestStatus = QuestBox:AddLabel("Quest status: idle", true)
QuestBox:AddLabel("1. Choose a quest giver  2. Choose a quest  3. Enable auto accept + turn in and farm quest objectives.", true)
Toggles.AutoProgression:OnChanged(function()
	resetFarmMotion()
	lastQuestStatus = on("AutoProgression") and "scanning live quests" or "idle"
end)
Toggles.QuestFarm:OnChanged(function() resetFarmMotion() end)
Options.SelectedQuestNPC:OnChanged(function()
	local names = filteredQuestNames(tostring(val("SelectedQuestNPC", "All NPCs")))
	Options.SelectedQuest:SetValues(names)
	if #names > 0 then Options.SelectedQuest:SetValue(names[1]) end
	resetFarmMotion()
	nextQuestScan = 0
end)
Options.SelectedQuest:OnChanged(function()
	resetFarmMotion()
	nextQuestScan = 0
	lastQuestStatus = "selected " .. tostring(val("SelectedQuest", "Lesson On Ladybugs"))
end)
Toggles.SelectedQuestOnly:OnChanged(function() resetFarmMotion(); nextQuestScan = 0 end)
local QuestInfo = box("Quest", "Right", "Active Quests", "scroll-text")
QuestProgressLabel = QuestInfo:AddLabel("No active quests", true)
button(QuestInfo, "Go to current objective field", function()
	local zone = questFarmZone()
	if zone then task.spawn(travelTo, zone.Position) end
end)

local toyNames = {}
local toyFolder = Workspace:FindFirstChild("Toys")
if toyFolder then
	for _, toy in ipairs(toyFolder:GetChildren()) do
		if toy:FindFirstChild("Platform") and toy:FindFirstChild("ServerEffect") then table.insert(toyNames, toy.Name) end
	end
end
table.sort(toyNames)
local ToyBox = box("Toy", "Left", "Dispensers & Toys", "joystick")
ToyBox:AddDropdown("SelectedToy", { Text = "Toy", Values = toyNames, Default = math.max(1, table.find(toyNames, "Honey Dispenser") or 1), Searchable = true })
button(ToyBox, "Travel and use selected toy", function()
	task.spawn(useToy, val("SelectedToy", "Honey Dispenser"))
end)
button(ToyBox, "Travel to selected toy", function()
	local toy = toyFolder and toyFolder:FindFirstChild(tostring(val("SelectedToy", "Honey Dispenser")))
	if toy and toy:FindFirstChild("Platform") then task.spawn(travelTo, toy.Platform.Position) end
end)
ToyStatus = ToyBox:AddLabel("Toy status: idle", true)
ToyCooldownLabel = ToyBox:AddLabel("Selected cooldown: unavailable", true)
local CodeBox = box("Toy", "Left", "Promo Codes", "ticket")
local CodeStatus = CodeBox:AddLabel("Code status: ready", true)
local bssCodes = {
	"FOURtunate", "DiscordMillion", "LatePresents", "777", "ThreeBeeVee",
	"15MMembers", "38217", "BeesBuzz123", "BopMaster", "ClubBean",
	"ClubConverters", "Connoisseur", "Crawlers", "Nectar", "Roof", "FrogFix",
	"Summer", "summersmas", "1MLikes", "Cubly", "Wink", "Buzz", "Cog",
	"Wax", "CARMENSANDIEGO", "GumdropsForScience",
}
button(CodeBox, "Redeem all researched codes", function()
	if codeRedeemInProgress then
		CodeStatus:SetText("Code status: already running")
		return
	end
	codeRedeemInProgress = true
	task.spawn(function()
		local failed = 0
		for index, code in ipairs(bssCodes) do
			if not running or Library.Unloaded then break end
			CodeStatus:SetText(string.format("Code status: %d/%d %s", index, #bssCodes, code))
			local ok = pcall(PromoCodes.Redeem, code)
			if not ok then failed += 1 end
			task.wait(0.75)
		end
		CodeStatus:SetText(failed == 0 and ("Code status: finished " .. #bssCodes .. " codes")
			or string.format("Code status: finished, %d local errors", failed))
		codeRedeemInProgress = false
	end)
end)
CodeBox:AddLabel("Researched 21 Dec 2026 from current BSS code guides. Uses the game's PromoCodes.Redeem function sequentially; group and already-redeemed responses are controlled by the game.", true)
local ToyAutomation = box("Toy", "Right", "Automatic Use", "timer")
toggle(ToyAutomation, "AutoDispensers", "Auto free dispensers")
toggle(ToyAutomation, "AutoFieldBoosters", "Auto field boosters")
toggle(ToyAutomation, "AutoInstantConverters", "Auto instant converters")
toggle(ToyAutomation, "AutoWealthClock", "Auto Wealth Clock")
ToyAutomation:AddLabel("Automatic use respects live cooldowns, Busy state, access requirements, and the shared farm travel lock.", true)
for _, id in ipairs({ "AutoDispensers", "AutoFieldBoosters", "AutoInstantConverters", "AutoWealthClock" }) do
	Toggles[id]:OnChanged(function() resetFarmMotion(); nextToyScan = 0 end)
end

local HiveBox = box("Hive", "Left", "Hive Controls", "hexagon")
button(HiveBox, "Claim free hive", function() claimHive() end)
button(HiveBox, "Convert pollen now", function() task.spawn(convertNow) end)
button(HiveBox, "Place sprinkler", function()
	Events.PlayerActivesCommand:FireServer({ Name = "Sprinkler Builder" })
end)
button(HiveBox, "Setup starter hive", setupStarterHive, true)
HiveBox:AddLabel("Starter setup claims a free hive and consumes one Basic egg when available. Double-click is required.", true)
local HiveActions = box("Hive", "Right", "Travel", "map-pin")
button(HiveActions, "Go to my hive", function()
	local position = hivePosition()
	if position then travelTo(position) else notify("XRCG", "Claim a hive first") end
end)

local GearBox = box("Hive", "Right", "Tools & Backpacks", "backpack")
local backpackNames = {
	"Pouch", "Jar", "Backpack", "Canister", "Mega-Jug", "Compressor",
	"Elite Barrel", "Port-O-Hive", "Porcelain Port-O-Hive", "Debug-Bag",
}
local collectorNames = {
	"Scooper", "Rake", "Clippers", "Magnet", "Vacuum", "Super-Scooper",
	"Pulsar", "Electro-Magnet", "Scissors", "Honey Dipper", "Bubble Wand",
	"Scythe", "Elite Scythe", "Sticker-Seeker", "Bow Rake", "Golden Rake",
	"Momentum Magnet", "Spark Staff", "Porcelain Dipper", "Petal Wand",
	"Tide Popper", "Dark Scythe", "Gummyballer", "Honey Hammer",
	"ClassicSword", "ClassicFirebrand", "ClassicIllumina",
}
local function includeRegisteredGear(module, names)
	if type(debug) ~= "table" or type(debug.getupvalue) ~= "function" then return end
	local ok, database = pcall(debug.getupvalue, module.Exists, 1)
	if not ok or type(database) ~= "table" then return end
	local registered = {}
	for name, definition in pairs(database) do
		if type(name) == "string" and name ~= "None" and type(definition) == "table" and definition.Model then
			table.insert(registered, { Name = name, Cost = tonumber(definition.Cost) or math.huge })
		end
	end
	table.sort(registered, function(a, b)
		if a.Cost == b.Cost then return a.Name < b.Name end
		return a.Cost < b.Cost
	end)
	if #registered == 0 then return end
	table.clear(names)
	for _, entry in ipairs(registered) do table.insert(names, entry.Name) end
end
includeRegisteredGear(Backpacks, backpackNames)
includeRegisteredGear(Collectors, collectorNames)
GearBox:AddDropdown("SelectedBackpack", {
	Text = "Backpack", Values = backpackNames, Default = 1, Searchable = true,
	MaxVisibleDropdownItems = 10,
})
GearBox:AddDropdown("SelectedCollector", {
	Text = "Tool", Values = collectorNames, Default = 1, Searchable = true,
	MaxVisibleDropdownItems = 10,
})
local GearStatus = GearBox:AddLabel("Gear status: ready", true)
local function ownedGear(category, name)
	local key = category == "Backpack" and "Backpacks" or "Collectors"
	local owned = stat(key, {})
	return type(owned) == "table" and table.find(owned, name) ~= nil
end
local function gearCommand(category, name)
	if gearCommandInProgress or not name then return end
	gearCommandInProgress = true
	task.spawn(function()
		local owned = ownedGear(category, name)
		GearStatus:SetText(string.format("Gear status: %s %s", owned and "equipping" or "purchasing", name))
		local ok, result = pcall(function()
			return Events.ItemPackageEvent:InvokeServer(owned and "Equip" or "Purchase", {
				Type = name, Category = category, Mute = true,
			})
		end)
		if ok and result == true and not owned then
			task.wait(0.25)
			ok, result = pcall(function()
				return Events.ItemPackageEvent:InvokeServer("Equip", {
					Type = name, Category = category, Mute = true,
				})
			end)
		end
		GearStatus:SetText(ok and result == true and ("Gear status: equipped " .. name)
			or ("Gear status: game declined " .. name .. " (cost, ownership, or requirements)"))
		gearCommandInProgress = false
	end)
end
button(GearBox, "Buy / equip selected backpack", function()
	gearCommand("Backpack", tostring(val("SelectedBackpack", "Pouch")))
end)
button(GearBox, "Buy / equip selected tool", function()
	gearCommand("Collector", tostring(val("SelectedCollector", "Scooper")))
end)
GearBox:AddLabel("Every registered collector and container is included, including classic and special tools. Collection timing automatically follows the equipped tool's cooldown; the game enforces ownership, cost, materials, and unlock requirements.", true)

local TokenBox = box("Tokens", "Left", "Collection", "sparkles")
TokenBox:AddLabel("Token farming uses normal movement and touch contact inside the selected field. Its settings are in Farming.", true)
button(TokenBox, "Nearest token", function()
	local token = nearestToken(selectedZone(), val("TokenRange", 120))
	if token then travelTo(token.Position) else notify("XRCG", "No token found in this field") end
end)

local PlayerESP = box("Visuals", "Left", "Player & Item ESP", "eye")
toggle(PlayerESP, "PlayerESP", "Enable player ESP")
toggle(PlayerESP, "ESPHighlights", "White highlights", true)
toggle(PlayerESP, "ESPNames", "Display names", true)
toggle(PlayerESP, "ESPUsernames", "Original usernames", true)
toggle(PlayerESP, "ESPDistance", "Distance", true)
toggle(PlayerESP, "TokenESP", "Token ESP")
toggle(PlayerESP, "MonsterESP", "Monster ESP")
slider(PlayerESP, "ESPRange", "ESP range", 500, 50, 2500, 0, " studs")
local WorldVisuals = box("Visuals", "Right", "World", "sun")
toggle(WorldVisuals, "Fullbright", "Fullbright")
toggle(WorldVisuals, "NoFog", "Remove fog")
slider(WorldVisuals, "FieldOfView", "Camera FOV", 70, 30, 120, 0, "°")

local Travel = box("Teleports", "Left", "Fields & Hive", "map-pin")
Travel:AddLabel("Travel uses the mode selected in Settings. Walk follows roads, Teleport moves directly, and Tween flies before returning control on landing.", true)
button(Travel, "Travel to selected field", function()
	local zone = selectedZone()
	if zone then travelTo(zone.Position) end
end)
button(Travel, "Travel to my hive", function()
	local position = hivePosition()
	if position then travelTo(position) end
end)
local FieldList = box("Teleports", "Right", "Quick Fields", "sprout")
for _, name in ipairs({ "Sunflower Field", "Dandelion Field", "Mushroom Field", "Blue Flower Field", "Clover Field" }) do
	button(FieldList, name, function()
		local zone = FlowerZones:FindFirstChild(name)
		if zone then teleport(zone.Position) end
	end)
end

local TravelSettings = box("Settings", "Left", "Travel", "map-pin")
TravelSettings:AddDropdown("FarmMode", { Text = "Travel mode", Values = { "Walk", "Teleport", "Tween" }, Default = 1 })
slider(TravelSettings, "TweenSpeed", "Tween flight speed", 90, 30, 250, 0, " studs/s")
Options.FarmMode:OnChanged(function() resetFarmMotion() end)
TravelSettings:AddLabel("Tween flies to fields and hives. Ordinary movement resumes after landing.", true)
local CharacterSettings = box("Settings", "Left", "Character", "person-standing")
toggle(CharacterSettings, "CustomSpeed", "Custom walk speed")
slider(CharacterSettings, "WalkSpeed", "Walk speed", 16, 16, 100, 0)
toggle(CharacterSettings, "CustomJump", "Custom jump power")
slider(CharacterSettings, "JumpPower", "Jump power", 50, 50, 150, 0)
toggle(CharacterSettings, "InfiniteJump", "Infinite jump")
local FlyBox = box("Settings", "Right", "Flight", "feather")
toggle(FlyBox, "Fly", "Fly")
slider(FlyBox, "FlySpeed", "Fly speed", 60, 10, 180, 0)
FlyBox:AddLabel("Fly key"):AddKeyPicker("FlyKey", { Default = "F", Text = "Fly", Mode = "Toggle", SyncToggleState = false })
Options.FlyKey:OnClick(function() Toggles.Fly:SetValue(not Toggles.Fly.Value) end)
FlyBox:AddLabel("Space rises; LeftControl descends while flying.", true)

local Menu = box("Settings", "Right", "Menu", "settings")
Menu:AddLabel("Menu key"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "Menu keybind" })
Library.ToggleKeybind = Options.MenuKeybind
button(Menu, "Unload XRCG", function() Library:Unload() end, true)

local function makeTextReadable(object)
	if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
		object.Font = Enum.Font.Gotham
		if object.TextSize > 0 and object.TextSize < 15 then object.TextSize = 15 end
	end
end
for _, object in ipairs(Library.ScreenGui:GetDescendants()) do makeTextReadable(object) end
bind(Library.ScreenGui.DescendantAdded, function(object)
	makeTextReadable(object)
	task.defer(makeTextReadable, object)
end)

local function makeBillboard(name, width, height)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = name
	billboard.Size = UDim2.fromOffset(width, height)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = espFolder
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextSize = 14
	text.TextColor3 = Color3.fromHex("ffffff")
	text.TextStrokeTransparency = 0.25
	text.Parent = billboard
	return billboard, text
end
local function destroyObjectSet(objects)
	for _, object in pairs(objects) do
		if object and object.Parent then object:Destroy() end
	end
end
local function updatePlayerESP()
	local hrp = root()
	for _, player in ipairs(Players:GetPlayers()) do
		if player == LocalPlayer then continue end
		local model = player.Character
		local head = model and model:FindFirstChild("Head")
		local otherRoot = model and model:FindFirstChild("HumanoidRootPart")
		local hum = model and model:FindFirstChildOfClass("Humanoid")
		local distance = hrp and otherRoot and (hrp.Position - otherRoot.Position).Magnitude or math.huge
		local enabled = on("PlayerESP") and head and hum and hum.Health > 0 and distance <= val("ESPRange", 500)
		if not enabled then
			local old = playerObjects[player]
			if old then destroyObjectSet(old); playerObjects[player] = nil end
			continue
		end
		local objects = playerObjects[player]
		if not objects then
			local highlight = Instance.new("Highlight")
			highlight.Name = "XRCG_Player"
			highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			highlight.FillTransparency = 0.78
			highlight.OutlineTransparency = 0
			highlight.FillColor = Color3.fromHex("ffffff")
			highlight.OutlineColor = Color3.fromHex("ffffff")
			highlight.Parent = espFolder
			local billboard, text = makeBillboard("XRCG_PlayerTag", 240, 64)
			objects = { Highlight = highlight, Billboard = billboard, Text = text }
			playerObjects[player] = objects
		end
		objects.Highlight.Adornee = model
		objects.Highlight.Enabled = on("ESPHighlights")
		objects.Billboard.Adornee = head
		objects.Billboard.MaxDistance = val("ESPRange", 500)
		local lines = {}
		if on("ESPNames") then table.insert(lines, player.DisplayName) end
		if on("ESPUsernames") then table.insert(lines, "@" .. player.Name) end
		if on("ESPDistance") then table.insert(lines, math.floor(distance) .. " studs") end
		objects.Text.Text = table.concat(lines, "\n")
	end
end
local function updateTokenESP()
	local hrp = root()
	local seen = {}
	if on("TokenESP") and hrp then
		local inspected = 0
		for _, token in ipairs(Collectibles:GetChildren()) do
			inspected += 1
			if inspected > 500 then break end
			local part = token:IsA("BasePart") and token or token:FindFirstChildWhichIsA("BasePart", true)
			if part and part.CanTouch then
				local distance = (part.Position - hrp.Position).Magnitude
				if distance <= val("ESPRange", 500) then
					seen[token] = true
					local objects = tokenObjects[token]
					if not objects then
						local billboard, text = makeBillboard("XRCG_Token", 130, 36)
						objects = { Billboard = billboard, Text = text }
						tokenObjects[token] = objects
					end
					objects.Billboard.Adornee = part
					objects.Billboard.MaxDistance = val("ESPRange", 500)
					objects.Text.Text = "TOKEN\n" .. math.floor(distance) .. " studs"
				end
			end
		end
	end
	for token, objects in pairs(tokenObjects) do
		if not seen[token] then destroyObjectSet(objects); tokenObjects[token] = nil end
	end
end
local function monsterPart(model)
	if model:IsA("BasePart") then return model end
	return model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end
local function updateMonsterESP()
	local hrp = root()
	local seen = {}
	local monsters = Workspace:FindFirstChild("Monsters")
	if on("MonsterESP") and hrp and monsters then
		for _, monster in ipairs(monsters:GetChildren()) do
			local part = monsterPart(monster)
			if part then
				local distance = (part.Position - hrp.Position).Magnitude
				if distance <= val("ESPRange", 500) then
					seen[monster] = true
					local objects = monsterObjects[monster]
					if not objects then
						local billboard, text = makeBillboard("XRCG_Monster", 200, 42)
						objects = { Billboard = billboard, Text = text }
						monsterObjects[monster] = objects
					end
					local hum = monster:FindFirstChildOfClass("Humanoid")
					objects.Billboard.Adornee = part
					objects.Billboard.MaxDistance = val("ESPRange", 500)
					objects.Text.Text = monster.Name .. (hum and string.format("\n%d HP | ", math.max(0, hum.Health)) or "\n") .. math.floor(distance) .. " studs"
				end
			end
		end
	end
	for monster, objects in pairs(monsterObjects) do
		if not seen[monster] then destroyObjectSet(objects); monsterObjects[monster] = nil end
	end
end

bind(UserInputService.JumpRequest, function()
	if on("InfiniteJump") then
		local hum = humanoid()
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end)
bind(Players.PlayerRemoving, function(player)
	local objects = playerObjects[player]
	if objects then destroyObjectSet(objects); playerObjects[player] = nil end
end)
bind(LocalPlayer.Idled, function()
	if not running then return end
	VirtualUser:CaptureController()
	VirtualUser:ClickButton2(Vector2.zero)
end)

RunService:BindToRenderStep("XRCG_BSS_Movement", Enum.RenderPriority.Character.Value, function()
	if not running then return end
	local hum, hrp = humanoid(), root()
	if not hum or not hrp then return end
	if on("CustomSpeed") then hum.WalkSpeed = val("WalkSpeed", 16) end
	if on("CustomJump") then
		hum.UseJumpPower = true
		hum.JumpPower = val("JumpPower", 50)
	end
	if on("Fly") then
		hum.PlatformStand = true
		local vertical = 0
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then vertical += 1 end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then vertical -= 1 end
		hrp.AssemblyLinearVelocity = hum.MoveDirection * val("FlySpeed", 60) + Vector3.new(0, vertical * val("FlySpeed", 60), 0)
	else
		hum.PlatformStand = false
	end
end)

task.spawn(function()
	while running and not Library.Unloaded do
		local ok, farmError = xpcall(function()
		local revision = farmRevision
		if automationEnabled() and not convertInProgress and not automationBlocked() then
			if not findHive() and on("AutoClaimHive") then claimHive() end
			local currentPollen = pollen()
			local threshold = capacity() * val("ConvertAt", 95) / 100
			if on("AutoConvert") and currentPollen >= threshold then
				convertNow(revision)
			else
				local zone = (on("AutoProgression") and on("QuestFarm")) and questFarmZone() or selectedZone()
				local hrp = root()
				if zone and hrp then
					if not fieldContains(zone, hrp.Position) then
						setStatus((val("FarmMode", "Walk") == "Tween" and "tweening to " or "travelling to ") .. zone.Name)
						if not travelTo(zone.Position, revision) and intentCurrent(revision) then
							setStatus("field route blocked")
							task.wait(0.25)
						end
					else
						local now = os.clock()
						local threat = on("DodgeAttacks") and nearestThreat() or nil
						if threat and now >= nextDodge then
							nextDodge = now + 0.18
							nextMove = now + 0.4
							dodgeSide = math.floor(now * 1.5) % 2 == 0 and 1 or -1
							local destination = dodgeDestination(zone, threat)
							local hum = humanoid()
							if hum and destination then
								hum:MoveTo(destination)
								if threat.Distance <= threat.Radius + 7 or string.find(threat.Command, "lunge", 1, true) then hum.Jump = true end
							end
							setStatus("dodging " .. threat.Model.Name)
						elseif not threat and (trackedToken ~= nil or trackedPetal ~= nil or now >= nextMove) then
							nextMove = now + val("MoveInterval", 2.5)
							local destination
							local token = on("TokenFarm") and nearestToken(zone, val("TokenRange", 120)) or nil
							local petal = not token and on("AutoFarmPetals") and nearestPetal(zone) or nil
							local sprout = not token and not petal and on("AutoFarmSprouts") and nearestHappening(zone, "Sprouts") or nil
							local bloom = not token and not petal and not sprout and on("AutoFarmBlooms") and nearestBloom(zone) or nil
							local puffshroom = not token and not petal and not sprout and not bloom and on("AutoFarmPuffshrooms") and nearestHappening(zone, "Happenings/Puffshrooms") or nil
							local leaf = not token and not petal and not sprout and not bloom and not puffshroom and on("AutoFarmLeaves") and nearestLeaf(zone) or nil
							trackedToken = token
							trackedPetal = not token and petal or nil
							if token then
								destination = token.Position
								nextMove = now
								setStatus("collecting priority token in " .. zone.Name)
							elseif petal then
								-- Bypass the movement cooldown while the petal exists and when it
								-- disappears. The next target is selected on the very next farm tick.
								local predicted = petal.Position + petal.AssemblyLinearVelocity * 0.12
								local point = zone.CFrame:PointToObjectSpace(predicted)
								destination = zone.CFrame:PointToWorldSpace(Vector3.new(point.X, 0, point.Z))
								local offset = petal.Position - hrp.Position
								local horizontal = Vector2.new(offset.X, offset.Z).Magnitude
								if horizontal <= 4.5 and offset.Y >= 1.5 and offset.Y <= 22 and now >= nextPetalJump then
									local hum = humanoid()
									if hum then hum.Jump = true end
									nextPetalJump = now + 0.25
								end
								nextMove = now
								setStatus(horizontal <= 4.5 and "jumping for petal in " .. zone.Name
									or "tracking falling petal in " .. zone.Name)
							elseif sprout then
								destination = sprout.Position
								nextMove = now + 0.4
								setStatus("farming sprout in " .. zone.Name)
							elseif bloom then
								-- Aim beyond the bloom instead of stopping on its origin. As the
								-- character passes, the updated heading brings it back through.
								local delta = bloom.Position - hrp.Position
								local flat = Vector3.new(delta.X, 0, delta.Z)
								local direction = flat.Magnitude > 0.25 and flat.Unit or Vector3.new(1, 0, 0)
								local passThrough = bloom.Position + direction * 7
								local point = zone.CFrame:PointToObjectSpace(passThrough)
								point = Vector3.new(
									math.clamp(point.X, -zone.Size.X * 0.43, zone.Size.X * 0.43),
									0,
									math.clamp(point.Z, -zone.Size.Z * 0.43, zone.Size.Z * 0.43)
								)
								destination = zone.CFrame:PointToWorldSpace(point)
								nextMove = now + 0.3
								setStatus("walking through bloom in " .. zone.Name)
							elseif puffshroom then
								destination = puffshroom.Position
								nextMove = now + 0.4
								setStatus("farming puffshroom in " .. zone.Name)
							elseif leaf then
								destination = leaf.Position
								setStatus("farming leaves in " .. zone.Name)
							else
								destination = randomFieldPosition(zone)
								setStatus("farming " .. zone.Name)
							end
							if destination then
								if val("FarmMode", "Walk") == "Teleport" then teleport(destination)
								else
									local hum = humanoid()
									if hum then hum:MoveTo(destination) end
								end
							end
						end
						if now >= nextSwing then
							nextSwing = now + collectorCooldown()
							Events.ToolCollect:FireServer()
						end
						if on("AutoSprinkler") and now >= nextSprinkler then
							nextSprinkler = now + val("SprinklerInterval", 35)
							Events.PlayerActivesCommand:FireServer({ Name = "Sprinkler Builder" })
						end
					end
				end
			end
		elseif not automationEnabled() and lastStatus ~= "idle" and not convertInProgress and not automationBlocked() then
			setStatus("idle")
		end
		end, debug.traceback)
		if not ok then
			if lastFarmError ~= farmError then warn("[XRCG BSS] " .. tostring(farmError)) end
			lastFarmError = farmError
			setStatus("farm error - retrying")
			task.wait(1)
		end
		task.wait(0.05)
	end
end)

task.spawn(function()
	while running and not Library.Unloaded do
		if on("AutoProgression") and not automationBlocked() and not convertInProgress and os.clock() >= nextQuestScan then
			nextQuestScan = os.clock() + 2
			local command = nextQuestCommand()
			if command then
				local ok, err = pcall(performQuestCommand, command)
				if not ok then
					questCommandInProgress = false
					lastQuestStatus = "quest error: " .. tostring(err)
				end
			elseif on("SelectedQuestOnly") then
				local name = tostring(val("SelectedQuest", "Lesson On Ladybugs"))
				local definition = questDefinitions[name]
				lastQuestStatus = activeQuest(name) and ("farming selected: " .. name)
					or (definition and questWasCompleted(definition)) and ("completed: " .. name)
					or ("requirements not met: " .. name)
			end
		end
		if not automationBlocked() and not convertInProgress and os.clock() >= nextToyScan then
			nextToyScan = os.clock() + 5
			local name = nextAutomaticToy()
			if name then
				local ok, err = pcall(useToy, name)
				if not ok then
					toyUseInProgress = false
					lastToyStatus = "toy error: " .. tostring(err)
					toyRetry[name] = os.clock() + 60
				end
			end
		end
		task.wait(0.25)
	end
end)

task.spawn(function()
	while running and not Library.Unloaded do
		PollenLabel:SetText(string.format("Pollen: %.0f / %.0f", pollen(), capacity()))
		HoneyLabel:SetText("Honey: " .. string.format("%.0f", honey()))
		local platform = findHive()
		HiveLabel:SetText("Hive: " .. (platform and platform:GetFullName():match("HivePlatforms%.(.+)") or "unclaimed"))
		local elapsedMinutes = math.max((os.clock() - sessionStarted) / 60, 1 / 60)
		local earned = math.max(0, honey() - sessionHoney)
		SessionLabel:SetText(string.format("Session: +%.0f honey (%.0f/min) | %d cycles", earned, earned / elapsedMinutes, completedCycles))
		QuestStatus:SetText("Quest status: " .. lastQuestStatus)
		QuestProgressLabel:SetText(questSummary())
		ToyStatus:SetText("Toy status: " .. lastToyStatus)
		local toys = Workspace:FindFirstChild("Toys")
		local selectedToy = toys and toys:FindFirstChild(tostring(val("SelectedToy", "Honey Dispenser")))
		if selectedToy then
			local remaining = toyRemaining(selectedToy)
			ToyCooldownLabel:SetText(remaining > 0 and string.format("Selected cooldown: %ds", math.ceil(remaining)) or "Selected cooldown: ready")
		else
			ToyCooldownLabel:SetText("Selected cooldown: unavailable")
		end
		updatePlayerESP()
		updateTokenESP()
		updateMonsterESP()
		if on("Fullbright") then
			Lighting.Brightness = 2
			Lighting.ClockTime = 14
			Lighting.Ambient = Color3.new(1, 1, 1)
			Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
			Lighting.GlobalShadows = false
		else
			Lighting.Brightness = originalLighting.Brightness
			Lighting.ClockTime = originalLighting.ClockTime
			Lighting.Ambient = originalLighting.Ambient
			Lighting.OutdoorAmbient = originalLighting.OutdoorAmbient
			Lighting.GlobalShadows = originalLighting.GlobalShadows
		end
		Lighting.FogEnd = on("NoFog") and 1000000 or originalLighting.FogEnd
		Lighting.FogStart = on("NoFog") and 1000000 or originalLighting.FogStart
		if Camera then Camera.FieldOfView = val("FieldOfView", 70) end
		task.wait(0.5)
	end
end)

local function unload()
	if not running then return end
	running = false
	if activeTravelTween then activeTravelTween:Cancel(); activeTravelTween = nil end
	RunService:UnbindFromRenderStep("XRCG_BSS_Movement")
	for _, connection in ipairs(connections) do
		if connection.Connected then connection:Disconnect() end
	end
	if espFolder and espFolder.Parent then espFolder:Destroy() end
	tokenObjects, monsterObjects, playerObjects = {}, {}, {}
	local hum, hrp = humanoid(), root()
	if hum then
		hum.PlatformStand = false
		hum.WalkSpeed = 16
		hum.JumpPower = 50
		hum:Move(Vector3.zero)
	end
	if hrp then hrp.Anchored = false; hrp.AssemblyLinearVelocity = Vector3.zero end
	for key, value in pairs(originalLighting) do Lighting[key] = value end
	if Camera then Camera.FieldOfView = originalFOV end
	if getgenv().UDBeeSwarmSimulator and getgenv().UDBeeSwarmSimulator.Unload then
		getgenv().UDBeeSwarmSimulator = nil
	end
end
Library:OnUnload(unload)
getgenv().UDBeeSwarmSimulator = { Unload = function() Library:Unload() end }
notify("XRCG BSS", "Loaded | RightShift opens the menu")
print("[XRCG] Bee Swarm Simulator hub loaded for " .. LocalPlayer.Name)
