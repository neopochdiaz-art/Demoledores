--[[
	ToolController: cuando usas un mazo (clic o toque), hace la animación
	del golpe y le dice al servidor hacia dónde has golpeado.
	El servidor es quien decide si el golpe vale.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local mouse = player:GetMouse()

-- Punto al que apuntas. mouse.Hit choca con tu propio personaje (y con lo que
-- llevas en la mano), así que lanzamos un rayo que lo atraviesa.
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
local function aimPoint(): Vector3
	local ray = mouse.UnitRay
	local ignore = { player.Character }
	for _ = 1, 6 do
		aimParams.FilterDescendantsInstances = ignore
		local result = workspace:Raycast(ray.Origin, ray.Direction * 1000, aimParams)
		if not result then
			break
		end
		-- También atraviesa lo invisible y las bolas que ya has lanzado
		if result.Instance.Name ~= "BolaDemolicion" and (result.Instance:IsA("Terrain") or result.Instance.Transparency < 0.95) then
			return result.Position
		end
		table.insert(ignore, result.Instance)
	end
	return ray.Origin + ray.Direction * 300
end

local lastSwing = {} -- lastSwing[toolId]: cada herramienta tiene su propia espera

-- Silbido del mazo al aire (cada vez un poco distinto)
local swing = Instance.new("Sound")
swing.SoundId = Config.Sounds.Swing
swing.Parent = game:GetService("SoundService")

local function playSwing(tool: Tool, lift: boolean?)
	if not lift then
		swing.Volume = 0.35 * Config.SoundVolume * (player:GetAttribute("Volumen") or 1)
		swing.PlaybackSpeed = 0.9 + math.random() * 0.25
		swing:Play()
		-- El brazo acompaña al mazo: esta etiqueta la lee el script Animate de Roblox
		local slash = Instance.new("StringValue")
		slash.Name = "toolanim"
		slash.Value = "Slash"
		slash.Parent = tool
	end
	local base = tool.Grip
	-- El mazo baja de golpe; la pesa sube hasta el hombro
	local down = if lift then base * CFrame.new(0, -1.2, 0.6) else base * CFrame.Angles(math.rad(-70), 0, 0)
	local info = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tween = TweenService:Create(tool, info, { Grip = down })
	tween:Play()
	tween.Completed:Wait()
	TweenService:Create(tool, TweenInfo.new(0.2), { Grip = base }):Play()
end

local function setupTool(tool: Instance)
	if not tool:IsA("Tool") or tool:GetAttribute("ToolId") == nil then
		return
	end
	if tool:GetAttribute("ClientReady") then
		return
	end
	tool:SetAttribute("ClientReady", true)

	tool.Activated:Connect(function()
		local cfg = Config.GetTool(tool:GetAttribute("ToolId"))
		if not cfg then
			return
		end
		local now = os.clock()
		if now - (lastSwing[cfg.id] or 0) < cfg.cooldown then
			return
		end
		lastSwing[cfg.id] = now
		Remotes.SwingTool:FireServer(aimPoint())
		task.spawn(playSwing, tool, cfg.kind == "training")
	end)
end

local function onCharacter(character: Model)
	character.ChildAdded:Connect(setupTool)
	for _, child in ipairs(character:GetChildren()) do
		setupTool(child)
	end
end

player.CharacterAdded:Connect(onCharacter)
if player.Character then
	onCharacter(player.Character)
end
