--[[
	Welcome (cliente): la bienvenida de los jugadores nuevos.
	La cámara da vueltas a su obra con 3 pasos cortos por delante. Al pulsar el
	botón, aparece en su obra con el mazo en la mano, listo para golpear.
	Quien ya ha jugado (Config.IsNewcomer = no) ve la presentación de su contrato.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- La parcela llega cuando el servidor ya ha cargado los datos del jugador
while typeof(player:GetAttribute("PlotCenter")) ~= "Vector3" do
	player:GetAttributeChangedSignal("PlotCenter"):Wait()
end
if not Config.IsNewcomer(player) then
	return
end

local center: Vector3 = player:GetAttribute("PlotCenter")
local camera = workspace.CurrentCamera
local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresBienvenida"
gui.DisplayOrder = 20
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false

-- Oscurece los bordes para que se lean las letras y se siga viendo la ciudad
local shade = Instance.new("Frame")
shade.Size = UDim2.fromScale(1, 1)
shade.BackgroundColor3 = Color3.fromRGB(12, 14, 24)
shade.BorderSizePixel = 0
shade.Parent = gui
local shadeGradient = Instance.new("UIGradient")
shadeGradient.Rotation = 90
shadeGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.35),
	NumberSequenceKeypoint.new(0.35, 0.85),
	NumberSequenceKeypoint.new(1, 0.15),
})
shadeGradient.Parent = shade

local content = Instance.new("Frame")
content.Size = UDim2.fromOffset(900, 560)
content.AnchorPoint = Vector2.new(0.5, 0.5)
content.Position = UDim2.fromScale(0.5, 0.52)
content.BackgroundTransparency = 1
content.Parent = gui
local fit = Instance.new("UIScale")
fit.Parent = content
local function fitScreen()
	local size = camera.ViewportSize
	fit.Scale = math.clamp(math.min(size.X / 960, size.Y / 620), 0.4, 1.3)
end
fitScreen()
local sizeConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScreen)

local title = Ui.text(content, "DEMOLEDORES", {
	Size = UDim2.fromOffset(760, 116),
	Position = UDim2.fromOffset(70, -6),
	Font = Ui.TITLE,
	TextColor3 = Ui.Colors.yellow,
	Rotation = -2,
})
title:FindFirstChildOfClass("UIStroke").Thickness = 7
Ui.text(content, "¡Tira edificios y hazte rico!", { Size = UDim2.fromOffset(600, 34), Position = UDim2.fromOffset(150, 114) })

local STEPS = {
	{ icon = "mazo", title = "GOLPEA", text = Ui.isTouch and "Toca tu edificio con el mazo" or "Haz clic en tu edificio con el mazo", color = Ui.Colors.orange },
	{ icon = "moneda", title = "GANA", text = "Cada bloque que rompes da dinero", color = Ui.Colors.green },
	{ icon = "tienda", title = "MEJORA", text = "Compra mazos más fuertes en la tienda", color = Ui.Colors.blue },
}
for i, step in ipairs(STEPS) do
	local card = Ui.panel(content, step.color, 22, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(270, 216),
		Position = UDim2.fromOffset(450 + (i - 2) * 295, 312),
	})
	Ui.outline(card, 5)
	Ui.icon(card, step.icon, { Size = UDim2.fromOffset(120, 120), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -22) }, true)
	local name = Ui.text(card, i .. ". " .. step.title, { Size = UDim2.new(1, -20, 0, 42), Position = UDim2.fromOffset(10, 98), Font = Ui.TITLE })
	name:FindFirstChildOfClass("UIStroke").Thickness = 3
	Ui.text(card, step.text, { Size = UDim2.new(1, -28, 0, 54), Position = UDim2.fromOffset(14, 146), TextWrapped = true })
	-- Entran de una en una
	local pop = Ui.new("UIScale", card, { Scale = 0 })
	TweenService:Create(pop, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0.3 + i * 0.25), { Scale = 1 }):Play()
end

local start = Ui.button(content, "¡A DEMOLER!", Ui.Colors.green, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(390, 90),
	Position = UDim2.fromOffset(450, 496),
})
start.label:FindFirstChildOfClass("UIStroke").Thickness = 4
local button = start.button
local beat = Ui.new("UIScale", button)
TweenService:Create(beat, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.07 }):Play()
gui.Parent = playerGui

-- Mientras tanto, nada más en la pantalla
local hiddenGuis = {}
for _, name in ipairs({ "DemoledoresHud", "DemoledoresProgreso", "DemoledoresMenu", "DemoledoresEfectos", "DemoledoresAvisos", "DemoledoresBarra" }) do
	task.spawn(function()
		local other = playerGui:WaitForChild(name, 20)
		if other and gui.Parent then
			other.Enabled = false
			table.insert(hiddenGuis, other)
		end
	end)
end
local function setBackpack(enabled: boolean)
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, enabled)
end
setBackpack(false)
if UserInputService.GamepadEnabled then
	GuiService.SelectedObject = button
end

-- La cámara gira despacio alrededor de su obra, por el lado de la entrada
local front = center.Z < 0 and 0 or math.pi
local startedAt = os.clock()
local orbit = RunService.RenderStepped:Connect(function()
	camera.CameraType = Enum.CameraType.Scriptable
	local angle = front + math.sin((os.clock() - startedAt) * 0.25) * 0.7
	local eye = center + Vector3.new(math.sin(angle) * 34, 15, math.cos(angle) * 34)
	camera.CFrame = CFrame.lookAt(eye, center + Vector3.new(0, 5, 0))
end)

local function equipHammer()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or character:FindFirstChildOfClass("Tool") then
		return
	end
	for _, tool in ipairs(player.Backpack:GetChildren()) do
		local cfg = tool:IsA("Tool") and Config.GetTool(tool:GetAttribute("ToolId"))
		if cfg and cfg.kind == "hammer" then
			humanoid:EquipTool(tool)
			return
		end
	end
end

local started = false
button.Activated:Connect(function()
	if started then
		return
	end
	started = true
	-- Si se ha reiniciado con la bienvenida abierta, espera a que reaparezca
	local limit = os.clock() + 10
	local root
	repeat
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		root = humanoid and humanoid.Health > 0 and player.Character:FindFirstChild("HumanoidRootPart")
		if not root then
			task.wait(0.1)
		end
	until root or os.clock() > limit
	Remotes.Teleport:FireServer("plot")
	-- Espera a que el servidor lo haya llevado a su obra
	limit = os.clock() + 2
	repeat
		task.wait()
		root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	until (root and (root.Position - center).Magnitude < 60) or os.clock() > limit
	orbit:Disconnect()
	sizeConnection:Disconnect()
	if root then
		-- Detrás del jugador, mirando al edificio
		local away = (root.Position - center) * Vector3.new(1, 0, 1)
		local back = away.Magnitude > 0.1 and away.Unit or Vector3.zAxis
		camera.CameraSubject = root.Parent:FindFirstChildOfClass("Humanoid") -- por si ha reaparecido
		camera.CFrame = CFrame.lookAt(root.Position + back * 12 + Vector3.new(0, 6, 0), root.Position + Vector3.new(0, 2, 0))
	end
	camera.CameraType = Enum.CameraType.Custom
	gui:Destroy()
	for _, other in ipairs(hiddenGuis) do
		other.Enabled = true
	end
	equipHammer() -- la mochila de Roblox sigue escondida: la sustituye la barra propia (Hotbar)
end)
