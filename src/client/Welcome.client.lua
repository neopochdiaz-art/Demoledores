--[[
	Welcome (cliente): la bienvenida de los jugadores nuevos, SIN pantalla que bloquee.
	El servidor ya lo pone delante de su primer edificio (Main.server.lua) y aquí se le
	pone el mazo en la mano y sale un aviso corto arriba: en segundos ya está rompiendo.
	Quien ya ha jugado (Config.IsNewcomer = no) ve la presentación de su contrato.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- La parcela llega cuando el servidor ya ha cargado los datos del jugador
while typeof(player:GetAttribute("PlotCenter")) ~= "Vector3" do
	player:GetAttributeChangedSignal("PlotCenter"):Wait()
end
if not Config.IsNewcomer(player) then
	return
end

-- El mazo, directamente en la mano (la mochila de Roblox la sustituye la barra propia)
local function equipHammer(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return false
	end
	if character:FindFirstChildOfClass("Tool") then
		return true
	end
	for _, tool in ipairs(player.Backpack:GetChildren()) do
		local cfg = tool:IsA("Tool") and Config.GetTool(tool:GetAttribute("ToolId"))
		if cfg and cfg.kind == "hammer" then
			humanoid:EquipTool(tool)
			return true
		end
	end
	return false
end
task.spawn(function()
	local limit = os.clock() + 15
	while not equipHammer() and os.clock() < limit do
		task.wait(0.2)
	end
end)

-- Primero, el regalo del día (Progress lo abre al entrar)
local limit = os.clock() + 15
while not player:GetAttribute("RegaloVisto") and (Ui.windowOpen() or os.clock() < limit) do
	task.wait(0.1)
end
if not Config.IsNewcomer(player) then
	return -- ya ha empezado a romper
end

-- Aviso arriba, sin tapar nada: se va solo o al ganar el primer dinero
local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresBienvenida"
gui.DisplayOrder = 5
gui.ResetOnSpawn = false
Ui.fit(gui) -- mismo tamaño y sitio que los avisos (Hud), también en el móvil
local banner = Ui.panel(gui, Ui.Colors.orange, 18, {
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromOffset(440, 84),
	Position = Ui.isTouch and UDim2.new(0.4, 190, 0, 72) or UDim2.new(0.5, 0, 0, 156),
})
Ui.outline(banner, 4)
Ui.icon(banner, "mazo", { Size = UDim2.fromOffset(68, 68), Position = UDim2.fromOffset(8, 8) }, true)
Ui.text(banner, "¡BIENVENIDO, DEMOLEDOR!", { Size = UDim2.new(1, -96, 0, 34), Position = UDim2.fromOffset(84, 8), Font = Ui.TITLE })
Ui.text(banner, Ui.isTouch and "Toca tu edificio para romperlo y ganar dinero" or "Haz clic en tu edificio para romperlo y ganar dinero", { Size = UDim2.new(1, -96, 0, 32), Position = UDim2.fromOffset(84, 44), TextWrapped = true })
local pop = Ui.new("UIScale", banner, { Scale = 0 })
TweenService:Create(pop, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
-- Móvil: en el hueco libre que mide Hud (AvisosBanda), más pequeño si no cabe
local function fitBanner()
	local band = player:GetAttribute("AvisosBanda")
	if Ui.isTouch and typeof(band) == "Vector2" then
		banner.Position = UDim2.fromOffset(band.X, 72)
		task.delay(0.45, function()
			pop.Scale = math.min(0.75, band.Y / 440)
		end)
	end
end
fitBanner()
player:GetAttributeChangedSignal("AvisosBanda"):Connect(fitBanner)
gui.Parent = playerGui
-- Con una ventana abierta o una escena (huevo, tienda...) no se pinta encima: espera
task.spawn(function()
	while gui.Parent do
		gui.Enabled = not Ui.windowOpen() and not player:GetAttribute("Cine")
		task.wait(0.1)
	end
end)
player:SetAttribute("AvisoFijo", true) -- mientras se ve, los avisos (Hud) esperan su turno

local gone = false
local function hide()
	if gone then
		return
	end
	gone = true
	player:SetAttribute("AvisoFijo", nil)
	local tween = TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 })
	tween.Completed:Once(function()
		gui:Destroy()
	end)
	tween:Play()
end
player:GetAttributeChangedSignal("Earned"):Once(function()
	task.delay(1.5, hide)
end)
task.delay(12, hide)
