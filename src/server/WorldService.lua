--[[
	WorldService: el paisaje de la ciudad. Césped, playa, mar, carretera, edificios
	de fondo, árboles, plaza con fuente, grúa, faro y la luz del atardecer.

	- Los edificios, árboles, coches, etc. son modelos 3D guardados en el sitio, en
	  ReplicatedStorage.Modelos (hechos con el generador de Roblox Studio).
	- Todo está anclado y hecho con pocas piezas, para que vaya bien en móvil.
	- Lo que se mueve (coches, gente, barcos, globos, pájaros, dirigible, brazo de la
	  grúa) lo crea cada jugador en su pantalla: src/client/World.client.lua.
	- Zonas libres: las 8 parcelas (Config.Building.PlotPositions, filas de Z 47 a 103
	  y de -103 a -47), la tienda (X de 27 a 53, Z de -11 a 11) y el panel (-26, 11, -6).
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local WorldService = {}

-- La carretera es un anillo alrededor de la plaza y las parcelas. World.client.lua
-- lee estos números como atributos de workspace.Mundo, así solo se cambian aquí.
local ROAD_HALF_X = 160
local ROAD_Z_MIN = -130
local ROAD_Z_MAX = 130
local ROAD_WIDTH = 24
local CRANE = Vector3.new(88, 0, 0)
local CRANE_HEIGHT = 80
local SEA_Z = 152 -- aquí empieza la playa; más allá, el mar
local SEA_LEVEL = -3

local CENTER_Z = (ROAD_Z_MIN + ROAD_Z_MAX) / 2
local ROAD_HALF_Z = (ROAD_Z_MAX - ROAD_Z_MIN) / 2

local M = Enum.Material
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- pone de pie un cilindro

local random = Random.new(7) -- semilla fija: la ciudad es siempre la misma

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
	p.Material = material or M.SmoothPlastic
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

-- Luz de atardecer. Reutiliza los efectos que ya haya en Lighting.
-- (LightingStyle = Realistic no se puede poner por código: está puesto en el sitio.)
local function setupLight()
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	Lighting.ClockTime = 16.6
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 3
	Lighting.ExposureCompensation = 0.1
	Lighting.Ambient = Color3.fromRGB(70, 65, 75)
	Lighting.OutdoorAmbient = Color3.fromRGB(130, 120, 130)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 205, 150)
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
		Density = 0.28,
		Offset = 0.15,
		Haze = 1.3,
		Glare = 0.35,
		Color = Color3.fromRGB(230, 205, 190),
		Decay = Color3.fromRGB(150, 110, 110),
	})
	effect("Sky", { SunAngularSize = 13 })
	effect("BloomEffect", { Intensity = 0.45, Size = 26, Threshold = 1.6 })
	effect("ColorCorrectionEffect", { Saturation = 0.06, Contrast = 0.1, TintColor = Color3.fromRGB(255, 250, 242) })
	effect("SunRaysEffect", { Intensity = 0.07, Spread = 0.7 })
	-- Solo desenfoca un poco lo que está muy lejos
	effect("DepthOfFieldEffect", { FarIntensity = 0.12, NearIntensity = 0, FocusDistance = 80, InFocusRadius = 160 })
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
	terrain:SetMaterialColor(M.Grass, Color3.fromRGB(78, 108, 58))
	terrain:SetMaterialColor(M.Sand, Color3.fromRGB(225, 200, 150))
	terrain:SetMaterialColor(M.LeafyGrass, Color3.fromRGB(86, 118, 62)) -- césped corto, sin briznas
	terrain:SetMaterialColor(M.Ground, Color3.fromRGB(125, 98, 72))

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
	local shop = Config.Shop.Position
	fill(shop.X - 16, shop.X + 15, shop.Z - 13, shop.Z + 13, -12, -0.1, M.LeafyGrass)

	if not terrain:FindFirstChildOfClass("Clouds") then
		local clouds = Instance.new("Clouds")
		clouds.Cover = 0.58
		clouds.Density = 0.45
		clouds.Color = Color3.fromRGB(255, 238, 225)
		clouds.Parent = terrain
	end
end

-- Camino rectangular: baldosas con bordillo, y sin hierba debajo
local function path(parent, x1: number, x2: number, z1: number, z2: number, top: number)
	fill(x1 - 2, x2 + 2, z1 - 2, z2 + 2, -12, -0.1, M.LeafyGrass)
	block(parent, Vector3.new(x2 - x1, 0.6, z2 - z1), CFrame.new((x1 + x2) / 2, top - 0.3, (z1 + z2) / 2), Color3.fromRGB(196, 184, 166), M.Pavement, true)
	block(parent, Vector3.new(x2 - x1 + 1, 0.6, z2 - z1 + 1), CFrame.new((x1 + x2) / 2, top - 0.36, (z1 + z2) / 2), Color3.fromRGB(140, 130, 120), M.Concrete, true)
end

-- Farola con luz de verdad
local function plazaLamp(parent, x: number, z: number)
	local lamp = group(parent, "Farola")
	local iron = Color3.fromRGB(38, 44, 50)
	pillar(lamp, 0.8, 1.8, Vector3.new(x, 0.4, z), iron, M.Metal, true)
	pillar(lamp, 10, 0.5, Vector3.new(x, 5.5, z), iron, M.Metal, true, true)
	local globe = ball(lamp, 1.8, Vector3.new(x, 11, z), Color3.fromRGB(255, 222, 165), M.Neon)
	pillar(lamp, 0.4, 2, Vector3.new(x, 11.9, z), iron, M.Metal)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 205, 140)
	light.Range = 20
	light.Brightness = 1.2
	light.Parent = globe
end

-- Paseos de la plaza: un anillo, el eje central y una entrada para cada parcela
local function buildPlaza(world)
	local plaza = group(world, "Plaza")
	for _, side in ipairs({ -1, 1 }) do
		local z = side * 32
		path(plaza, -122, 122, z - 4, z + 4, 0.14)
		path(plaza, side * 118 - 4, side * 118 + 4, -28, 28, 0.12)
		for _, center in ipairs(Config.Building.PlotPositions) do
			if math.sign(center.Z) == side then
				local far = side * 48
				path(plaza, center.X - 5, center.X + 5, math.min(z + side * 4, far), math.max(z + side * 4, far), 0.12)
			end
		end
		-- Del centro a la carretera, por el hueco entre las parcelas
		path(plaza, -5, 5, math.min(side * 36, side * 112), math.max(side * 36, side * 112), 0.1)
		path(plaza, -5, 5, math.min(side * 18, side * 28), math.max(side * 18, side * 28), 0.1)
	end
	path(plaza, -114, 27, -4, 4, 0.1)

	-- Plaza redonda alrededor del punto de aparición
	fill(-22, 22, -22, 22, -12, -0.1, M.LeafyGrass)
	pillar(plaza, 0.6, 44, Vector3.new(0, -0.14, 0), Color3.fromRGB(150, 138, 125), M.Concrete, true)
	pillar(plaza, 0.6, 41, Vector3.new(0, -0.08, 0), Color3.fromRGB(205, 192, 172), M.Cobblestone, true)
	pillar(plaza, 0.6, 24, Vector3.new(0, -0.04, 0), Color3.fromRGB(240, 180, 60), M.Pavement, true)
	pillar(plaza, 0.6, 21, Vector3.new(0, 0, 0), Color3.fromRGB(205, 192, 172), M.Pavement, true)

	-- Farolas de los paseos
	for _, side in ipairs({ -1, 1 }) do
		for _, x in ipairs({ -88, -52, -15, 15, 52, 88 }) do
			plazaLamp(plaza, x, side * 26.5)
		end
		for _, z in ipairs({ 62, 88 }) do
			plazaLamp(plaza, -6.2, side * z)
		end
	end

	-- Guirnaldas de bombillas sobre la plaza redonda
	local bulbs = { Color3.fromRGB(255, 200, 90), Color3.fromRGB(255, 120, 90), Color3.fromRGB(120, 210, 255), Color3.fromRGB(160, 255, 140) }
	local poles = {}
	for i = 0, 7 do
		local angle = math.rad(22.5 + i * 45) -- dejan libres los cuatro caminos
		local at = Vector3.new(math.cos(angle) * 20, 0, math.sin(angle) * 20)
		pillar(plaza, 13, 0.5, at + Vector3.new(0, 6.5, 0), Color3.fromRGB(38, 44, 50), M.Metal, true, true)
		table.insert(poles, at + Vector3.new(0, 13, 0))
	end
	for i, from in ipairs(poles) do
		local to = poles[i % #poles + 1]
		local last = from
		-- El tramo 4 pasaría por delante del panel de clasificación
		for k = 1, i == 4 and 0 or 5 do
			local t = k / 5
			local at = from:Lerp(to, t) - Vector3.new(0, math.sin(t * math.pi) * 2, 0)
			block(plaza, Vector3.new(0.12, 0.12, (at - last).Magnitude), CFrame.lookAt((at + last) / 2, at), Color3.fromRGB(30, 30, 35))
			if k < 5 then
				ball(plaza, 0.8, at - Vector3.new(0, 0.5, 0), bulbs[(i + k) % #bulbs + 1], M.Neon)
			end
			last = at
		end
	end

	-- Arco de bienvenida sobre el camino que viene de la carretera
	for _, side in ipairs({ -1, 1 }) do
		local arch = group(plaza, "Arco")
		local z = side * 108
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
			text.Text = "DEMOLEDORES"
			text.Parent = gui
			local outline = Instance.new("UIStroke")
			outline.Color = Color3.fromRGB(224, 92, 30)
			outline.Thickness = 5
			outline.Parent = text
		end
	end

	-- Jardineras con flores junto a la plaza
	for _, side in ipairs({ -1, 1 }) do
		for _, x in ipairs({ -70, -34, 34, 70 }) do
			local box = group(plaza, "Jardinera")
			block(box, Vector3.new(13, 1.2, 3.4), CFrame.new(x, 0.6, side * 25), Color3.fromRGB(225, 215, 198), M.Marble, true, true)
			block(box, Vector3.new(12.4, 0.3, 2.8), CFrame.new(x, 1.15, side * 25), Color3.fromRGB(95, 70, 50), M.Ground)
			for k = -1, 1 do
				model(box, "Arbusto", CFrame.new(x + k * 4, 1, side * 25) * CFrame.Angles(0, k * 2, 0), 0.75)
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
		for dz = -100, 100, 20 do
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

-- Casas de la primera fila, con su escala
local HOUSES = {
	{ "Edificio1", 1.2 },
	{ "Edificio3", 1.3 },
	{ "Edificio2", 1.2 },
	{ "Edificio4", 1.3 },
	{ "Oficinas", 1.15 },
}

local function buildCity(world)
	local city = group(world, "Ciudad")
	-- Primera fila: casas con tiendas, sin repetir la de al lado
	local last = 0
	buildRing(43, 39, function(base)
		last = (last + random:NextInteger(0, #HOUSES - 2)) % #HOUSES + 1
		model(city, HOUSES[last][1], base, HOUSES[last][2] * random:NextNumber(0.97, 1.05), true)
	end)
	-- Detrás: rascacielos de cristal y de piedra, y edificios altos
	local count = 0
	buildRing(98, 54, function(base)
		count += 1
		if count % 3 == 0 then
			model(city, "RascacielosPiedra", base, random:NextNumber(0.85, 1.1))
		elseif count % 3 == 1 then
			model(city, "RascacielosCristal", base, random:NextNumber(1.25, 1.6))
		else
			model(city, count % 2 == 0 and "Edificio2" or "Edificio1", base, random:NextNumber(1.7, 2))
		end
	end)
	-- Horizonte
	for i = 1, 26 do
		local angle = i / 26 * math.pi * 2
		local distance = random:NextNumber(330, 430)
		local position = Vector3.new(math.cos(angle) * distance, 0, CENTER_Z + math.sin(angle) * distance)
		if position.Z > 90 then
			continue -- hacia el mar no hay rascacielos
		end
		local stone = i % 3 == 0
		model(
			city,
			stone and "RascacielosPiedra" or "RascacielosCristal",
			CFrame.new(position) * CFrame.Angles(0, i % 4 * math.pi / 2, 0),
			stone and random:NextNumber(1.1, 1.5) or random:NextNumber(1.9, 3),
			false,
			false
		)
	end
	-- Colinas detrás de la ciudad: bolas enormes medio enterradas
	for i = 1, 14 do
		local angle = (i + 0.5) / 14 * math.pi * 2
		local diameter = random:NextInteger(380, 560)
		local position = Vector3.new(math.cos(angle) * 720, -diameter * 0.32, CENTER_Z + math.sin(angle) * 720)
		if position.Z > 200 then
			position -= Vector3.new(0, diameter * 0.1, 0) -- islas en el mar, más bajitas
		end
		ball(city, diameter, position, Color3.fromRGB(90, 130, 85), M.Grass)
	end
end

-- Árbol: la copa no choca, solo el tronco
local function buildTree(parent, x: number, z: number)
	local autumn = random:NextNumber() < 0.28
	local base = CFrame.new(x, -0.2, z) * CFrame.Angles(0, random:NextNumber(0, 6), 0)
	model(parent, autumn and "Arbol2" or "Arbol1", base, random:NextNumber(0.85, 1.2))
	local trunk = pillar(parent, 8, 2, Vector3.new(x, 4, z), Color3.new(), nil, true)
	trunk.Transparency = 1
end

-- Sitios del interior donde no se planta nada: { xMin, xMax, zMin, zMax }
local CLEAR = {
	{ -125, 125, -48, -20 }, -- paseos
	{ -125, 125, 20, 48 },
	{ -118, 60, -9, 9 },
	{ -28, 28, -28, 28 }, -- plaza redonda
	{ -84, -40, -22, 22 }, -- fuente
	{ 18, 62, -20, 20 }, -- tienda
	{ 60, 125, -28, 28 }, -- material de obra
}
local function isClear(x: number, z: number): boolean
	if math.abs(z) > 44 then
		return false -- parcelas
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
		for _, z in ipairs({ 58, 74, 90 }) do
			buildTree(nature, -70, side * z)
			buildTree(nature, 70, side * z)
		end
		for x = -126, 126, 18 do
			if math.abs(x) > 12 then
				buildTree(nature, x, side * 108)
			end
		end
		for z = -90, 90, 18 do
			buildTree(nature, side * 138, z)
		end
	end
	-- Arbustos con flores en el césped de la plaza
	for _ = 1, 110 do
		local x, z = random:NextNumber(-132, 132), random:NextNumber(-44, 44)
		if isClear(x, z) then
			model(nature, "Arbusto", CFrame.new(x, -0.3, z) * CFrame.Angles(0, random:NextNumber(0, 6), 0), random:NextNumber(0.6, 1))
		end
	end
	for _, spot in ipairs({ { -100, 14 }, { -100, -14 }, { -90, 17 }, { -90, -17 } }) do
		buildTree(nature, spot[1], spot[2])
	end
end

local function buildPalm(parent, x: number, z: number)
	model(parent, "Palmera", CFrame.new(x, -0.6, z) * CFrame.Angles(0, random:NextNumber(0, 6), 0), random:NextNumber(1, 1.35))
	local trunk = pillar(parent, 8, 1.6, Vector3.new(x, 4, z), Color3.new(), nil, true)
	trunk.Transparency = 1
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

-- Fuente grande con bancos, a la izquierda del punto de aparición
local function buildPark(world)
	local park = group(world, "Parque")
	local center = Vector3.new(-62, 0, 0)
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
	water.Rate = 45
	water.Speed = NumberRange.new(8, 11)
	water.SpreadAngle = Vector2.new(14, 14)
	water.Acceleration = Vector3.new(0, -32, 0)
	water.Parent = jet

	for i = 0, 3 do
		local turn = CFrame.new(center) * CFrame.Angles(0, math.rad(45 + i * 90), 0)
		model(park, "Banco", turn * CFrame.new(0, 0.15, 15), 1.15, true)
	end
end

-- Grúa (la parte de arriba gira y la mueve el cliente) y material de obra
local function buildConstruction(world)
	local yellow = Color3.fromRGB(250, 190, 40)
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

	local yard = group(world, "Material")
	fill(64, 112, -26, 26, -12, -0.05, M.Ground)
	-- Caseta de los obreros
	block(yard, Vector3.new(9, 8, 16), CFrame.new(104, 4.4, -14), Color3.fromRGB(60, 130, 190), M.DiamondPlate, true, true)
	block(yard, Vector3.new(9.8, 0.6, 16.8), CFrame.new(104, 8.7, -14), Color3.fromRGB(235, 235, 235), M.Metal, true)
	block(yard, Vector3.new(0.3, 5.6, 3), CFrame.new(99.4, 3.2, -18), Color3.fromRGB(235, 235, 235), M.Metal)
	block(yard, Vector3.new(0.3, 2.6, 5), CFrame.new(99.4, 5, -11.5), Color3.fromRGB(255, 220, 150), M.Neon)
	-- Tubos apilados
	for _, tube in ipairs({ { 0, 1.5 }, { 3, 1.5 }, { 1.5, 4.1 } }) do
		local pipe = block(yard, Vector3.new(14, 3, 3), CFrame.new(102, tube[2], 17 + tube[1]), Color3.fromRGB(215, 120, 60), M.Metal, true, true)
		pipe.Shape = Enum.PartType.Cylinder
	end
	-- Palés de ladrillos y montón de arena
	for i = 0, 2 do
		block(yard, Vector3.new(4, 3, 4), CFrame.new(82 + i * 5, 1.9, -20), Color3.fromRGB(185, 95, 70), M.Brick, true, true)
		block(yard, Vector3.new(4.4, 0.4, 4.4), CFrame.new(82 + i * 5, 0.2, -20), Color3.fromRGB(160, 120, 75), M.Wood)
	end
	ball(yard, 16, Vector3.new(72, -4, -16), Color3.fromRGB(225, 195, 135), M.Sand, true)
	ball(yard, 11, Vector3.new(66, -3, -9), Color3.fromRGB(215, 185, 125), M.Sand, true)

	model(yard, "Excavadora", CFrame.new(78, 0, 15) * CFrame.Angles(0, math.rad(35), 0), 1, true)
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
	world:SetAttribute("CraneTop", CRANE + Vector3.new(0, CRANE_HEIGHT, 0))

	setupLight()
	buildGround(world)
	buildPlaza(world)
	buildRoad(world)
	buildCity(world)
	buildNature(world)
	buildBeach(world)
	buildPark(world)
	buildConstruction(world)

	world.Parent = workspace
end

return WorldService
