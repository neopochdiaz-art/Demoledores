--[[
	Config: todos los números del juego en un solo sitio.
	Si quieres cambiar precios, daño, tamaños o recompensas, cámbialos aquí.
]]

local Config = {}

-- Dinero con el que empieza un jugador nuevo
Config.StartingMoney = 0

-- Herramientas. El orden de la lista es el orden en la tienda.
--   price    = precio en la tienda (0 = gratis, se da al empezar)
--   damage   = vida que quita a cada bloque golpeado
--   radius   = radio (en studs) del golpe: rompe varios bloques cerca del impacto
--   range    = distancia máxima desde el jugador hasta el punto golpeado
--   cooldown = segundos entre golpes
--   force    = empuje que reciben los bloques que se sueltan
Config.Tools = {
	{
		id = "Mazo",
		name = "Mazo",
		price = 0,
		damage = 1,
		radius = 2.5,
		range = 14,
		cooldown = 0.6,
		force = 40,
		color = Color3.fromRGB(120, 120, 125),
	},
	{
		id = "MazoAcero",
		name = "Mazo de acero",
		price = 300,
		damage = 2,
		radius = 4,
		range = 16,
		cooldown = 0.55,
		force = 70,
		color = Color3.fromRGB(70, 110, 160),
	},
	{
		id = "Dinamita",
		name = "Dinamita",
		price = 800,
		damage = 4,
		radius = 9,
		range = 40,
		cooldown = 3,
		force = 110,
		color = Color3.fromRGB(200, 40, 40),
		explosive = true, -- se coloca donde apuntas y explota tras la mecha
		fuse = 1.5, -- segundos de mecha
	},
	{
		id = "Bola",
		name = "Bola de demolición",
		price = 2500,
		damage = 3,
		radius = 4.5,
		range = 0,
		cooldown = 2.5,
		force = 60,
		color = Color3.fromRGB(45, 45, 50),
		projectile = true, -- lanza una bola de hierro gigante con física real
		speed = 130, -- velocidad de lanzamiento
		lifetime = 5, -- segundos hasta que la bola desaparece
	},
}

-- Busca una herramienta por su id
function Config.GetTool(id: string)
	for _, tool in ipairs(Config.Tools) do
		if tool.id == id then
			return tool
		end
	end
	return nil
end

-- Contratos de demolición (edificios). Se van alternando en la obra.
--   floors = plantas, width/depth = bloques de ancho/fondo
--   reward = dinero para CADA jugador que haya ayudado a demolerlo
--   toughness = multiplica la vida de los bloques (edificios más duros)
--   style = "ladrillo" o "acero" (aspecto del edificio)
Config.Contracts = {
	{ name = "Caseta", floors = 1, width = 4, depth = 4, reward = 60, toughness = 1, style = "ladrillo" },
	{ name = "Casa", floors = 2, width = 6, depth = 5, reward = 140, toughness = 1, style = "ladrillo" },
	{ name = "Bloque de pisos", floors = 3, width = 6, depth = 6, reward = 260, toughness = 1, style = "ladrillo" },
	{ name = "Torre", floors = 4, width = 5, depth = 5, reward = 450, toughness = 1.5, style = "ladrillo" },
	{ name = "Rascacielos", floors = 6, width = 4, depth = 4, reward = 900, toughness = 2, style = "acero" },
}

-- Bloque dorado: uno por edificio, en la planta baja. ¡Rómpelo tú para ganar el premio!
Config.GoldBonus = 50

-- Bloques de TNT por edificio: explotan al romperse
Config.TntPerBuilding = 2

-- Construcción
Config.Building = {
	CellSize = 4, -- ancho y fondo de cada bloque (studs)
	WallHeight = 4, -- alto de cada bloque de pared
	WallThickness = 1, -- grosor de las paredes (las esquinas son pilares macizos)
	WallBlocksPerFloor = 2, -- bloques de pared apilados por planta
	SlabHeight = 1, -- grosor del suelo/techo
	WindowChance = 0.25, -- probabilidad de que un bloque de pared sea ventana
	MaxParts = 320, -- límite de piezas por edificio (rendimiento en móvil)
	FurniturePerFloor = 3, -- muebles por planta
	MaxFurnitureParts = 70, -- límite de piezas de muebles por edificio
	WallHealth = 2,
	SlabHealth = 2,
	WindowHealth = 1,
	PlotPosition = Vector3.new(0, 0, -45), -- dónde está la obra
}

-- Demolición
Config.Demolition = {
	CompletePercent = 0.8, -- 80% destruido = contrato completado
	ImpactSpeed = 30, -- velocidad a la que un trozo que cae rompe lo que toca
	CheckInterval = 0.5, -- cada cuánto se calcula el progreso (segundos)
	DebrisLifetime = 10, -- segundos que duran los escombros sueltos
	MaxLooseDebris = 150, -- si hay más escombros que esto, se borran los más viejos
	NextBuildingDelay = 5, -- segundos hasta que aparece el siguiente edificio
}

-- Física de la demolición
Config.Physics = {
	MaxOverhang = 3, -- pasos en horizontal que aguanta un bloque sin apoyo debajo
	CollapseBatch = 25, -- bloques que se sueltan por vuelta (derrumbe en cascada)
	DetachShrink = 0.96, -- al soltarse, el bloque encoge un poco para no atascarse
	Spin = 8, -- giro que reciben los bloques que salen volando
	FragmentScatter = 12, -- fuerza con la que se separan los trozos
	MaxFragments = 160, -- límite de trozos a la vez (rendimiento)
	FragmentLifetime = 6, -- segundos que duran los trozos
}

-- Combos: golpes seguidos rompiendo bloques suben el multiplicador
Config.Combo = {
	Window = 2, -- segundos para seguir el combo
	MoneyPerBlock = 1, -- dinero por cada bloque que sueltas
	BlocksPerLevel = 5, -- cada 5 bloques seguidos, +1 al multiplicador
	MaxMultiplier = 5,
}

-- Sonidos (ids de la Creator Store de Roblox)
Config.Sounds = {
	Hit = "rbxassetid://9119049891",
	Break = "rbxassetid://9118588165",
	Debris = "rbxassetid://9118691958",
	Glass = "rbxassetid://9120369181",
	Explosion = "rbxassetid://138533090376585",
}

-- Guardado
Config.DataStoreName = "Demoledores_v1"
Config.AutoSaveInterval = 120

return Config
