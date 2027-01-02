--[[
	ToolController: cuando usas un mazo (clic o toque), hace la animación
	del golpe y le dice al servidor hacia dónde has golpeado.
	El servidor es quien decide si el golpe vale.
	También lleva el AUTO-GOLPE: si el atributo "Auto" está encendido (botón del Hud),
	golpea solo mientras apuntes o mires a tu obra.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ui"))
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

-- Da un golpe si ya ha pasado la espera de esa herramienta
local function swingTool(tool: Tool, cfg, point: Vector3)
	local now = os.clock()
	if now - (lastSwing[cfg.id] or 0) < cfg.cooldown then
		return
	end
	lastSwing[cfg.id] = now
	Remotes.SwingTool:FireServer(point)
	task.spawn(playSwing, tool, cfg.kind == "training")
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
		if Ui.windowOpen() then
			return -- un toque en una ventana no golpea el edificio de detrás
		end
		local cfg = Config.GetTool(tool:GetAttribute("ToolId"))
		if cfg then
			swingTool(tool, cfg, aimPoint())
		end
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

------------------------------------------------------------------
-- Auto-golpe
------------------------------------------------------------------

-- Punto de tu obra al alcance del mazo: donde apuntas o, si no, delante de ti
local lastNearest = 0
local nearParams = OverlapParams.new()
nearParams.FilterType = Enum.RaycastFilterType.Include
local ownParams = RaycastParams.new()
ownParams.FilterType = Enum.RaycastFilterType.Include
local function autoTarget(character: Model, range: number): Vector3?
	local head = character:FindFirstChild("Head") :: BasePart?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local center = player:GetAttribute("PlotCenter")
	local buildings = workspace:FindFirstChild("Obras")
	if not head or not root or not buildings or typeof(center) ~= "Vector3" then
		return nil
	end
	ownParams.FilterDescendantsInstances = { buildings }
	local look = root.CFrame.LookVector
	for _, direction in ipairs({ aimPoint() - head.Position, look, look - Vector3.new(0, 0.6, 0) }) do
		local hit = workspace:Raycast(head.Position, direction.Unit * range, ownParams)
		-- Lo anclado (los cimientos) no se rompe
		if hit and not hit.Instance.Anchored then
			local away = hit.Position - center
			if math.max(math.abs(away.X), math.abs(away.Z)) <= Config.Building.PlotHalfSize then
				return hit.Position
			end
		end
	end
	-- Ningún rayo toca nada (p. ej. miras por el hueco de la puerta): la pieza suelta de
	-- tu obra más cercana que esté al alcance. Como mucho dos veces por segundo
	if os.clock() - lastNearest < 0.5 then
		return nil
	end
	lastNearest = os.clock()
	local best, bestDistance = nil, range
	-- (solo lo que hay alrededor: en Obras están los edificios de todos, miles de piezas)
	nearParams.FilterDescendantsInstances = { buildings }
	for _, part in ipairs(workspace:GetPartBoundsInRadius(head.Position, range, nearParams)) do
		if not part.Anchored then
			local away = part.Position - center
			if math.max(math.abs(away.X), math.abs(away.Z)) <= Config.Building.PlotHalfSize then
				local distance = (part.Position - head.Position).Magnitude
				if distance < bestDistance then
					best, bestDistance = part, distance
				end
			end
		end
	end
	return best and best.Position
end

task.spawn(function()
	while true do
		task.wait(0.05)
		if not player:GetAttribute("Auto") then
			continue
		end
		local character = player.Character
		local tool = character and character:FindFirstChildOfClass("Tool")
		local cfg = tool and Config.GetTool(tool:GetAttribute("ToolId"))
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			cfg
			and cfg.kind == "hammer"
			and humanoid
			and humanoid.Health > 0
			and os.clock() - (lastSwing[cfg.id] or 0) >= cfg.cooldown
			and workspace.CurrentCamera.CameraType ~= Enum.CameraType.Scriptable -- en las cinemáticas, no
			and Config.HasAutoSwing(player)
		then
			local point = autoTarget(character, cfg.range)
			if point then
				swingTool(tool, cfg, point)
			end
		end
	end
end)
