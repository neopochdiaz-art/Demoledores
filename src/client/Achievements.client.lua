--[[
	Achievements (cliente): botón 🏆 LOGROS y su ventana, con la lista para bajar.
	La lista está en Config.Achievements; lo conseguido llega en los atributos
	"Logros" y "Logro_<stat>" desde AchievementService.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local player = Players.LocalPlayer

local GOLD = Color3.fromRGB(255, 200, 60)
local GREEN = Color3.fromRGB(90, 210, 110)
local DARK = Color3.fromRGB(24, 24, 32)
local TITLE_FONT = Enum.Font.LuckiestGuy
local BODY_FONT = Enum.Font.GothamBold

local function decorate(frame: GuiObject, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(10, 10, 14)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
end

local function gradient(frame: GuiObject, top: Color3, bottom: Color3)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(top, bottom)
	g.Rotation = 90
	g.Parent = frame
	return g
end

local function label(parent, text: string, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = BODY_FONT
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextScaled = true
	l.Text = text
	for k, v in pairs(props or {}) do
		l[k] = v
	end
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Transparency = 0.3
	stroke.Parent = l
	l.Parent = parent
	return l
end

local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresLogros"
gui.DisplayOrder = 2
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- la ventana (ZIndex 5) tapa los botones
gui.Parent = player:WaitForChild("PlayerGui")
local uiScale = Instance.new("UIScale")
uiScale.Parent = gui
local function fitScreen()
	local camera = workspace.CurrentCamera
	if camera then
		-- En pantallas táctiles, botones algo más grandes para los dedos
		local smallest = game:GetService("UserInputService").TouchEnabled and 0.72 or 0.6
		uiScale.Scale = math.clamp(camera.ViewportSize.Y / 720, smallest, 1.15)
	end
end
fitScreen()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScreen)
end

-- Botón: quinto icono de la fila de la izquierda
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local button = Instance.new("TextButton")
button.Name = "BotonLogros"
button.Size = UDim2.fromOffset(58, 60)
button.Position = UDim2.new(0, 12 + 4 * 64, 0.5, isTouch and 8 or 100)
button.BackgroundColor3 = Color3.new(1, 1, 1)
button.Text = ""
button.AutoButtonColor = true
gradient(button, Color3.fromRGB(60, 160, 200), Color3.fromRGB(35, 100, 135))
decorate(button, 10)
button.Parent = gui
label(button, "🏆", { Size = UDim2.new(1, -16, 0, 34), Position = UDim2.fromOffset(8, 4) })
label(button, "LOGROS", { Size = UDim2.new(1, -2, 0, 17), Position = UDim2.new(0, 1, 1, -20), Font = TITLE_FONT })

-- Ventana
local window = Instance.new("Frame")
window.Size = UDim2.fromOffset(460, 330)
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.BackgroundColor3 = Color3.new(1, 1, 1)
window.Visible = false
window.ZIndex = 5
window:GetPropertyChangedSignal("Visible"):Connect(function()
	gui.DisplayOrder = window.Visible and 4 or 2 -- también por encima de otros scripts
end)
gradient(window, Color3.fromRGB(52, 52, 70), DARK)
decorate(window, 18)
window.Parent = gui
local windowScale = Instance.new("UIScale")
windowScale.Parent = window
local title = label(window, "🏆 LOGROS", {
	Size = UDim2.new(1, -90, 0, 36),
	Position = UDim2.fromOffset(20, 12),
	Font = TITLE_FONT,
	TextColor3 = GOLD,
	TextXAlignment = Enum.TextXAlignment.Left,
})
local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(40, 40)
close.Position = UDim2.new(1, -52, 0, 10)
close.BackgroundColor3 = Color3.new(1, 1, 1)
close.Text = ""
gradient(close, Color3.fromRGB(220, 70, 70), Color3.fromRGB(150, 45, 45))
decorate(close, 10)
close.Parent = window
label(close, "X", { Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.16), Font = TITLE_FONT })
close.Activated:Connect(function()
	window.Visible = false
end)

local list = Instance.new("ScrollingFrame")
list.Size = UDim2.new(1, -32, 1, -74)
list.Position = UDim2.fromOffset(16, 60)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 8
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.CanvasSize = UDim2.fromOffset(0, #Config.Achievements * 64 + 4)
list.Parent = window

local rows = {}
for i, achievement in ipairs(Config.Achievements) do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -20, 0, 56)
	row.Position = UDim2.fromOffset(4, (i - 1) * 64 + 4)
	row.BackgroundColor3 = Color3.fromRGB(36, 36, 48)
	decorate(row, 10)
	row.Parent = list
	label(row, achievement.icon, { Size = UDim2.fromOffset(36, 36), Position = UDim2.fromOffset(8, 10) })
	label(row, achievement.name, {
		Size = UDim2.new(1, -180, 0, 22),
		Position = UDim2.fromOffset(54, 6),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	label(row, "+" .. Config.FormatMoney(achievement.reward) .. " $", {
		Size = UDim2.fromOffset(110, 20),
		Position = UDim2.new(1, -120, 0, 7),
		TextColor3 = Color3.fromRGB(140, 255, 140),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local back = Instance.new("Frame")
	back.Size = UDim2.new(1, -66, 0, 18)
	back.Position = UDim2.fromOffset(54, 32)
	back.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
	back.Parent = row
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = back
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = GOLD
	fill.Parent = back
	c:Clone().Parent = fill
	local count = label(back, "", { Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	rows[i] = { frame = row, fill = fill, count = count }
end

local function refresh()
	local done = {}
	for id in string.gmatch(player:GetAttribute("Logros") or "", "[^,]+") do
		done[id] = true
	end
	local total = 0
	for i, achievement in ipairs(Config.Achievements) do
		local row = rows[i]
		local won = done[achievement.id]
		if won then
			total += 1
		end
		if window.Visible then
			local value = math.min(player:GetAttribute("Logro_" .. achievement.stat) or 0, achievement.goal)
			row.fill.Size = UDim2.fromScale(won and 1 or value / achievement.goal, 1)
			row.fill.BackgroundColor3 = won and GREEN or GOLD
			row.count.Text = won and "¡CONSEGUIDO!" or Config.FormatMoney(value) .. " / " .. Config.FormatMoney(achievement.goal)
		end
	end
	title.Text = "🏆 LOGROS  " .. total .. "/" .. #Config.Achievements
end
player.AttributeChanged:Connect(function(name)
	if window.Visible and string.sub(name, 1, 5) == "Logro" then
		refresh()
	end
end)

button.Activated:Connect(function()
	window.Visible = not window.Visible
	if window.Visible then
		player:SetAttribute("Ventana", "logros")
		refresh()
		windowScale.Scale = 0.7
		TweenService:Create(windowScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end)
player:GetAttributeChangedSignal("Ventana"):Connect(function()
	if player:GetAttribute("Ventana") ~= "logros" then
		window.Visible = false
	end
end)