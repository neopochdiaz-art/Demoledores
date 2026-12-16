--[[
	Quests (cliente): botón 📜 MISIONES y la ventana con las misiones del día.
	Los datos llegan en el atributo "Quests" (JSON) desde QuestService.
	Cuando una misión avanza, el botón da un saltito.
]]

local HttpService = game:GetService("HttpService")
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
gui.Name = "DemoledoresMisiones"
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

-- Botón: tercer icono de la fila de la izquierda (los otros están en Progress.client.lua)
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local button = Instance.new("TextButton")
button.Name = "BotonMisiones"
button.Size = UDim2.fromOffset(58, 60)
button.Position = UDim2.new(0, 12 + 2 * 64, 0.5, isTouch and 8 or 100)
button.BackgroundColor3 = Color3.new(1, 1, 1)
button.Text = ""
button.AutoButtonColor = true
gradient(button, Color3.fromRGB(200, 150, 50), Color3.fromRGB(140, 100, 30))
decorate(button, 10)
button.Parent = gui
label(button, "📜", { Size = UDim2.new(1, -16, 0, 34), Position = UDim2.fromOffset(8, 4) })
local buttonText = label(button, "MISIONES", { Size = UDim2.new(1, -2, 0, 17), Position = UDim2.new(0, 1, 1, -20), Font = TITLE_FONT })
local buttonScale = Instance.new("UIScale")
buttonScale.Parent = button

-- Ventana
local window = Instance.new("Frame")
window.Size = UDim2.fromOffset(460, 330)
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.BackgroundColor3 = Color3.new(1, 1, 1)
window.Visible = false
window.ZIndex = 5
window:GetPropertyChangedSignal("Visible"):Connect(function()
	gui.DisplayOrder = window.Visible and 4 or 1 -- también por encima de otros scripts
end)
gradient(window, Color3.fromRGB(52, 52, 70), DARK)
decorate(window, 18)
window.Parent = gui
local windowScale = Instance.new("UIScale")
windowScale.Parent = window
label(window, "📜 MISIONES DE HOY", {
	Size = UDim2.new(1, -90, 0, 36),
	Position = UDim2.fromOffset(20, 12),
	Font = TITLE_FONT,
	TextColor3 = GOLD,
	TextXAlignment = Enum.TextXAlignment.Left,
})
local resetLabel = label(window, "", {
	Size = UDim2.new(1, -40, 0, 16),
	Position = UDim2.new(0, 20, 1, -28),
	Font = Enum.Font.Gotham,
	TextColor3 = Color3.fromRGB(170, 170, 185),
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

local rows = {}
for i = 1, 3 do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -40, 0, 76)
	row.Position = UDim2.fromOffset(20, 56 + (i - 1) * 84)
	row.BackgroundColor3 = Color3.fromRGB(36, 36, 48)
	decorate(row, 10)
	row.Parent = window
	local text = label(row, "", {
		Size = UDim2.new(1, -130, 0, 24),
		Position = UDim2.fromOffset(12, 8),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local reward = label(row, "", {
		Size = UDim2.new(0, 110, 0, 22),
		Position = UDim2.new(1, -120, 0, 9),
		TextColor3 = Color3.fromRGB(140, 255, 140),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local back = Instance.new("Frame")
	back.Size = UDim2.new(1, -24, 0, 22)
	back.Position = UDim2.fromOffset(12, 44)
	back.BackgroundColor3 = Color3.fromRGB(60, 60, 72)
	back.Parent = row
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = back
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.Parent = back
	local fillGradient = gradient(fill, GOLD, GOLD:Lerp(Color3.new(0, 0, 0), 0.35))
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(1, 0)
	c2.Parent = fill
	local count = label(back, "", { Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	rows[i] = { frame = row, text = text, reward = reward, fill = fill, fillGradient = fillGradient, count = count }
end

local lastDone = -1
local lastTotal = -1
local function refresh()
	local ok, quests = pcall(function()
		return HttpService:JSONDecode(player:GetAttribute("Quests") or "[]")
	end)
	if not ok or type(quests) ~= "table" then
		return
	end
	local done, total = 0, 0
	for i, row in ipairs(rows) do
		local q = quests[i]
		row.frame.Visible = q ~= nil
		if q then
			total += q.progress / q.goal
			row.text.Text = (q.done and "✅ " or "") .. q.text
			row.reward.Text = "+" .. Config.FormatMoney(q.reward) .. " $"
			row.count.Text = q.done and "¡HECHA!" or (q.progress .. " / " .. q.goal)
			row.fill.Size = UDim2.fromScale(math.clamp(q.progress / q.goal, 0, 1), 1)
			local color = q.done and GREEN or GOLD
			row.fillGradient.Color = ColorSequence.new(color, color:Lerp(Color3.new(0, 0, 0), 0.35))
			if q.done then
				done += 1
			end
		end
	end
	buttonText.Text = #quests > 0 and done == #quests and "¡HECHAS!" or "MISIONES"
	-- Saltito del botón cuando algo avanza (no la primera vez)
	if lastTotal >= 0 and (total > lastTotal + 0.001 or done ~= lastDone) then
		buttonScale.Scale = 1.12
		TweenService:Create(buttonScale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
	lastDone, lastTotal = done, total
end
player:GetAttributeChangedSignal("Quests"):Connect(refresh)
refresh()

button.Activated:Connect(function()
	window.Visible = not window.Visible
	if window.Visible then
		player:SetAttribute("Ventana", "misiones")
		refresh()
		windowScale.Scale = 0.7
		TweenService:Create(windowScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end)

player:GetAttributeChangedSignal("Ventana"):Connect(function()
	if player:GetAttribute("Ventana") ~= "misiones" then
		window.Visible = false
	end
end)

-- Cuenta atrás hasta las misiones nuevas
task.spawn(function()
	while true do
		if window.Visible then
			local left = math.max(0, (player:GetAttribute("QuestsReset") or 0) - os.time())
			resetLabel.Text = string.format("Misiones nuevas en %d h %02d min", math.floor(left / 3600), math.floor(left / 60) % 60)
		end
		task.wait(1)
	end
end)
