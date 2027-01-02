--[[
	Construccion: levanta los edificios bloque a bloque y prepara las obras.
	Solo construye: romper, derrumbar y pagar lo hace BuildingService.

	- Building(contract, plot, theme, withChest, folder): crea el edificio en la parcela
	  y devuelve sus datos (qué hay en ellos está explicado en BuildingService).
	- Site(plot): vallas, conos, suelo y cartel de una parcela. Deja en plot.signs las
	  etiquetas del cartel; lo que pone en ellas lo escribe BuildingService.

	El aspecto (colores y materiales) sale de Estilos; las molduras, de Adornos; y los
	muebles, de Furniture.
]]

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Adornos = require(script.Parent.Adornos)
local Estilos = require(script.Parent.Estilos)
local Furniture = require(script.Parent.Furniture)

local Construccion = {}

local B = Config.Building
local M = Enum.Material
local rgb = Color3.fromRGB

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

-- Estilos de edificio: de qué están hechas las paredes (peso y física)
local STYLES = {
	ladrillo = "wall",
	acero = "steel",
	cristal = "steel",
	piedra = "stone",
	oro = "goldwall",
}

local MAX_TRIMS = 320 -- límite de adornos por edificio (rendimiento en móvil)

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

-- shell = pieza ya hecha (un muro con hueco); si no hay, se crea una Part
local function makePart(model, size: Vector3, cframe: CFrame, kind: string, color: Color3, shell: BasePart?)
	local part = shell or Instance.new("Part")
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

-- ¿La pieza b está encima o debajo de a (y no al lado)?
local function isVertical(a: BasePart, b: BasePart): boolean
	local d = b.Position - a.Position
	return math.abs(d.Y) > math.max(math.abs(d.X), math.abs(d.Z))
end

-- Crea un edificio para un contrato. theme = estilo de rebirth (o nil), withChest = con cofre,
-- folder = carpeta de Workspace donde se pone
function Construccion.Building(contract, plot, theme, withChest: boolean, folder: Instance)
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
	local wallKind = STYLES[contract.style] or "wall"
	local look = Estilos.Look(contract, theme)
	local glassColors = Estilos.Glass(theme)
	local floorColor, deckColor = theme and theme.floors or rgb(206, 198, 184), theme and theme.deck or rgb(112, 112, 116)
	local facade = look.walls[math.random(1, #look.walls)]
	local wallColor = facade[2]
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
			-- Se apunta si están una encima de otra: mientras siguen en pie no se mueven, y
			-- mirarlo en cada revisión de apoyos era lo más caro del derrumbe
			local vertical = isVertical(a, b)
			parts[a].links[b] = vertical
			parts[b].links[a] = vertical
		else
			parts[a].foundationWeld = w
		end
	end

	-- Bloque de pared. out = hacia qué lado da (local). template = muro con hueco,
	-- "Cortina" (todo cristal) o nil (macizo)
	local inset = (cell - B.WallThickness) / 2
	local facades = {} -- datos de cada bloque de pared, para ponerle adornos
	local function addWall(x, y, z, worldY, out: Vector3, isCorner: boolean, template: string?)
		if count >= B.MaxParts then
			return nil
		end
		local cf = CFrame.lookAlong(cellPos(x, z) + Vector3.new(0, worldY + B.WallHeight / 2, 0), L(out))
		local size = Vector3.new(cell, B.WallHeight, isCorner and cell or B.WallThickness)
		if not isCorner then
			cf *= CFrame.new(0, 0, -inset)
		end
		local curtain = template == "Cortina"
		local shell = template and not curtain and Adornos.Block(template) or nil
		local part = makePart(model, size, cf, curtain and "window" or wallKind, wallColor, shell)
		if curtain then
			part.Color = look.curtain[math.random(1, #look.curtain)]
			part.Transparency = 0.12
			part.Reflectance = 0.28
		else
			local paint = isCorner and look.corner or facade
			part.Material = paint[1]
			part.Color = paint[2]
			part.Reflectance = paint[1] == M.Glass and 0.28 or 0
			if shell then
				part.Name = "window" -- suena a cristal al romperse
			end
		end
		grid[key(x, y, z)] = part
		register(part, hpOf(curtain and B.WindowHealth or B.WallHealth))
		table.insert(facades, { part = part, cf = cf, x = x, z = z, out = out, corner = isCorner, template = template })
		return part
	end

	-- ¿Qué ventana toca aquí? Las ventanas van en columnas simétricas
	local function windowAt(floor, k, x, z, out: Vector3): string?
		if out.Z == -1 and floor == 0 then
			return nil -- la pared de atrás de la planta baja es maciza
		end
		if look.curtain then
			return (floor > 0 or k > 0) and "Cortina" or nil
		end
		if look.shop and floor == 0 and out.Z == 1 then
			return k == 0 and "MuroTienda" or nil
		end
		local along, size = x, contract.width
		if out.X ~= 0 then
			along, size = z, contract.depth
		end
		if math.min(along, size - 1 - along) % 2 == 1 then
			return k == 0 and "MuroBajo" or "MuroAlto"
		end
		return nil
	end

	local groundWalls = {} -- paredes de la planta baja (candidatas a bloque dorado)
	local upperWalls = {} -- paredes de otras plantas (candidatas a TNT)
	local upperCorners = {} -- esquinas de otras plantas (TNT si todo lo demás es cristal)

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
						local out = Vector3.new(x == 0 and -1 or 1, 0, 0)
						if z == 0 or z == contract.depth - 1 then
							out = Vector3.new(0, 0, z == 0 and -1 or 1)
						end
						local template = not isCorner and windowAt(floor, k, x, z, out) or nil
						local wall = addWall(x, y, z, worldY, out, isCorner, template)
						if wall then
							facades[#facades].floor = floor
							facades[#facades].k = k
							if isCorner then
								if floor > 0 then
									table.insert(upperCorners, wall)
								end
							elseif not template then
								table.insert(floor == 0 and groundWalls or upperWalls, wall)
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
					local slab = add(x, y, z, Vector3.new(cell, B.SlabHeight, cell), worldY, "slab", hpOf(B.SlabHealth))
					if slab then
						slab.Color = isRoof and deckColor or floorColor
					end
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
	local chest = nil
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
			-- Cofre de obra: en la planta baja, lejos de las paredes si hay sitio
			if withChest and floor == 0 and #free > 0 then
				local pick = math.random(1, #free)
				for i, spot in ipairs(free) do
					if not spot[3] then
						pick = i
						break
					end
				end
				local spot = table.remove(free, pick)
				local c = cellPos(spot[1], spot[2])
				local at = Vector3.new(c.X, baseY, c.Z)
				local chestModel, chestParts = Furniture.BuildChest(model, CFrame.lookAlong(at, L(Vector3.new(0, 0, 1))))
				local welds = { weld(chestParts[1], foundation) }
				for _, p in ipairs(chestParts) do
					extras[p] = { furniture = true, chest = true, welds = welds, looseSince = nil }
				end
				chest = { model = chestModel, parts = chestParts, hits = Config.Chest.Hits }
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
	local tntCandidates = #upperWalls > 0 and upperWalls or #upperCorners > 0 and upperCorners or groundWalls
	for _ = 1, math.min(contract.tnt or 0, #tntCandidates) do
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

	-- ADORNOS: cada uno se pega a un bloque y cae (o desaparece) con él
	local trims = 0
	local function trim(host: BasePart?, name: string, cframe: CFrame, color: Color3?, material: Enum.Material?)
		if host and trims < MAX_TRIMS and Adornos.Attach(host, name, cframe, color, material) then
			trims += 1
		end
	end
	local function trimBox(host: BasePart?, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?, class: string?)
		if not host or trims >= MAX_TRIMS then
			return nil
		end
		local p = Instance.new(class or "Part") :: BasePart
		p.Size = size
		p.CFrame = cframe
		p.Color = color
		p.Material = material or M.SmoothPlastic
		-- Lo que brilla, los cristales y las tiras finas no dan una sombra que se note, y son
		-- más de cien por edificio
		p.CastShadow = material ~= M.Neon and material ~= M.Glass and size.X * size.Y * size.Z > 2
		trims += 1
		return Adornos.Glue(host, p)
	end
	-- Rótulo: una tabla con texto por delante
	local function trimSign(host: BasePart?, size: Vector3, cframe: CFrame, text: string, back: Color3, front: Color3)
		local board = trimBox(host, size, cframe, back)
		if not board then
			return
		end
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		gui.Parent = board
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(0.92, 0.76)
		label.Position = UDim2.fromScale(0.04, 0.12)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = front
		label.Text = text
		label.Parent = gui
	end

	local top = contract.floors - 1
	local W, DEPTH = contract.width * cell, contract.depth * cell
	local function slabAt(floor, x, z): BasePart?
		return grid[key(x, slabY[floor], z)]
	end
	-- Bloques de suelo del borde, con su marco mirando a la calle (las esquinas, dos veces)
	local function eachEdge(floor: number, callback: (BasePart, CFrame, number, number, Vector3) -> ())
		for x = 0, contract.width - 1 do
			for z = 0, contract.depth - 1 do
				local slab = slabAt(floor, x, z)
				if slab then
					local function side(out: Vector3)
						callback(slab, CFrame.lookAlong(slab.Position, L(out)), x, z, out)
					end
					if z == contract.depth - 1 then
						side(Vector3.new(0, 0, 1))
					end
					if z == 0 then
						side(Vector3.new(0, 0, -1))
					end
					if x == 0 then
						side(Vector3.new(-1, 0, 0))
					end
					if x == contract.width - 1 then
						side(Vector3.new(1, 0, 0))
					end
				end
			end
		end
	end

	-- Puerta, escalón y rótulo
	local doorSlab = slabAt(0, doorX, contract.depth - 1)
	if doorSlab then
		local cf = CFrame.lookAlong(doorSlab.Position, L(Vector3.new(0, 0, 1)))
		trim(doorSlab, "Puerta", cf)
		if look.shop then
			trimSign(doorSlab, Vector3.new(math.min(W * 0.55, 13), 1.7, 0.3), cf * CFrame.new(0, 1, -2.45), look.shop, rgb(34, 38, 46), rgb(255, 214, 120))
		end
		local step = makePart(model, Vector3.new(5, 0.5, 1.6), cf * CFrame.new(0, 0.25 - doorSlab.Position.Y, -3.8), "slab", wallColor)
		step.Name = "Escalon"
		step.Anchored = true
		local ground = origin.Y - doorSlab.Position.Y -- altura del suelo, relativa al techo de la planta baja
		if look.canopy then
			-- Marquesina con dos pilares y dos surtidores
			local color, text = look.canopy[1], look.canopy[2]
			trimBox(doorSlab, Vector3.new(W * 0.9, 1, 7), cf * CFrame.new(0, ground + 8, -9), color, M.SmoothPlastic)
			trimBox(doorSlab, Vector3.new(W * 0.9 + 0.2, 0.25, 7.2), cf * CFrame.new(0, ground + 7.4, -9), rgb(255, 255, 255), M.Neon)
			trimSign(doorSlab, Vector3.new(6, 1, 0.2), cf * CFrame.new(0, ground + 8, -12.6), text, color, rgb(255, 255, 255))
			for _, x in ipairs({ -1, 1 }) do
				trimBox(doorSlab, Vector3.new(0.7, 7.5, 0.7), cf * CFrame.new(x * W * 0.3, ground + 3.75, -9), rgb(230, 230, 230), M.Metal)
				trimBox(doorSlab, Vector3.new(1.3, 2.6, 0.9), cf * CFrame.new(x * W * 0.15, ground + 1.3, -9), color, M.SmoothPlastic)
				trimBox(doorSlab, Vector3.new(1, 0.6, 0.95), cf * CFrame.new(x * W * 0.15, ground + 2, -9), rgb(30, 30, 34), M.Glass)
			end
		end
		if look.columns then
			-- Columnas clásicas delante de la fachada
			for x = -2, 2 do
				local column = trimBox(doorSlab, Vector3.new(wallsHeight * contract.floors + 1, 1.3, 1.3), cf * CFrame.new(x * W / 5.2, ground + (wallsHeight * contract.floors + 1) / 2, -cell / 2 - 1.3) * CFrame.Angles(0, 0, math.rad(90)), look.corner[2], M.Marble)
				if column then
					(column :: Part).Shape = Enum.PartType.Cylinder
				end
			end
		end
	end
	if look.neonSign then
		-- Letrero vertical de neón en la esquina de delante
		local host = slabAt(0, 0, contract.depth - 1)
		if host then
			local text, color = look.neonSign[1], look.neonSign[2]
			local cf = CFrame.lookAlong(host.Position, L(Vector3.new(-1, 0, 0)))
			-- Fuera de la pared (antes quedaba medio metido dentro y se leía a medias)
			local out = host.Size.X / 2
			local blade = trimBox(host, Vector3.new(0.3, 6, 1.8), cf * CFrame.new(0, 2.4, -out - 1), rgb(25, 22, 30), M.SmoothPlastic)
			if blade then
				trimBox(host, Vector3.new(0.35, 6.3, 0.15), cf * CFrame.new(0, 2.4, -out - 1.95), color, M.Neon)
				trimBox(host, Vector3.new(0.35, 0.3, 1.2), cf * CFrame.new(0, 4.2, -out - 0.3), rgb(60, 60, 66), M.Metal)
				trimBox(host, Vector3.new(0.35, 0.3, 1.2), cf * CFrame.new(0, 0.6, -out - 0.3), rgb(60, 60, 66), M.Metal)
				for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
					local gui = Instance.new("SurfaceGui")
					gui.Face = face
					gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
					gui.PixelsPerStud = 30
					gui.LightInfluence = 0
					gui.Parent = blade
					local label = Instance.new("TextLabel")
					label.Size = UDim2.fromScale(0.9, 0.94)
					label.Position = UDim2.fromScale(0.05, 0.03)
					label.BackgroundTransparency = 1
					label.Font = Enum.Font.FredokaOne
					label.TextScaled = true
					label.TextColor3 = color
					label.TextStrokeTransparency = 0.3
					label.Text = table.concat(string.split(text, ""), "\n")
					label.Parent = gui
				end
			end
		end
	end
	if look.fireEscape then
		-- Escalera de incendios en el lateral derecho: rellano en cada planta y tramos en zigzag
		local z = math.floor(contract.depth / 2)
		for floor = 0, top - 1 do
			local host = slabAt(floor, contract.width - 1, z)
			if host then
				local cf = CFrame.lookAlong(host.Position, L(Vector3.new(1, 0, 0)))
				local length = math.min(DEPTH - 2, 10)
				trimBox(host, Vector3.new(length, 0.25, 1.8), cf * CFrame.new(0, 0, -cell / 2 - 0.9), look.fireEscape, M.DiamondPlate)
				trimBox(host, Vector3.new(length, 0.15, 0.15), cf * CFrame.new(0, 1.3, -cell / 2 - 1.75), look.fireEscape, M.Metal)
				for _, x in ipairs({ -length / 2, length / 2 }) do
					trimBox(host, Vector3.new(0.15, 1.3, 0.15), cf * CFrame.new(x, 0.65, -cell / 2 - 1.75), look.fireEscape, M.Metal)
				end
				-- Tramo que baja a la planta de abajo
				local angle = math.atan2(floorHeight, length * 0.8) * (floor % 2 == 0 and 1 or -1)
				trimBox(host, Vector3.new(math.sqrt(floorHeight ^ 2 + (length * 0.8) ^ 2), 0.3, 1.2), cf * CFrame.new(0, -floorHeight / 2, -cell / 2 - 0.9) * CFrame.Angles(0, 0, angle), look.fireEscape, M.DiamondPlate)
			end
		end
	end

	-- Tejado a dos aguas: una cuña por columna y lado
	if look.roof == "tejado" then
		local run = DEPTH / 2 + 1.2
		local rise = run * 0.62
		for x = 0, contract.width - 1 do
			local first, last = x == 0, x == contract.width - 1
			local wide = cell + ((first or last) and 1 or 0)
			local shift = first and -0.5 or last and 0.5 or 0
			for _, side in ipairs({ 1, -1 }) do
				local host = slabAt(top, x, side == 1 and contract.depth - 2 or 1)
				if host then
					local base = Vector3.new(host.Position.X, host.Position.Y + 0.5, origin.Z) + L(Vector3.new(shift, 0, side * run / 2))
					local cf = CFrame.lookAlong(base + Vector3.new(0, rise / 2, 0), L(Vector3.new(0, 0, side)))
					trimBox(host, Vector3.new(wide, rise, run), cf, look.roofColor, look.roofMaterial, "WedgePart")
					if side == 1 then
						local ridge = Vector3.new(base.X, host.Position.Y + 0.5 + rise, origin.Z)
						trimBox(host, Vector3.new(wide + 0.1, 0.5, 0.9), CFrame.new(ridge), look.roofColor:Lerp(Color3.new(0, 0, 0), 0.25), look.roofMaterial)
					end
					if first or last then
						-- Triángulo de la fachada lateral
						local edge = Vector3.new(origin.X, base.Y, origin.Z)
							+ L(Vector3.new((first and -1 or 1) * (W / 2 + 1), 0, side * (run - 1.6) / 2))
						local gable = CFrame.lookAlong(edge + Vector3.new(0, (rise - 1) / 2, 0), L(Vector3.new(0, 0, side)))
						trimBox(host, Vector3.new(0.2, rise - 1, run - 1.6), gable, wallColor, facade[1], "WedgePart")
					end
				end
			end
		end
		if look.chimney then
			local host = slabAt(top, contract.width - 2, 1)
			if host then
				trim(host, "Chimenea", CFrame.new(host.Position + Vector3.new(0, rise * 0.35, 0)))
			end
		end
	else
		if look.roof == "sierra" then
			-- Dientes de sierra con claraboyas, fila a fila
			for z = 0, contract.depth - 1 do
				local host = slabAt(top, math.floor(contract.width / 2), z)
				if host then
					local base = Vector3.new(origin.X, host.Position.Y + 0.25, host.Position.Z)
					local cf = CFrame.lookAlong(base + Vector3.new(0, 1.2, 0), L(Vector3.new(0, 0, 1)))
					trimBox(host, Vector3.new(W, 2.4, cell), cf, look.trim:Lerp(rgb(120, 120, 124), 0.6), M.Metal, "WedgePart")
					local skylight = trimBox(host, Vector3.new(W - 0.4, 2.2, 0.15), cf * CFrame.new(0, 0, cell / 2 - 0.1), rgb(150, 200, 230), M.Glass)
					if skylight then
						skylight.Transparency = 0.3
					end
				end
			end
		else
			eachEdge(top, function(slab, cf)
				trim(slab, look.roof == "almenas" and "Almena" or "Antepecho", cf, look.trim)
			end)
		end
		-- Chimeneas de fábrica con humo
		for i = 1, look.stacks or 0 do
			local host = slabAt(top, i == 1 and 1 or contract.width - 2, contract.depth - 2)
			if host then
				local stack = trimBox(host, Vector3.new(16, 2.2, 2.2), CFrame.new(host.Position + Vector3.new(0, 8.3, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(150, 70, 56), M.Brick)
				if stack then
					(stack :: Part).Shape = Enum.PartType.Cylinder
					local band = trimBox(host, Vector3.new(1.2, 2.4, 2.4), CFrame.new(host.Position + Vector3.new(0, 14.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(240, 240, 240), M.SmoothPlastic)
					if band then
						(band :: Part).Shape = Enum.PartType.Cylinder
					end
					local smoke = Instance.new("ParticleEmitter")
					smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
					smoke.Color = ColorSequence.new(rgb(200, 200, 200))
					smoke.Transparency = NumberSequence.new(0.4, 1)
					smoke.Size = NumberSequence.new(2, 6)
					smoke.Lifetime = NumberRange.new(3, 5)
					smoke.Rate = 2
					smoke.Speed = NumberRange.new(3, 5)
					smoke.EmissionDirection = Enum.NormalId.Right -- el cilindro está tumbado: su +X apunta arriba
					smoke.SpreadAngle = Vector2.new(10, 10)
					smoke.Parent = stack
				end
			end
		end
		-- Aguja en la azotea con luz roja arriba
		if look.spire then
			local host = slabAt(top, math.floor(contract.width / 2), math.floor(contract.depth / 2))
			if host then
				local height = 10 + contract.floors * 2
				trimBox(host, Vector3.new(2.4, 1.2, 2.4), CFrame.new(host.Position + Vector3.new(0, 0.85, 0)), rgb(60, 62, 70), M.Metal)
				trimBox(host, Vector3.new(0.6, height, 0.6), CFrame.new(host.Position + Vector3.new(0, height / 2 + 1, 0)), look.spire, M.Metal)
				for _, k in ipairs({ 0.35, 0.65 }) do
					trimBox(host, Vector3.new(1.6, 0.3, 1.6), CFrame.new(host.Position + Vector3.new(0, height * k, 0)), look.spire, M.Metal)
				end
				local beacon = trimBox(host, Vector3.one * 0.9, CFrame.new(host.Position + Vector3.new(0, height + 1.5, 0)), rgb(255, 40, 40), M.Neon)
				if beacon then
					(beacon :: Part).Shape = Enum.PartType.Ball
					local light = Instance.new("PointLight")
					light.Color = rgb(255, 40, 40)
					light.Range = 14
					light.Parent = beacon
				end
			end
		end
		-- Aparatos de la azotea, repartidos por el centro
		local spots = {}
		for x = 1, contract.width - 2 do
			for z = 1, contract.depth - 2 do
				table.insert(spots, { x, z })
			end
		end
		for _, name in ipairs(look.top or {}) do
			if #spots > 0 then
				local spot = table.remove(spots, math.random(1, #spots))
				local host = slabAt(top, spot[1], spot[2])
				if host then
					trim(host, name, CFrame.new(host.Position))
				end
			end
		end
		-- Banderas y cúpulas en las esquinas
		for _, x in ipairs({ 0, contract.width - 1 }) do
			for _, z in ipairs({ 0, contract.depth - 1 }) do
				local host = slabAt(top, x, z)
				if host then
					local at = CFrame.new(host.Position)
					if look.domes then
						local dome = trimBox(host, Vector3.one * 4.4, at * CFrame.new(0, 2.6, 0), look.domes, M.Foil)
						if dome then
							(dome :: Part).Shape = Enum.PartType.Ball
							dome.Reflectance = 0.2
						end
					end
					if look.flags then
						trimBox(host, Vector3.new(0.25, 9, 0.25), at * CFrame.new(0, 5, 0), rgb(90, 70, 50), M.Wood)
						trimBox(host, Vector3.new(3.2, 1.9, 0.12), at * CFrame.new(1.7, 8.4, 0), look.flags, M.Fabric)
					end
				end
			end
		end
		if look.bigSign then
			local host = slabAt(top, doorX, contract.depth - 1)
			if host then
				local cf = CFrame.lookAlong(host.Position, L(Vector3.new(0, 0, 1)))
				for _, x in ipairs({ -4, 4 }) do
					trimBox(host, Vector3.new(0.35, 4, 0.35), cf * CFrame.new(x, 2.5, -0.6), rgb(50, 52, 58), M.Metal)
				end
				trimSign(host, Vector3.new(14, 4, 0.5), cf * CFrame.new(0, 5.6, -1), look.bigSign, look.signBack or rgb(150, 34, 48), look.signText or rgb(255, 236, 190))
				if look.bulbs then
					-- Bombillas alrededor del cartel, como en los cines de antes
					for i = 0, 9 do
						for _, y in ipairs({ 3.4, 7.8 }) do
							local bulb = trimBox(host, Vector3.one * 0.5, cf * CFrame.new(-6.75 + i * 1.5, y, -1.35), i % 2 == 0 and rgb(255, 236, 160) or rgb(255, 170, 70), M.Neon)
							if bulb then
								(bulb :: Part).Shape = Enum.PartType.Ball
							end
						end
					end
				end
			end
		end
	end

	-- Ventanas, jardineras, toldos, aires y neones
	for _, f in ipairs(facades) do
		local glass = glassColors[math.random(1, #glassColors)]
		local lit = look.lit and math.random() < look.lit
		local function pane(width, height, py)
			local p = trimBox(f.part, Vector3.new(width, height, 0.14), f.cf * CFrame.new(0, py, 0), lit and rgb(255, 214, 140) or glass, lit and M.Neon or M.Glass)
			if p then
				p.Transparency = lit and 0.35 or 0.2
				p.Reflectance = lit and 0 or 0.2
			end
		end
		if f.template == "MuroBajo" then
			trim(f.part, "MarcoBajo", f.cf, look.trim)
			pane(2.6, 2.2, 0.9)
			if look.flowers then
				trim(f.part, "Jardinera", f.cf)
			end
		elseif f.template == "MuroAlto" then
			trim(f.part, "MarcoAlto", f.cf, look.trim)
			pane(2.6, 2.4, -0.8)
		elseif f.template == "MuroTienda" then
			trim(f.part, "MarcoTienda", f.cf, look.trim)
			pane(3.4, 3, 0.1)
		elseif f.template == "Cortina" then
			trim(f.part, "MarcoCortina", f.cf, look.trim)
		elseif f.corner and look.neon then
			local sx, sz = f.x == 0 and -1 or 1, f.z == 0 and -1 or 1
			local at = f.part.Position + L(Vector3.new(sx, 0, sz) * (cell / 2))
			trimBox(f.part, Vector3.new(0.5, B.WallHeight + 1, 0.5), CFrame.new(at), look.neon, M.Neon)
		elseif not f.corner then
			if look.awning and f.floor == 0 and f.k == 1 and f.out.Z == 1 then
				trim(f.part, look.awning, f.cf)
			elseif look.ac and f.floor > 0 and f.k == 1 and f.out.X ~= 0 and math.random() < 0.5 then
				trim(f.part, "AirePared", f.cf)
			end
		end
	end

	-- Balcones y franjas entre plantas
	for floor = 0, top - 1 do
		eachEdge(floor, function(slab, cf, x, z, out)
			if look.band then
				trimBox(slab, Vector3.new(cell + 0.36, 0.8, 0.36), cf * CFrame.new(0, 0, -cell / 2), look.trim, theme and theme.band)
			end
			local isCorner = (x == 0 or x == contract.width - 1) and (z == 0 or z == contract.depth - 1)
			local underSign = look.shop and floor == 0 and math.abs(x - doorX) <= 1
			if look.balcony and out.Z ~= 0 and not isCorner and not underSign and windowAt(floor + 1, 0, x, z, out) then
				trim(slab, "Balcon", cf)
			end
		end)
	end
	model.PrimaryPart = foundation
	model.Parent = folder

	return {
		model = model,
		contract = contract,
		parts = parts,
		extras = extras,
		total = count,
		contributors = {},
		broken = {}, -- [jugador] = bloques que ha roto (para repartir la paga en equipo)
		completed = false,
		lastPercent = -1,
		supportDirty = false,
		fragments = 0,
		plot = plot,
		chest = chest,
	}
end

-- Decoración de la obra: conos, vallas y cartel
function Construccion.Site(plot)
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

	-- Vallas de obra a los lados y detrás (delante queda abierto)
	local function place(name: string, cframe: CFrame)
		local p = Adornos.Place(deco, name, cframe)
		if p then
			p.Anchored = true
		end
	end
	local sections = 8
	local length = half * 2 / sections
	for _, out in ipairs({ Vector3.new(-1, 0, 0), Vector3.new(1, 0, 0), Vector3.new(0, 0, -1) }) do
		local side = CFrame.lookAlong(center + L(out * half), L(out))
		for i = 0, sections - 1 do
			place("Valla", side * CFrame.new((i + 0.5) * length - half, 0.2, 0))
		end
	end

	-- Conos en la entrada
	for i = -3, 3 do
		if math.abs(i) >= 2 then
			place("Cono", CFrame.new(center + L(Vector3.new(i * 5, 0, half)) + Vector3.new(0, 0.2, 0)))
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

	-- Cartel de la obra, en la entrada. Se lee por los dos lados.
	local signFrame = CFrame.lookAlong(center + L(Vector3.new(-15, 0, half + 1)), L(Vector3.new(0, 0, 1)))
	local metal = Color3.fromRGB(52, 56, 64)
	for _, x in ipairs({ -6.6, 6.6 }) do
		anchoredPart(Vector3.new(0.6, 10.4, 0.6), signFrame * CFrame.new(x, 5.2, 0), metal, Enum.Material.Metal)
		anchoredPart(Vector3.new(1.6, 0.5, 1.6), signFrame * CFrame.new(x, 0.35, 0), metal, Enum.Material.Metal)
	end
	anchoredPart(Vector3.new(14.4, 5.4, 0.5), signFrame * CFrame.new(0, 7.6, 0), metal, Enum.Material.Metal)
	local board = anchoredPart(Vector3.new(13.8, 4.8, 0.7), signFrame * CFrame.new(0, 7.6, 0), Color3.fromRGB(26, 30, 40))
	plot.signs = {}
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.LightInfluence = 0
		gui.Parent = board

		local header = Instance.new("TextLabel")
		header.Size = UDim2.fromScale(1, 0.3)
		header.BackgroundColor3 = Color3.fromRGB(255, 196, 40)
		header.BorderSizePixel = 0
		header.Font = Enum.Font.FredokaOne
		header.TextSize = 50
		header.TextColor3 = Color3.fromRGB(30, 30, 36)
		header.Parent = gui

		local photo = Instance.new("ImageLabel")
		photo.AnchorPoint = Vector2.new(0, 0.5)
		photo.Position = UDim2.fromScale(0.03, 0.65)
		photo.Size = UDim2.fromOffset(146, 146)
		photo.BackgroundColor3 = Color3.fromRGB(70, 84, 108)
		photo.Parent = gui
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = photo
		local ring = Instance.new("UIStroke")
		ring.Color = Color3.fromRGB(255, 196, 40)
		ring.Thickness = 5
		ring.Parent = photo

		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Font = Enum.Font.FredokaOne
		name.TextScaled = true
		name.TextColor3 = Color3.new(1, 1, 1)
		name.Parent = gui
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 96
		limit.Parent = name

		table.insert(plot.signs, { header = header, photo = photo, name = name })
	end
	deco.Parent = workspace
end

return Construccion
