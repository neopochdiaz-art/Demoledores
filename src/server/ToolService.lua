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
local farWarned = {} -- farWarned[player] = os.clock() del último aviso de "acércate"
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
	local crew = BuildingService.InCrew(player) and 1 + Config.Crew.Bonus or 1 -- extra por ir en equipo
	local money = DataService.AddMoney(player, broken * blockMoney * multiplier * crew)
	Remotes.Effects:FireClient(player, "combo", combo.count, multiplier, money)

	DataService.SetBestCombo(player, combo.count)
end

-- Premio del cofre de obra: dinero o explosivos. Devuelve el texto para el jugador.
local function rewardChest(player: Player, contract): string
	local C = Config.Chest
	if math.random() < C.ItemChance then
		local item = Config.Consumables[math.random(1, #Config.Consumables)]
		local count = math.random(1, 3)
		DataService.AddItems(player, item.id, count)
		ToolService.RefreshTools(player)
		return (item.emoji or "") .. " " .. item.name .. " x" .. count
	end
	local money = DataService.AddMoney(player, math.max(C.MinMoney, contract.reward * C.MoneyShare))
	return "+" .. Config.FormatMoney(money) .. " $"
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
		-- El neón puro se ve blanco con tanta luz: más oscuro se ve de su color
		p.Color = material == Enum.Material.Neon and color:Lerp(Color3.new(0, 0, 0), 0.35) or color
		p.Material = material
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false -- el golpe lo calcula el servidor: el mazo no tiene que avisar de lo que roza
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p:SetAttribute("Offset", offset)
		table.insert(parts, p)
		return p
	end

	local handle = piece("Handle", Vector3.new(0.35, 4, 0.35), CFrame.new(), look.handle, look.handleMaterial)
	handle.Massless = false
	handle.Transparency = 1 -- lo que se ve es el mango redondo de debajo

	-- Pieza redonda: length = a lo largo de "axis" ("Y" = mango, "Z" = cabeza)
	local function round(name, length: number, diameter: number, at: Vector3, axis: string, color, material)
		local turn = axis == "Y" and CFrame.Angles(0, 0, math.rad(90)) or CFrame.Angles(0, math.rad(90), 0)
		local p = piece(name, Vector3.new(length, diameter, diameter), CFrame.new(at) * turn, color, material)
		p.Shape = Enum.PartType.Cylinder
		return p
	end

	local headSize = look.headSize
	local black = Color3.new(0, 0, 0)
	local trimColor = look.cap or look.head:Lerp(black, 0.4)
	local trimMaterial = look.cap and (look.capMaterial or look.headMaterial) or look.headMaterial
	if trimMaterial == Enum.Material.Neon or trimMaterial == Enum.Material.ForceField then
		trimMaterial = Enum.Material.SmoothPlastic -- con sombras se le nota la forma
	end
	round("Mango", 4, 0.4, Vector3.zero, "Y", look.handle, look.handleMaterial)
	round("Virola", 0.45, 0.62, Vector3.new(0, 2 - headSize.Y / 2 - 0.15, 0), "Y", trimColor, trimMaterial)
	if not look.orb then
		round("Pomo", 0.28, 0.6, Vector3.new(0, -1.95, 0), "Y", trimColor, trimMaterial)
	end
	local head = piece("Cabeza", headSize, CFrame.new(0, 2, 0), look.head, look.headMaterial)
	if look.shape == "round" then
		-- Cabeza redonda: un cilindro tumbado a lo largo del golpe
		head.Shape = Enum.PartType.Cylinder
		head.Size = Vector3.new(headSize.Z, headSize.Y, headSize.Y)
		head:SetAttribute("Offset", CFrame.new(0, 2, 0) * CFrame.Angles(0, math.rad(90), 0))
	elseif look.shape == "double" then
		-- Cabeza enorme con dos bloques que sobresalen
		for _, side in ipairs({ -1, 1 }) do
			piece(
				"Bloque",
				Vector3.new(headSize.X * 1.2, headSize.Y * 1.2, headSize.Z * 0.28),
				CFrame.new(0, 2, side * headSize.Z * 0.36),
				look.head,
				look.headMaterial
			)
		end
	end
	if look.headMaterial == Enum.Material.ForceField then
		-- El campo de fuerza casi no se ve: lleva un núcleo de color dentro
		piece("Nucleo", headSize * 0.8, CFrame.new(0, 2, 0), look.head, Enum.Material.Neon)
	end
	-- Banda en el centro de la cabeza
	local bandColor = look.ring or look.head:Lerp(black, 0.45)
	local bandMaterial = look.ring and Enum.Material.Neon or Enum.Material.Metal
	if look.shape == "round" then
		round("Aro", 0.4, headSize.Y + 0.2, Vector3.new(0, 2, 0), "Z", bandColor, bandMaterial)
	else
		piece("Aro", Vector3.new(headSize.X + 0.2, headSize.Y + 0.2, 0.4), CFrame.new(0, 2, 0), bandColor, bandMaterial)
	end
	if look.spike then
		-- Pincho en un lado de la cabeza
		local spike = piece("Pincho", Vector3.new(0.5, headSize.Y * 0.6, 1.2), CFrame.new(0, 2, -headSize.Z / 2 - 0.5) * CFrame.Angles(math.rad(-90), 0, 0), look.spike, Enum.Material.Metal)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Wedge
		mesh.Parent = spike
	end
	if look.orb then
		local orb = piece("Bola", Vector3.new(0.7, 0.7, 0.7), CFrame.new(0, -2.1, 0), look.orb, Enum.Material.Neon)
		orb.Shape = Enum.PartType.Ball
	end
	-- Placas de golpe en los dos extremos de la cabeza
	for _, side in ipairs({ -1, 1 }) do
		local at = Vector3.new(0, 2, side * (headSize.Z / 2 - 0.05))
		if look.shape == "round" then
			round("Remate", 0.35, headSize.Y * 1.22, at, "Z", trimColor, trimMaterial)
		elseif look.shape ~= "double" or look.cap then
			local grow = look.shape == "double" and 1.3 or 1.18
			piece("Remate", Vector3.new(headSize.X * grow, headSize.Y * grow, 0.35), CFrame.new(at), trimColor, trimMaterial)
		end
	end
	if look.grip then
		-- Empuñadura con dos topes
		round("Empunadura", 1.3, 0.5, Vector3.new(0, -1.15, 0), "Y", look.grip, Enum.Material.Fabric)
	end
	if look.aura then
		-- Gemas brillantes a los lados de la cabeza
		for _, side in ipairs({ -1, 1 }) do
			local gem = piece("Gema", Vector3.new(0.38, 0.38, 0.38), CFrame.new(side * (headSize.X / 2 + 0.12), 2, 0) * CFrame.Angles(0, 0, math.rad(45)), look.ring or look.glow or look.head, Enum.Material.Neon)
			gem.Shape = Enum.PartType.Block
		end
	end
	if look.grip then
		for _, y in ipairs({ -0.45, -1.8 }) do
			round("Tope", 0.1, 0.58, Vector3.new(0, y, 0), "Y", look.grip:Lerp(black, 0.4), Enum.Material.SmoothPlastic)
		end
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
		light.Brightness = 0.6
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
	if look.aura then
		-- Mazos de rebirth: halo de luz que late alrededor de la cabeza y luz más fuerte
		local color = look.rainbow and RAINBOW or ColorSequence.new(look.glow or look.head)
		local aura = Instance.new("ParticleEmitter")
		aura.Name = "Aura"
		aura.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		aura.Color = color
		aura.LightEmission = 1
		aura.LockedToPart = true
		aura.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, headSize.Y * 1.6), NumberSequenceKeypoint.new(1, 0) })
		aura.Transparency = NumberSequence.new(0.55, 1)
		aura.Lifetime = NumberRange.new(0.5, 0.8)
		aura.Rate = 6
		aura.Speed = NumberRange.new(0)
		aura.Rotation = NumberRange.new(0, 360)
		aura.RotSpeed = NumberRange.new(-90, 90)
		aura.Parent = head
		local embers = Instance.new("ParticleEmitter")
		embers.Name = "Chispas"
		embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		embers.Color = color
		embers.LightEmission = 1
		embers.Size = NumberSequence.new(0.2, 0)
		embers.Lifetime = NumberRange.new(0.6, 1.2)
		embers.Rate = 14
		embers.Speed = NumberRange.new(1, 3)
		embers.Acceleration = Vector3.new(0, 4, 0)
		embers.SpreadAngle = Vector2.new(180, 180)
		embers.Parent = head
		local light = head:FindFirstChildOfClass("PointLight")
		if light then
			light.Range = 12
			light.Brightness = 1.2
		end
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
	local tool = newTool(cfg, "Daño " .. cfg.damage .. " · Alcance " .. cfg.radius)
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
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanTouch = false
	handle.Parent = tool
	-- Tres cartuchos atados, con su mecha
	local function extra(size: Vector3, offset: CFrame, color: Color3, shape: Enum.PartType?)
		local p = Instance.new("Part")
		p.Size = size
		p.Shape = shape or Enum.PartType.Block
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = handle.CFrame * offset
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = p
		weld.Parent = p
		p.Parent = tool
	end
	local upright = CFrame.Angles(0, 0, math.rad(90))
	for i = 0, 2 do
		local angle = math.rad(i * 120)
		local at = CFrame.new(math.cos(angle) * 0.32, 0, math.sin(angle) * 0.32)
		extra(Vector3.new(1.8, 0.55, 0.55), at * upright, cfg.color, Enum.PartType.Cylinder)
		extra(Vector3.new(0.08, 0.4, 0.4), at * CFrame.new(0, 0.92, 0) * upright, Color3.fromRGB(235, 215, 180), Enum.PartType.Cylinder)
	end
	extra(Vector3.new(0.3, 1.24, 1.24), upright, Color3.fromRGB(45, 45, 50), Enum.PartType.Cylinder)
	extra(Vector3.new(0.1, 0.7, 0.1), CFrame.new(0.1, 1.2, 0) * CFrame.Angles(0, 0, math.rad(-20)), Color3.fromRGB(225, 215, 190))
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
	handle.CanTouch = false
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
			-- Anclado no necesita soldaduras (en las paredes de la tienda eran cientos)
			for _, joint in ipairs(child:GetChildren()) do
				if joint:IsA("WeldConstraint") then
					joint:Destroy()
				end
			end
			child.Parent = model
		end
	end
	tool:Destroy()
	model.PrimaryPart = handle
	return model
end

-- El mazo que lleva el jugador: el que ha elegido o, si no, el que más daño hace
function ToolService.CarriedHammer(profile)
	if profile.hammer and profile.tools[profile.hammer] then
		return Config.GetTool(profile.hammer)
	end
	local best = nil
	for _, hammer in ipairs(Config.Hammers) do
		if profile.tools[hammer.id] and (not best or hammer.damage > best.damage) then
			best = hammer
		end
	end
	return best
end

--[[
	Pone en la mochila lo que toca: su mazo, su pesa y los consumibles que tenga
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
	local hammer = ToolService.CarriedHammer(profile)
	if hammer then
		wanted[hammer.id] = hammer.name
	end
	for _, item in ipairs(Config.Consumables) do
		local count = profile.items[item.id] or 0
		if count > 0 then
			wanted[item.id] = item.name .. " x" .. count
		end
	end

	local containers = { player:FindFirstChild("StarterGear"), player:FindFirstChild("Backpack"), player.Character }
	local found = {} -- found[container][toolId] = true
	local handEmptied = false -- llevaba en la mano un mazo que ya no toca (ha comprado otro)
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
						if i == 3 then
							local old = Config.GetTool(id)
							handEmptied = handEmptied or (old ~= nil and old.kind == "hammer")
						end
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
	-- Si le hemos quitado de la mano un mazo (ha comprado otro, o ha hecho rebirth), el que
	-- toca llevar va directo a la mano: si no, se queda con las manos vacías y sin saber por qué
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if handEmptied and hammer and humanoid and containers[2] then
		for _, tool in ipairs(containers[2]:GetChildren()) do
			if tool:IsA("Tool") and tool:GetAttribute("ToolId") == hammer.id then
				humanoid:EquipTool(tool)
				break
			end
		end
	end
end

-- El bloque entero, al alcance del mazo, más cercano a la línea del clic (como mucho a 8 studs
-- de ella). Para que un clic hacia la obra siempre haga algo si queda algo al alcance.
local function nearestToLine(origin: Vector3, direction: Vector3, range: number): BasePart?
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { BuildingService.GetFolder() }
	local best, bestDistance = nil, 8
	for _, part in ipairs(workspace:GetPartBoundsInRadius(origin, range + 2, overlap)) do
		local away = part.Position - origin
		local along = away:Dot(direction)
		local distance = (away - direction * along).Magnitude
		if along > 0 and distance < bestDistance and away.Magnitude <= range + 2 and BuildingService.IsAlive(part) then
			best, bestDistance = part, distance
		end
	end
	return best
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
	local key = cfg.id
	if swings[key] and now - swings[key] < cfg.cooldown * 0.85 then
		return
	end
	swings[key] = now

	-- La Fuerza multiplica el daño de los mazos
	if cfg.damage then
		local strength = DataService.GetStatLevel(player, "Fuerza")
		cfg = table.clone(cfg)
		cfg.damage *= Config.StrengthMultiplier(strength)
		if cfg.kind == "hammer" and math.random() < Config.Crit.Chance then
			cfg.crit = true
			cfg.damage *= Config.Crit.Multiplier
		end
	end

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
	-- Los escombros, los trozos y los cimientos no se rompen: el golpe sigue hasta el primer
	-- bloque que aún se puede romper (si no, el clic de un niño en el suelo de la obra se pierde)
	if result and not cfg.explosive then
		local first, from, left = result, origin, cfg.range
		while result and not BuildingService.IsAlive(result.Instance) do
			left -= (result.Position - from).Magnitude + 0.05
			from = result.Position + direction * 0.05
			result = if left > 0 then workspace:Raycast(from, direction * left, params) else nil
		end
		result = result or first
	end
	-- Por un hueco (la puerta, una ventana) el rayo no toca nada a su alcance: un rayo
	-- "gordo" pilla el marco o la pared de al lado
	if not result and not cfg.explosive then
		local sweep = workspace:Spherecast(origin, 2, direction * cfg.range, params)
		if sweep and BuildingService.IsAlive(sweep.Instance) then
			result = sweep
		elseif workspace:Raycast(origin, direction * (cfg.range + 12), params) then
			-- Apunta a su obra, más allá del alcance (un hueco grande, o por debajo del techo
			-- hasta la pared del fondo)
			local best = nearestToLine(origin, direction, cfg.range)
			if best then
				result = { Instance = best, Position = best.Position }
			end
		end
	end
	-- Ayuda a apuntar: si da en el suelo de la obra, en un hueco o en un escombro, el golpe
	-- va al bloque entero más cercano (a unos pasos). Así cada clic hace algo.
	local hitPosition = result and result.Position
	if result and not cfg.explosive and not BuildingService.IsAlive(result.Instance) then
		local overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Include
		overlap.FilterDescendantsInstances = { BuildingService.GetFolder() }
		local best, bestDistance = nil, math.huge
		for _, part in ipairs(workspace:GetPartBoundsInRadius(result.Position, 5, overlap)) do
			if BuildingService.IsAlive(part) then
				local distance = (part.Position - result.Position).Magnitude
				if distance < bestDistance and (part.Position - origin).Magnitude <= cfg.range + 2 then
					best, bestDistance = part, distance
				end
			end
		end
		-- (si no, el que esté a su alcance más cerca de la línea del clic: p. ej. clica en los
		-- cimientos y solo quedan las losas del techo)
		best = best or nearestToLine(origin, direction, cfg.range)
		if best then
			hitPosition = best.Position
		else
			result = nil -- no hay nada que romper cerca: cuenta como fallo (y avisa si está lejos)
		end
	end
	if not result then
		-- Ha apuntado a su obra pero está lejos: se le dice (si no, parece que no funciona)
		local far = workspace:Raycast(origin, direction * 250, params)
		local center = player:GetAttribute("PlotCenter")
		-- (la ayuda a apuntar ya ha buscado a lo largo del clic: si no hay nada, lo que
		-- queda por romper está lejos o hacia otro lado)
		if cfg.kind == "hammer" and typeof(center) == "Vector3" then
			local away = (if far then far.Position else target) - center
			if math.max(math.abs(away.X), math.abs(away.Z)) <= Config.Building.PlotHalfSize and now - (farWarned[player] or 0) > 4 then
				farWarned[player] = now
				Remotes.Notify:FireClient(player, "🚶 ¡Acércate más a tu edificio!")
			end
		end
		return
	end
	if cfg.explosive then
		if DataService.UseItem(player, cfg.id) then
			placeDynamite(player, result.Position, cfg)
			ToolService.RefreshTools(player)
		end
	else
		rewardBlocks(player, BuildingService.Damage(player, hitPosition, cfg, direction))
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
	-- Hay que estar en la tienda para comprar
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or (root.Position - Config.Shop.Position).Magnitude > 52 then
		return false, "Ve a la tienda para comprar"
	end
	if cfg.kind == "hammer" then
		if profile.tools[cfg.id] then
			return false, "Ya tienes el " .. cfg.name
		end
		if cfg.vip then
			return false, "⭐ El " .. cfg.name .. " viene con el pase VIP"
		end
		if cfg.gift then
			return false, "🎁 El " .. cfg.name .. " es gratis: juega 10 minutos y cógelo en REGALOS"
		end
		if cfg.rebirths > profile.rebirths then
			return false, "🔒 Necesitas " .. cfg.rebirths .. " rebirth" .. (cfg.rebirths == 1 and "" or "s")
		end
		local price = Config.ToolPrice(cfg, profile.rebirths)
		if not DataService.SpendMoney(player, price) then
			return false, "Te faltan " .. Config.FormatMoney(price - profile.money) .. " $ para el " .. cfg.name
		end
		-- Si es mejor que el que lleva, se lo pone
		local carried = ToolService.CarriedHammer(profile)
		if not carried or cfg.damage > carried.damage then
			profile.hammer = cfg.id
		end
		DataService.GiveTool(player, cfg.id)
		DataService.LogFunnel(player, DataService.Funnel.FirstHammer)
		ToolService.RefreshTools(player)
		return true, "🔨 ¡Has comprado el " .. cfg.name .. "!"
	end

	-- Consumible: por unidades
	count = tonumber(count) or 1
	if count ~= 1 and count ~= 5 then
		return false, "Cantidad no válida"
	end
	if (profile.items[cfg.id] or 0) + count > Config.MaxItems then
		return false, "🎒 Solo puedes llevar " .. Config.MaxItems .. " de cada explosivo"
	end
	local total = Config.ItemPrice(cfg, profile.level, profile.rebirths) * count
	if not DataService.SpendMoney(player, total) then
		return false, "Te faltan " .. Config.FormatMoney(total - profile.money) .. " $"
	end
	DataService.AddItems(player, cfg.id, count)
	ToolService.RefreshTools(player)
	return true, "💥 +" .. count .. " " .. cfg.name
end

-- Elige qué mazo lleva en la mochila (tiene que ser suyo)
function ToolService.Equip(player: Player, toolId): boolean
	local profile = DataService.Get(player)
	local cfg = type(toolId) == "string" and Config.GetTool(toolId)
	if not profile or not cfg then
		return false
	end
	if cfg.kind == "hammer" and profile.tools[cfg.id] then
		profile.hammer = cfg.id
	else
		return false
	end
	DataService.MarkChanged(player)
	ToolService.RefreshTools(player)
	return true
end

function ToolService.Start()
	local equip = Instance.new("RemoteFunction")
	equip.Name = "EquipTool"
	equip.OnServerInvoke = ToolService.Equip
	equip.Parent = Remotes
	Remotes.SwingTool.OnServerEvent:Connect(onSwing)
	BuildingService.SetRewardHandler(rewardBlocks)
	BuildingService.SetChestHandler(rewardChest)
	Remotes.BuyTool.OnServerInvoke = function(player, toolId, count)
		local ok, message = ToolService.Buy(player, toolId, count)
		if not ok then
			Remotes.Notify:FireClient(player, message) -- si sale bien, ya se ve la celebración
		end
		Remotes.Effects:FireClient(player, ok and "buy" or "nobuy", toolId)
		return ok, message
	end

	Players.PlayerRemoving:Connect(function(player)
		lastSwing[player] = nil
		farWarned[player] = nil
		combos[player] = nil
	end)
end

return ToolService
