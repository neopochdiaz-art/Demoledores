--[[
	ToolService: crea las herramientas (mazos), las da a los jugadores,
	comprueba los golpes y gestiona la tienda.

	Seguridad: el cliente solo dice "he golpeado hacia este punto".
	El servidor comprueba que tenga la herramienta, que respete el tiempo
	entre golpes y que esté cerca, y hace él mismo el rayo (raycast).
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local BuildingService = require(script.Parent.BuildingService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local ToolService = {}

local lastSwing = {} -- lastSwing[player][toolId] = os.clock() del último uso de esa herramienta
local combos = {} -- combos[player] = { count = bloques seguidos, last = os.clock() }

-- Paga los bloques rotos con el multiplicador de combo y avisa al jugador
local function rewardBlocks(player: Player, broken: number, gold: number?)
	if broken <= 0 or player.Parent ~= Players then
		return
	end
	if gold and gold > 0 then
		DataService.AddMoney(player, gold * Config.GoldBonus)
	end
	local C = Config.Combo
	local now = os.clock()
	local combo = combos[player]
	if combo and now - combo.last <= C.Window then
		combo.count += broken
	else
		combo = { count = broken, last = now }
		combos[player] = combo
	end
	combo.last = now
	local multiplier = math.min(C.MaxMultiplier, 1 + math.floor(combo.count / C.BlocksPerLevel))
	local money = broken * C.MoneyPerBlock * multiplier
	DataService.AddMoney(player, money)
	Remotes.Effects:FireClient(player, "combo", combo.count, multiplier, money)

	-- ¿Nuevo récord de combo? Se avisa una vez por combo, a partir de 10
	if DataService.SetBestCombo(player, combo.count) and combo.count >= 10 and not combo.announced then
		combo.announced = true
		Remotes.Notify:FireClient(player, "🏆 ¡Nuevo récord de combo!")
	end
end

-- Lanza una bola de demolición de hierro con física real
local function launchBall(player: Player, origin: Vector3, direction: Vector3, cfg)
	local ball = Instance.new("Part")
	ball.Name = "BolaDemolicion"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(4, 4, 4)
	ball.Material = Enum.Material.Metal
	ball.Color = cfg.color
	ball.CustomPhysicalProperties = PhysicalProperties.new(30, 0.4, 0.1) -- muy pesada
	ball.CFrame = CFrame.new(origin + direction * 4)
	ball.CanQuery = false

	-- Estela detrás de la bola
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 1.2, 0)
	a0.Parent = ball
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -1.2, 0)
	a1.Parent = ball
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.3
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 220, 150))
	trail.Transparency = NumberSequence.new(0.3, 1)
	trail.Parent = ball

	ball.Parent = workspace
	ball:SetNetworkOwner(nil)
	ball.AssemblyLinearVelocity = direction * cfg.speed + Vector3.new(0, 8, 0)

	-- Touched llega DESPUÉS del choque, con la bola ya frenada: guardamos la
	-- velocidad que llevaba justo antes de cada paso de física
	local incoming = ball.AssemblyLinearVelocity
	local tracker = RunService.Stepped:Connect(function()
		incoming = ball.AssemblyLinearVelocity
	end)
	ball.Destroying:Connect(function()
		tracker:Disconnect()
	end)

	local lastHit = 0
	ball.Touched:Connect(function(other)
		local now = os.clock()
		if now - lastHit < 0.08 or not BuildingService.IsBuildingPart(other) then
			return
		end
		local velocity = incoming
		if velocity.Magnitude < 20 or player.Parent ~= Players then
			return
		end
		lastHit = now
		local broken, gold = BuildingService.Damage(player, ball.Position, cfg, velocity.Unit)
		rewardBlocks(player, broken, gold)
		if broken > 0 then
			-- Ha roto algo: atraviesa el hueco en vez de rebotar
			ball.AssemblyLinearVelocity = velocity * 0.75
		end
	end)
	Debris:AddItem(ball, cfg.lifetime)
end

-- Coloca una dinamita con mecha y la hace explotar
local function placeDynamite(player: Player, position: Vector3, cfg)
	local stick = Instance.new("Part")
	stick.Name = "Dinamita"
	stick.Shape = Enum.PartType.Cylinder
	stick.Size = Vector3.new(1.6, 0.7, 0.7)
	stick.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	stick.Color = cfg.color
	stick.Material = Enum.Material.SmoothPlastic
	stick.Anchored = true
	stick.CanCollide = false
	stick.CanQuery = false

	local spark = Instance.new("ParticleEmitter")
	spark.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spark.Color = ColorSequence.new(Color3.fromRGB(255, 220, 80), Color3.fromRGB(255, 80, 20))
	spark.Size = NumberSequence.new(0.4, 0)
	spark.Lifetime = NumberRange.new(0.2, 0.5)
	spark.Rate = 60
	spark.Speed = NumberRange.new(4, 8)
	spark.SpreadAngle = Vector2.new(40, 40)
	spark.Parent = stick

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 40)
	light.Range = 8
	light.Brightness = 3
	light.Parent = stick

	stick.Parent = workspace
	task.delay(cfg.fuse, function()
		stick:Destroy()
		if player.Parent == Players then
			rewardBlocks(player, BuildingService.Explode(player, position, cfg))
		end
	end)
end

-- Construye el modelo de un mazo con piezas simples
local function createDynamiteTool(cfg)
	local tool = Instance.new("Tool")
	tool.Name = cfg.name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = "¡Haz clic en el edificio para poner dinamita!"
	tool:SetAttribute("ToolId", cfg.id)
	tool.Grip = CFrame.new(0, 0, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.6, 1.6, 0.6)
	handle.Color = cfg.color
	handle.Material = Enum.Material.SmoothPlastic
	handle.CanCollide = false
	handle.Parent = tool
	return tool
end

local function createBallTool(cfg)
	local tool = Instance.new("Tool")
	tool.Name = cfg.name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = "¡Haz clic para lanzar una bola de hierro gigante!"
	tool:SetAttribute("ToolId", cfg.id)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Ball
	handle.Size = Vector3.new(1.6, 1.6, 1.6)
	handle.Material = Enum.Material.Metal
	handle.Color = cfg.color
	handle.CanCollide = false
	handle.Parent = tool
	return tool
end

local function createTool(cfg)
	if cfg.explosive then
		return createDynamiteTool(cfg)
	elseif cfg.projectile then
		return createBallTool(cfg)
	end
	local tool = Instance.new("Tool")
	tool.Name = cfg.name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = "Daño " .. cfg.damage .. " · Radio " .. cfg.radius
	tool:SetAttribute("ToolId", cfg.id)
	tool.Grip = CFrame.new(0, -1.4, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.35, 4, 0.35)
	handle.Material = Enum.Material.Wood
	handle.Color = Color3.fromRGB(110, 75, 45)
	handle.CanCollide = false
	handle.Parent = tool

	local head = Instance.new("Part")
	head.Name = "Cabeza"
	head.Size = Vector3.new(1, 1, 2)
	head.Material = Enum.Material.Metal
	head.Color = cfg.color
	head.CanCollide = false
	head.Massless = true
	head.CFrame = handle.CFrame * CFrame.new(0, 2, 0)
	head.Parent = tool

	local w = Instance.new("WeldConstraint")
	w.Part0 = handle
	w.Part1 = head
	w.Parent = handle

	return tool
end

local function containsTool(container: Instance?, toolId: string): boolean
	if not container then
		return false
	end
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("Tool") and child:GetAttribute("ToolId") == toolId then
			return true
		end
	end
	return false
end

--[[
	Da al jugador todas las herramientas que tiene compradas.
	- StarterGear: Roblox copia esto a la mochila cada vez que reaparece.
	- Backpack: para que las tenga ya, sin esperar a reaparecer.
]]
function ToolService.GiveOwnedTools(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local starterGear = player:FindFirstChild("StarterGear")
	local backpack = player:FindFirstChild("Backpack")
	for _, cfg in ipairs(Config.Tools) do
		if profile.tools[cfg.id] then
			if starterGear and not containsTool(starterGear, cfg.id) then
				createTool(cfg).Parent = starterGear
			end
			local inHand = containsTool(player.Character, cfg.id)
			if backpack and not inHand and not containsTool(backpack, cfg.id) then
				createTool(cfg).Parent = backpack
			end
		end
	end
end

local function onSwing(player: Player, target)
	-- Nunca te fíes de lo que manda el cliente: compruébalo todo
	if typeof(target) ~= "Vector3" or target ~= target then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local head = character and character:FindFirstChild("Head")
	if not humanoid or humanoid.Health <= 0 or not head then
		return
	end
	local equipped = character:FindFirstChildOfClass("Tool")
	local toolId = equipped and equipped:GetAttribute("ToolId")
	local cfg = toolId and Config.GetTool(toolId)
	local profile = DataService.Get(player)
	if not cfg or not profile or not profile.tools[cfg.id] then
		return
	end

	local now = os.clock()
	local swings = lastSwing[player]
	if not swings then
		swings = {}
		lastSwing[player] = swings
	end
	if swings[cfg.id] and now - swings[cfg.id] < cfg.cooldown * 0.85 then
		return
	end
	swings[cfg.id] = now

	local origin = head.Position
	local offset = target - origin
	local distance = offset.Magnitude
	-- Esto también descarta valores NaN o infinitos
	if not (distance >= 0.1 and distance < 1e6) then
		return
	end
	local direction = offset.Unit

	if cfg.projectile then
		launchBall(player, origin, direction, cfg)
		return
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { BuildingService.GetFolder() }
	local result = workspace:Raycast(origin, direction * cfg.range, params)
	if not result then
		return
	end
	if cfg.explosive then
		placeDynamite(player, result.Position, cfg)
	else
		rewardBlocks(player, BuildingService.Damage(player, result.Position, cfg, direction))
	end
end

local function onBuy(player: Player, toolId)
	if type(toolId) ~= "string" then
		return false, "Petición no válida"
	end
	local cfg = Config.GetTool(toolId)
	local profile = DataService.Get(player)
	if not cfg or not profile then
		return false, "Herramienta no encontrada"
	end
	if profile.tools[cfg.id] then
		return false, "Ya la tienes"
	end
	if not DataService.SpendMoney(player, cfg.price) then
		return false, "No tienes suficiente dinero"
	end
	DataService.GiveTool(player, cfg.id)
	ToolService.GiveOwnedTools(player)
	return true, "¡Has comprado " .. cfg.name .. "!"
end

function ToolService.Start()
	Remotes.SwingTool.OnServerEvent:Connect(onSwing)
	BuildingService.SetRewardHandler(rewardBlocks)
	Remotes.BuyTool.OnServerInvoke = onBuy

	Players.PlayerRemoving:Connect(function(player)
		lastSwing[player] = nil
		combos[player] = nil
	end)
end

return ToolService
