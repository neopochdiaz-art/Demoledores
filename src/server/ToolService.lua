--[[
	ToolService: crea las herramientas (mazos y consumibles), las da a los
	jugadores, comprueba los golpes y hace las compras.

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
	local blockMoney, goldBonus = BuildingService.GetEconomy()
	if gold and gold > 0 then
		DataService.AddMoney(player, gold * goldBonus)
	end
	DataService.AddBlocks(player, broken)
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
	local money = broken * blockMoney * multiplier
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

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 60)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 255, 120)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(80, 180, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 80, 255)),
})

--[[
	Construye las piezas de un mazo según su "look" (Config.Hammers).
	Devuelve el mango (Handle) y la lista de piezas, todas soldadas al mango.
	El mango va en vertical; la cabeza arriba.
]]
local function buildHammerParts(cfg)
	local look = cfg.look
	local parts = {}

	local function piece(name, size, offset, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = material
		p.CanCollide = false
		p.CanQuery = false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p:SetAttribute("Offset", offset)
		table.insert(parts, p)
		return p
	end

	local handle = piece("Handle", Vector3.new(0.35, 4, 0.35), CFrame.new(), look.handle, look.handleMaterial)
	handle.Massless = false
	local headSize = look.headSize
	local head = piece("Cabeza", headSize, CFrame.new(0, 2, 0), look.head, look.headMaterial)
	if look.cap then
		-- Remates en los dos extremos de la cabeza
		for _, side in ipairs({ -1, 1 }) do
			piece(
				"Remate",
				Vector3.new(headSize.X + 0.15, headSize.Y + 0.15, 0.3),
				CFrame.new(0, 2, side * (headSize.Z / 2 - 0.1)),
				look.cap,
				look.capMaterial or look.headMaterial
			)
		end
	end
	if look.grip then
		-- Empuñadura
		piece("Empunadura", Vector3.new(0.45, 1.2, 0.45), CFrame.new(0, -1.3, 0), look.grip, Enum.Material.Fabric)
	end

	-- Coloca y suelda todo al mango
	for _, p in ipairs(parts) do
		p.CFrame = handle.CFrame * p:GetAttribute("Offset")
		p:SetAttribute("Offset", nil)
		if p ~= handle then
			local w = Instance.new("WeldConstraint")
			w.Part0 = handle
			w.Part1 = p
			w.Parent = p
		end
	end

	-- Efectos de los mazos buenos
	if look.glow then
		local light = Instance.new("PointLight")
		light.Color = look.glow
		light.Range = 8
		light.Brightness = 2
		light.Parent = head
	end
	if look.sparkles then
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkles.Color = look.rainbow and RAINBOW or ColorSequence.new(look.sparkles)
		sparkles.LightEmission = 1
		sparkles.Size = NumberSequence.new(0.35, 0)
		sparkles.Lifetime = NumberRange.new(0.4, 0.9)
		sparkles.Rate = look.rainbow and 25 or 10
		sparkles.Speed = NumberRange.new(0.5, 2)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.Parent = head
	end
	if look.trail then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0, headSize.Z / 2)
		a0.Parent = head
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, 0, -headSize.Z / 2)
		a1.Parent = head
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.25
		trail.LightEmission = 1
		trail.Color = look.rainbow and RAINBOW or ColorSequence.new(look.trail)
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.Parent = head
	end
	return handle, parts
end

local function newTool(cfg, tip: string)
	local tool = Instance.new("Tool")
	tool.Name = cfg.name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = tip
	tool:SetAttribute("ToolId", cfg.id)
	return tool
end

local function createHammerTool(cfg)
	local tool = newTool(cfg, "Daño " .. cfg.damage .. " · Radio " .. cfg.radius)
	tool.Grip = CFrame.new(0, -1.4, 0)
	local _, parts = buildHammerParts(cfg)
	for _, p in ipairs(parts) do
		p.Parent = tool
	end
	return tool
end

local function createDynamiteTool(cfg)
	local tool = newTool(cfg, "¡Haz clic en el edificio para poner dinamita!")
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
	local tool = newTool(cfg, "¡Haz clic para lanzar una bola de hierro gigante!")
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
	return createHammerTool(cfg)
end

-- Modelo anclado de una herramienta, para el escaparate de la tienda
function ToolService.BuildDisplay(cfg): Model
	local model = Instance.new("Model")
	model.Name = cfg.name
	local tool = createTool(cfg)
	local handle = tool:FindFirstChild("Handle")
	for _, child in ipairs(tool:GetChildren()) do
		if child:IsA("BasePart") then
			child.Anchored = true
			child.CanCollide = false
			child.Parent = model
		end
	end
	tool:Destroy()
	model.PrimaryPart = handle
	return model
end

-- El mejor mazo que tiene el jugador (el último de la lista que tenga)
local function bestHammer(profile)
	local best = nil
	for _, hammer in ipairs(Config.Hammers) do
		if profile.tools[hammer.id] then
			best = hammer
		end
	end
	return best
end

--[[
	Pone en la mochila lo que toca: el mejor mazo y los consumibles que tenga
	(con el número de unidades en el nombre). Quita lo que sobre.
	- StarterGear: Roblox copia esto a la mochila cada vez que reaparece.
	- Backpack: para que las tenga ya, sin esperar a reaparecer.
]]
function ToolService.RefreshTools(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local wanted = {} -- [toolId] = nombre que debe tener
	local best = bestHammer(profile)
	if best then
		wanted[best.id] = best.name
	end
	for _, item in ipairs(Config.Consumables) do
		local count = profile.items[item.id] or 0
		if count > 0 then
			wanted[item.id] = item.name .. " x" .. count
		end
	end

	local containers = { player:FindFirstChild("StarterGear"), player:FindFirstChild("Backpack"), player.Character }
	local found = {} -- found[container][toolId] = true
	for i = 1, 3 do
		found[i] = {}
		local container = containers[i]
		if container then
			for _, child in ipairs(container:GetChildren()) do
				local id = child:IsA("Tool") and child:GetAttribute("ToolId")
				if id then
					if wanted[id] and not found[i][id] then
						found[i][id] = true
						child.Name = wanted[id]
					else
						child:Destroy()
					end
				end
			end
		end
	end

	-- Añade lo que falta (a la mochila solo si no lo lleva en la mano)
	for id, name in pairs(wanted) do
		local cfg = Config.GetTool(id)
		if containers[1] and not found[1][id] then
			local tool = createTool(cfg)
			tool.Name = name
			tool.Parent = containers[1]
		end
		if containers[2] and not found[2][id] and not found[3][id] then
			local tool = createTool(cfg)
			tool.Name = name
			tool.Parent = containers[2]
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
	if not cfg or not profile then
		return
	end
	if cfg.kind == "hammer" and not profile.tools[cfg.id] then
		return
	end
	if cfg.kind == "consumable" and (profile.items[cfg.id] or 0) <= 0 then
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
		if DataService.UseItem(player, cfg.id) then
			launchBall(player, origin, direction, cfg)
			ToolService.RefreshTools(player)
		end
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
		if DataService.UseItem(player, cfg.id) then
			placeDynamite(player, result.Position, cfg)
			ToolService.RefreshTools(player)
		end
	else
		rewardBlocks(player, BuildingService.Damage(player, result.Position, cfg, direction))
	end
end

-- Compra en la tienda. count = unidades (solo para consumibles).
-- Devuelve: éxito, mensaje para el jugador.
function ToolService.Buy(player: Player, toolId, count)
	if type(toolId) ~= "string" then
		return false, "Petición no válida"
	end
	local cfg = Config.GetTool(toolId)
	local profile = DataService.Get(player)
	if not cfg or not profile then
		return false, "Herramienta no encontrada"
	end
	if cfg.kind == "hammer" then
		if profile.tools[cfg.id] then
			return false, "Ya tienes el " .. cfg.name
		end
		if not DataService.SpendMoney(player, cfg.price) then
			return false, "Te faltan " .. (cfg.price - profile.money) .. " $ para el " .. cfg.name
		end
		DataService.GiveTool(player, cfg.id)
		ToolService.RefreshTools(player)
		return true, "🔨 ¡Has comprado el " .. cfg.name .. "!"
	end

	-- Consumible: por unidades
	count = tonumber(count) or 1
	if count ~= 1 and count ~= 5 then
		return false, "Cantidad no válida"
	end
	local total = cfg.price * count
	if not DataService.SpendMoney(player, total) then
		return false, "Te faltan " .. (total - profile.money) .. " $"
	end
	DataService.AddItems(player, cfg.id, count)
	ToolService.RefreshTools(player)
	return true, "💥 +" .. count .. " " .. cfg.name
end

function ToolService.Start()
	Remotes.SwingTool.OnServerEvent:Connect(onSwing)
	BuildingService.SetRewardHandler(rewardBlocks)
	Remotes.BuyTool.OnServerInvoke = ToolService.Buy

	Players.PlayerRemoving:Connect(function(player)
		lastSwing[player] = nil
		combos[player] = nil
	end)
end

return ToolService
