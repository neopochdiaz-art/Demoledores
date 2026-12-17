--[[
	Gym (cliente): entrenar en el GIMNASIO (GymService).
	- En un puesto: panel abajo con el puesto, cuánto da cada repetición y los botones
	  LEVANTAR y SALIR. En el ordenador, también clic, E (levantar) y espacio (salir).
	  Con el AUTO encendido levanta solo.
	- Hablar con Bruno abre la pestaña PESAS del inventario.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt:GetAttribute("OpenWeights") then
		player:SetAttribute("AbrirInventario", "pesas") -- lo mira Inventory
	end
end)

local gui = Ui.new("ScreenGui", player.PlayerGui, { Name = "DemoledoresGimnasio", ResetOnSpawn = false, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
Ui.fit(gui)
local panel = Ui.panel(gui, Ui.Colors.red, 18, { Size = UDim2.fromOffset(420, 150), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24) })
Ui.outline(panel, 4)
Ui.icon(panel, "pesa", { Size = UDim2.fromOffset(84, 84), Position = UDim2.fromOffset(-20, -30), Rotation = -10, ZIndex = 4 }, true)
local title = Ui.text(panel, "", { Size = UDim2.new(1, -90, 0, 30), Position = UDim2.fromOffset(70, 8), Font = Ui.TITLE })
local info = Ui.text(panel, "", { Size = UDim2.new(1, -90, 0, 22), Position = UDim2.fromOffset(70, 40), TextColor3 = Ui.Colors.yellow })
local repsText = Ui.text(panel, "", { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.new(0, 12, 1, -24), TextColor3 = Color3.fromRGB(255, 225, 200) })

local lastLift, reps = 0, 0
local function lift()
	if not player:GetAttribute("Puesto") or os.clock() - lastLift < Config.Gym.RepCooldown then
		return
	end
	lastLift = os.clock()
	reps += 1
	repsText.Text = Ui.isTouch and "Repeticiones: " .. reps or "Repeticiones: " .. reps .. "   ·   Clic o E: levantar   ·   Espacio: salir"
	Remotes:WaitForChild("GymLift"):FireServer()
end
local function leave()
	if player:GetAttribute("Puesto") then
		Remotes:WaitForChild("GymLeave"):FireServer()
	end
end

local liftButton = Ui.button(panel, "¡LEVANTAR!", Ui.Colors.green, { Size = UDim2.new(0.62, -16, 0, 52), Position = UDim2.new(0, 12, 0, 68) }, lift)
local pop = Ui.new("UIScale", liftButton.button)
liftButton.button.Activated:Connect(function()
	pop.Scale = 0.88
	TweenService:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end)
Ui.button(panel, "SALIR", Ui.Colors.dark, { Size = UDim2.new(0.38, -12, 0, 52), Position = UDim2.new(0.62, 0, 0, 68) }, leave)

local function refresh()
	local name = player:GetAttribute("Puesto")
	gui.Enabled = name ~= nil
	if name then
		reps = 0
		local weight = Config.GetTool(player:GetAttribute("PesaPuesta") or "")
		local mult = player:GetAttribute("PuestoMult") or 1
		title.Text = name
		info.Text = "x" .. mult .. " puesto  ·  x" .. (weight and weight.xp or 1) .. " " .. (weight and weight.name or "")
		repsText.Text = Ui.isTouch and "Pulsa LEVANTAR" or "Clic o E: levantar   ·   Espacio: salir"
	end
end
player:GetAttributeChangedSignal("Puesto"):Connect(refresh)
player:GetAttributeChangedSignal("PesaPuesta"):Connect(refresh)
refresh()

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not player:GetAttribute("Puesto") then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.E then
		lift()
	end
end)
UserInputService.JumpRequest:Connect(leave)

-- Con el AUTO encendido (y desbloqueado), levanta solo
task.spawn(function()
	while true do
		task.wait(Config.Gym.RepCooldown + 0.02)
		if player:GetAttribute("Puesto") and player:GetAttribute("Auto") and Config.HasAutoSwing(player) then
			lift()
		end
	end
end)
