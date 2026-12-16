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

local lastSwing = {} -- lastSwing[toolId]: cada herramienta tiene su propia espera

local function playSwing(tool: Tool, lift: boolean?)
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
		Remotes.SwingTool:FireServer(mouse.Hit.Position)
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
