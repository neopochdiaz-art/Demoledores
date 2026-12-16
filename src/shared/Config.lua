--[[
	Config: todos los números del juego en un solo sitio.
	Si quieres cambiar precios, daño, tamaños o recompensas, cámbialos aquí.
]]

local Config = {}

-- Dinero con el que empieza un jugador nuevo
Config.StartingMoney = 0

-- Mazos (se compran una vez y son tuyos para siempre).
-- En la mochila solo llevas el MEJOR que tengas.
--   price    = precio en la tienda (0 = gratis, se da al empezar)
--   damage   = vida que quita a cada bloque golpeado
--   radius   = radio (en studs) del golpe: rompe varios bloques cerca del impacto
--   range    = distancia máxima desde el jugador hasta el punto golpeado
--   cooldown = segundos entre golpes
--   force    = empuje que reciben los bloques que se sueltan
--   look     = aspecto: colores, materiales y efectos (brillo, destellos, estela)
Config.Hammers = {
	{
		id = "MazoMadera",
		name = "Mazo de madera",
		price = 0,
		damage = 1,
		radius = 2.5,
		range = 14,
		cooldown = 0.6,
		force = 40,
		look = {
			handle = Color3.fromRGB(120, 80, 45),
			handleMaterial = Enum.Material.Wood,
			head = Color3.fromRGB(170, 125, 80),
			headMaterial = Enum.Material.WoodPlanks,
			headSize = Vector3.new(1, 1, 1.8),
		},
	},
	{
		id = "MazoPiedra",
		name = "Mazo de piedra",
		price = 150,
		damage = 2,
		radius = 3,
		range = 14,
		cooldown = 0.6,
		force = 50,
		look = {
			handle = Color3.fromRGB(110, 75, 45),
			handleMaterial = Enum.Material.Wood,
			head = Color3.fromRGB(120, 120, 115),
			headMaterial = Enum.Material.Slate,
			headSize = Vector3.new(1.2, 1.2, 2),
			cap = Color3.fromRGB(90, 90, 85),
		},
	},
	{
		id = "MazoHierro",
		name = "Mazo de hierro",
		price = 600,
		damage = 3,
		radius = 3.5,
		range = 15,
		cooldown = 0.55,
		force = 60,
		look = {
			handle = Color3.fromRGB(90, 60, 40),
			handleMaterial = Enum.Material.Wood,
			head = Color3.fromRGB(70, 70, 75),
			headMaterial = Enum.Material.Metal,
			headSize = Vector3.new(1.2, 1.2, 2.2),
			cap = Color3.fromRGB(40, 40, 45),
			grip = Color3.fromRGB(30, 30, 30),
		},
	},
	{
		id = "MazoAcero",
		name = "Mazo de acero",
		price = 1800,
		damage = 5,
		radius = 4,
		range = 16,
		cooldown = 0.5,
		force = 75,
		look = {
			handle = Color3.fromRGB(35, 35, 40),
			handleMaterial = Enum.Material.Metal,
			head = Color3.fromRGB(90, 120, 160),
			headMaterial = Enum.Material.DiamondPlate,
			headSize = Vector3.new(1.3, 1.3, 2.4),
			cap = Color3.fromRGB(255, 200, 40),
			capMaterial = Enum.Material.Neon,
			grip = Color3.fromRGB(255, 200, 40),
		},
	},
	{
		id = "MazoOro",
		name = "Mazo de oro",
		price = 5000,
		damage = 8,
		radius = 4.5,
		range = 17,
		cooldown = 0.5,
		force = 90,
		look = {
			handle = Color3.fromRGB(25, 25, 30),
			handleMaterial = Enum.Material.SmoothPlastic,
			head = Color3.fromRGB(255, 195, 50),
			headMaterial = Enum.Material.Foil,
			headSize = Vector3.new(1.4, 1.4, 2.6),
			cap = Color3.fromRGB(255, 240, 180),
			grip = Color3.fromRGB(255, 195, 50),
			glow = Color3.fromRGB(255, 210, 100),
			sparkles = Color3.fromRGB(255, 230, 120),
		},
	},
	{
		id = "MazoRubi",
		name = "Mazo de rubí",
		price = 14000,
		damage = 13,
		radius = 5.5,
		range = 18,
		cooldown = 0.45,
		force = 110,
		look = {
			handle = Color3.fromRGB(20, 20, 25),
			handleMaterial = Enum.Material.Metal,
			head = Color3.fromRGB(220, 20, 60),
			headMaterial = Enum.Material.Glass,
			headSize = Vector3.new(1.5, 1.5, 2.8),
			cap = Color3.fromRGB(255, 80, 110),
			capMaterial = Enum.Material.Neon,
			grip = Color3.fromRGB(200, 200, 210),
			glow = Color3.fromRGB(255, 60, 90),
			sparkles = Color3.fromRGB(255, 120, 150),
			trail = Color3.fromRGB(255, 60, 90),
		},
	},
	{
		id = "MazoCosmico",
		name = "Mazo cósmico",
		price = 40000,
		damage = 22,
		radius = 7,
		range = 20,
		cooldown = 0.4,
		force = 150,
		look = {
			handle = Color3.fromRGB(30, 10, 50),
			handleMaterial = Enum.Material.Neon,
			head = Color3.fromRGB(130, 60, 255),
			headMaterial = Enum.Material.Neon,
			headSize = Vector3.new(1.7, 1.7, 3.2),
			cap = Color3.fromRGB(80, 220, 255),
			capMaterial = Enum.Material.Neon,
			grip = Color3.fromRGB(255, 255, 255),
			glow = Color3.fromRGB(150, 100, 255),
			sparkles = Color3.fromRGB(180, 220, 255),
			trail = Color3.fromRGB(80, 220, 255),
			rainbow = true,
		},
	},
}

-- Consumibles: se compran por unidades y se gastan al usarlos.
Config.Consumables = {
	{
		id = "Dinamita",
		name = "Dinamita",
		price = 120, -- por unidad
		damage = 6,
		radius = 9,
		range = 40,
		cooldown = 1,
		force = 110,
		color = Color3.fromRGB(200, 40, 40),
		explosive = true, -- se coloca donde apuntas y explota tras la mecha
		fuse = 1.5, -- segundos de mecha
	},
	{
		id = "Bola",
		name = "Bola de demolición",
		price = 350, -- por unidad
		damage = 8,
		radius = 4.5,
		range = 0,
		cooldown = 1.5,
		force = 60,
		color = Color3.fromRGB(45, 45, 50),
		projectile = true, -- lanza una bola de hierro gigante con física real
		speed = 130, -- velocidad de lanzamiento
		lifetime = 5, -- segundos hasta que la bola desaparece
	},
}

-- Todas las herramientas juntas (mazos + consumibles)
Config.Tools = {}
for _, hammer in ipairs(Config.Hammers) do
	hammer.kind = "hammer"
	table.insert(Config.Tools, hammer)
end
for _, item in ipairs(Config.Consumables) do
	item.kind = "consumable"
	table.insert(Config.Tools, item)
end

-- Busca una herramienta por su id
function Config.GetTool(id: string)
	for _, tool in ipairs(Config.Tools) do
		if tool.id == id then
			return tool
		end
	end
	return nil
end

-- Contratos de demolición: cada uno desbloquea el siguiente.
-- La obra construye el contrato más alto que tenga desbloqueado algún jugador del servidor.
--   floors = plantas, width/depth = bloques de ancho/fondo
--   reward = dinero para CADA jugador que haya ayudado a demolerlo
--   blockMoney = dinero por cada bloque que rompes
--   toughness = multiplica la vida de los bloques (edificios más duros)
--   tnt = bloques de TNT escondidos en las paredes
--   style = ladrillo, acero, cristal, piedra u oro
Config.Contracts = {
	{ name = "Caseta", floors = 1, width = 4, depth = 4, reward = 50, blockMoney = 1, toughness = 2, tnt = 0, style = "ladrillo" },
	{ name = "Casa", floors = 2, width = 6, depth = 5, reward = 150, blockMoney = 1, toughness = 3, tnt = 1, style = "ladrillo" },
	{ name = "Bloque de pisos", floors = 3, width = 6, depth = 6, reward = 400, blockMoney = 2, toughness = 5, tnt = 2, style = "ladrillo" },
	{ name = "Torre", floors = 4, width = 5, depth = 5, reward = 900, blockMoney = 3, toughness = 8, tnt = 2, style = "ladrillo" },
	{ name = "Hotel", floors = 4, width = 6, depth = 5, reward = 1800, blockMoney = 5, toughness = 12, tnt = 2, style = "ladrillo" },
	{ name = "Rascacielos de acero", floors = 6, width = 4, depth = 4, reward = 3500, blockMoney = 8, toughness = 18, tnt = 2, style = "acero" },
	{ name = "Torre de cristal", floors = 7, width = 4, depth = 4, reward = 7000, blockMoney = 12, toughness = 26, tnt = 2, style = "cristal" },
	{ name = "Fortaleza", floors = 3, width = 6, depth = 6, reward = 12000, blockMoney = 18, toughness = 38, tnt = 3, style = "piedra" },
	{ name = "Megatorre", floors = 5, width = 5, depth = 5, reward = 20000, blockMoney = 25, toughness = 55, tnt = 3, style = "acero" },
	{ name = "Palacio dorado", floors = 3, width = 6, depth = 6, reward = 40000, blockMoney = 40, toughness = 75, tnt = 3, style = "oro" },
}

-- Rangos: tu nivel es el contrato más alto que tienes desbloqueado.
-- ¡El objetivo final es demoler el Palacio dorado y ser "Dios de la demolición"!
Config.Ranks = {
	"Aprendiz",
	"Peón",
	"Albañil",
	"Capataz",
	"Jefe de obra",
	"Ingeniero",
	"Experto en explosivos",
	"Maestro demoledor",
	"Leyenda",
	"Leyenda de oro",
	"Dios de la demolición", -- tras completar el último contrato
}

function Config.GetRank(level: number): string
	return Config.Ranks[math.clamp(level, 1, #Config.Ranks)]
end

-- Clasificación global (por dinero ganado en total)
Config.LeaderboardName = "Demoledores_Ranking_v1"
Config.LeaderboardRefresh = 30 -- segundos entre actualizaciones del panel

-- Tienda física
Config.Shop = {
	Position = Vector3.new(40, 0, 0), -- centro de la tienda (a la derecha del punto de aparición)
	ConsumableBundles = { 1, 5 }, -- se puede comprar de 1 en 1 o de 5 en 5
}

-- Bloque dorado: uno por edificio, en la planta baja. ¡Rómpelo tú para ganar el premio!
-- Premio = esta parte de la recompensa del contrato
Config.GoldBonusShare = 0.25

-- Construcción
Config.Building = {
	CellSize = 4, -- ancho y fondo de cada bloque (studs)
	WallHeight = 4, -- alto de cada bloque de pared
	WallThickness = 1, -- grosor de las paredes (las esquinas son pilares macizos)
	WallBlocksPerFloor = 2, -- bloques de pared apilados por planta
	SlabHeight = 1, -- grosor del suelo/techo
	WindowChance = 0.25, -- probabilidad de que un bloque de pared sea ventana
	MaxParts = 340, -- límite de piezas por edificio (rendimiento en móvil)
	FurniturePerFloor = 3, -- muebles por planta
	MaxFurnitureParts = 70, -- límite de piezas de muebles por edificio
	WallHealth = 2,
	SlabHealth = 2,
	WindowHealth = 1,
	-- Parcelas: 8 obras, una por jugador, en dos filas a los lados de la plaza
	PlotPositions = {
		Vector3.new(-105, 0, -75),
		Vector3.new(-35, 0, -75),
		Vector3.new(35, 0, -75),
		Vector3.new(105, 0, -75),
		Vector3.new(-105, 0, 75),
		Vector3.new(-35, 0, 75),
		Vector3.new(35, 0, 75),
		Vector3.new(105, 0, 75),
	},
	PlotHalfSize = 26, -- cada parcela mide 52x52 studs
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
	BlocksPerLevel = 5, -- cada 5 bloques seguidos, +1 al multiplicador
	MaxMultiplier = 5,
}

-- Volumen general de los efectos (1 = normal, 0.5 = la mitad)
Config.SoundVolume = 0.35

-- Sonidos (ids de la Creator Store de Roblox)
Config.Sounds = {
	Hit = "rbxassetid://9119049891",
	Break = "rbxassetid://9118588165",
	Debris = "rbxassetid://9118691958",
	Glass = "rbxassetid://9120369181",
	Explosion = "rbxassetid://138533090376585",
}

-- Guardado
Config.DataStoreName = "Demoledores_v2" -- v2: nueva progresión (empieza de cero)
Config.AutoSaveInterval = 120

return Config
