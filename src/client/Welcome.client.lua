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

-- Aviso arriba, sin tapar nada: se va solo o al ganar el primer dinero
local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresBienvenida"
gui.DisplayOrder = 5
gui.ResetOnSpawn = false
local banner = Ui.panel(gui, Ui.Colors.orange, 18, {
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromOffset(460, 92),
	Position = UDim2.new(0.5, 0, 0, Ui.isTouch and 150 or 176),
})
Ui.outline(banner, 4)
Ui.icon(banner, "mazo", { Size = UDim2.fromOffset(76, 76), Position = UDim2.fromOffset(8, 8) }, true)
Ui.text(banner, "¡BIENVENIDO, DEMOLEDOR!", { Size = UDim2.new(1, -100, 0, 38), Position = UDim2.fromOffset(92, 8), Font = Ui.TITLE })
Ui.text(banner, Ui.isTouch and "Toca tu edificio para romperlo y ganar dinero" or "Haz clic en tu edificio para romperlo y ganar dinero", { Size = UDim2.new(1, -104, 0, 36), Position = UDim2.fromOffset(92, 48), TextWrapped = true })
local pop = Ui.new("UIScale", banner, { Scale = 0 })
TweenService:Create(pop, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
gui.Parent = playerGui

local gone = false
local function hide()
	if gone then
		return
	end
	gone = true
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
