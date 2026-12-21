-- UD // Game Loader | Obsidian UI | place-aware script carousel
local previous = getgenv().UDLoader
if previous and previous.Unload then previous.Unload() end

local repo = "https://raw.githubusercontent.com/deividcomsono/Obsidian/main/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local SOURCE_BASE = "https://raw.githubusercontent.com/archlnx324-collab/PatronsScripts/main/"
local Games = {
	{
		Name = "Murder Mystery 2",
		PlaceId = 142823291,
		UniverseId = 66654135,
		File = "ud_murder_mystery_2.lua",
		Description = "Role ESP, RMB aimbot, coin farming, weapon utilities, movement and teleports.",
	},
	{
		Name = "Slap Battles",
		PlaceId = 6403373529,
		UniverseId = 2380077519,
		File = "ud_slap_battles.lua",
		Description = "Target-locked auto farm, movement, combat utilities, ESP and teleports.",
	},
	{
		Name = "Bee Swarm Simulator",
		PlaceId = 1537690962,
		UniverseId = 601130232,
		File = "ud_bee_swarm_simulator.lua",
		Description = "Field farming, blooms, petals, sprouts, tokens, combat dodging and hive conversion.",
	},
	{
		Name = "Dueling Grounds",
		PlaceId = 94217045453265,
		UniverseId = 9051406594,
		File = "ud_dueling_grounds.lua",
		Description = "Adjustable 1-100% perfect parries, infinite-strength blocking, animation attack detection, timed dodging and range controls.",
	},
}

local running = true
local loading = false
local selectedIndex = 1
local connections = {}
local controller = {}

local function bind(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(connections, connection)
	return connection
end
local function detectedIndex()
	for index, entry in ipairs(Games) do
		if entry.PlaceId == game.PlaceId then return index end
	end
	return nil
end
local function notify(title, description)
	Library:Notify({ Title = title, Description = tostring(description), Time = 3 })
end

selectedIndex = detectedIndex() or 1

local function getBackgroundAsset()
	if type(getcustomasset) ~= "function" then return "" end
	local file = "ud_loader_background_bw.png"
	local loaded, asset = pcall(getcustomasset, file)
	if loaded then return asset end
	if type(writefile) ~= "function" then return "" end
	local fetched, data = pcall(game.HttpGet, game, SOURCE_BASE .. file, true)
	if fetched and type(data) == "string" and #data > 1000 then
		pcall(writefile, file, data)
		local retry, retryAsset = pcall(getcustomasset, file)
		if retry then return retryAsset end
	end
	return ""
end

local Window = Library:CreateWindow({
	Title = "UD // Game Loader",
	Footer = "Ultimate Domination | Select a game, then load",
	Icon = 95816097006870,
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
Window.MainFrame.ClipsDescendants = true
for _, child in ipairs(Window.MainFrame:GetDescendants()) do
	if child:IsA("GuiObject") then child.ZIndex = math.max(child.ZIndex, 2) end
end
local background = Instance.new("ImageLabel")
background.Name = "UDLoaderBackground"
background.Active = false
background.Position = UDim2.fromOffset(14, 14)
background.Size = UDim2.new(1, -28, 1, -28)
background.BackgroundTransparency = 1
background.Image = getBackgroundAsset()
background.ImageTransparency = 0.58
background.ScaleType = Enum.ScaleType.Crop
background.ZIndex = 1
background.Parent = Window.MainFrame
local backgroundCorner = Instance.new("UICorner")
backgroundCorner.CornerRadius = UDim.new(0, 4)
backgroundCorner.Parent = background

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

local LoaderTab = Window:AddTab("Games", "gamepad-2")
local Browser = LoaderTab:AddGroupbox({ Side = "Left", Name = "Select Game", IconName = "library" })
local leftColumn = Browser.Container:FindFirstAncestorWhichIsA("ScrollingFrame")
if leftColumn then
	leftColumn.Size = UDim2.fromScale(1, 1)
	for _, column in ipairs(leftColumn.Parent:GetChildren()) do
		if column:IsA("ScrollingFrame") and column ~= leftColumn then column.Visible = false end
	end
end
local Artwork = Browser:AddImage("UDLoaderArtwork", {
	Image = "rbxthumb://type=GameIcon&id=" .. Games[selectedIndex].UniverseId .. "&w=512&h=512",
	Height = 105,
	ScaleType = Enum.ScaleType.Fit,
	BackgroundTransparency = 0,
})
Artwork.Holder.LayoutOrder = -100
Artwork.Holder.ZIndex = 20
for _, part in ipairs(Artwork.Holder:GetDescendants()) do
	if part:IsA("GuiObject") then
		part.ZIndex = 20
		part.Visible = true
	end
	if part:IsA("ImageLabel") then
		part.ImageTransparency = 0
		part.ImageColor3 = Color3.new(1, 1, 1)
	end
end
local PositionLabel = Browser:AddLabel("", true)
local GameLabel = Browser:AddLabel("", true)
local StatusLabel

local function refresh()
	local entry = Games[selectedIndex]
	Artwork:SetImage("rbxthumb://type=GameIcon&id=" .. entry.UniverseId .. "&w=512&h=512")
	PositionLabel:SetText(string.format("Game %d of %d", selectedIndex, #Games))
	GameLabel:SetText(entry.Name)
end
local function selectGame(index)
	selectedIndex = (index - 1) % #Games + 1
	StatusLabel:SetText("Selected " .. Games[selectedIndex].Name)
	refresh()
end

local PreviousButton = Browser:AddButton({ Text = "← Previous", Func = function()
	if not loading then selectGame(selectedIndex - 1) end
end })
PreviousButton:AddButton({ Text = "Next →", Func = function()
	if not loading then selectGame(selectedIndex + 1) end
end })

local function loadCurrentGame()
	if loading or not running then return end
	local entry = Games[selectedIndex]
	if game.PlaceId ~= entry.PlaceId then
		LocalPlayer:Kick("This is the wrong game")
		return
	end
	loading = true
	StatusLabel:SetText("Status: downloading " .. entry.Name .. "...")
	task.spawn(function()
		local fetched, source = pcall(game.HttpGet, game, SOURCE_BASE .. entry.File, true)
		if not fetched or type(source) ~= "string" or #source == 0 then
			loading = false
			StatusLabel:SetText("Status: download failed")
			notify("UD Loader", source)
			return
		end
		local chunk, compileError = loadstring(source)
		if not chunk then
			loading = false
			StatusLabel:SetText("Status: compile failed")
			notify("UD Loader", compileError)
			return
		end
		StatusLabel:SetText("Status: loading " .. entry.Name)
		Library:Unload()
		local ok, runtimeError = xpcall(chunk, debug.traceback)
		if not ok then
			notify("UD Loader", runtimeError)
			warn("[UD Loader] " .. tostring(runtimeError))
		end
	end)
end

local LaunchButton = Browser:AddButton({ Text = "Launch Script", Func = loadCurrentGame })
LaunchButton.Base.Parent.Size = UDim2.new(1, 0, 0, 46)
LaunchButton.Base.BackgroundColor3 = Color3.fromHex("f5f5f5")
LaunchButton.Label.Font = Enum.Font.GothamBold
LaunchButton.Label.TextSize = 18
LaunchButton.Label.TextColor3 = Color3.fromHex("050505")
LaunchButton.Label.TextTransparency = 0
local launchCorner = LaunchButton.Base:FindFirstChildOfClass("UICorner")
if launchCorner then launchCorner.CornerRadius = UDim.new(1, 0) end
StatusLabel = Browser:AddLabel("", true)
Library.ToggleKeybind = Enum.KeyCode.RightShift

bind(UserInputService.InputBegan, function(input, processed)
	if processed or loading then return end
	if input.KeyCode == Enum.KeyCode.Left then
		selectGame(selectedIndex - 1)
	elseif input.KeyCode == Enum.KeyCode.Right then
		selectGame(selectedIndex + 1)
	elseif input.KeyCode == Enum.KeyCode.Return then
		loadCurrentGame()
	end
end)

controller.Unload = function() Library:Unload() end
controller.Load = loadCurrentGame
controller.Detect = function()
	local detected = detectedIndex()
	if detected then selectGame(detected) end
end
controller.Next = function() selectGame(selectedIndex + 1) end
controller.Previous = function() selectGame(selectedIndex - 1) end
getgenv().UDLoader = controller

Library:OnUnload(function()
	if not running then return end
	running = false
	for _, connection in ipairs(connections) do
		if connection.Connected then connection:Disconnect() end
	end
	if getgenv().UDLoader == controller then getgenv().UDLoader = nil end
end)

refresh()
local detected = detectedIndex()
if detected then
	StatusLabel:SetText("Status: detected " .. Games[detected].Name)
else
	StatusLabel:SetText("Status: unsupported place " .. tostring(game.PlaceId))
end
task.defer(function()
	if leftColumn and leftColumn.Parent then leftColumn.Size = UDim2.new(1, 0, 1, 0) end
end)
notify("UD Loader", detected and ("Detected " .. Games[detected].Name) or "No registered script for this place")
print("[UD Loader] ready for " .. LocalPlayer.Name .. " | place " .. tostring(game.PlaceId))
