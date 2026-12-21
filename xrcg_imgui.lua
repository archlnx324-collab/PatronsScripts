-- XRCG Atlas-style UI | native Roblox UI, no external library
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")

local Library = {
	Options = {},
	Toggles = {},
	Scheme = {},
	Unloaded = false,
	ToggleKeybind = nil,
}
local unloadCallbacks = {}
local connections = {}

local COLORS = {
	Accent = Color3.fromHex("3593ff"),
	AccentDark = Color3.fromHex("2169bd"),
	Background = Color3.fromHex("121212"),
	Sidebar = Color3.fromHex("252525"),
	Panel = Color3.fromHex("1c1c1c"),
	PanelAlt = Color3.fromHex("292929"),
	Outline = Color3.fromHex("303030"),
	Text = Color3.fromHex("e1e1e1"),
	Muted = Color3.fromHex("a5a5a5"),
}

local function connect(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(connections, connection)
	return connection
end
local function corner(parent, radius)
	local object = Instance.new("UICorner")
	object.CornerRadius = UDim.new(0, radius or 4)
	object.Parent = parent
	return object
end
local function stroke(parent, color)
	local object = Instance.new("UIStroke")
	object.Color = color or COLORS.Outline
	object.Thickness = 1
	object.Parent = parent
	return object
end
local function label(parent, text, size, color)
	local object = Instance.new("TextLabel")
	object.BackgroundTransparency = 1
	object.Font = Enum.Font.Gotham
	object.Text = tostring(text)
	object.TextColor3 = color or COLORS.Text
	object.TextSize = size or 16
	object.TextXAlignment = Enum.TextXAlignment.Left
	object.TextYAlignment = Enum.TextYAlignment.Center
	object.TextWrapped = true
	object.Parent = parent
	return object
end
local function frame(parent, color)
	local object = Instance.new("Frame")
	object.BackgroundColor3 = color or COLORS.Panel
	object.BorderSizePixel = 0
	object.Parent = parent
	return object
end
local function button(parent, text, height)
	local object = Instance.new("TextButton")
	object.AutoButtonColor = false
	object.BackgroundColor3 = COLORS.PanelAlt
	object.BorderSizePixel = 0
	object.Font = Enum.Font.GothamMedium
	object.Text = tostring(text)
	object.TextColor3 = COLORS.Text
	object.TextSize = 16
	object.Size = UDim2.new(1, 0, 0, height or 36)
	object.Parent = parent
	corner(object)
	stroke(object)
	object.MouseEnter:Connect(function() object.BackgroundColor3 = COLORS.AccentDark end)
	object.MouseLeave:Connect(function() object.BackgroundColor3 = COLORS.PanelAlt end)
	return object
end
local function event()
	local bindable = Instance.new("BindableEvent")
	return bindable
end
local function changedCallback(bindable, valueFunction)
	return function(_, callback)
		return bindable.Event:Connect(function() callback(valueFunction()) end)
	end
end

local old = CoreGui:FindFirstChild("XRCG_BSS_IMGUI")
if old then old:Destroy() end
local screen = Instance.new("ScreenGui")
screen.Name = "XRCG_BSS_IMGUI"
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screen.Parent = CoreGui
Library.ScreenGui = screen

function Library:UpdateColorsUsingRegistry() end
function Library:Notify(info)
	local notice = frame(screen, COLORS.Panel)
	notice.AnchorPoint = Vector2.new(1, 0)
	notice.Position = UDim2.new(1, -16, 0, 16)
	notice.Size = UDim2.fromOffset(320, 72)
	notice.ZIndex = 100
	corner(notice, 5)
	stroke(notice, COLORS.Accent)
	local title = label(notice, info.Title or "XRCG", 16, COLORS.Accent)
	title.Position = UDim2.fromOffset(12, 7)
	title.Size = UDim2.new(1, -24, 0, 22)
	title.ZIndex = 101
	local description = label(notice, info.Description or "", 14)
	description.Position = UDim2.fromOffset(12, 30)
	description.Size = UDim2.new(1, -24, 1, -36)
	description.TextYAlignment = Enum.TextYAlignment.Top
	description.ZIndex = 101
	task.delay(tonumber(info.Time) or 3, function()
		if notice.Parent then notice:Destroy() end
	end)
end
function Library:OnUnload(callback)
	table.insert(unloadCallbacks, callback)
end
function Library:Unload()
	if self.Unloaded then return end
	self.Unloaded = true
	for _, callback in ipairs(unloadCallbacks) do pcall(callback) end
	for _, connection in ipairs(connections) do
		if connection.Connected then connection:Disconnect() end
	end
	if screen.Parent then screen:Destroy() end
	if getgenv().Library == self then getgenv().Library = nil end
end

local Window = {}
Window.__index = Window

local function makeControl(group, height)
	local control = frame(group.Body, COLORS.Panel)
	control.BackgroundTransparency = 1
	control.Size = UDim2.new(1, 0, 0, height)
	return control
end

local Groupbox = {}
Groupbox.__index = Groupbox

function Groupbox:AddLabel(text, _)
	local control = makeControl(self, 24)
	control.AutomaticSize = Enum.AutomaticSize.Y
	local textLabel = label(control, text, 15)
	textLabel.Size = UDim2.new(1, 0, 0, 20)
	textLabel.AutomaticSize = Enum.AutomaticSize.Y
	local object = { Instance = textLabel }
	function object:SetText(value) textLabel.Text = tostring(value) end
	function object:AddKeyPicker(id, info)
		textLabel.Size = UDim2.new(1, -94, 0, 20)
		textLabel.AutomaticSize = Enum.AutomaticSize.None
		control.AutomaticSize = Enum.AutomaticSize.None
		control.Size = UDim2.new(1, 0, 0, 28)
		local keyButton = button(control, info.Default or "None", 26)
		keyButton.AnchorPoint = Vector2.new(1, 0)
		keyButton.Position = UDim2.fromScale(1, 0)
		keyButton.Size = UDim2.fromOffset(88, 26)
		keyButton.Visible = not info.NoUI
		local changed, clicked = event(), event()
		local listening = false
		local option = { Value = info.Default or "None" }
		Library.Options[id] = option
		option.OnChanged = changedCallback(changed, function() return option.Value end)
		option.OnClick = changedCallback(clicked, function() return option.Value end)
		function option:SetValue(value)
			option.Value = tostring(value)
			keyButton.Text = option.Value
			changed:Fire()
		end
		keyButton.MouseButton1Click:Connect(function()
			listening = true
			keyButton.Text = "..."
		end)
		connect(UserInputService.InputBegan, function(input, processed)
			if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
			if listening then
				listening = false
				if input.KeyCode.Name ~= "Unknown" then option:SetValue(input.KeyCode.Name) end
				keyButton.Text = option.Value
				return
			end
			if not processed and input.KeyCode.Name == option.Value then
				clicked:Fire()
				if Library.ToggleKeybind == option then screen.Enabled = not screen.Enabled end
			end
		end)
		return option
	end
	return object
end

function Groupbox:AddButton(info)
	local object = button(self.Body, info.Text, 35)
	object.BackgroundColor3 = COLORS.AccentDark
	object.MouseLeave:Connect(function() object.BackgroundColor3 = COLORS.AccentDark end)
	local armed = false
	object.MouseButton1Click:Connect(function()
		if info.DoubleClick and not armed then
			armed = true
			object.Text = "Click again: " .. tostring(info.Text)
			task.delay(3, function()
				armed = false
				if object.Parent then object.Text = info.Text end
			end)
			return
		end
		armed = false
		object.Text = info.Text
		info.Func()
	end)
	return object
end

function Groupbox:AddToggle(id, info)
	local control = makeControl(self, 42)
	control.BackgroundTransparency = 0
	corner(control, 4)
	local hit = Instance.new("TextButton")
	hit.BackgroundTransparency = 1
	hit.Text = ""
	hit.Size = UDim2.fromScale(1, 1)
	hit.Parent = control
	local box = frame(hit, COLORS.PanelAlt)
	box.Position = UDim2.fromOffset(10, 10)
	box.Size = UDim2.fromOffset(22, 22)
	corner(box)
	stroke(box)
	local mark = label(box, "✓", 15, Color3.fromHex("ffffff"))
	mark.Size = UDim2.fromScale(1, 1)
	mark.TextXAlignment = Enum.TextXAlignment.Center
	mark.Visible = false
	local text = label(hit, info.Text, 16)
	text.Position = UDim2.fromOffset(42, 0)
	text.Size = UDim2.new(1, -48, 1, 0)
	local changed = event()
	local toggle = { Value = info.Default == true }
	Library.Toggles[id] = toggle
	toggle.OnChanged = changedCallback(changed, function() return toggle.Value end)
	function toggle:SetValue(value)
		value = value == true
		if toggle.Value == value then return end
		toggle.Value = value
		mark.Visible = value
		box.BackgroundColor3 = value and COLORS.Accent or COLORS.PanelAlt
		changed:Fire()
	end
	mark.Visible = toggle.Value
	box.BackgroundColor3 = toggle.Value and COLORS.Accent or COLORS.PanelAlt
	hit.MouseButton1Click:Connect(function() toggle:SetValue(not toggle.Value) end)
	return toggle
end

function Groupbox:AddSlider(id, info)
	local control = makeControl(self, 58)
	control.BackgroundTransparency = 0
	corner(control, 4)
	local text = label(control, info.Text, 15)
	text.Size = UDim2.new(1, -76, 0, 22)
	local valueLabel = label(control, "", 15, COLORS.Accent)
	valueLabel.AnchorPoint = Vector2.new(1, 0)
	valueLabel.Position = UDim2.fromScale(1, 0)
	valueLabel.Size = UDim2.fromOffset(72, 22)
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	local minus = button(control, "-", 25)
	minus.Position = UDim2.fromOffset(0, 27)
	minus.Size = UDim2.fromOffset(28, 25)
	local plus = button(control, "+", 25)
	plus.AnchorPoint = Vector2.new(1, 0)
	plus.Position = UDim2.new(1, 0, 0, 27)
	plus.Size = UDim2.fromOffset(28, 25)
	local bar = button(control, "", 25)
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 27)
	bar.Size = UDim2.new(1, -66, 0, 25)
	local fill = frame(bar, COLORS.Accent)
	fill.Size = UDim2.fromScale(0, 1)
	fill.ZIndex = 2
	corner(fill)
	local changed = event()
	local option = { Value = info.Default }
	Library.Options[id] = option
	option.OnChanged = changedCallback(changed, function() return option.Value end)
	local function setFromRatio(ratio)
		local raw = info.Min + math.clamp(ratio, 0, 1) * (info.Max - info.Min)
		local multiplier = 10 ^ (info.Rounding or 0)
		option:SetValue(math.floor(raw * multiplier + 0.5) / multiplier)
	end
	function option:SetValue(value)
		value = math.clamp(tonumber(value) or info.Default, info.Min, info.Max)
		if option.Value == value then return end
		option.Value = value
		local ratio = (value - info.Min) / math.max(info.Max - info.Min, 0.0001)
		fill.Size = UDim2.fromScale(ratio, 1)
		valueLabel.Text = tostring(value) .. tostring(info.Suffix or "")
		changed:Fire()
	end
	local initial = option.Value
	option.Value = nil
	option:SetValue(initial)
	minus.MouseButton1Click:Connect(function()
		local step = info.Rounding == 0 and 1 or 1 / (10 ^ (info.Rounding or 0))
		option:SetValue(option.Value - step)
	end)
	plus.MouseButton1Click:Connect(function()
		local step = info.Rounding == 0 and 1 or 1 / (10 ^ (info.Rounding or 0))
		option:SetValue(option.Value + step)
	end)
	bar.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		setFromRatio((input.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X)
		local move, release
		move = UserInputService.InputChanged:Connect(function(changedInput)
			if changedInput.UserInputType == Enum.UserInputType.MouseMovement then
				setFromRatio((changedInput.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X)
			end
		end)
		release = UserInputService.InputEnded:Connect(function(endedInput)
			if endedInput.UserInputType == Enum.UserInputType.MouseButton1 then
				move:Disconnect()
				release:Disconnect()
			end
		end)
	end)
	return option
end

function Groupbox:AddDropdown(id, info)
	local control = makeControl(self, 68)
	control.BackgroundTransparency = 0
	corner(control, 4)
	control.AutomaticSize = Enum.AutomaticSize.Y
	local caption = label(control, info.Text, 16)
	caption.Position = UDim2.fromOffset(8, 2)
	caption.Size = UDim2.new(1, -16, 0, 22)
	local selector = button(control, "", 36)
	selector.Position = UDim2.fromOffset(8, 27)
	selector.Size = UDim2.new(1, -16, 0, 36)
	selector.TextXAlignment = Enum.TextXAlignment.Left
	local list = frame(control, COLORS.Sidebar)
	list.Position = UDim2.fromOffset(8, 68)
	list.Size = UDim2.new(1, -16, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.Visible = false
	corner(list)
	stroke(list)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.Parent = list
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.PaddingLeft = UDim.new(0, 5)
	padding.PaddingRight = UDim.new(0, 5)
	padding.Parent = list
	local search
	if info.Searchable then
		search = Instance.new("TextBox")
		search.BackgroundColor3 = COLORS.PanelAlt
		search.BorderSizePixel = 0
		search.Font = Enum.Font.Gotham
		search.PlaceholderText = "Search..."
		search.PlaceholderColor3 = COLORS.Muted
		search.Text = ""
		search.TextColor3 = COLORS.Text
		search.TextSize = 15
		search.Size = UDim2.new(1, 0, 0, 28)
		search.Parent = list
		corner(search)
	end
	local scroller = Instance.new("ScrollingFrame")
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.ScrollBarThickness = 4
	scroller.ScrollBarImageColor3 = COLORS.Accent
	scroller.Size = UDim2.new(1, 0, 0, math.min(info.MaxVisibleDropdownItems or 7, 8) * 31)
	scroller.Parent = list
	local optionsLayout = Instance.new("UIListLayout")
	optionsLayout.Padding = UDim.new(0, 3)
	optionsLayout.Parent = scroller
	local changed = event()
	local option = { Value = nil, Values = info.Values or {} }
	Library.Options[id] = option
	option.OnChanged = changedCallback(changed, function() return option.Value end)
	local open = false
	local function rebuild()
		for _, child in ipairs(scroller:GetChildren()) do
			if child:IsA("TextButton") then child:Destroy() end
		end
		local query = search and string.lower(search.Text) or ""
		for _, value in ipairs(option.Values) do
			if query == "" or string.find(string.lower(tostring(value)), query, 1, true) then
				local item = button(scroller, tostring(value), 28)
				item.BackgroundColor3 = COLORS.Panel
				item.TextSize = 14
				item.MouseButton1Click:Connect(function()
					option:SetValue(value)
					open = false
					list.Visible = false
					control.Size = UDim2.new(1, 0, 0, 68)
				end)
			end
		end
		task.defer(function()
			if scroller.Parent then scroller.CanvasSize = UDim2.fromOffset(0, optionsLayout.AbsoluteContentSize.Y) end
		end)
	end
	function option:SetValue(value)
		if option.Value == value then return end
		option.Value = value
		selector.Text = "  " .. tostring(value)
		changed:Fire()
	end
	function option:SetValues(values)
		option.Values = values or {}
		if open then rebuild() end
	end
	selector.MouseButton1Click:Connect(function()
		open = not open
		list.Visible = open
		control.Size = UDim2.new(1, 0, 0, open and (search and 320 or 288) or 68)
		if open then rebuild() end
	end)
	if search then search:GetPropertyChangedSignal("Text"):Connect(rebuild) end
	local default = info.Values[info.Default or 1]
	if default ~= nil then option:SetValue(default) end
	return option
end

local Tab = {}
Tab.__index = Tab
function Tab:AddGroupbox(info)
	local parent = self.Columns[info.Side] or self.Columns.Left
	local group = setmetatable({ Body = nil }, Groupbox)
	local container = frame(parent, COLORS.Background)
	container.Size = UDim2.new(1, 0, 0, 32)
	container.AutomaticSize = Enum.AutomaticSize.Y
	local title = label(container, info.Name, 16, COLORS.Muted)
	title.Position = UDim2.fromOffset(5, 0)
	title.Size = UDim2.new(1, -10, 0, 20)
	local body = frame(container, COLORS.Background)
	body.Position = UDim2.fromOffset(5, 23)
	body.Size = UDim2.new(1, -10, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.Padding = UDim.new(0, 7)
	bodyLayout.Parent = body
	local bodyPadding = Instance.new("UIPadding")
	bodyPadding.PaddingBottom = UDim.new(0, 9)
	bodyPadding.Parent = body
	group.Body = body
	return group
end

local function createWindow(info)
	local self = setmetatable({}, Window)
	local main = frame(screen, COLORS.Background)
	main.Name = "Main"
	main.AnchorPoint = Vector2.new(0.5, 0.5)
	main.Position = UDim2.fromScale(0.5, 0.5)
	main.Size = info.Size or UDim2.fromOffset(900, 580)
	main.ClipsDescendants = true
	corner(main, 7)
	self.MainFrame = main
	local top = frame(main, Color3.fromHex("1e1e1e"))
	top.Size = UDim2.new(1, 0, 0, 34)
	top.ZIndex = 10
	corner(top, 7)
	local topFill = frame(top, Color3.fromHex("1e1e1e"))
	topFill.Position = UDim2.fromOffset(0, 27)
	topFill.Size = UDim2.new(1, 0, 0, 7)
	topFill.ZIndex = 10
	local accentLine = frame(main, COLORS.Accent)
	accentLine.Position = UDim2.fromOffset(0, 34)
	accentLine.Size = UDim2.new(1, 0, 0, 2)
	accentLine.ZIndex = 10
	local brand = label(top, "XRCG", 14, COLORS.Muted)
	brand.Position = UDim2.fromOffset(12, 0)
	brand.Size = UDim2.fromOffset(70, 34)
	brand.Font = Enum.Font.GothamBold
	brand.ZIndex = 11
	local title = label(top, info.Title or "XRCG", 16, COLORS.Accent)
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.5)
	title.Size = UDim2.new(1, -150, 1, 0)
	title.Font = Enum.Font.GothamBlack
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.ZIndex = 11
	local close = button(top, "×", 24)
	close.AnchorPoint = Vector2.new(1, 0.5)
	close.Position = UDim2.new(1, -7, 0.5, 0)
	close.Size = UDim2.fromOffset(25, 24)
	close.BackgroundColor3 = Color3.fromHex("1e1e1e")
	close.TextSize = 19
	close.ZIndex = 11
	close.MouseButton1Click:Connect(function() screen.Enabled = false end)
	local dragging, dragStart, startPosition
	connect(top.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = input.Position
			startPosition = main.Position
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X, startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
	end)
	local content = frame(main, COLORS.Background)
	content.Position = UDim2.fromOffset(188, 36)
	content.Size = UDim2.new(1, -188, 1, -36)
	local sidebar = frame(main, Color3.fromHex("191919"))
	sidebar.Position = UDim2.fromOffset(0, 36)
	sidebar.Size = UDim2.new(0, 180, 1, -36)
	sidebar.Visible = true
	sidebar.ZIndex = 30
	corner(sidebar, 6)
	local tabs = Instance.new("ScrollingFrame")
	tabs.BackgroundTransparency = 1
	tabs.BorderSizePixel = 0
	tabs.ScrollBarThickness = 3
	tabs.ScrollBarImageColor3 = COLORS.Muted
	tabs.Position = UDim2.fromOffset(10, 12)
	tabs.Size = UDim2.new(1, -20, 1, -24)
	tabs.ZIndex = 31
	tabs.Parent = sidebar
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.Padding = UDim.new(0, 7)
	tabLayout.Parent = tabs
	connect(tabLayout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
		tabs.CanvasSize = UDim2.fromOffset(0, tabLayout.AbsoluteContentSize.Y)
	end)
	local first = true
	function self:AddTab(name, _)
		local tab = setmetatable({ Columns = {} }, Tab)
		local tabButton = button(tabs, name, 42)
		tabButton.Size = UDim2.new(1, 0, 0, 42)
		tabButton.TextSize = 16
		tabButton.Font = Enum.Font.GothamMedium
		tabButton.TextXAlignment = Enum.TextXAlignment.Center
		tabButton.ZIndex = 32
		local page = frame(content, COLORS.Background)
		page.Size = UDim2.fromScale(1, 1)
		page.Visible = first
		for side, x in pairs({ Left = 0, Right = 0.5 }) do
			local column = Instance.new("ScrollingFrame")
			column.BackgroundTransparency = 1
			column.BorderSizePixel = 0
			column.ScrollBarThickness = 4
			column.ScrollBarImageColor3 = COLORS.Muted
			column.Position = UDim2.new(x, side == "Left" and 8 or 3, 0, 8)
			column.Size = UDim2.new(0.5, -11, 1, -16)
			column.Parent = page
			local columnLayout = Instance.new("UIListLayout")
			columnLayout.Padding = UDim.new(0, 8)
			columnLayout.Parent = column
			local columnPadding = Instance.new("UIPadding")
			columnPadding.PaddingRight = UDim.new(0, 5)
			columnPadding.PaddingBottom = UDim.new(0, 8)
			columnPadding.Parent = column
			connect(columnLayout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
				column.CanvasSize = UDim2.fromOffset(0, columnLayout.AbsoluteContentSize.Y + 12)
			end)
			tab.Columns[side] = column
		end
		tabButton.MouseButton1Click:Connect(function()
			for _, other in ipairs(self.Tabs) do
				other.Page.Visible = false
				other.Button.BackgroundColor3 = COLORS.PanelAlt
			end
			page.Visible = true
			tabButton.BackgroundColor3 = COLORS.AccentDark
		end)
		tabButton.MouseLeave:Connect(function()
			if page.Visible then tabButton.BackgroundColor3 = COLORS.AccentDark end
		end)
		tab.Page = page
		tab.Button = tabButton
		self.Tabs = self.Tabs or {}
		table.insert(self.Tabs, tab)
		if first then
			tabButton.BackgroundColor3 = COLORS.AccentDark
			first = false
		end
		return tab
	end
	return self
end

function Library:CreateWindow(info)
	return createWindow(info)
end

getgenv().Library = Library
return Library
