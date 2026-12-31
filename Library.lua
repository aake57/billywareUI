-- RainUI: Linoria-compatible UI library. Sizes and colors are grey theme with columba-style titled boxes, large sliders and subtle animations.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local LocalPlayer = Players.LocalPlayer

local Toggles, Options = {}, {}
getgenv().Toggles, getgenv().Options = Toggles, Options

local rgb = Color3.fromRGB
local Library = {
	-- Linoria theme names, so ThemeManager keeps working
	FontColor = rgb(230, 230, 232),
	DimColor = rgb(138, 138, 142),
	MainColor = rgb(30, 30, 31),
	BackgroundColor = rgb(20, 20, 21),
	AccentColor = rgb(140, 143, 156),
	OutlineColor = rgb(54, 54, 57),
	RiskColor = rgb(255, 80, 80),
	-- extra shades seen in the references
	DarkColor = rgb(4, 4, 5),
	TabColor = rgb(44, 44, 46),
	Toggled = false,
	Toggles = Toggles,
	Options = Options,
}

local registry, connections, unloadCallbacks, rows = {}, {}, {}, {}

local function connect(signal, fn)
	local c = signal:Connect(fn)
	table.insert(connections, c)
	return c
end

function Library:GiveSignal(connection)
	table.insert(connections, connection)
	return connection
end

function Library:GetDarkerColor(color)
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, s, v / 1.5)
end
Library.AccentColorDark = Library:GetDarkerColor(Library.AccentColor)

local function safe(fn, ...)
	if fn then
		local ok, err = pcall(fn, ...)
		if not ok then
			warn("[RainUI] callback: " .. tostring(err))
		end
	end
end

---------------------------------------------------------------- font (Lexend matches the glyph widths in the references)
local FONT_URL = "https://raw.githubusercontent.com/googlefonts/lexend/main/fonts/lexend/ttf/Lexend-Regular.ttf"

local function loadFont()
	local ok, font = pcall(function()
		if not isfolder("RainUI") then
			makefolder("RainUI")
		end
		if not isfile("RainUI/Lexend.ttf") then
			local data = game:HttpGet(FONT_URL)
			assert(#data > 50000 and string.sub(data, 1, 4) == "\0\1\0\0", "download is not a TrueType font")
			writefile("RainUI/Lexend.ttf", data)
		end
		writefile("RainUI/Lexend.json", game:GetService("HttpService"):JSONEncode({
			name = "Lexend",
			faces = { { name = "Regular", weight = 400, style = "normal", assetId = getcustomasset("RainUI/Lexend.ttf") } },
		}))
		return Font.new(getcustomasset("RainUI/Lexend.json"))
	end)
	if ok then
		return font, true
	end
	warn("[RainUI] Lexend failed, using Gotham: " .. tostring(font))
	return Font.fromEnum(Enum.Font.Gotham), false
end
Library.Font, Library.FontLoaded = loadFont()
local TEXT, TITLE = 15, 17

---------------------------------------------------------------- instance helpers
-- a property given as a string that names a theme colour is re-themed automatically
local function new(class, props, parent)
	local inst = Instance.new(class)
	if class == "Frame" or class == "TextButton" or class == "TextLabel" or class == "TextBox"
		or class == "ScrollingFrame" then
		inst.BorderSizePixel = 0
	end
	if class == "TextButton" then
		inst.AutoButtonColor = false
		inst.Text = ""
	end
	for key, value in props do
		if type(value) == "string" and string.find(key, "Color3$") then
			registry[inst] = registry[inst] or {}
			registry[inst][key] = value
			value = Library[value]
		end
		inst[key] = value
	end
	inst.Parent = parent
	if registry[inst] then
		inst.Destroying:Connect(function()
			registry[inst] = nil
		end)
	end
	return inst
end

local function paint(inst, key, name)
	registry[inst] = registry[inst] or {}
	registry[inst][key] = name
	inst[key] = Library[name]
end

-- a string names a theme colour, so a later theme change still repaints it
local function tween(inst, props, seconds, style)
	local goal = {}
	for key, value in props do
		if type(value) == "string" then
			registry[inst] = registry[inst] or {}
			registry[inst][key] = value
			value = Library[value]
		end
		goal[key] = value
	end
	local t = TweenService:Create(inst, TweenInfo.new(seconds or 0.1, style or Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

function Library:UpdateColorsUsingRegistry()
	for inst, map in registry do
		for key, name in map do
			inst[key] = Library[name]
		end
	end
end

local function text(parent, str, props)
	local label = new("TextLabel", {
		BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), FontFace = Library.Font, TextSize = TEXT,
		TextColor3 = "FontColor", TextStrokeTransparency = 0.35, TextXAlignment = Enum.TextXAlignment.Left,
		Text = str,
	}, parent)
	for key, value in props or {} do
		label[key] = value
	end
	return label
end

local CENTER = { TextXAlignment = Enum.TextXAlignment.Center }

-- the references' double border: 1px dark outside, 1px outline inside, then fill
local function field(parent, size, position, fill)
	local outer = new("TextButton", { Size = size, Position = position or UDim2.new(), BackgroundColor3 = "DarkColor" }, parent)
	local line = new("Frame", { Size = UDim2.new(1, -2, 1, -2), Position = UDim2.fromOffset(1, 1),
		BackgroundColor3 = "OutlineColor" }, outer)
	local inner = new("Frame", { Size = UDim2.new(1, -2, 1, -2), Position = UDim2.fromOffset(1, 1),
		BackgroundColor3 = fill or "MainColor", ClipsDescendants = true }, line)
	return outer, inner
end

local function list(parent, padding, direction, align)
	return new("UIListLayout", { Padding = UDim.new(0, padding or 0), SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = direction or Enum.FillDirection.Vertical,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left }, parent)
end

local gui = new("ScreenGui", { Name = "RainUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, nil)
gui.Parent = gethui()
Library.ScreenGui = gui

local function mouse()
	return UserInputService:GetMouseLocation()
end

local function isClick(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
end

local dragging -- function called every mouse move while the button is held
connect(UserInputService.InputChanged, function(input)
	if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
		if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
			dragging()
		else
			dragging = nil
		end
	end
end)
connect(UserInputService.InputEnded, function(input)
	if isClick(input) then
		dragging = nil
	end
end)
connect(UserInputService.WindowFocusReleased, function()
	dragging = nil
end)

local popup

local function drag(target, fn)
	connect(target.InputBegan, function(input)
		if isClick(input) and not (popup and not target:IsDescendantOf(popup)) then
			dragging = fn
			fn()
		end
	end)
end

---------------------------------------------------------------- popups and tooltip
local function closePopup()
	if popup then
		popup:Destroy()
		popup = nil
	end
end

local function openPopup(anchor, width, height, onClose)
	closePopup()
	popup = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 50 }, gui)
	connect(popup.MouseButton1Click, closePopup)
	local position = anchor.AbsolutePosition + Vector2.new(0, anchor.AbsoluteSize.Y + 1)
	local inset = game:GetService("GuiService"):GetGuiInset()
	local screen = gui.AbsoluteSize
	local x = math.clamp(position.X, 0, math.max(screen.X - width, 0))
	local y = math.clamp(position.Y + inset.Y, 0, math.max(screen.Y - height, 0))
	local _, inner = field(popup, UDim2.fromOffset(width, height), UDim2.fromOffset(x, y))
	if onClose then
		popup.Destroying:Connect(onClose)
	end
	return inner
end

local tip = text(gui, "", { Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X,
	Visible = false, ZIndex = 80, TextTransparency = 0.35, TextSize = 14 })

local function tooltip(target, str)
	if not str then
		return
	end
	connect(target.MouseEnter, function()
		tip.Text, tip.Visible = str, true
	end)
	connect(target.MouseMoved, function()
		local at = mouse()
		tip.Position = UDim2.fromOffset(at.X + 14, at.Y + 6)
	end)
	connect(target.MouseLeave, function()
		tip.Visible = false
	end)
end

---------------------------------------------------------------- shared value object
local function valueObject(kind, idx, value, store)
	local obj = { Type = kind, Value = value, listeners = {} }
	function obj:OnChanged(fn)
		table.insert(self.listeners, fn)
		safe(fn, self.Value)
	end
	function obj:Fire()
		safe(self.Callback, self.Value)
		for _, fn in self.listeners do
			safe(fn, self.Value)
		end
	end
	if idx then
		(store or Options)[idx] = obj
	end
	return obj
end

---------------------------------------------------------------- key picker and colour picker
-- add-ons sit right-aligned on their row: [key][swatch]
local function addons(api, row)
	local holder = row:FindFirstChild("Addons")
	if not holder then
		holder = new("Frame", { Name = "Addons", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 17),
			Position = UDim2.fromOffset(0, 1) }, row)
		local layout = list(holder, 4, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
	end

	function api:AddKeyPicker(idx, info)
		local obj = valueObject("KeyPicker", idx, info.Default or "N/A")
		obj.Mode, obj.Callback, obj.ChangedCallback = info.Mode or "Toggle", info.Callback, info.ChangedCallback
		local state, waiting = false, false
		local box, inner = field(holder, UDim2.fromOffset(29, 17))
		box.LayoutOrder = 1
		local label = text(inner, obj.Value, CENTER)
		label.TextSize = 14
		-- long names are cut on the right ("None" reads "Non"), as in the reference
		local function fit()
			local long = #label.Text > 3
			label.TextXAlignment = Enum.TextXAlignment[long and "Left" or "Center"]
			label.Position = UDim2.fromOffset(long and 2 or 0, 0)
		end
		fit()

		local function matches(input)
			return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == obj.Value
		end

		-- older configs may hold a mouse bind
		local function keyOnly(name)
			return (name == "MB1" or name == "MB2") and "N/A" or name
		end
		obj.Value = keyOnly(obj.Value)
		label.Text = obj.Value
		fit()

		function obj:GetState()
			if self.Mode == "Always" then
				return true
			elseif self.Mode ~= "Hold" then
				return state
			end
			local ok, down = pcall(function()
				return UserInputService:IsKeyDown(Enum.KeyCode[self.Value])
			end)
			return ok and down
		end

		function obj:SetValue(data)
			self.Value, self.Mode = keyOnly(data[1] or self.Value), data[2] or self.Mode
			label.Text = self.Value
			fit()
			safe(self.ChangedCallback, self.Value)
			for _, fn in self.listeners do
				safe(fn, self.Value)
			end
		end
		function obj:OnClick(fn)
			self.Clicked = fn
		end

		connect(box.MouseButton1Click, function()
			task.defer(function()
				waiting, label.Text = true, "..."
			end)
		end)
		-- right click cycles the mode
		connect(box.MouseButton2Click, function()
			obj.Mode = ({ Toggle = "Hold", Hold = "Always", Always = "Toggle" })[obj.Mode] or "Toggle"
			Library:Notify((info.Text or idx) .. ": " .. obj.Mode .. " mode", 2)
		end)
		connect(UserInputService.InputBegan, function(input)
			if waiting then
				if input.UserInputType == Enum.UserInputType.Keyboard then
					waiting = false
					local name = input.KeyCode.Name
					local menu = Library.ToggleKeybind
					-- a closed menu or the menu key cancels instead of binding
					if not info.NoUI and (not Library.Toggled or name == (menu and menu.Value or "RightShift")) then
						name = obj.Value
					elseif name == "Escape" then
						name = "N/A"
					end
					obj:SetValue({ name })
				elseif input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.MouseButton2 then
					waiting = false
					label.Text = obj.Value
					fit()
				end
				return
			end
			if UserInputService:GetFocusedTextBox() or not matches(input) or info.NoUI then
				return
			end
			if obj.Mode == "Toggle" then
				state = not state
				if info.SyncToggleState and api.Type == "Toggle" then
					state = not api.Value
					api:SetValue(state)
				end
			end
			safe(obj.Callback, obj:GetState())
			safe(obj.Clicked, obj:GetState())
		end)
		return api
	end

	function api:AddColorPicker(idx, info)
		local obj = valueObject("ColorPicker", idx, info.Default or rgb(255, 255, 255))
		obj.Transparency, obj.Callback = info.Transparency or 0, info.Callback
		local box, inner = field(holder, UDim2.fromOffset(28, 15))
		box.LayoutOrder = 2
		registry[inner].BackgroundColor3 = nil -- a theme refresh must not repaint the swatch
		inner.BackgroundColor3 = obj.Value
		local h, s, v = obj.Value:ToHSV()

		function obj:SetValueRGB(color, transparency)
			self.Value, self.Transparency = color, transparency or self.Transparency
			h, s, v = color:ToHSV()
			inner.BackgroundColor3 = color
			self:Fire()
		end
		function obj:SetValue(hsv, transparency)
			self:SetValueRGB(Color3.fromHSV(hsv[1], hsv[2], hsv[3]), transparency)
		end

		connect(box.MouseButton1Click, function()
			local panel = openPopup(box, 213, 234)
			text(panel, info.Title or "Color", { Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, -8, 0, 18) })

			local map = new("ImageLabel", { Position = UDim2.fromOffset(4, 20), Size = UDim2.fromOffset(180, 180),
				BorderSizePixel = 0, Image = "rbxassetid://4155801252" }, panel) -- Linoria's SatVibMap image
			local cursor = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(8, 8),
				BackgroundColor3 = rgb(255, 255, 255) }, map)
			new("UICorner", { CornerRadius = UDim.new(1, 0) }, cursor)
			new("UIStroke", { Thickness = 1, Color = rgb(0, 0, 0) }, cursor)

			local strip = new("Frame", { Position = UDim2.fromOffset(189, 20), Size = UDim2.fromOffset(16, 180),
				BackgroundColor3 = rgb(255, 255, 255) }, panel)
			local keys = {}
			for i = 0, 10 do
				table.insert(keys, ColorSequenceKeypoint.new(i / 10, Color3.fromHSV(i / 10, 1, 1)))
			end
			new("UIGradient", { Color = ColorSequence.new(keys), Rotation = 90 }, strip)
			local line = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.new(1, 0, 0, 3),
				BackgroundColor3 = rgb(255, 255, 255) }, strip)
			new("UIStroke", { Thickness = 1, Color = rgb(0, 0, 0) }, line)

			local function entry(x, width)
				local _, holder = field(panel, UDim2.fromOffset(width, 20), UDim2.fromOffset(x, 205))
				return new("TextBox", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 1, 0),
					Position = UDim2.fromOffset(4, 0), FontFace = Library.Font, TextSize = 14, TextColor3 = "FontColor",
					TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, Text = "" }, holder)
			end
			local hexBox, rgbBox = entry(4, 80), entry(88, 117)

			local function sync()
				map.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
				cursor.Position = UDim2.fromScale(s, 1 - v)
				line.Position = UDim2.fromScale(0, h)
				local c = obj.Value
				hexBox.Text = "#" .. string.upper(c:ToHex())
				rgbBox.Text = string.format("%d, %d, %d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5),
					math.floor(c.B * 255 + 0.5))
			end
			local function commit()
				obj.Value = Color3.fromHSV(h, s, v)
				inner.BackgroundColor3 = obj.Value
				sync()
				obj:Fire()
			end
			-- 0..1 position of the mouse inside a frame; AbsolutePosition excludes the top bar inset
			local function at(frame)
				local m, inset = mouse(), game:GetService("GuiService"):GetGuiInset()
				return math.clamp((m.X - frame.AbsolutePosition.X) / frame.AbsoluteSize.X, 0, 1),
					math.clamp((m.Y - inset.Y - frame.AbsolutePosition.Y) / frame.AbsoluteSize.Y, 0, 1)
			end
			drag(map, function()
				local x, y = at(map)
				s, v = x, 1 - y
				commit()
			end)
			drag(strip, function()
				local _, y = at(strip)
				h = y
				commit()
			end)
			local function typed(color)
				if color then
					obj:SetValueRGB(color)
				end
				sync() -- also restores the text after bad input
			end
			connect(hexBox.FocusLost, function()
				local ok, color = pcall(Color3.fromHex, hexBox.Text)
				typed(ok and color)
			end)
			connect(rgbBox.FocusLost, function()
				local r, g, b = string.match(rgbBox.Text, "^%s*(%d+)%D+(%d+)%D+(%d+)%s*$")
				r, g, b = tonumber(r), tonumber(g), tonumber(b)
				typed(r and r <= 255 and g <= 255 and b <= 255 and rgb(r, g, b))
			end)
			sync()
		end)
		return api
	end
	return api
end

---------------------------------------------------------------- elements
local Container = {}
Container.__index = Container

function Container:Row(height, searchText)
	self.order += 1
	local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = self.order }, self.frame)
	table.insert(rows, { frame = row, text = string.lower(searchText or "") })
	self.resize()
	return row
end

function Container:AddToggle(idx, info)
	local row = self:Row(20, info.Text)
	local obj = valueObject("Toggle", idx, info.Default == true, Toggles)
	obj.Callback = info.Callback
	local box, inner = field(row, UDim2.fromOffset(13, 13), UDim2.fromOffset(1, 3))
	local square = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(), BackgroundColor3 = "AccentColor" }, inner)
	local label = text(row, info.Text or idx, { Position = UDim2.fromOffset(19, 0), Size = UDim2.new(1, -19, 1, 0) })
	local hit = new("TextButton", { BackgroundTransparency = 1, Size = UDim2.new(1, -90, 1, 0) }, row)
	local hovered = false
	local function colour()
		return info.Risky and "RiskColor" or (obj.Value or hovered) and "FontColor" or "DimColor"
	end
	local function show()
		tween(square, { Size = obj.Value and UDim2.fromOffset(7, 7) or UDim2.new() })
		tween(label, { TextColor3 = colour() })
	end
	local function hover(on)
		hovered = on
		tween(label, { TextColor3 = colour() })
	end
	connect(hit.MouseEnter, function()
		hover(true)
	end)
	connect(hit.MouseLeave, function()
		hover(false)
	end)
	function obj:SetValue(value)
		value = value == true
		if value ~= self.Value then
			self.Value = value
			show()
			self:Fire()
		end
	end
	local function flip()
		obj:SetValue(not obj.Value)
	end
	connect(hit.MouseButton1Click, flip)
	connect(box.MouseButton1Click, flip)
	tooltip(hit, info.Tooltip)
	show()
	return addons(obj, row)
end

function Container:AddSlider(idx, info)
	local row = self:Row(40, info.Text)
	local min, max, rounding = info.Min, info.Max, info.Rounding or 0
	assert(max > min, "slider " .. tostring(idx) .. ": Max must exceed Min")
	local obj = valueObject("Slider", idx, math.clamp(info.Default or min, min, max))
	obj.Callback = info.Callback
	local name = text(row, info.Compact and "" or info.Text or idx, { Size = UDim2.new(1, 0, 0, 17) })
	local amount = text(row, "", { Size = UDim2.new(1, -1, 0, 17), TextXAlignment = Enum.TextXAlignment.Right })
	paint(name, "TextColor3", "DimColor")
	local bar = new("TextButton", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 19),
		Size = UDim2.new(1, 0, 0, 18) }, row)
	local track = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 1, 0.5, 0),
		Size = UDim2.new(1, -2, 0, 10), BackgroundColor3 = "MainColor" }, bar)
	local fill = new("Frame", { BackgroundColor3 = "AccentColor", Size = UDim2.new() }, track)
	local function show()
		fill.Size = UDim2.fromScale((obj.Value - min) / (max - min), 1)
		amount.Text = string.format("%." .. rounding .. "f", obj.Value) .. (info.Suffix or "")
	end
	local function hover(on)
		tween(name, { TextColor3 = on and "FontColor" or "DimColor" })
	end
	connect(bar.MouseEnter, function()
		hover(true)
	end)
	connect(bar.MouseLeave, function()
		hover(false)
	end)
	function obj:SetValue(value)
		value = tonumber(value)
		if not value or value ~= value then
			return
		end
		local scale = 10 ^ rounding
		value = math.clamp(math.floor(value * scale + 0.5) / scale, min, max)
		if value ~= self.Value then
			self.Value = value
			show()
			self:Fire()
		end
	end
	drag(bar, function()
		obj:SetValue(min + (max - min) * math.clamp((mouse().X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1))
	end)
	tooltip(bar, info.Tooltip)
	show()
	return obj
end

function Container:AddDropdown(idx, info)
	local title = info.Text
	local height = title and 37 or 22
	local row = self:Row(height, title)
	if title then
		text(row, title, { Size = UDim2.new(1, 0, 0, 17) })
	end
	local obj = valueObject("Dropdown", idx, nil)
	obj.Callback, obj.Multi, obj.Values = info.Callback, info.Multi == true, info.Values or {}
	local box, inner = field(row, UDim2.new(1, -2, 0, 20), UDim2.fromOffset(1, height - 21))
	local label = text(inner, "", { Position = UDim2.fromOffset(3, 0), Size = UDim2.new(1, -22, 1, 0),
		ClipsDescendants = true })
	local plus = {}
	for i = 1, 2 do
		plus[i] = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
			Size = i == 1 and UDim2.fromOffset(9, 1) or UDim2.fromOffset(1, 9), BackgroundColor3 = "DimColor" }, inner)
	end
	local function spin(open)
		for _, stroke in plus do
			stroke.Rotation = open and 45 or 0
			tween(stroke, { BackgroundColor3 = open and "FontColor" or "DimColor" })
		end
	end

	local function values()
		if info.SpecialType == "Player" then
			local names = {}
			for _, player in Players:GetPlayers() do
				if player ~= LocalPlayer then
					table.insert(names, player.Name)
				end
			end
			table.sort(names)
			return names
		end
		return obj.Values
	end
	local function show()
		local shown = {}
		if obj.Multi then
			for _, value in values() do
				if obj.Value[value] then
					table.insert(shown, tostring(value))
				end
			end
		elseif obj.Value ~= nil then
			shown[1] = tostring(obj.Value)
		end
		label.Text = #shown > 0 and table.concat(shown, ", ") or "Select..."
	end
	function obj:SetValue(value)
		if self.Multi then
			self.Value = {}
			for key, on in value or {} do
				if on then
					self.Value[key] = true
				end
			end
		else
			self.Value = value
		end
		show()
		self:Fire()
	end
	function obj:SetValues(new_values)
		self.Values = new_values or {}
		show()
	end

	local default = info.Default
	if obj.Multi then
		obj.Value = {}
		for _, d in type(default) == "table" and default or { default } do
			local value = type(d) == "number" and obj.Values[d] or d
			obj.Value[value] = true
		end
	elseif type(default) == "number" then
		obj.Value = obj.Values[default]
	else
		obj.Value = default
	end
	show()

	connect(box.MouseButton1Click, function()
		local choices = values()
		local panel = openPopup(box, box.AbsoluteSize.X, math.clamp(#choices, 1, 8) * 18 + 4, function()
			spin(false)
		end)
		spin(true)
		local opened = popup
		local scroll = new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
			ScrollBarThickness = 2, CanvasSize = UDim2.fromOffset(0, #choices * 18) }, panel)
		list(scroll)
		for i, value in choices do
			local item = new("TextButton", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1,
				LayoutOrder = i }, scroll)
			local name = text(item, tostring(value), { Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -8, 1, 0) })
			local bar = new("Frame", { Size = UDim2.new(0, 2, 1, -4), Position = UDim2.fromOffset(1, 2),
				BackgroundColor3 = "AccentColor" }, item)
			local hovered = false
			local function mark()
				local on
				if obj.Multi then
					on = obj.Value[value]
				else
					on = obj.Value == value
				end
				bar.Visible = on == true
				paint(name, "TextColor3", on and "FontColor" or "DimColor")
				tween(item, { BackgroundColor3 = hovered and "OutlineColor" or "TabColor",
					BackgroundTransparency = (hovered or on) and 0 or 1 })
			end
			mark()
			connect(item.MouseEnter, function()
				hovered = true
				mark()
			end)
			connect(item.MouseLeave, function()
				hovered = false
				mark()
			end)
			connect(item.MouseButton1Click, function()
				if obj.Multi then
					local picked = table.clone(obj.Value)
					picked[value] = not picked[value] or nil
					obj:SetValue(picked)
				elseif info.AllowNull and obj.Value == value then
					obj:SetValue(nil)
				else
					obj:SetValue(value)
				end
				mark()
				item.BackgroundTransparency, item.BackgroundColor3 = 0, Library.AccentColor
				tween(item, { BackgroundColor3 = "TabColor" }, 0.15)
				if not obj.Multi then
					task.delay(0.12, function() -- long enough to see the pick
						if popup == opened then
							closePopup()
						end
					end)
				end
			end)
		end
	end)
	connect(box.MouseEnter, function()
		tween(inner.Parent, { BackgroundColor3 = "AccentColor" })
	end)
	connect(box.MouseLeave, function()
		tween(inner.Parent, { BackgroundColor3 = "OutlineColor" })
	end)
	tooltip(box, info.Tooltip)
	return obj
end

function Container:AddButton(a, b)
	local info = type(a) == "table" and a or { Text = a, Func = b }
	local row = self:Row(25, info.Text)
	list(row, 4, Enum.FillDirection.Horizontal)
	local buttons = {}
	local function make(config)
		local box, inner = field(row, UDim2.new(1, 0, 0, 21))
		local label = text(inner, config.Text, CENTER)
		local armed = false
		connect(box.MouseEnter, function()
			tween(inner.Parent, { BackgroundColor3 = "AccentColor" })
		end)
		connect(box.MouseLeave, function()
			tween(inner.Parent, { BackgroundColor3 = "OutlineColor" })
		end)
		connect(box.MouseButton1Click, function()
			inner.BackgroundColor3 = Library.AccentColor
			tween(inner, { BackgroundColor3 = "MainColor" }, 0.15)
			if config.DoubleClick and not armed then
				armed, label.Text = true, "Are you sure?"
				task.delay(1.5, function()
					armed, label.Text = false, config.Text
				end)
				return
			end
			armed, label.Text = false, config.Text
			safe(config.Func)
		end)
		tooltip(box, config.Tooltip)
		table.insert(buttons, box)
		for _, each in buttons do
			each.Size = UDim2.new(1 / #buttons, #buttons > 1 and -2 or 0, 0, 21)
		end
	end
	make(info)
	local api = {}
	function api:AddButton(c, d)
		make(type(c) == "table" and c or { Text = c, Func = d })
		return self
	end
	return api
end

function Container:AddLabel(str, wrap)
	local row = self:Row(18, str)
	local label = text(row, str, { TextWrapped = wrap == true, TextYAlignment = Enum.TextYAlignment.Top })
	local api = { Type = "Label" }
	local resize = self.resize
	function api:SetText(value)
		label.Text = value
		if wrap then
			local lines = select(2, string.gsub(value, "\n", "")) + 1
			row.Size = UDim2.new(1, 0, 0, math.max(label.TextBounds.Y + 2, lines * 17 + 2))
			resize()
		end
	end
	api:SetText(str)
	return addons(api, row)
end

function Container:AddInput(idx, info)
	local row = self:Row(info.Text and 40 or 24, info.Text)
	if info.Text then
		text(row, info.Text, { Size = UDim2.new(1, 0, 0, 17) })
	end
	local _, inner = field(row, UDim2.new(1, -2, 0, 20), UDim2.fromOffset(1, info.Text and 18 or 2))
	local obj = valueObject("Input", idx, info.Default or "")
	obj.Callback = info.Callback
	local input = new("TextBox", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 1, 0),
		Position = UDim2.fromOffset(4, 0), FontFace = Library.Font, TextSize = TEXT, TextColor3 = "FontColor",
		TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, Text = obj.Value,
		PlaceholderText = info.Placeholder or "" }, inner)
	function obj:SetValue(value)
		value = tostring(value)
		if info.MaxLength then
			value = string.sub(value, 1, info.MaxLength)
		end
		if info.Numeric and value ~= "" and not tonumber(value) then
			value = self.Value
		end
		input.Text = value
		if value ~= self.Value then
			self.Value = value
			self:Fire()
		end
	end
	connect(input.FocusLost, function(enter)
		if info.Finished and not enter then
			input.Text = obj.Value
			return
		end
		obj:SetValue(input.Text)
	end)
	return obj
end

function Container:AddDivider()
	local row = self:Row(8)
	new("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.fromOffset(0, 3),
		BackgroundColor3 = "OutlineColor" }, row)
end

---------------------------------------------------------------- groupboxes and tabboxes
local function shell(column, order, title)
	local wrap = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = order }, column)
	local _, inner = field(wrap, UDim2.new(1, 0, 1, -7), UDim2.fromOffset(0, 7), "BackgroundColor")
	if title and title ~= "" then
		local label = text(wrap, title, { Position = UDim2.fromOffset(9, 0), Size = UDim2.fromOffset(0, 15),
			AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0, ZIndex = 3,
			TextXAlignment = Enum.TextXAlignment.Center })
		paint(label, "BackgroundColor3", "BackgroundColor")
		new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, label)
	end
	return wrap, inner
end

local function container(parent, top, onSize)
	local frame = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(2, top),
		Size = UDim2.new(1, -4, 1, -top) }, parent)
	local layout = list(frame)
	local self = setmetatable({ frame = frame, order = 0 }, Container)
	function self.resize()
		onSize(layout.AbsoluteContentSize.Y)
	end
	connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), self.resize)
	return self
end

local function groupbox(column, order, title)
	local wrap, inner = shell(column, order, title)
	return container(inner, 8, function(height)
		wrap.Size = UDim2.new(1, 0, 0, height + 23)
		wrap.Visible = height > 0
	end)
end

local function tabbox(column, order)
	local outer, inner = shell(column, order)
	local header = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 2),
		Size = UDim2.new(1, 0, 0, 19) }, inner)
	list(header, 0, Enum.FillDirection.Horizontal)
	local tabs, current = {}, nil
	local api = {}
	local function select(tab)
		current = tab
		for _, other in tabs do
			other.body.frame.Visible = other == tab
			tween(other.button, { BackgroundColor3 = other == tab and "TabColor" or "BackgroundColor" })
			other.edge.Visible = other ~= tab
		end
		tab.body.resize()
	end
	function api:AddTab(name)
		local tab = {}
		tab.button = new("TextButton", { BackgroundColor3 = "BackgroundColor", LayoutOrder = #tabs + 1 }, header)
		tab.edge = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, tab.button)
		new("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1),
			BackgroundColor3 = "OutlineColor" }, tab.edge)
		new("Frame", { Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = "OutlineColor" }, tab.edge)
		text(tab.button, name, CENTER)
		tab.body = container(inner, 24, function(height)
			if current == tab then
				outer.Size = UDim2.new(1, 0, 0, height + 36)
			end
		end)
		table.insert(tabs, tab)
		for _, other in tabs do
			other.button.Size = UDim2.new(1 / #tabs, 0, 1, 0)
		end
		connect(tab.button.MouseButton1Click, function()
			select(tab)
		end)
		select(current or tab)
		return tab.body
	end
	return api
end

---------------------------------------------------------------- window
function Library:CreateWindow(info)
	local window, root = field(gui, UDim2.fromOffset(550, 550), UDim2.fromOffset(100, 100), "BackgroundColor")
	window.Visible = false
	local baseScale = info.Scale or 1
	local scale = new("UIScale", { Scale = baseScale }, window)
	self.Animate = function(state)
		if state then
			window.Visible = true
			scale.Scale = baseScale * 0.98
			tween(scale, { Scale = baseScale })
		else
			tween(scale, { Scale = baseScale * 0.98 })
			task.delay(0.1, function()
				if not self.Toggled then
					window.Visible = false
				end
			end)
		end
	end
	if info.Center then
		window.AnchorPoint = Vector2.new(0.5, 0.5)
		window.Position = UDim2.fromScale(0.5, 0.5)
	end
	-- frees the mouse in first person while the menu is open
	new("TextButton", { Modal = true, Size = UDim2.new(), BackgroundTransparency = 1 }, window)

	local bar = new("TextButton", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26) }, root)
	local title = text(bar, "", { TextSize = TITLE, RichText = true, Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(0.6, 0, 1, 0) })
	local function setTitle()
		title.Text = info.Title .. (info.SubTitle and '<font size="13" color="#' .. Library.AccentColor:ToHex() .. '">'
			.. info.SubTitle .. "</font>" or "")
	end
	setTitle()

	local icon = new("TextButton", { BackgroundTransparency = 1, Position = UDim2.new(1, -26, 0, 4),
		Size = UDim2.fromOffset(20, 20) }, bar)
	local lens = new("Frame", { Position = UDim2.fromOffset(4, 3), Size = UDim2.fromOffset(9, 9),
		BackgroundTransparency = 1 }, icon)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, lens)
	local ring = new("UIStroke", { Thickness = 2, Color = Library.FontColor }, lens)
	new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(14, 13),
		Size = UDim2.fromOffset(6, 2), Rotation = 45, BackgroundColor3 = "FontColor" }, icon)
	local search = new("TextBox", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -28, 0, 4),
		Size = UDim2.fromOffset(0, 19), BackgroundColor3 = "MainColor", ClipsDescendants = true, FontFace = Library.Font,
		TextSize = TEXT, TextColor3 = "FontColor", PlaceholderColor3 = "DimColor", PlaceholderText = "search...",
		Text = "", ClearTextOnFocus = false, Visible = false }, bar)
	local function openSearch()
		search.Visible = true
		tween(search, { Size = UDim2.fromOffset(150, 19) })
		search:CaptureFocus()
	end
	connect(icon.MouseButton1Click, openSearch)
	connect(icon.MouseEnter, function()
		tween(ring, { Color = Library.AccentColor })
	end)
	connect(icon.MouseLeave, function()
		tween(ring, { Color = Library.FontColor })
	end)
	connect(search.FocusLost, function()
		if search.Text == "" then
			tween(search, { Size = UDim2.fromOffset(0, 19) })
			task.delay(0.1, function()
				if not search:IsFocused() and search.Text == "" then
					search.Visible = false
				end
			end)
		end
	end)

	local stripe = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 27),
		Size = UDim2.new(1, -12, 0, 3), BackgroundColor3 = "AccentColor" }, root)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, stripe)

	connect(bar.InputBegan, function(input)
		if not isClick(input) or popup then
			return
		end
		local start, origin = mouse(), window.Position
		dragging = function()
			local d = mouse() - start
			window.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
		end
	end)

	local _, strip = field(root, UDim2.new(1, -12, 0, 26), UDim2.fromOffset(6, 34), "BackgroundColor")
	local indicator = new("Frame", { BackgroundColor3 = "TabColor", Size = UDim2.new() }, strip)
	new("Frame", { Position = UDim2.new(0, 6, 1, -1), Size = UDim2.new(1, -12, 0, 1),
		BackgroundColor3 = "AccentColor" }, indicator)
	local tabBar = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, strip)
	list(tabBar, 0, Enum.FillDirection.Horizontal)

	local tabs = {}
	local Window = { Holder = window }

	local current
	local function place(seconds)
		if current then
			tween(indicator, { Position = UDim2.fromScale((current.index - 1) / #tabs, 0),
				Size = UDim2.fromScale(1 / #tabs, 1) }, seconds)
		end
	end
	local function select(tab)
		closePopup()
		current = tab
		for _, other in tabs do
			other.page.Visible = other == tab
			tween(other.label, { TextColor3 = other == tab and "FontColor" or "DimColor" })
		end
		place()
	end

	function Window:AddTab(name)
		local tab = { order = { 0, 0 }, columns = {} }
		tab.index = #tabs + 1
		tab.button = new("TextButton", { BackgroundTransparency = 1, LayoutOrder = tab.index }, tabBar)
		tab.label = text(tab.button, name, CENTER)
		paint(tab.label, "TextColor3", "DimColor")
		connect(tab.button.MouseEnter, function()
			tween(tab.label, { TextColor3 = "FontColor" })
		end)
		connect(tab.button.MouseLeave, function()
			tween(tab.label, { TextColor3 = current == tab and "FontColor" or "DimColor" })
		end)
		tab.page = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 66),
			Size = UDim2.new(1, -12, 1, -70), ClipsDescendants = true }, root)
		for side = 1, 2 do
			local column = new("ScrollingFrame", { BackgroundTransparency = 1, ScrollBarThickness = 0,
				Size = UDim2.new(0.5, -3, 1, 0), Position = UDim2.new((side - 1) * 0.5, (side - 1) * 3, 0, 0),
				CanvasSize = UDim2.new() }, tab.page)
			local layout = list(column, 9)
			connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
				column.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y + 2)
			end)
			connect(column:GetPropertyChangedSignal("CanvasPosition"), closePopup)
			tab.columns[side] = column
		end
		table.insert(tabs, tab)
		for _, other in tabs do
			other.button.Size = UDim2.new(1 / #tabs, 0, 1, 0)
		end
		connect(tab.button.MouseButton1Click, function()
			select(tab)
		end)
		select(current or tabs[1])
		place(0)

		local function nextOrder(side)
			tab.order[side] += 1
			return tab.order[side]
		end
		local api = {}
		for side, sideName in { "Left", "Right" } do
			api["Add" .. sideName .. "Groupbox"] = function(_, boxTitle)
				return groupbox(tab.columns[side], nextOrder(side), boxTitle)
			end
			api["Add" .. sideName .. "Tabbox"] = function()
				return tabbox(tab.columns[side], nextOrder(side))
			end
		end
		return api
	end

	connect(search:GetPropertyChangedSignal("Text"), function()
		local query = string.lower(search.Text)
		for _, row in rows do
			row.frame.Visible = query == "" or string.find(row.text, query, 1, true) ~= nil
		end
	end)

	Window.SetTitle = function(_, value)
		info.Title = value
		setTitle()
	end

	Library.Window = window
	if info.AutoShow ~= false then
		Library:Toggle(true)
	end
	return Window
end

function Library:Toggle(state)
	if state == nil then
		state = not self.Toggled
	end
	self.Toggled = state
	if self.Animate then
		self.Animate(state)
	end
	closePopup()
	tip.Visible, dragging = false, nil
end

connect(UserInputService.InputBegan, function(input)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	local bind = Library.ToggleKeybind
	-- "N/A" (Esc while rebinding) would leave no way to reopen the menu
	local name = bind and bind.Value ~= "N/A" and bind.Value or "RightShift"
	if input.KeyCode.Name == name then
		Library:Toggle()
	end
end)

---------------------------------------------------------------- notifications (not in the references: same palette)
local notices = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 64),
	Size = UDim2.fromOffset(300, 500) }, gui)
list(notices, 6)

function Library:Notify(message, duration)
	message = tostring(message)
	local lines = math.ceil(#message / 40)
	local holder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(300, lines * 17 + 12) }, notices)
	local slot, inner = field(holder, UDim2.fromScale(1, 1), UDim2.fromOffset(-12, 0), "BackgroundColor")
	text(inner, message, { Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -12, 1, 0), TextWrapped = true })
	local timer = new("Frame", { Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = "AccentColor" }, inner)
	tween(slot, { Position = UDim2.new() })
	tween(timer, { Size = UDim2.fromOffset(0, 2) }, duration or 5, Enum.EasingStyle.Linear)
	task.delay(duration or 5, function()
		holder:Destroy()
	end)
end

function Library:OnUnload(fn)
	table.insert(unloadCallbacks, fn)
end

function Library:Unload()
	if self.Unloaded then
		return
	end
	self.Unloaded = true
	for _, fn in unloadCallbacks do
		safe(fn)
	end
	for _, c in connections do
		c:Disconnect()
	end
	gui:Destroy()
end

if not Library.FontLoaded then
	Library:Notify("Lexend font failed to load, using Gotham", 6)
end

return Library
