--[[
	BuildingService: construye los edificios bloque a bloque, los rompe,
	calcula cuánto se ha demolido, paga el contrato y limpia los escombros.

	Cómo funciona la física:
	- Cada bloque es una Part NO anclada, unida a sus vecinos con WeldConstraint.
	- La fila de abajo está unida a unos cimientos anclados.
	- Al golpear, los bloques pierden vida. Con vida 0 se sueltan, se parten en
	  trozos y salen volando.
	- Apoyo estructural: un bloque necesita un camino hasta los cimientos con
	  pocos pasos en horizontal (voladizo máximo). Si no, se suelta. Así los
	  edificios se derrumban en cascada en vez de colgar de un solo bloque.
	- Un trozo que cae rápido rompe lo que golpea (y se rompe él).
	- Dentro hay escaleras, tabiques (habitaciones) y muebles soldados al suelo:
	  caen con su planta y salen volando al golpearlos.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local Furniture = require(script.Parent.Furniture)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local BuildingService = {}

local B = Config.Building
local D = Config.Demolition
local P = Config.Physics

local WALL_COLORS = {
	Color3.fromRGB(196, 112, 82), -- ladrillo
	Color3.fromRGB(214, 200, 170), -- beige
	Color3.fromRGB(160, 170, 180), -- gris
	Color3.fromRGB(120, 150, 110), -- verde
}

local INTERIOR_COLORS = {
	Color3.fromRGB(240, 230, 200),
	Color3.fromRGB(200, 225, 240),
	Color3.fromRGB(240, 210, 210),
	Color3.fromRGB(215, 240, 205),
}

-- Densidad, fricción y rebote de cada material
local PHYSICS = {
	wall = PhysicalProperties.new(1.9, 0.8, 0.05),
	slab = PhysicalProperties.new(2.4, 0.8, 0.02),
	window = PhysicalProperties.new(1.2, 0.4, 0.1),
	steel = PhysicalProperties.new(4, 0.6, 0.05),
	stone = PhysicalProperties.new(2.7, 0.8, 0.02),
	goldwall = PhysicalProperties.new(5, 0.6, 0.05),
	stair = PhysicalProperties.new(0.8, 0.6, 0.1),
	partition = PhysicalProperties.new(0.9, 0.6, 0.05),
}

-- Carpeta de las obras en Workspace
local plotFolder: Folder

--[[
	Parcelas: hasta 8 jugadores, cada uno con su propia obra.
	plots[i] = { index, center, flip (1 o -1: hacia dónde mira la entrada), owner, building, signText }
]]
local plots = {}
-- Qué edificio es dueño de cada pieza (para saber a quién afecta un golpe)
local partBuilding = setmetatable({}, { __mode = "k" })
-- El último edificio golpeado (para saber cuánto paga cada bloque)
local lastDamaged = nil

--[[
	"current" es el edificio con el que se está trabajando en este momento.
	Antes de tocar un edificio se pone con use(edificio).
	current = {
		model = Model,
		contract = {...},
		parts = { [Part] = { hp, maxHp, welds, links = {[vecino] = weld}, foundationWeld, looseSince, lastImpact } },
		extras = { [Part] = { furniture = bool, welds, looseSince } },  -- muebles y trozos
		total = number,
		contributors = { [Player] = true },
		lastHitter = Player,
		completed = boolean,
		lastPercent = number,
		supportDirty = boolean,
		fragments = number,
		plot = parcela,
		index = número de contrato,
		goldBonus = premio del bloque dorado,
	}
]]
local current = nil
local function use(building)
	current = building
end
-- Elige qué contrato construir (lo pone Main según el nivel de los jugadores)
local contractPicker: ((Player) -> number)? = nil

-- Estilos de edificio: tipo de pared, color y ventanas
local STYLES = {
	ladrillo = { kind = "wall" },
	acero = { kind = "steel", color = Color3.fromRGB(120, 140, 160) },
	cristal = { kind = "steel", color = Color3.fromRGB(200, 215, 230), windowChance = 0.75 },
	piedra = { kind = "stone", color = Color3.fromRGB(130, 125, 115), windowChance = 0.1 },
	oro = { kind = "goldwall", color = Color3.fromRGB(255, 200, 60), windowChance = 0.3 },
}
-- Función que paga los bloques rotos (la pone ToolService). Se usa para la TNT en cadena.
local rewardHandler: ((Player, number, number) -> ())? = nil
local explodeTnt -- se define más abajo

-- Aspecto de la TNT: roja con letras blancas
local function applyTnt(part: BasePart)
	part.Name = "tnt"
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(200, 30, 30)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = part
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 0.4)
		label.Position = UDim2.fromScale(0, 0.3)
		label.BackgroundColor3 = Color3.new(1, 1, 1)
		label.BorderSizePixel = 0
		label.Font = Enum.Font.LuckiestGuy
		label.TextScaled = true
		label.TextColor3 = Color3.new(0, 0, 0)
		label.Text = "TNT"
		label.Parent = gui
	end
end

-- Aspecto del bloque dorado: brilla y suelta destellos
local function applyGold(part: BasePart)
	part.Name = "gold"
	part.Material = Enum.Material.Foil
	part.Color = Color3.fromRGB(255, 200, 40)
	part.Reflectance = 0.3
	local shine = Instance.new("ParticleEmitter")
	shine.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	shine.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120))
	shine.Size = NumberSequence.new(0.5, 0)
	shine.Lifetime = NumberRange.new(0.6, 1.2)
	shine.Rate = 6
	shine.Speed = NumberRange.new(1, 3)
	shine.SpreadAngle = Vector2.new(180, 180)
	shine.Parent = part
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 210, 90)
	light.Range = 10
	light.Brightness = 1.5
	light.Parent = part
end

local function makePart(model, size: Vector3, cframe: CFrame, kind: string, color: Color3)
	local part = Instance.new("Part")
	part.Size = size
	part.CFrame = cframe
	part.Anchored = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if kind == "window" then
		part.Material = Enum.Material.Glass
		part.Color = Color3.fromRGB(170, 210, 230)
		part.Transparency = 0.45
	elseif kind == "slab" then
		part.Material = Enum.Material.Concrete
		part.Color = Color3.fromRGB(150, 150, 150)
	elseif kind == "stone" then
		part.Material = Enum.Material.Slate
		part.Color = color
	elseif kind == "goldwall" then
		part.Material = Enum.Material.Foil
		part.Color = color
		part.Reflectance = 0.15
	elseif kind == "steel" then
		part.Material = Enum.Material.DiamondPlate
		part.Color = color
	elseif kind == "stair" then
		part.Material = Enum.Material.WoodPlanks
		part.Color = Color3.fromRGB(150, 105, 70)
	elseif kind == "partition" then
		part.Material = Enum.Material.SmoothPlastic
		part.Color = color
	else
		part.Material = Enum.Material.Brick
		part.Color = color
	end
	part.CustomPhysicalProperties = PHYSICS[kind] or PHYSICS.wall
	part.Name = kind
	part.Parent = model
	return part
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
	return w
end

local function serverOwns(part: BasePart)
	pcall(function()
		part:SetNetworkOwner(nil)
	end)
end

-- Suelta un bloque: borra sus soldaduras, lo encoge un poco (para que no se
-- quede atascado entre sus vecinos) y le da un empujón con giro
local function detach(part: BasePart, push: Vector3?)
	local info = current and current.parts[part]
	if not info then
		return
	end
	if #info.welds == 0 then
		return
	end
	for _, w in ipairs(info.welds) do
		w:Destroy()
	end
	table.clear(info.welds)
	current.supportDirty = true
	part.Size *= P.DetachShrink
	serverOwns(part)
	if push then
		local mass = part.AssemblyMass
		part:ApplyImpulse(push * mass)
		local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * P.Spin
		part:ApplyAngularImpulse(spin * mass)
	end
end

-- Parte un bloque suelto en 4 trozos (en sus dos lados más largos)
local function fragment(part: BasePart, push: Vector3?)
	local building = current
	if not building or building.fragments >= P.MaxFragments then
		return
	end
	local size = part.Size
	if math.max(size.X, size.Y, size.Z) < 3 then
		return
	end
	-- Elige los dos ejes más largos
	local axes = { { "X", size.X }, { "Y", size.Y }, { "Z", size.Z } }
	table.sort(axes, function(a, b)
		return a[2] > b[2]
	end)
	local a1, a2 = axes[1][1], axes[2][1]
	local half = Vector3.new(
		(a1 == "X" or a2 == "X") and size.X / 2 or size.X,
		(a1 == "Y" or a2 == "Y") and size.Y / 2 or size.Y,
		(a1 == "Z" or a2 == "Z") and size.Z / 2 or size.Z
	)
	local velocity = part.AssemblyLinearVelocity
	local now = os.clock()
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			local offset = Vector3.zero
			if a1 == "X" then
				offset += Vector3.new(sx * half.X / 2, 0, 0)
			elseif a1 == "Y" then
				offset += Vector3.new(0, sx * half.Y / 2, 0)
			else
				offset += Vector3.new(0, 0, sx * half.Z / 2)
			end
			if a2 == "X" then
				offset += Vector3.new(sy * half.X / 2, 0, 0)
			elseif a2 == "Y" then
				offset += Vector3.new(0, sy * half.Y / 2, 0)
			else
				offset += Vector3.new(0, 0, sy * half.Z / 2)
			end
			local piece = Instance.new("Part")
			piece.Name = "trozo"
			piece.Size = half * 0.94
			piece.CFrame = part.CFrame * CFrame.new(offset)
			piece.Color = part.Color
			piece.Material = part.Material
			piece.Transparency = part.Transparency
			piece.Reflectance = part.Reflectance
			piece.CustomPhysicalProperties = part.CustomPhysicalProperties
			piece.TopSurface = Enum.SurfaceType.Smooth
			piece.BottomSurface = Enum.SurfaceType.Smooth
			piece.Parent = building.model
			serverOwns(piece)
			piece.AssemblyLinearVelocity = velocity
			local scatter = (part.CFrame:VectorToWorldSpace(offset)).Unit * P.FragmentScatter
			piece:ApplyImpulse(((push or Vector3.zero) * 0.6 + scatter) * piece.AssemblyMass)
			piece:ApplyAngularImpulse(
				Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * P.Spin * piece.AssemblyMass
			)
			building.extras[piece] = { furniture = false, looseSince = now }
			partBuilding[piece] = building
			building.fragments += 1
		end
	end
	building.parts[part] = nil
	part:Destroy()
end

-- Rompe un mueble: suelta sus piezas y las lanza
local function breakFurniture(part: BasePart, push: Vector3)
	local info = current and current.extras[part]
	if not info or not info.furniture then
		return
	end
	for _, w in ipairs(info.welds) do
		w:Destroy()
	end
	serverOwns(part)
	part:ApplyImpulse(push * 0.6 * part.AssemblyMass)
end

-- Quita vida a un bloque. Devuelve true si el bloque se ha soltado.
local function damagePart(part: BasePart, amount: number, push: Vector3?): boolean
	local info = current and current.parts[part]
	if not info or info.hp <= 0 then
		return false
	end
	info.hp -= amount
	if info.hp <= 0 then
		local name, position = part.Name, part.Position
		detach(part, push)
		if name == "tnt" then
			explodeTnt(position)
		end
		-- La TNT y el oro se quedan enteros; el resto se parte en trozos
		if name ~= "gold" then
			fragment(part, push)
		end
		return true
	end
	-- Oscurece el bloque para que se vea que está dañado
	part.Color = part.Color:Lerp(Color3.new(0.15, 0.15, 0.15), 0.35)
	return false
end

-- Polvo cuando caen escombros (limitado para no saturar la red)
local lastDustTime = 0
local function dustAt(position: Vector3, size: number)
	local now = os.clock()
	if now - lastDustTime < 0.12 then
		return
	end
	lastDustTime = now
	Remotes.Effects:FireAllClients("dust", position, size)
end

local function onImpact(part: BasePart, other: BasePart)
	local building = partBuilding[part]
	if not building or building.completed then
		return
	end
	use(building)
	if partBuilding[other] ~= building then
		other = nil -- no rompemos piezas de otra parcela
	end
	local info = current.parts[part]
	if not info then
		return
	end
	local now = os.clock()
	if now - info.lastImpact < 0.3 then
		return
	end
	local velocity = part.AssemblyLinearVelocity
	local speed = velocity.Magnitude
	if speed < D.ImpactSpeed or part:IsGrounded() then
		return
	end
	info.lastImpact = now
	-- Cuanto más rápido cae, más daño hace
	local damage = math.clamp(math.floor(speed / D.ImpactSpeed), 1, 3)
	if other then
		damagePart(other, damage, velocity * 0.2)
	end
	if current.parts[part] then
		damagePart(part, damage, nil)
	end
	dustAt(part.Position, math.clamp(speed / 30, 1, 3))
end

-- Desvanece una pieza y la borra
local function removePart(part: BasePart)
	if current then
		current.parts[part] = nil
		current.extras[part] = nil
	end
	if not part.Parent then
		return
	end
	part.CanCollide = false
	part.Anchored = true
	local tween = TweenService:Create(part, TweenInfo.new(0.6), { Transparency = 1 })
	tween.Completed:Connect(function()
		part:Destroy()
	end)
	tween:Play()
end

-- Crea un edificio para un contrato
local function build(contract, plot)
	local model = Instance.new("Model")
	model.Name = contract.name
	local origin = plot.center
	local flip = plot.flip
	-- Pasa un desplazamiento "local" (entrada hacia +Z) al mundo: en las parcelas
	-- de la otra fila todo se gira 180 grados
	local function L(v: Vector3): Vector3
		return Vector3.new(v.X * flip, v.Y, v.Z * flip)
	end
	local cell = B.CellSize
	local style = STYLES[contract.style] or STYLES.ladrillo
	local wallColor = style.color or WALL_COLORS[math.random(1, #WALL_COLORS)]
	local wallKind = style.kind
	local windowChance = style.windowChance or B.WindowChance
	local toughness = contract.toughness or 1
	local function hpOf(base: number): number
		return math.ceil(base * toughness)
	end

	-- Cimientos anclados (no se rompen)
	local foundation = Instance.new("Part")
	foundation.Name = "Cimientos"
	foundation.Anchored = true
	foundation.Size = Vector3.new(contract.width * cell + 2, 1, contract.depth * cell + 2)
	foundation.CFrame = CFrame.new(origin + Vector3.new(0, 0.5, 0))
	foundation.Material = Enum.Material.Concrete
	foundation.Color = Color3.fromRGB(90, 90, 90)
	foundation.TopSurface = Enum.SurfaceType.Smooth
	foundation.Parent = model

	local parts = {}
	local extras = {}
	local grid = {} -- grid["x,y,z"] = part
	local count = 0

	local function key(x, y, z)
		return x .. "," .. y .. "," .. z
	end

	-- Centro de una celda a ras de suelo (Y = 0)
	local function cellPos(x, z): Vector3
		return origin + L(Vector3.new((x - (contract.width - 1) / 2) * cell, 0, (z - (contract.depth - 1) / 2) * cell))
	end

	local function register(part: BasePart, hp: number)
		parts[part] = { hp = hp, maxHp = hp, welds = {}, links = {}, looseSince = nil, lastImpact = 0 }
		count += 1
	end

	local function add(x, y, z, size, worldY, kind, hp, shift: Vector3?)
		if count >= B.MaxParts then
			return nil
		end
		local pos = cellPos(x, z) + Vector3.new(0, worldY + size.Y / 2, 0) + L(shift or Vector3.zero)
		local part = makePart(model, size, CFrame.new(pos), kind, wallColor)
		grid[key(x, y, z)] = part
		register(part, hp)
		return part
	end

	-- Une dos piezas del edificio (o una pieza con los cimientos)
	local function link(a: BasePart, b: BasePart)
		local w = weld(a, b)
		table.insert(parts[a].welds, w)
		if parts[b] then
			table.insert(parts[b].welds, w)
			parts[a].links[b] = w
			parts[b].links[a] = w
		else
			parts[a].foundationWeld = w
		end
	end

	local groundWalls = {} -- paredes de la planta baja (candidatas a bloque dorado)
	local upperWalls = {} -- paredes de otras plantas (candidatas a TNT)

	-- Interior: escaleras si hay varias plantas y sitio, tabiques si es ancho
	local interior = contract.width >= 4 and contract.depth >= 4
	local hasStairs = interior and contract.floors > 1
	-- La escalera cambia de columna y de sentido en cada planta (zigzag): así
	-- tiene suelo debajo y se llega a la siguiente sin pasar por el hueco anterior
	local function stairX(floor: number): number
		return floor % 2 + 1
	end
	local function isStairCell(floor, x, z)
		return hasStairs and x == stairX(floor) and (z == 1 or z == 2)
	end
	local partitionX = contract.width >= 6 and math.floor(contract.width / 2) or nil
	local wallsHeight = B.WallHeight * B.WallBlocksPerFloor
	local floorHeight = wallsHeight + B.SlabHeight

	local worldY = 1 -- encima de los cimientos
	local y = 0
	local doorX = math.floor(contract.width / 2)
	local floorBase = {} -- altura del suelo de cada planta
	local slabY = {} -- fila de la cuadrícula del techo de cada planta
	for floor = 0, contract.floors - 1 do
		floorBase[floor] = worldY
		-- Paredes: solo el borde del edificio
		for k = 0, B.WallBlocksPerFloor - 1 do
			for x = 0, contract.width - 1 do
				for z = 0, contract.depth - 1 do
					local isEdge = x == 0 or z == 0 or x == contract.width - 1 or z == contract.depth - 1
					local isCorner = (x == 0 or x == contract.width - 1) and (z == 0 or z == contract.depth - 1)
					-- La puerta mira hacia el punto de aparición y mide 2 bloques de alto
					local isDoor = floor == 0 and k <= 1 and z == contract.depth - 1 and x == doorX
					if isEdge and not isDoor then
						local isWindow = k == B.WallBlocksPerFloor - 1
							and not isCorner
							and math.random() < windowChance
						-- Paredes finas pegadas al borde: dejan sitio dentro para las habitaciones
						local size, shift = Vector3.new(cell, B.WallHeight, cell), Vector3.zero
						local inset = (cell - B.WallThickness) / 2
						if not isCorner and (x == 0 or x == contract.width - 1) then
							size = Vector3.new(B.WallThickness, B.WallHeight, cell)
							shift = Vector3.new(x == 0 and -inset or inset, 0, 0)
						elseif not isCorner then
							size = Vector3.new(cell, B.WallHeight, B.WallThickness)
							shift = Vector3.new(0, 0, z == 0 and -inset or inset)
						end
						if isWindow then
							add(x, y, z, size, worldY, "window", hpOf(B.WindowHealth), shift)
						else
							local wall = add(x, y, z, size, worldY, wallKind, hpOf(B.WallHealth), shift)
							if wall and floor == 0 and not isCorner then
								table.insert(groundWalls, wall)
							elseif wall and not isCorner then
								table.insert(upperWalls, wall)
							end
						end
					end
				end
			end
			y += 1
			worldY += B.WallHeight
		end
		-- Techo / suelo de la siguiente planta (con hueco encima de la escalera)
		slabY[floor] = y
		local isRoof = floor == contract.floors - 1
		for x = 0, contract.width - 1 do
			for z = 0, contract.depth - 1 do
				if isRoof or not isStairCell(floor, x, z) then
					add(x, y, z, Vector3.new(cell, B.SlabHeight, cell), worldY, "slab", hpOf(B.SlabHealth))
				end
			end
		end
		y += 1
		worldY += B.SlabHeight
	end

	-- Lo que hay debajo / encima de una celda en una planta
	local function groundAt(floor, x, z): BasePart?
		if floor == 0 then
			return foundation
		end
		return grid[key(x, slabY[floor - 1], z)]
	end
	local function ceilingAt(floor, x, z): BasePart?
		return grid[key(x, slabY[floor], z)]
	end

	local furnitureParts = 0
	for floor = 0, contract.floors - 1 do
		local baseY = floorBase[floor]

		-- Escalera de 8 escalones hasta la planta de arriba
		if hasStairs and floor < contract.floors - 1 then
			local steps = 8
			local rise = floorHeight / steps
			local run = (2 * cell) / steps
			local goesBack = floor % 2 == 1 -- las plantas impares suben en sentido contrario
			local dir = goesBack and -1 or 1
			local start = cellPos(stairX(floor), goesBack and 2 or 1) - L(Vector3.new(0, 0, dir * cell / 2))
			local previous = nil
			for i = 0, steps - 1 do
				if count >= B.MaxParts then
					break
				end
				local h = rise * (i + 1)
				local flat = start + L(Vector3.new(0, 0, dir * run * (i + 0.5)))
				local pos = Vector3.new(flat.X, baseY + h / 2, flat.Z)
				local step = makePart(model, Vector3.new(cell - 0.6, h, run), CFrame.new(pos), "stair", wallColor)
				register(step, hpOf(1))
				local firstHalf = i < steps / 2
				local below = groundAt(floor, stairX(floor), firstHalf ~= goesBack and 1 or 2)
				if below then
					link(step, below)
				end
				if previous then
					link(step, previous)
				end
				previous = step
			end
		end

		-- Tabique con puerta, de pared a pared: divide la planta en dos habitaciones
		local doorZ = nil
		if partitionX and count < B.MaxParts then
			local paint = INTERIOR_COLORS[math.random(1, #INTERIOR_COLORS)]
			doorZ = math.random(3, contract.depth - 2) -- nunca delante de la escalera
			for z = 0, contract.depth - 1 do
				if z ~= doorZ and count < B.MaxParts then
					local c = cellPos(partitionX, z)
					local length, shiftZ = cell, 0
					if z == 0 or z == contract.depth - 1 then
						length = cell - B.WallThickness
						shiftZ = (z == 0 and 1 or -1) * B.WallThickness / 2
					end
					local flat = c + L(Vector3.new(-cell / 2 + 0.25, 0, shiftZ))
					local pos = Vector3.new(flat.X, baseY + wallsHeight / 2, flat.Z)
					local panel = makePart(model, Vector3.new(0.5, wallsHeight, length), CFrame.new(pos), "partition", paint)
					register(panel, hpOf(1))
					local below, above = groundAt(floor, partitionX, z), ceilingAt(floor, partitionX, z)
					if below then
						link(panel, below)
					end
					if above then
						link(panel, above)
					end
				end
			end
		end

		-- Muebles: pegados a las paredes laterales y, si no estorban, en el centro
		if interior then
			local free = {} -- { x, z, lado de la pared (-1, 1) o nil }
			for z = 1, contract.depth - 2 do
				table.insert(free, { 0, z, -1 })
				table.insert(free, { contract.width - 1, z, 1 })
			end
			-- Las columnas 1 y 2 se dejan libres cuando hay escalera
			for x = hasStairs and 3 or 1, contract.width - 2 do
				for z = 1, contract.depth - 2 do
					local blocksDoor = (x == doorX and z == contract.depth - 2) or (x == partitionX and z == doorZ)
					if not blocksDoor then
						table.insert(free, { x, z })
					end
				end
			end
			for n = 1, math.min(B.FurniturePerFloor, #free) do
				if furnitureParts >= B.MaxFurnitureParts then
					break
				end
				local spot = table.remove(free, math.random(1, #free))
				local c = cellPos(spot[1], spot[2])
				local side = spot[3]
				local place = CFrame.new(c.X, baseY, c.Z)
				if side then
					local at = place.Position + L(Vector3.new(-side * 0.9, 0, 0))
					place = CFrame.lookAt(at, at + L(Vector3.new(side, 0, 0)))
				end
				-- El primero de cada planta es una lámpara, para que no quede a oscuras
				local kind = n == 1 and "Lámpara" or nil
				local pieceParts = Furniture.BuildRandom(model, place, side ~= nil, kind)
				local welds = {}
				for _, p in ipairs(pieceParts) do
					for _, child in ipairs(p:GetChildren()) do
						if child:IsA("WeldConstraint") then
							table.insert(welds, child)
						end
					end
				end
				local ground = groundAt(floor, spot[1], spot[2])
				if ground then
					table.insert(welds, weld(pieceParts[1], ground))
				end
				for _, p in ipairs(pieceParts) do
					extras[p] = { furniture = true, welds = welds, looseSince = nil }
					furnitureParts += 1
				end
			end
		end
	end

	-- Convierte una pared de la planta baja en el bloque dorado
	if #groundWalls > 0 then
		applyGold(table.remove(groundWalls, math.random(1, #groundWalls)))
	end

	-- Bloques de TNT: al romperse explotan (¡y pueden encadenarse!)
	local tntCandidates = #upperWalls > 0 and upperWalls or groundWalls
	for _ = 1, math.min(Config.TntPerBuilding, #tntCandidates) do
		applyTnt(table.remove(tntCandidates, math.random(1, #tntCandidates)))
	end

	-- Soldaduras entre vecinos (derecha, arriba, delante) y con los cimientos
	for gridKey, part in pairs(grid) do
		local gx, gy, gz = string.match(gridKey, "(-?%d+),(-?%d+),(-?%d+)")
		gx, gy, gz = tonumber(gx), tonumber(gy), tonumber(gz)
		for _, offset in ipairs({ { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }) do
			local neighbor = grid[key(gx + offset[1], gy + offset[2], gz + offset[3])]
			if neighbor then
				link(part, neighbor)
			end
		end
		if gy == 0 then
			link(part, foundation)
		end
	end

	for part in pairs(parts) do
		part.Touched:Connect(function(other)
			onImpact(part, other)
		end)
	end

	model.PrimaryPart = foundation
	model.Parent = plotFolder

	local building = {
		model = model,
		contract = contract,
		parts = parts,
		extras = extras,
		total = count,
		contributors = {},
		completed = false,
		lastPercent = -1,
		supportDirty = false,
		fragments = 0,
		plot = plot,
	}
	for part in pairs(parts) do
		partBuilding[part] = building
	end
	for part in pairs(extras) do
		partBuilding[part] = building
	end
	return building
end

-- Jugadores que ven la barra de este edificio: el dueño y quien le ayuda
local function audience(building): { Player }
	local list = {}
	local owner = building.plot.owner
	if owner and owner.Parent == Players then
		table.insert(list, owner)
	end
	for player in pairs(building.contributors) do
		if player ~= owner and player.Parent == Players then
			table.insert(list, player)
		end
	end
	return list
end

local function broadcastProgress(percent: number)
	for _, player in ipairs(audience(current)) do
		Remotes.BuildingProgress:FireClient(player, current.contract.name, percent, current.contract.reward)
	end
end

-- Construye el siguiente edificio en una parcela (según el nivel del dueño)
local function spawnNext(plot)
	local owner = plot.owner
	if not owner or owner.Parent ~= Players then
		return
	end
	local index = contractPicker and contractPicker(owner) or 1
	index = math.clamp(index, 1, #Config.Contracts)
	use(build(Config.Contracts[index], plot))
	plot.building = current
	current.index = index
	current.goldBonus = math.floor(current.contract.reward * Config.GoldBonusShare)
	-- Cinemática de presentación del nuevo edificio (solo para el dueño)
	local contract = current.contract
	local height = contract.floors * (B.WallHeight * B.WallBlocksPerFloor + B.SlabHeight)
	Remotes.Effects:FireClient(owner, "newcontract", plot.center, contract.name, contract.reward, height)
	broadcastProgress(0)
end

-- Borra el edificio de una parcela de golpe (cuando el dueño se va)
local function clearPlot(plot)
	local building = plot.building
	plot.building = nil
	if building then
		building.completed = true
		building.model:Destroy()
	end
end

local function complete()
	current.completed = true
	local contract = current.contract
	for player in pairs(current.contributors) do
		if player.Parent == Players then
			DataService.AddMoney(player, contract.reward)
			local index = current.index
			if DataService.CompleteContract(player, index) then
				local profile = DataService.Get(player)
				local nextContract = Config.Contracts[index + 1]
				local text = "⬆️ ¡Ahora eres " .. Config.GetRank(profile.level) .. "!"
				if nextContract then
					text ..= " Nuevo contrato: " .. nextContract.name
				end
				Remotes.Notify:FireClient(player, text)
			else
				Remotes.Notify:FireClient(
					player,
					"¡Contrato completado: " .. contract.name .. "! +" .. contract.reward .. " $"
				)
			end
		end
	end

	-- ¡Derrumbe final! Todo lo que queda en pie se viene abajo
	local finished = current
	local center = finished.model.PrimaryPart.Position
	for _, player in ipairs(audience(finished)) do
		Remotes.Effects:FireClient(player, "complete", center, contract.name, contract.reward)
	end
	for part in pairs(finished.parts) do
		local outward = part.Position - center
		outward = Vector3.new(outward.X, 0, outward.Z)
		local push = (outward.Magnitude > 0.1 and outward.Unit or Vector3.zero) * math.random(10, 25)
		detach(part, push + Vector3.new(0, math.random(5, 15), 0))
	end
	for part, info in pairs(finished.extras) do
		if info.furniture then
			breakFurniture(part, Vector3.new(0, math.random(10, 20), 0))
		end
	end

	-- Limpia lo que queda y trae el siguiente edificio
	local plot = finished.plot
	task.delay(4, function()
		use(finished)
		for part in pairs(finished.parts) do
			removePart(part)
		end
		for part in pairs(finished.extras) do
			removePart(part)
		end
		task.wait(1)
		finished.model:Destroy()
		task.wait(D.NextBuildingDelay)
		-- Solo si la parcela sigue siendo del mismo dueño y no ha cambiado de edificio
		if plot.building == finished then
			spawnNext(plot)
		end
	end)
end

-- ¿La pieza b está encima o debajo de a (y no al lado)?
local function isVertical(a: BasePart, b: BasePart): boolean
	local d = b.Position - a.Position
	return math.abs(d.Y) > math.max(math.abs(d.X), math.abs(d.Z))
end

--[[
	Apoyo estructural. Recorre el edificio desde los cimientos: subir o bajar
	no cuesta, moverse en horizontal cuesta 1. Lo que esté a más de
	MaxOverhang pasos en horizontal (o no tenga camino) se suelta.
	Se suelta por tandas, así se ve el derrumbe en cascada.
]]
local function checkSupport()
	local building = current
	building.supportDirty = false
	local cost = {}
	local buckets = {}
	for c = 0, P.MaxOverhang do
		buckets[c] = {}
	end
	for part, info in pairs(building.parts) do
		if info.foundationWeld and info.foundationWeld.Parent then
			cost[part] = 0
			table.insert(buckets[0], part)
		end
	end
	for c = 0, P.MaxOverhang do
		local bucket = buckets[c]
		local i = 1
		while i <= #bucket do
			local part = bucket[i]
			i += 1
			if cost[part] == c then
				for neighbor, w in pairs(building.parts[part].links) do
					if w.Parent and building.parts[neighbor] then
						local nc = c + (isVertical(part, neighbor) and 0 or 1)
						if nc <= P.MaxOverhang and (cost[neighbor] == nil or nc < cost[neighbor]) then
							cost[neighbor] = nc
							table.insert(buckets[nc], neighbor)
						end
					end
				end
			end
		end
	end

	local unsupported = {}
	for part, info in pairs(building.parts) do
		if not cost[part] and #info.welds > 0 then
			table.insert(unsupported, part)
		end
	end
	-- Primero lo más bajo: así se ve caer de abajo arriba
	table.sort(unsupported, function(a, b)
		return a.Position.Y < b.Position.Y
	end)
	for i, part in ipairs(unsupported) do
		if i > P.CollapseBatch then
			building.supportDirty = true -- el resto en la siguiente vuelta
			break
		end
		detach(part, Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 6)
	end
end

-- Revisa qué bloques siguen en pie, limpia escombros y calcula el progreso
local function update(building)
	if not building or building.completed then
		return
	end
	use(building)
	if current.supportDirty then
		checkSupport()
	end
	local now = os.clock()
	local standing = 0
	local loose = {}
	for part, info in pairs(current.parts) do
		if part.Parent == nil then
			current.parts[part] = nil
		elseif part:IsGrounded() then
			standing += 1
		else
			if not info.looseSince then
				info.looseSince = now
				serverOwns(part)
			end
			table.insert(loose, part)
		end
	end

	-- Escombros: se borran tras un tiempo, y si hay demasiados, los más viejos primero
	table.sort(loose, function(a, b)
		return current.parts[a].looseSince < current.parts[b].looseSince
	end)
	local extra = #loose - D.MaxLooseDebris
	for i, part in ipairs(loose) do
		if i <= extra or now - current.parts[part].looseSince > D.DebrisLifetime then
			removePart(part)
		end
	end

	-- Muebles caídos y trozos: también desaparecen con el tiempo
	for part, info in pairs(current.extras) do
		if part.Parent == nil then
			current.extras[part] = nil
			if not info.furniture then
				current.fragments -= 1
			end
		elseif not info.furniture or not part:IsGrounded() then
			info.looseSince = info.looseSince or now
			local lifetime = info.furniture and D.DebrisLifetime or P.FragmentLifetime
			if now - info.looseSince > lifetime then
				if not info.furniture then
					current.fragments -= 1
				end
				removePart(part)
			end
		end
	end

	local percent = 1 - standing / current.total
	if math.abs(percent - current.lastPercent) >= 0.01 then
		current.lastPercent = percent
		broadcastProgress(percent)
	end
	if percent >= D.CompletePercent then
		complete()
	end
end

-- Golpe de una herramienta en un punto del edificio.
-- Devuelve: bloques soltados, bloques dorados soltados.
function BuildingService.Damage(player: Player, position: Vector3, tool, direction: Vector3): (number, number)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { plotFolder }
	local hits = workspace:GetPartBoundsInRadius(position, tool.radius, params)
	local broken = 0
	local gold = 0
	local glass = false
	local touchedOwn = false
	for _, part in ipairs(hits) do
		local building = partBuilding[part]
		if not building or building.completed then
			continue
		end
		-- Solo el dueño puede demoler su obra
		if building.plot.owner ~= player then
			continue
		end
		use(building)
		lastDamaged = building
		touchedOwn = true
		local push
		if tool.explosive then
			-- La explosión empuja hacia fuera desde el centro
			local away = part.Position - position
			push = ((away.Magnitude > 0.1 and away.Unit or Vector3.yAxis) + Vector3.new(0, 0.6, 0)).Unit * tool.force
		else
			-- Empuja hacia donde mira el jugador y un poco hacia arriba
			push = (direction + Vector3.new(0, 0.3, 0)).Unit * tool.force
		end
		if current.parts[part] then
			-- Solo cuenta como ayudante quien de verdad toca el edificio
			current.contributors[player] = true
			current.lastHitter = player
			local name, partPosition = part.Name, part.Position
			if damagePart(part, tool.damage, push) then
				broken += 1
				if name == "window" then
					glass = true
				elseif name == "gold" then
					gold += 1
					Remotes.Effects:FireAllClients("gold", partPosition, player.DisplayName, current.goldBonus)
				end
			end
		elseif current.extras[part] then
			breakFurniture(part, push)
		end
	end
	if touchedOwn and not tool.explosive then
		Remotes.Effects:FireAllClients("hit", position, broken, glass)
	end
	return broken, gold
end

-- Explosión de dinamita: efecto visual + daño en radio
function BuildingService.Explode(player: Player, position: Vector3, tool): (number, number)
	local explosion = Instance.new("Explosion")
	explosion.Position = position
	explosion.BlastRadius = tool.radius
	explosion.BlastPressure = 0 -- el empuje lo hacemos nosotros
	explosion.DestroyJointRadiusPercent = 0 -- no mata a los jugadores
	explosion.Parent = workspace
	Remotes.Effects:FireAllClients("explosion", position, tool.radius)
	return BuildingService.Damage(player, position, tool, Vector3.yAxis)
end

-- Decoración de la obra: conos y vallas alrededor
local function buildSite(plot)
	local deco = Instance.new("Model")
	deco.Name = "Parcela" .. plot.index
	local center = plot.center
	local half = B.PlotHalfSize
	local flip = plot.flip
	local function L(v: Vector3): Vector3
		return Vector3.new(v.X * flip, v.Y, v.Z * flip)
	end

	local function anchoredPart(size, cframe, color, material)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = size
		p.CFrame = cframe
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = deco
		return p
	end

	-- Vallas amarillas y negras a los lados y detrás (delante queda abierto)
	local fences = {
		{ Vector3.new(-half, 0, 0), Vector3.new(1, 3, half * 2) },
		{ Vector3.new(half, 0, 0), Vector3.new(1, 3, half * 2) },
		{ Vector3.new(0, 0, -half), Vector3.new(half * 2, 3, 1) },
	}
	for _, f in ipairs(fences) do
		anchoredPart(f[2], CFrame.new(center + L(f[1]) + Vector3.new(0, 1.5, 0)), Color3.fromRGB(255, 200, 40))
		-- Franja negra encima
		anchoredPart(
			Vector3.new(f[2].X, 0.5, f[2].Z),
			CFrame.new(center + L(f[1]) + Vector3.new(0, 3.25, 0)),
			Color3.fromRGB(30, 30, 30)
		)
	end

	-- Conos en la entrada
	for i = -3, 3 do
		if math.abs(i) >= 2 then
			local pos = center + L(Vector3.new(i * 5, 0, half))
			-- El cilindro de Roblox va a lo largo del eje X: lo giramos para ponerlo de pie
			local cone = anchoredPart(
				Vector3.new(2.5, 1.5, 1.5),
				CFrame.new(pos + Vector3.new(0, 1.25, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(255, 110, 20)
			)
			cone.Shape = Enum.PartType.Cylinder
			anchoredPart(Vector3.new(0.6, 0.3, 1.6), CFrame.new(pos + Vector3.new(0, 1.6, 0)), Color3.new(1, 1, 1))
		end
	end

	-- Suelo de la parcela
	local ground = anchoredPart(
		Vector3.new(half * 2, 0.2, half * 2),
		CFrame.new(center + Vector3.new(0, 0.1, 0)),
		Color3.fromRGB(150, 130, 100),
		Enum.Material.Ground
	)
	ground.CanCollide = false

	-- Cartel de la obra, en la entrada mirando hacia la plaza
	local signPos = center + L(Vector3.new(-14, 0, half + 2))
	local sign = anchoredPart(Vector3.new(14, 4, 0.5), CFrame.new(signPos + Vector3.new(0, 7, 0)), Color3.fromRGB(30, 30, 35))
	local gui = Instance.new("SurfaceGui")
	gui.Face = flip == 1 and Enum.NormalId.Back or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.Parent = sign
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.LuckiestGuy
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 200, 40)
	text.Text = "PARCELA LIBRE"
	text.Parent = gui
	plot.signText = text
	for _, x in ipairs({ -6, 6 }) do
		anchoredPart(Vector3.new(0.6, 9, 0.6), CFrame.new(signPos + L(Vector3.new(x, 4.5, -0.6))), Color3.fromRGB(80, 80, 80), Enum.Material.Metal)
	end

	deco.Parent = workspace
end

local TNT_BLAST = { damage = 3, radius = 7, force = 90, explosive = true }

-- Explosión de un bloque de TNT (con un pequeño retraso para que se vea la cadena)
explodeTnt = function(position: Vector3)
	local building = current
	local player = building and building.lastHitter
	task.delay(0.25, function()
		-- Si el edificio ya cambió, o el jugador se fue, no hacemos nada
		if not building or building.completed or building.plot.building ~= building then
			return
		end
		if not player or player.Parent ~= Players then
			return
		end
		local broken, gold = BuildingService.Explode(player, position, TNT_BLAST)
		if rewardHandler then
			rewardHandler(player, broken, gold)
		end
	end)
end

function BuildingService.SetContractPicker(picker)
	contractPicker = picker
end

-- Dinero por bloque y premio del bloque dorado del edificio actual
function BuildingService.GetEconomy(): (number, number)
	if not lastDamaged then
		return 1, 0
	end
	return lastDamaged.contract.blockMoney or 1, lastDamaged.goldBonus or 0
end

function BuildingService.SetRewardHandler(handler)
	rewardHandler = handler
end

-- ¿Es una pieza del edificio actual? (para la bola de demolición)
function BuildingService.IsBuildingPart(part: BasePart): boolean
	local building = partBuilding[part]
	return building ~= nil and not building.completed and building.parts[part] ~= nil
end

function BuildingService.GetFolder(): Folder
	return plotFolder
end

-- Da una parcela libre a un jugador y construye su primer edificio
function BuildingService.AssignPlot(player: Player)
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			return plot
		end
	end
	for _, plot in ipairs(plots) do
		if not plot.owner then
			plot.owner = player
			plot.signText.Text = "OBRA DE " .. string.upper(player.DisplayName)
			player:SetAttribute("Plot", plot.index)
			player:SetAttribute("PlotCenter", plot.center)
			spawnNext(plot)
			return plot
		end
	end
	return nil -- servidor lleno (no debería pasar: máximo 8 jugadores)
end

function BuildingService.ReleasePlot(player: Player)
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			plot.owner = nil
			plot.signText.Text = "PARCELA LIBRE"
			clearPlot(plot)
		end
	end
end

-- Posición delante de la entrada de la parcela de un jugador (para teletransportarle)
function BuildingService.GetPlotEntrance(player: Player): CFrame?
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			local position = plot.center + Vector3.new(0, 4, plot.flip * (B.PlotHalfSize + 6))
			return CFrame.lookAt(position, plot.center + Vector3.new(0, 4, 0))
		end
	end
	return nil
end

-- Para que un jugador que acaba de entrar vea la barra de su obra
function BuildingService.SendProgressTo(player: Player)
	for _, plot in ipairs(plots) do
		local building = plot.building
		if plot.owner == player and building then
			Remotes.BuildingProgress:FireClient(
				player,
				building.contract.name,
				math.max(0, building.lastPercent),
				building.contract.reward
			)
		end
	end
end

function BuildingService.Start()
	plotFolder = Instance.new("Folder")
	plotFolder.Name = "Obras"
	plotFolder.Parent = workspace

	-- Dos filas de parcelas, una a cada lado de la plaza. La entrada mira a la plaza.
	for i, position in ipairs(B.PlotPositions) do
		local plot = {
			index = i,
			center = position,
			flip = position.Z < 0 and 1 or -1,
			owner = nil,
			building = nil,
		}
		plots[i] = plot
		buildSite(plot)
	end

	task.spawn(function()
		while true do
			task.wait(D.CheckInterval)
			for _, plot in ipairs(plots) do
				local ok, err = pcall(update, plot.building)
				if not ok then
					warn("[Demoledores] Error al actualizar la parcela", plot.index, err)
				end
			end
		end
	end)
end

return BuildingService
