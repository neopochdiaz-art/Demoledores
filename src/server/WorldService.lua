--[[
	WorldService: el paisaje de la ciudad. Césped, playa, mar, carretera, edificios
	de fondo, árboles, plaza con fuente, grúa, faro y la luz del atardecer.

	- Los edificios, árboles, coches, etc. son modelos 3D guardados en el sitio, en
	  ReplicatedStorage.Modelos (hechos con el generador de Roblox Studio).
	- Todo está anclado y hecho con pocas piezas, para que vaya bien en móvil.
	- Lo que se mueve (coches, gente, barcos, globos, pájaros, dirigible, brazo de la
	  grúa) lo crea cada jugador en su pantalla: src/client/World.client.lua.
	- Zonas libres: las 8 parcelas (Config.Building.PlotPositions, filas de Z 47 a 103
	  y de -103 a -47), la tienda (X de 27 a 61, Z de -20 a 20) y el panel (-26, 11, -6).
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pets = require(ReplicatedStorage.Shared.Pets)

local WorldService = {}

-- La carretera es un anillo alrededor de la plaza y las parcelas. World.client.lua
-- lee estos números como atributos de workspace.Mundo, así solo se cambian aquí.
local ROAD_HALF_X = 160
local ROAD_Z_MIN = -172
local ROAD_Z_MAX = 172
local ROAD_WIDTH = 24
local CRANE = Vector3.new(128, 0, 0)
local CRANE_HEIGHT = 80
local SEA_Z = 194 -- aquí empieza la playa; más allá, el mar
local SEA_LEVEL = -3
-- Paseos de la plaza: uno delante de cada fila de obras (z = ±WALK_Z) y dos laterales.
-- Por ellos pasea la gente (World.client.lua lee estos valores del mundo).
local WALK_Z = math.abs(Config.Building.PlotPositions[1].Z) - Config.Building.PlotHalfSize - 5 -- 87
local WALK_WEST = -112
local WALK_EAST = 112

local CENTER_Z = (ROAD_Z_MIN + ROAD_Z_MAX) / 2
local ROAD_HALF_Z = (ROAD_Z_MAX - ROAD_Z_MIN) / 2

local M = Enum.Material
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- pone de pie un cilindro

local random = Random.new(7) -- semilla fija: la ciudad es siempre la misma

-- Color como en Pixar: lo que importa (tu obra, la tienda, los huevos) lleva los colores vivos,
-- y el fondo se apaga cuanto más lejos está, hacia el azul claro del aire. Así el ojo va solo.
local AIR = Color3.fromRGB(196, 214, 232)
local CITY_FADE = { near = 0.22, middle = 0.42, far = 0.62 } -- 0 = color entero, 1 = solo aire
local CRANE_COLOR = Color3.fromRGB(226, 142, 74) -- naranja de obra: el dorado es para la META

local AWNINGS = {
	Color3.fromRGB(220, 60, 60),
	Color3.fromRGB(50, 140, 210),
	Color3.fromRGB(250, 180, 40),
	Color3.fromRGB(70, 170, 90),
}
-- Crea una pieza fija. solid = se puede chocar con ella; shadow = da sombra
local function block(parent, size: Vector3, cframe: CFrame, color: Color3, material, solid: boolean?, shadow: boolean?)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	-- Estilo Roblox: todo de plástico liso (solo el neón y el cristal se quedan como son)
	p.Material = (material == M.Neon or material == M.Glass) and material or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = solid == true
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = shadow == true
	p.Parent = parent
	return p
end

local function ball(parent, diameter: number, position: Vector3, color: Color3, material, shadow: boolean?)
	local p = block(parent, Vector3.one * diameter, CFrame.new(position), color, material, false, shadow)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Cilindro de pie: position es el centro
local function pillar(parent, height: number, diameter: number, position: Vector3, color: Color3, material, solid: boolean?, shadow: boolean?)
	local p = block(parent, Vector3.new(height, diameter, diameter), CFrame.new(position) * UPRIGHT, color, material, solid, shadow)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Pone una copia de un modelo de ReplicatedStorage.Modelos. base = punto del suelo
-- y hacia dónde mira; size = escala (número) o tamaño exacto (Vector3)
local models = ReplicatedStorage:WaitForChild("Modelos")
local function model(parent, name: string, base: CFrame, size: number | Vector3, solid: boolean?, shadow: boolean?)
	local m = models[name]:Clone()
	m.Size = if typeof(size) == "Vector3" then size else m.Size * size
	m.CFrame = base * CFrame.new(0, m.Size.Y / 2, 0)
	m.Anchored = true
	m.CanCollide = solid == true
	m.CanTouch = false
	m.CanQuery = false
	m.CastShadow = shadow ~= false
	m.Parent = parent
	return m
end

local function group(parent, name: string)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

------------------------------------------------------------------
-- Decorado estilo Roblox: bloques de colores lisos, esquinas rectas, nada de texturas de foto
------------------------------------------------------------------

local WHITE = Color3.new(1, 1, 1)
local TOY_WALLS = {
	Color3.fromRGB(196, 72, 60), -- ladrillo rojo
	Color3.fromRGB(240, 196, 80), -- amarillo
	Color3.fromRGB(90, 160, 220), -- azul
	Color3.fromRGB(110, 190, 120), -- verde
	Color3.fromRGB(236, 236, 230), -- blanco
	Color3.fromRGB(240, 150, 90), -- naranja
	Color3.fromRGB(170, 130, 200), -- lila
	Color3.fromRGB(160, 165, 175), -- gris
	Color3.fromRGB(80, 200, 200), -- turquesa
	Color3.fromRGB(240, 140, 170), -- rosa
}
local WINDOW = Color3.fromRGB(150, 205, 255)

--[[ Edificio de bloques: cuerpo de un color, ventanas en filas con marcos blancos, cornisa
	y algo en la azotea. base = punto del suelo, mirando hacia la obra (la fachada es -Z).
	sides = también ventanas en los lados; shop = planta baja con tienda y toldo.
	fade = cuánto se apagan sus colores (CITY_FADE). ]]
local function toyBuilding(parent, base: CFrame, width: number, depth: number, height: number, sides: boolean, shop: boolean, fade: number)
	local m = group(parent, "Edificio")
	local wall = TOY_WALLS[random:NextInteger(1, #TOY_WALLS)]:Lerp(AIR, fade)
	local glass = WINDOW:Lerp(AIR, fade)
	local trim = wall:Lerp(WHITE, 0.6)
	block(m, Vector3.new(width, height, depth), base * CFrame.new(0, height / 2, 0), wall, nil, true, true)
	block(m, Vector3.new(width + 1.2, 1.4, depth + 1.2), base * CFrame.new(0, height + 0.7, 0), trim)
	-- Ventanas: una franja de cristal por planta y marcos blancos de arriba abajo (pocas piezas)
	local floorHeight = height > 60 and 8 or 6
	local first = shop and 9 or 3
	local floors = math.max(1, math.floor((height - first - 1) / floorHeight))
	local function facade(face: CFrame, span: number)
		for f = 0, floors - 1 do
			block(m, Vector3.new(span - 3, floorHeight * 0.5, 0.3), face * CFrame.new(0, first + f * floorHeight + floorHeight * 0.4, 0), glass)
		end
		local columns = math.max(2, math.floor(span / (sides and 5 or 10)))
		local top = first + floors * floorHeight - floorHeight * 0.1
		for c = 0, columns do
			local x = -(span - 3) / 2 + c * (span - 3) / columns
			block(m, Vector3.new(0.6, top - first + 0.4, 0.45), face * CFrame.new(x, (first + top) / 2, -0.05), trim)
		end
		-- Repisas, solo en la primera fila: detrás no se distinguen y eran miles de piezas
		for f = 0, shop and floors or -1 do
			block(m, Vector3.new(span - 2.4, 0.5, 0.6), face * CFrame.new(0, first + f * floorHeight - floorHeight * 0.1, -0.1), trim)
		end
	end
	facade(base * CFrame.new(0, 0, -depth / 2 - 0.1), width)
	if sides then
		facade(base * CFrame.new(-width / 2 - 0.1, 0, 0) * CFrame.Angles(0, math.rad(-90), 0), depth)
		facade(base * CFrame.new(width / 2 + 0.1, 0, 0) * CFrame.Angles(0, math.rad(90), 0), depth)
	end
	if shop then
		local front = base * CFrame.new(0, 0, -depth / 2)
		local awning = AWNINGS[random:NextInteger(1, #AWNINGS)]:Lerp(AIR, fade)
		block(m, Vector3.new(width - 4, 4.5, 0.3), front * CFrame.new(0, 3, -0.15), WINDOW, M.Glass)
		block(m, Vector3.new(4, 6, 0.4), front * CFrame.new(0, 3, -0.3), Color3.fromRGB(90, 60, 45))
		block(m, Vector3.new(width - 2, 0.8, 4), front * CFrame.new(0, 7, -2) * CFrame.Angles(math.rad(-15), 0, 0), awning)
		block(m, Vector3.new(width * 0.6, 1.8, 0.4), front * CFrame.new(0, 8.6, -0.3), WHITE)
	end
	-- Azotea: aire acondicionado o depósito de agua (de bloques)
	local roof = base * CFrame.new(random:NextNumber(-width / 4, width / 4), height, random:NextNumber(-depth / 5, depth / 5))
	if random:NextNumber() < 0.5 then
		block(m, Vector3.new(5, 2.5, 4), roof * CFrame.new(0, 1.25, 0), Color3.fromRGB(190, 195, 200))
	else
		block(m, Vector3.new(4.5, 5, 4.5), roof * CFrame.new(0, 4, 0), Color3.fromRGB(150, 105, 70))
		for _, corner in ipairs({ Vector3.new(-1.8, 0.75, -1.8), Vector3.new(1.8, 0.75, -1.8), Vector3.new(-1.8, 0.75, 1.8), Vector3.new(1.8, 0.75, 1.8) }) do
			block(m, Vector3.new(0.5, 1.5, 0.5), roof * CFrame.new(corner), Color3.fromRGB(90, 90, 95))
		end
	end
	return m
end

-- Árbol de Roblox: tronco y copa de bolas verdes (a veces rosa o naranja)
local TREE_LEAVES = { Color3.fromRGB(80, 170, 70), Color3.fromRGB(100, 190, 80), Color3.fromRGB(70, 150, 65) }
local function toyTree(parent, x: number, z: number, scale: number)
	local tree = group(parent, "Arbol")
	local leaves = TREE_LEAVES[random:NextInteger(1, #TREE_LEAVES)]
	local pick = random:NextNumber()
	if pick < 0.12 then
		leaves = Color3.fromRGB(255, 170, 200) -- cerezo
	elseif pick < 0.22 then
		leaves = Color3.fromRGB(240, 150, 60) -- otoño
	end
	pillar(tree, 8 * scale, 1.6 * scale, Vector3.new(x, 4 * scale, z), Color3.fromRGB(125, 88, 60), nil, true, true)
	ball(tree, 9 * scale, Vector3.new(x, 9.5 * scale, z), leaves, nil, true)
	ball(tree, 6.5 * scale, Vector3.new(x + 2 * scale, 12 * scale, z - 1 * scale), leaves:Lerp(WHITE, 0.15), nil, true)
	ball(tree, 6 * scale, Vector3.new(x - 2.2 * scale, 11 * scale, z + 1.4 * scale), leaves:Lerp(Color3.new(0, 0, 0), 0.08), nil, true)
	return tree
end

-- Arbusto: bolas verdes con alguna flor
local function toyBush(parent, position: Vector3, scale: number)
	local bush = group(parent, "Arbusto")
	local green = TREE_LEAVES[random:NextInteger(1, #TREE_LEAVES)]
	ball(bush, 3.6 * scale, position + Vector3.new(0, 1.1 * scale, 0), green)
	ball(bush, 2.8 * scale, position + Vector3.new(1.3 * scale, 0.9 * scale, 0.4 * scale), green:Lerp(WHITE, 0.12))
	if random:NextNumber() < 0.6 then
		local flower = AWNINGS[random:NextInteger(1, #AWNINGS)]:Lerp(WHITE, 0.25)
		ball(bush, 0.8 * scale, position + Vector3.new(0.4 * scale, 2.6 * scale, -0.8 * scale), flower)
		ball(bush, 0.8 * scale, position + Vector3.new(-0.9 * scale, 2.3 * scale, 0.6 * scale), flower)
	end
	return bush
end

-- Luz de día clara, estilo Roblox: cielo azul, colores vivos y sin niebla.
-- Reutiliza los efectos que ya haya en Lighting.
local function setupLight()
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.3
	Lighting.ClockTime = 14
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 2.2
	Lighting.ExposureCompensation = 0
	Lighting.Ambient = Color3.fromRGB(95, 95, 105)
	Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 138)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 248, 235)
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1

	local function effect(className: string, properties)
		local e = Lighting:FindFirstChildOfClass(className) or Instance.new(className)
		for name, value in pairs(properties) do
			e[name] = value
		end
		e.Parent = Lighting
	end
	effect("Atmosphere", {
		Density = 0.12,
		Offset = 0,
		Haze = 0,
		Glare = 0,
		Color = Color3.fromRGB(200, 225, 255),
		Decay = Color3.fromRGB(170, 205, 255),
	})
	-- El cielo de siempre de Roblox (el que se había puesto era de fotos)
	local oldSky = Lighting:FindFirstChildOfClass("Sky")
	if oldSky then
		oldSky:Destroy()
	end
	effect("Sky", { SunAngularSize = 14 })
	effect("BloomEffect", { Intensity = 0.3, Size = 20, Threshold = 2 })
	effect("ColorCorrectionEffect", { Saturation = 0.22, Contrast = 0.06, Brightness = 0.02, TintColor = Color3.fromRGB(255, 255, 255) })
	effect("SunRaysEffect", { Intensity = 0.03, Spread = 0.5 })
	effect("DepthOfFieldEffect", { Enabled = false })
end

-- Rellena terreno de modo que su superficie quede a la altura "top".
-- (Roblox dibuja la superficie 2 studs por encima del borde del relleno.)
local function fill(x1: number, x2: number, z1: number, z2: number, bottom: number, top: number, material)
	local y = top - 2
	local center, size = Vector3.new((x1 + x2) / 2, 0, (z1 + z2) / 2), Vector3.new(x2 - x1, 0, z2 - z1)
	if material == M.Ground or material == M.LeafyGrass then
		-- Primero se vacía: si no, el césped que ya había no se cambia por tierra
		workspace.Terrain:FillBlock(CFrame.new(center + Vector3.new(0, bottom / 2 + 2, 0)), size + Vector3.new(0, 4 - bottom, 0), M.Air)
	end
	workspace.Terrain:FillBlock(CFrame.new(center + Vector3.new(0, (bottom + y) / 2, 0)), size + Vector3.new(0, y - bottom, 0), material)
end

-- Césped, playa, mar y nubes
local function buildGround(world)
	local terrain = workspace.Terrain
	-- El suelo gris original baja y pasa a ser el fondo del mar
	local base = workspace:FindFirstChild("Baseplate")
	if base and base:IsA("BasePart") then
		base.Position = Vector3.new(0, -12 - base.Size.Y / 2, 0)
		base.Material = M.Sand
		base.Color = Color3.fromRGB(95, 125, 115)
		for _, child in ipairs(base:GetChildren()) do
			if child:IsA("Texture") or child:IsA("Decal") then
				child:Destroy()
			end
		end
	end

	terrain.WaterColor = Color3.fromRGB(25, 120, 150)
	terrain.WaterTransparency = 0.45
	terrain.WaterReflectance = 0.6
	terrain.WaterWaveSize = 0.35
	terrain.WaterWaveSpeed = 12
	-- Colores vivos, como en los juegos de Roblox
	terrain:SetMaterialColor(M.Grass, Color3.fromRGB(96, 178, 70))
	terrain:SetMaterialColor(M.Sand, Color3.fromRGB(245, 220, 150))
	terrain:SetMaterialColor(M.LeafyGrass, Color3.fromRGB(104, 186, 76)) -- césped corto, sin briznas
	terrain:SetMaterialColor(M.Ground, Color3.fromRGB(160, 118, 80))

	fill(-480, 480, SEA_Z, 640, -12, SEA_LEVEL, M.Water)
	task.wait()
	fill(-480, 480, -480, SEA_Z, -8, 0, M.Grass)
	task.wait()
	-- La playa baja poco a poco hasta meterse en el agua
	for i = 0, 11 do
		fill(-480, 480, SEA_Z + i * 4, SEA_Z + i * 4 + 4, -12, -0.1 - i * 0.75, M.Sand)
	end
	-- Sin hierba debajo de las parcelas, los caminos y la carretera (asomaría por el suelo)
	for _, center in ipairs(Config.Building.PlotPositions) do
		fill(center.X - 30, center.X + 30, center.Z - 30, center.Z + 30, -12, -0.1, M.Ground)
	end

	-- Ni debajo de la tienda
	local shop, size = Config.Shop.Position, Config.Shop.Size
	fill(shop.X - size.X / 2 - 3, shop.X + size.X / 2 + 2, shop.Z - size.Z / 2 - 2, shop.Z + size.Z / 2 + 2, -12, -0.1, M.LeafyGrass)

	if not terrain:FindFirstChildOfClass("Clouds") then
		local clouds = Instance.new("Clouds")
		clouds.Cover = 0.5
		clouds.Density = 0.5
		clouds.Color = Color3.fromRGB(255, 255, 255)
		clouds.Parent = terrain
	end
end

-- Camino rectangular: baldosas con bordillo, y sin hierba debajo
local function path(parent, x1: number, x2: number, z1: number, z2: number, top: number)
	fill(x1 - 2, x2 + 2, z1 - 2, z2 + 2, -12, -0.1, M.LeafyGrass)
	block(parent, Vector3.new(x2 - x1, 0.6, z2 - z1), CFrame.new((x1 + x2) / 2, top - 0.3, (z1 + z2) / 2), Color3.fromRGB(196, 184, 166), M.Pavement, true)
	block(parent, Vector3.new(x2 - x1 + 1, 0.6, z2 - z1 + 1), CFrame.new((x1 + x2) / 2, top - 0.36, (z1 + z2) / 2), Color3.fromRGB(140, 130, 120), M.Concrete, true)
end

-- Farola. Sin PointLight: en el juego siempre es de día, no se notaba y cada luz cuesta
local function plazaLamp(parent, x: number, z: number)
	local lamp = group(parent, "Farola")
	local iron = Color3.fromRGB(38, 44, 50)
	pillar(lamp, 0.8, 1.8, Vector3.new(x, 0.4, z), iron, M.Metal, true)
	pillar(lamp, 10, 0.5, Vector3.new(x, 5.5, z), iron, M.Metal, true, true)
	ball(lamp, 1.8, Vector3.new(x, 11, z), Color3.fromRGB(255, 222, 165), M.Neon)
	pillar(lamp, 0.4, 2, Vector3.new(x, 11.9, z), iron, M.Metal)
end

-- Plaza redonda alrededor de un punto de aparición, con guirnaldas de bombillas
local function buildSpawnPlaza(plaza, center: Vector3)
	fill(center.X - 22, center.X + 22, center.Z - 22, center.Z + 22, -12, -0.1, M.LeafyGrass)
	pillar(plaza, 0.6, 44, center + Vector3.new(0, -0.14, 0), Color3.fromRGB(150, 138, 125), M.Concrete, true)
	pillar(plaza, 0.6, 41, center + Vector3.new(0, -0.08, 0), Color3.fromRGB(205, 192, 172), M.Cobblestone, true)
	pillar(plaza, 0.6, 24, center + Vector3.new(0, -0.04, 0), Color3.fromRGB(240, 180, 60), M.Pavement, true)
	pillar(plaza, 0.6, 21, center, Color3.fromRGB(205, 192, 172), M.Pavement, true)

	local bulbs = { Color3.fromRGB(255, 200, 90), Color3.fromRGB(255, 120, 90), Color3.fromRGB(120, 210, 255), Color3.fromRGB(160, 255, 140) }
	local poles = {}
	for i = 0, 7 do
		local angle = math.rad(22.5 + i * 45) -- dejan libres los cuatro caminos
		local at = center + Vector3.new(math.cos(angle) * 20, 0, math.sin(angle) * 20)
		pillar(plaza, 13, 0.5, at + Vector3.new(0, 6.5, 0), Color3.fromRGB(38, 44, 50), M.Metal, true, true)
		table.insert(poles, at + Vector3.new(0, 13, 0))
	end
	for i, from in ipairs(poles) do
		local to = poles[i % #poles + 1]
		-- Los tramos del lado del centro taparían la montaña de huevos y el panel de los mejores
		if ((from + to) / 2 - center).Unit:Dot(-center.Unit) > 0.5 then
			continue
		end
		local last = from
		for k = 1, 5 do
			local t = k / 5
			local at = from:Lerp(to, t) - Vector3.new(0, math.sin(t * math.pi) * 2, 0)
			block(plaza, Vector3.new(0.12, 0.12, (at - last).Magnitude), CFrame.lookAt((at + last) / 2, at), Color3.fromRGB(30, 30, 35))
			if k < 5 then
				ball(plaza, 0.8, at - Vector3.new(0, 0.5, 0), bulbs[(i + k) % #bulbs + 1], M.Neon)
			end
			last = at
		end
	end
end

-- Paseos de la plaza: un anillo, el eje central y una entrada para cada parcela
local function buildPlaza(world)
	local plaza = group(world, "Plaza")
	-- Paseo delante de cada fila de parcelas (WALK_Z) y dos laterales que los unen
	local edge = Pets.PlazaRadius -- borde de la montaña de huevos, que está en el centro
	local spawnZ, fountain = Config.Center.SpawnZ, Config.Center.Fountain
	local function strip(side: number, x1: number, x2: number, z1: number, z2: number, top: number)
		path(plaza, x1, x2, math.min(side * z1, side * z2), math.max(side * z1, side * z2), top)
	end
	for _, side in ipairs({ -1, 1 }) do
		strip(side, WALK_WEST - 4, WALK_EAST + 4, WALK_Z - 4, WALK_Z + 4, 0.14)
		-- Del paseo a la carretera, por el hueco entre las parcelas
		strip(side, -5, 5, WALK_Z + 4, ROAD_HALF_Z - 16, 0.1)
		-- De la montaña de huevos a la de aparición, y de ahí al paseo de las obras
		strip(side, -5, 5, edge - 1, spawnZ - 20, 0.1)
		strip(side, -5, 5, spawnZ + 20, WALK_Z - 4, 0.1)
		-- De la plaza de aparición a los paseos laterales, pasando por las fuentes
		strip(side, 20, WALK_EAST - 4, fountain.Z - 3, fountain.Z + 3, 0.1)
		strip(side, WALK_WEST + 4, -20, fountain.Z - 3, fountain.Z + 3, 0.1)
	end
	path(plaza, WALK_WEST - 4, WALK_WEST + 4, -WALK_Z + 4, WALK_Z - 4, 0.12)
	path(plaza, WALK_EAST - 4, WALK_EAST + 4, -WALK_Z + 4, WALK_Z - 4, 0.12)
	-- De la montaña de huevos a la puerta del gimnasio y a la de la tienda
	path(plaza, Config.Gym.Position.X + Config.Gym.Size.X / 2, -edge + 1, -5, 5, 0.1)
	path(plaza, edge - 1, Config.Shop.Position.X - Config.Shop.Size.X / 2, -5, 5, 0.1)
	-- Sin hierba debajo de la montaña de huevos
	fill(-edge - 1, edge + 1, -edge - 1, edge + 1, -12, -0.1, M.LeafyGrass)

	-- Farolas: por dentro de los paseos de las obras
	for _, side in ipairs({ -1, 1 }) do
		for _, x in ipairs({ -88, -52, -18, 18, 52, 88 }) do
			plazaLamp(plaza, x, side * (WALK_Z - 6))
		end
		buildSpawnPlaza(plaza, Vector3.new(0, 0, side * spawnZ))
	end

	-- Arco de bienvenida sobre el camino que viene de la carretera
	for _, side in ipairs({ -1, 1 }) do
		local arch = group(plaza, "Arco")
		local z = side * (ROAD_HALF_Z - 22) -- entre las obras y la carretera
		for _, x in ipairs({ -7, 7 }) do
			block(arch, Vector3.new(2.4, 14, 2.4), CFrame.new(x, 7, z), Color3.fromRGB(255, 190, 40), M.Metal, true, true)
			block(arch, Vector3.new(3.2, 1.2, 3.2), CFrame.new(x, 0.6, z), Color3.fromRGB(60, 60, 65), M.Concrete, true, true)
			ball(arch, 2, Vector3.new(x, 17.4, z), Color3.fromRGB(255, 225, 150), M.Neon)
		end
		-- El cartel sobresale por delante y por detrás de los postes, para que no lo tapen
		block(arch, Vector3.new(21, 6, 2.8), CFrame.new(0, 13.5, z), Color3.fromRGB(255, 190, 40), M.SmoothPlastic, true, true)
		local banner = block(arch, Vector3.new(20.2, 5.2, 3.2), CFrame.new(0, 13.5, z), Color3.fromRGB(26, 30, 40), M.SmoothPlastic, true, true)
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 45
			gui.LightInfluence = 0
			gui.Parent = banner
			-- Franjas de obra arriba y abajo
			for _, y in ipairs({ 0, 0.87 }) do
				local strip = Instance.new("Frame")
				strip.Size = UDim2.fromScale(1, 0.13)
				strip.Position = UDim2.fromScale(0, y)
				strip.BackgroundColor3 = Color3.fromRGB(255, 190, 40)
				strip.BorderSizePixel = 0
				strip.ClipsDescendants = true
				strip.Parent = gui
				for i = 0, 15 do
					local stripe = Instance.new("Frame")
					stripe.AnchorPoint = Vector2.new(0.5, 0.5)
					stripe.Position = UDim2.fromScale((i + 0.5) / 16, 0.5)
					stripe.Size = UDim2.new(0, 26, 3, 0)
					stripe.Rotation = 35
					stripe.BackgroundColor3 = Color3.fromRGB(26, 30, 40)
					stripe.BorderSizePixel = 0
					stripe.Parent = strip
				end
			end
			local text = Instance.new("TextLabel")
			text.Size = UDim2.fromScale(0.92, 0.64)
			text.Position = UDim2.fromScale(0.04, 0.18)
			text.BackgroundTransparency = 1
			text.Font = Enum.Font.LuckiestGuy
			text.TextScaled = true
			text.TextColor3 = Color3.fromRGB(255, 244, 220)
			text.Text = "¡RÓMPELO TODO!"
			text.Parent = gui
			local outline = Instance.new("UIStroke")
			outline.Color = Color3.fromRGB(224, 92, 30)
			outline.Thickness = 5
			outline.Parent = text
		end
	end

	-- Jardineras con flores junto al camino del gimnasio a la tienda
	for _, side in ipairs({ -1, 1 }) do
		for _, x in ipairs({ -34 }) do -- en x = -62 está la fuente y en x = 34, la tienda
			local box = group(plaza, "Jardinera")
			block(box, Vector3.new(13, 1.2, 3.4), CFrame.new(x, 0.6, side * 25), Color3.fromRGB(225, 215, 198), M.Marble, true, true)
			block(box, Vector3.new(12.4, 0.3, 2.8), CFrame.new(x, 1.15, side * 25), Color3.fromRGB(95, 70, 50), M.Ground)
			for k = -1, 1 do
				toyBush(box, Vector3.new(x + k * 4, 1, side * 25), 0.75)
			end
		end
	end
end

-- Anillo de carretera con aceras, rayas, paso de cebra y farolas
local function buildRoad(world)
	local road = group(world, "Carretera")
	local asphalt = Color3.fromRGB(62, 62, 68)
	local pavement = Color3.fromRGB(170, 168, 162)
	local white = Color3.fromRGB(240, 240, 235)

	for _, side in ipairs({ -1, 1 }) do
		local z = CENTER_Z + side * ROAD_HALF_Z
		fill(-ROAD_HALF_X - 19, ROAD_HALF_X + 19, z - 19, z + 19, -12, -0.1, M.LeafyGrass)
		fill(side * ROAD_HALF_X - 19, side * ROAD_HALF_X + 19, ROAD_Z_MIN, ROAD_Z_MAX, -12, -0.1, M.LeafyGrass)
		block(road, Vector3.new(ROAD_HALF_X * 2 + ROAD_WIDTH, 0.3, ROAD_WIDTH), CFrame.new(0, 0, z), asphalt, M.Asphalt)
		block(
			road,
			Vector3.new(ROAD_WIDTH, 0.3, ROAD_HALF_Z * 2 - ROAD_WIDTH),
			CFrame.new(side * ROAD_HALF_X, 0, CENTER_Z),
			asphalt,
			M.Asphalt
		)
		-- Aceras: dentro (-1) y fuera (1) del anillo
		for _, edge in ipairs({ -1, 1 }) do
			local offset = edge * (ROAD_WIDTH / 2 + 3)
			local lengthX = (ROAD_HALF_X + offset) * 2 + 6
			local lengthZ = (ROAD_HALF_Z + offset) * 2 - 6
			block(road, Vector3.new(lengthX, 0.8, 6), CFrame.new(0, 0, z + side * offset), pavement, M.Pavement, true)
			block(
				road,
				Vector3.new(6, 0.8, lengthZ),
				CFrame.new(side * (ROAD_HALF_X + offset), 0, CENTER_Z),
				pavement,
				M.Pavement,
				true
			)
		end
		-- Rayas discontinuas del centro
		for x = -140, 140, 20 do
			if x ~= 0 then
				block(road, Vector3.new(7, 0.1, 0.6), CFrame.new(x, 0.13, z), white)
			end
		end
		for dz = -140, 140, 20 do
			block(road, Vector3.new(0.6, 0.1, 7), CFrame.new(side * ROAD_HALF_X, 0.13, CENTER_Z + dz), white)
		end
		-- Farolas en la acera de dentro
		for _, along in ipairs({ -126, -78, -30, 30, 78, 126 }) do
			local spots = {
				{ Vector3.new(along, 0, z - side * 14), Vector3.new(0, 0, side) },
				{ Vector3.new(side * (ROAD_HALF_X - 14), 0, CENTER_Z + along * 0.75), Vector3.new(side, 0, 0) },
			}
			for _, spot in ipairs(spots) do
				local lamp = group(road, "Farola")
				pillar(lamp, 14, 0.5, spot[1] + Vector3.new(0, 7, 0), Color3.fromRGB(45, 50, 55), M.Metal, true)
				local head = CFrame.lookAlong(spot[1] + spot[2] * 2 + Vector3.new(0, 14, 0), spot[2])
				block(lamp, Vector3.new(0.9, 0.35, 4.5), head, Color3.fromRGB(45, 50, 55), M.Metal)
				block(lamp, Vector3.new(0.7, 0.15, 1.8), head * CFrame.new(0, -0.22, -1), Color3.fromRGB(255, 225, 160), M.Neon)
			end
		end
	end
	-- Pasos de cebra donde acaba el paseo central
	for _, z in ipairs({ ROAD_Z_MIN, ROAD_Z_MAX }) do
		for i = -3, 3 do
			block(road, Vector3.new(1.4, 0.1, ROAD_WIDTH - 2), CFrame.new(i * 2.4, 0.14, z), white)
		end
	end
end

-- Coloca edificios mirando hacia la obra a una distancia fija de la carretera
local function buildRing(distance: number, spacing: number, build: (CFrame) -> ())
	local halfX, halfZ = ROAD_HALF_X + distance, ROAD_HALF_Z + distance
	local function place(x: number, z: number, facing: Vector3)
		if CENTER_Z + z < SEA_Z - 20 then -- el otro lado es la playa
			build(CFrame.lookAlong(Vector3.new(x, 0, CENTER_Z + z), facing))
		end
	end
	local countX = math.floor(halfX * 2 / spacing)
	for i = 0, countX do
		place(-halfX + i * (halfX * 2 / countX), -halfZ, Vector3.new(0, 0, 1))
	end
	local countZ = math.floor(halfZ * 2 / spacing)
	for i = 1, countZ do
		for _, side in ipairs({ -1, 1 }) do
			place(side * halfX, -halfZ + i * (halfZ * 2 / countZ), Vector3.new(-side, 0, 0))
		end
	end
end

local function buildCity(world)
	local city = group(world, "Ciudad")
	-- Primera fila: casas de 4 a 6 plantas con tienda abajo
	buildRing(43, 39, function(base)
		toyBuilding(city, base, random:NextInteger(26, 32), 22, random:NextInteger(4, 6) * 6 + 10, true, true, CITY_FADE.near)
	end)
	-- Detrás: edificios altos y rascacielos
	buildRing(98, 54, function(base)
		toyBuilding(city, base, random:NextInteger(32, 42), 30, random:NextInteger(7, 14) * 8, true, false, CITY_FADE.middle)
	end)
	-- Horizonte: torres muy altas (solo con ventanas por delante, que es lo que se ve)
	for i = 1, 26 do
		local angle = i / 26 * math.pi * 2
		local distance = random:NextNumber(330, 430)
		local position = Vector3.new(math.cos(angle) * distance, 0, CENTER_Z + math.sin(angle) * distance)
		if position.Z > 90 then
			continue -- hacia el mar no hay rascacielos
		end
		local facing = (Vector3.new(0, 0, CENTER_Z) - position) * Vector3.new(1, 0, 1)
		toyBuilding(city, CFrame.lookAlong(position, facing.Unit), random:NextInteger(40, 60), 40, random:NextInteger(12, 22) * 8, false, false, CITY_FADE.far)
	end
	-- Colinas verdes detrás de la ciudad: bolas enormes medio enterradas
	for i = 1, 14 do
		local angle = (i + 0.5) / 14 * math.pi * 2
		local diameter = random:NextInteger(380, 560)
		local position = Vector3.new(math.cos(angle) * 720, -diameter * 0.32, CENTER_Z + math.sin(angle) * 720)
		if position.Z > 200 then
			position -= Vector3.new(0, diameter * 0.1, 0) -- islas en el mar, más bajitas
		end
		ball(city, diameter, position, Color3.fromRGB(100, 175, 80))
	end
end

-- Árbol: la copa no choca, solo el tronco
local function buildTree(parent, x: number, z: number)
	toyTree(parent, x, z, random:NextNumber(0.9, 1.2))
end

-- Sitios del interior donde no se planta nada: { xMin, xMax, zMin, zMax }
local CLEAR = {
	{ WALK_WEST - 8, WALK_EAST + 8, WALK_Z - 9, WALK_Z + 9 }, -- paseos
	{ WALK_WEST - 8, WALK_EAST + 8, -WALK_Z - 9, -WALK_Z + 9 },
	{ WALK_WEST - 8, WALK_WEST + 8, -WALK_Z, WALK_Z },
	{ WALK_EAST - 8, WALK_EAST + 8, -WALK_Z, WALK_Z },
	{ -48, 48, -36, 36 }, -- montaña de huevos, con la vista libre hasta la tienda y el gimnasio
	{ -28, 28, -WALK_Z, WALK_Z }, -- caminos y plazas de aparición
	{ WALK_WEST, WALK_EAST, Config.Center.Fountain.Z - 8, Config.Center.Fountain.Z + 8 }, -- caminos de las fuentes
	{ WALK_WEST, WALK_EAST, -Config.Center.Fountain.Z - 8, -Config.Center.Fountain.Z + 8 },
	{ 40, 108, -36, 36 }, -- tienda
	{ CRANE.X - 14, CRANE.X + 14, CRANE.Z - 14, CRANE.Z + 14 }, -- obra de la grúa
}
local function isClear(x: number, z: number): boolean
	if math.abs(z) > WALK_Z - 4 then
		return false -- parcelas
	end
	local fountain = Config.Center.Fountain
	if (Vector3.new(math.abs(x), 0, math.abs(z)) - fountain).Magnitude < 23 then
		return false -- fuentes
	end
	local gym, half = Config.Gym.Position, Config.Gym.Size / 2 + Vector3.new(3, 0, 3)
	if math.abs(x - gym.X) < half.X and math.abs(z - gym.Z) < half.Z then
		return false -- el gimnasio
	end
	for _, r in ipairs(CLEAR) do
		if x > r[1] and x < r[2] and z > r[3] and z < r[4] then
			return false
		end
	end
	return true
end

local function buildNature(world)
	local nature = group(world, "Naturaleza")
	for _, side in ipairs({ -1, 1 }) do
		-- Avenida de árboles entre las parcelas y junto a la carretera
		local row = math.abs(Config.Building.PlotPositions[1].Z)
		for _, z in ipairs({ row - 18, row, row + 18 }) do
			buildTree(nature, -70, side * z)
			buildTree(nature, 70, side * z)
		end
		for x = -126, 126, 18 do
			if math.abs(x) > 12 then
				buildTree(nature, x, side * (ROAD_HALF_Z - 22))
			end
		end
		for z = -144, 144, 18 do
			-- (al este, sin pisar la grúa)
			if math.abs(z) > WALK_Z + 6 or math.abs(z) < WALK_Z - 6 and (side == -1 or math.abs(z) > 18) then
				buildTree(nature, side * 138, z)
			end
		end
	end
	-- Árboles por el césped grande, iguales en los cuatro cuartos del mapa
	for x = 11, 121, 22 do
		for z = 11, 77, 22 do
			local tx, tz = x + random:NextNumber(-6, 6), z + random:NextNumber(-6, 6)
			for _, sx in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					local ax, az = sx * tx, sz * tz
					if isClear(ax, az) and isClear(ax + 4, az + 4) and isClear(ax - 4, az - 4) then
						buildTree(nature, ax, az)
					end
				end
			end
		end
	end
	-- Arbustos con flores en el césped de la plaza
	for _ = 1, 170 do
		local x, z = random:NextNumber(-132, 132), random:NextNumber(-WALK_Z + 6, WALK_Z - 6)
		if isClear(x, z) then
			toyBush(nature, Vector3.new(x, -0.3, z), random:NextNumber(0.7, 1.1))
		end
	end
	-- (los 4 árboles de aquí al lado ya no: ahí está el gimnasio)
end

-- Palmera de bloques: tronco y 5 hojas planas
local function buildPalm(parent, x: number, z: number)
	local palm = group(parent, "Palmera")
	local s = random:NextNumber(1, 1.3)
	pillar(palm, 12 * s, 1.3 * s, Vector3.new(x, 6 * s - 0.6, z), Color3.fromRGB(170, 125, 80), nil, true, true)
	local top = Vector3.new(x, 12 * s - 0.6, z)
	local turn = random:NextNumber(0, 6)
	for k = 0, 4 do
		local leaf = CFrame.new(top) * CFrame.Angles(0, turn + k * math.pi * 2 / 5, 0) * CFrame.Angles(math.rad(-22), 0, 0) * CFrame.new(0, 0, -3.2 * s)
		block(palm, Vector3.new(1.8 * s, 0.4, 6.5 * s), leaf, Color3.fromRGB(80, 175, 70), nil, false, true)
	end
	ball(palm, 1.1 * s, top + Vector3.new(0.5, -0.6, 0), Color3.fromRGB(120, 80, 45))
end

-- Playa: palmeras, sombrillas, muelle y faro
local function buildBeach(world)
	local beach = group(world, "Playa")
	for x = -190, 190, 28 do
		if math.abs(x) > 12 then
			buildPalm(beach, x + random:NextNumber(-6, 6), SEA_Z + random:NextNumber(2, 7))
		end
	end
	for i, x in ipairs({ -150, -112, -74, -36, 38, 76, 114, 152 }) do
		local spot = Vector3.new(x, -1.6, SEA_Z + 12)
		local color = AWNINGS[i % #AWNINGS + 1]
		local set = group(beach, "Sombrilla")
		pillar(set, 7, 0.3, spot + Vector3.new(0, 3.4, 0), Color3.fromRGB(240, 240, 235), M.Metal)
		pillar(set, 0.4, 8, spot + Vector3.new(0, 6.6, 0), color, M.Fabric, false, true)
		pillar(set, 0.4, 5, spot + Vector3.new(0, 7, 0), Color3.fromRGB(250, 250, 245), M.Fabric)
		block(set, Vector3.new(2.6, 0.3, 6), CFrame.new(spot + Vector3.new(3, 0.5, 0)), color:Lerp(Color3.new(1, 1, 1), 0.4), M.Fabric, true)
	end

	-- Muelle de madera
	local wood = Color3.fromRGB(150, 108, 70)
	block(beach, Vector3.new(10, 0.6, 72), CFrame.new(0, 0.5, SEA_Z + 33), wood, M.WoodPlanks, true, true)
	block(beach, Vector3.new(24, 0.6, 14), CFrame.new(0, 0.52, SEA_Z + 74), wood, M.WoodPlanks, true, true)
	for z = SEA_Z + 8, SEA_Z + 80, 12 do
		for _, x in ipairs({ -5, 5 }) do
			pillar(beach, 22, 1, Vector3.new(x, -7, z), wood:Lerp(Color3.new(0, 0, 0), 0.3), M.Wood, true, true)
		end
	end
	for _, x in ipairs({ -11, 11 }) do
		plazaLamp(beach, x, SEA_Z + 79)
	end

	-- Faro sobre unas rocas
	local light = group(beach, "Faro")
	local at = Vector3.new(-130, 0, SEA_Z + 62)
	for _, rock in ipairs({ { 0, 0, 30 }, { 13, 5, 17 }, { -12, -6, 19 }, { 5, -13, 15 } }) do
		ball(light, rock[3], at + Vector3.new(rock[1], -rock[3] * 0.28, rock[2]), Color3.fromRGB(115, 110, 108), M.Slate, true)
	end
	for i = 0, 5 do
		pillar(light, 8, 11 - i * 0.9, at + Vector3.new(0, 8 + i * 8, 0), i % 2 == 0 and Color3.fromRGB(245, 240, 235) or Color3.fromRGB(205, 50, 45), M.Concrete, true, true)
	end
	pillar(light, 0.8, 10, at + Vector3.new(0, 52.4, 0), Color3.fromRGB(50, 50, 55), M.Metal, false, true)
	pillar(light, 5, 5, at + Vector3.new(0, 55, 0), Color3.fromRGB(255, 225, 150), M.Neon)
	ball(light, 6.4, at + Vector3.new(0, 57.4, 0), Color3.fromRGB(205, 50, 45), M.Metal, true)
end

-- Fuente con bancos: hay cuatro, una a cada lado de las plazas de aparición
local function buildPark(world, center: Vector3)
	local park = group(world, "Parque")
	fill(center.X - 19, center.X + 19, center.Z - 19, center.Z + 19, -12, -0.1, M.LeafyGrass)
	pillar(park, 0.6, 38, center - Vector3.new(0, 0.12, 0), Color3.fromRGB(185, 178, 165), M.Cobblestone, true)
	local bowl = model(park, "Fuente", CFrame.new(center), 1.5, true)
	local jet = Instance.new("Attachment")
	jet.Parent = bowl
	jet.WorldCFrame = CFrame.new(center + Vector3.new(0, bowl.Size.Y - 0.5, 0))
	local water = Instance.new("ParticleEmitter")
	water.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	water.Color = ColorSequence.new(Color3.fromRGB(190, 230, 255))
	water.Size = NumberSequence.new(0.7, 0.3)
	water.Transparency = NumberSequence.new(0.2, 0.8)
	water.Lifetime = NumberRange.new(1, 1.2)
	water.Rate = 25
	water.Speed = NumberRange.new(8, 11)
	water.SpreadAngle = Vector2.new(14, 14)
	water.Acceleration = Vector3.new(0, -32, 0)
	water.Parent = jet

	for i = 0, 3 do
		local turn = CFrame.new(center) * CFrame.Angles(0, math.rad(45 + i * 90), 0)
		model(park, "Banco", turn * CFrame.new(0, 0.15, 15), 1.15, true)
	end
end

-- Grúa (la parte de arriba gira y la mueve el cliente)
local function buildConstruction(world)
	local yellow = CRANE_COLOR
	local crane = group(world, "Grua")
	block(crane, Vector3.new(9, 2, 9), CFrame.new(CRANE + Vector3.new(0, 1, 0)), Color3.fromRGB(140, 140, 140), M.Concrete, true, true)
	for _, x in ipairs({ -1.6, 1.6 }) do
		for _, z in ipairs({ -1.6, 1.6 }) do
			block(crane, Vector3.new(0.6, CRANE_HEIGHT - 2, 0.6), CFrame.new(CRANE + Vector3.new(x, CRANE_HEIGHT / 2 + 1, z)), yellow, M.Metal, true, true)
		end
	end
	for i = 0, 9 do
		local y = 6 + i * 7.6
		local tilt = math.rad(i % 2 == 0 and 60 or -60)
		for _, side in ipairs({ -1.6, 1.6 }) do
			block(crane, Vector3.new(0.35, 8, 0.35), CFrame.new(CRANE + Vector3.new(0, y, side)) * CFrame.Angles(0, 0, math.rad(i % 2 == 0 and 24 or -24)), yellow, M.Metal)
			block(crane, Vector3.new(0.35, 8, 0.35), CFrame.new(CRANE + Vector3.new(side, y, 0)) * CFrame.Angles(tilt * 0.4, 0, 0), yellow, M.Metal)
		end
	end

end

function WorldService.Start()
	if workspace:FindFirstChild("Mundo") then
		return
	end
	local world = Instance.new("Folder")
	world.Name = "Mundo"
	world:SetAttribute("SeaZ", SEA_Z)
	world:SetAttribute("SeaLevel", SEA_LEVEL)
	world:SetAttribute("RoadHalfX", ROAD_HALF_X)
	world:SetAttribute("RoadZMin", ROAD_Z_MIN)
	world:SetAttribute("RoadZMax", ROAD_Z_MAX)
	world:SetAttribute("RoadWidth", ROAD_WIDTH)
	world:SetAttribute("WalkZ", WALK_Z)
	world:SetAttribute("WalkWest", WALK_WEST)
	world:SetAttribute("WalkEast", WALK_EAST)
	world:SetAttribute("CraneColor", CRANE_COLOR)
	world:SetAttribute("CraneTop", CRANE + Vector3.new(0, CRANE_HEIGHT, 0))

	setupLight()
	buildGround(world)
	buildPlaza(world)
	buildRoad(world)
	buildCity(world)
	buildNature(world)
	buildBeach(world)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			buildPark(world, Config.Center.Fountain * Vector3.new(sx, 1, sz))
		end
	end
	buildConstruction(world)

	world.Parent = workspace
end

return WorldService
