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
	- Los adornos (ventanas, balcones, tejados...) van pegados a un bloque: no chocan,
	  no cuentan para el porcentaje y desaparecen cuando se rompe su bloque.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Adornos = require(script.Parent.Adornos)
local DataService = require(script.Parent.DataService)
local Furniture = require(script.Parent.Furniture)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local BuildingService = {}

local B = Config.Building
local D = Config.Demolition
local P = Config.Physics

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
	plots[i] = { index, center, flip (1 o -1: hacia dónde mira la entrada), owner, building, signs }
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

-- Estilos de edificio: de qué están hechas las paredes (peso y física)
local STYLES = {
	ladrillo = "wall",
	acero = "steel",
	cristal = "steel",
	piedra = "stone",
	oro = "goldwall",
}

local MAX_TRIMS = 320 -- límite de adornos por edificio (rendimiento en móvil)

local M = Enum.Material
local rgb = Color3.fromRGB
--[[
	Aspecto de cada contrato (si no está aquí, se usa el de su estilo).
	walls = posibles fachadas { material, color }   corner = esquinas { material, color }
	trim = marcos y cornisas   roof = "tejado", "azotea" o "almenas"
	curtain = { color del cristal } para fachadas enteras de cristal
	balcony, band, flowers, ac = balcones, franjas entre plantas, flores, aires de pared
	shop = rótulo de la tienda de abajo   awning = toldo   top = aparatos de la azotea
]]
local LOOKS = {
	["Caseta"] = {
		walls = { { M.WoodPlanks, rgb(126, 160, 146) }, { M.WoodPlanks, rgb(176, 92, 74) }, { M.WoodPlanks, rgb(112, 146, 178) } },
		trim = rgb(242, 238, 228),
		roof = "tejado",
		roofColor = rgb(98, 72, 62),
		roofMaterial = M.RoofShingles,
		flowers = true,
		chimney = true,
	},
	["Casa"] = {
		walls = { { M.Plaster, rgb(238, 222, 188) }, { M.Plaster, rgb(206, 220, 226) }, { M.Plaster, rgb(232, 196, 170) } },
		corner = { M.Brick, rgb(172, 98, 76) },
		trim = rgb(248, 246, 240),
		roof = "tejado",
		roofColor = rgb(178, 84, 58),
		roofMaterial = M.ClayRoofTiles,
		flowers = true,
		balcony = true,
		band = true,
		chimney = true,
	},
	["Bloque de pisos"] = {
		walls = { { M.Brick, rgb(168, 84, 64) }, { M.Brick, rgb(188, 140, 98) } },
		corner = { M.Brick, rgb(128, 66, 54) },
		trim = rgb(232, 222, 202),
		roof = "azotea",
		balcony = true,
		band = true,
		ac = true,
		shop = "PANADERÍA",
		awning = "ToldoRojo",
		top = { "Deposito", "AireAzotea" },
	},
	["Torre"] = {
		walls = { { M.Concrete, rgb(214, 206, 192) }, { M.Plaster, rgb(226, 204, 168) } },
		corner = { M.Concrete, rgb(70, 110, 118) },
		trim = rgb(58, 92, 100),
		roof = "azotea",
		balcony = true,
		band = true,
		ac = true,
		shop = "CAFETERÍA",
		awning = "ToldoVerde",
		top = { "AireAzotea", "Antena", "AireAzotea" },
	},
	["Hotel"] = {
		walls = { { M.Plaster, rgb(240, 214, 200) }, { M.Plaster, rgb(244, 232, 206) } },
		corner = { M.Limestone, rgb(236, 226, 206) },
		trim = rgb(214, 172, 92),
		roof = "azotea",
		balcony = true,
		band = true,
		flowers = true,
		shop = "★ RECEPCIÓN ★",
		awning = "ToldoAzul",
		bigSign = "HOTEL",
		top = { "AireAzotea", "Deposito" },
	},
	["Rascacielos de acero"] = {
		walls = { { M.Metal, rgb(128, 138, 150) } },
		corner = { M.Metal, rgb(122, 132, 146) },
		trim = rgb(96, 104, 116),
		curtain = { rgb(120, 164, 196), rgb(104, 148, 182) },
		roof = "azotea",
		band = true,
		top = { "Antena", "AireAzotea", "AireAzotea" },
	},
	["Torre de cristal"] = {
		walls = { { M.Metal, rgb(214, 222, 230) } },
		corner = { M.Glass, rgb(74, 138, 172) },
		trim = rgb(236, 240, 244),
		curtain = { rgb(86, 160, 196), rgb(104, 178, 210) },
		roof = "azotea",
		band = true,
		top = { "AireAzotea", "Antena" },
	},
	["Fortaleza"] = {
		walls = { { M.Cobblestone, rgb(146, 140, 130) } },
		corner = { M.Slate, rgb(112, 108, 102) },
		trim = rgb(92, 86, 80),
		roof = "almenas",
		band = true,
		flags = rgb(176, 40, 44),
	},
	["Megatorre"] = {
		walls = { { M.Metal, rgb(52, 56, 68) } },
		corner = { M.DiamondPlate, rgb(38, 42, 52) },
		trim = rgb(28, 30, 38),
		curtain = { rgb(40, 66, 96) },
		roof = "azotea",
		neon = rgb(60, 220, 255),
		band = true,
		top = { "Antena", "AireAzotea", "Antena" },
	},
	["Palacio dorado"] = {
		walls = { { M.Marble, rgb(246, 238, 222) } },
		corner = { M.Foil, rgb(255, 204, 72) },
		trim = rgb(236, 182, 56),
		roof = "almenas",
		balcony = true,
		band = true,
		domes = rgb(255, 206, 80),
		flags = rgb(120, 40, 150),
	},
}
-- Los 10 contratos nuevos (ronda 19): cada uno con algo que lo distingue a simple vista
--   neonSign = { texto, color } letrero vertical de neón en la esquina de la fachada
--   canopy = { color, texto } marquesina con surtidores delante de la puerta (gasolinera)
--   fireEscape = color de la escalera de incendios del lateral
--   stacks = chimeneas de fábrica que echan humo · columns = columnas en la fachada
--   spire = color de la aguja de la azotea (con luz roja arriba) · bulbs = bombillas en el cartel
--   lit = parte de las ventanas con la luz encendida · signBack/signText = colores del cartel
--   roof = "sierra": tejado de fábrica en dientes de sierra con claraboyas
LOOKS["Cobertizo"] = {
	walls = { { M.WoodPlanks, rgb(150, 120, 86) }, { M.WoodPlanks, rgb(120, 140, 110) } },
	trim = rgb(90, 70, 52),
	roof = "tejado",
	roofColor = rgb(150, 156, 162),
	roofMaterial = M.Metal,
	flowers = true,
}
LOOKS["Pizzería"] = {
	walls = { { M.Brick, rgb(186, 90, 64) }, { M.Plaster, rgb(240, 226, 196) } },
	corner = { M.Brick, rgb(140, 66, 50) },
	trim = rgb(40, 120, 60),
	roof = "azotea",
	shop = "🍕 PIZZERÍA",
	awning = "ToldoRojo",
	neonSign = { "PIZZA", rgb(255, 120, 60) },
	top = { "AireAzotea" },
	lit = 0.4,
}
LOOKS["Gasolinera"] = {
	walls = { { M.SmoothPlastic, rgb(240, 240, 236) } },
	corner = { M.Metal, rgb(210, 40, 40) },
	trim = rgb(210, 40, 40),
	roof = "azotea",
	shop = "TIENDA 24H",
	canopy = { rgb(220, 40, 40), "⛽ GAS" },
	neon = rgb(255, 70, 70),
	band = true,
	lit = 0.5,
}
LOOKS["Pisos con escalera de incendios"] = {
	walls = { { M.Brick, rgb(150, 66, 52) }, { M.Brick, rgb(120, 60, 50) } },
	corner = { M.Brick, rgb(100, 50, 42) },
	trim = rgb(210, 200, 186),
	roof = "azotea",
	band = true,
	ac = true,
	fireEscape = rgb(40, 42, 48),
	shop = "LAVANDERÍA",
	awning = "ToldoVerde",
	top = { "Deposito", "AireAzotea" },
	lit = 0.35,
}
LOOKS["Cine"] = {
	walls = { { M.Plaster, rgb(70, 40, 90) }, { M.Plaster, rgb(110, 30, 50) } },
	corner = { M.Concrete, rgb(40, 30, 50) },
	trim = rgb(255, 200, 70),
	roof = "azotea",
	band = true,
	shop = "🎬 TAQUILLA",
	awning = "ToldoAzul",
	bigSign = "CINE",
	bulbs = true,
	signBack = rgb(30, 20, 40),
	signText = rgb(255, 220, 90),
	neonSign = { "CINE", rgb(255, 60, 200) },
	lit = 0.5,
}
LOOKS["Fábrica"] = {
	walls = { { M.Metal, rgb(112, 130, 146) }, { M.Metal, rgb(160, 120, 80) } },
	corner = { M.Brick, rgb(130, 70, 56) },
	trim = rgb(230, 190, 40),
	roof = "sierra",
	stacks = 2,
	shop = "⚙️ FÁBRICA",
	lit = 0.3,
}
LOOKS["Centro comercial"] = {
	walls = { { M.Concrete, rgb(236, 236, 240) } },
	corner = { M.Concrete, rgb(220, 222, 228) },
	trim = rgb(255, 255, 255),
	curtain = { rgb(90, 190, 200), rgb(110, 205, 215) },
	roof = "azotea",
	band = true,
	neon = rgb(255, 80, 200),
	bigSign = "🛍️ MALL",
	signBack = rgb(255, 80, 160),
	signText = rgb(255, 255, 255),
	top = { "AireAzotea", "AireAzotea", "Deposito" },
}
LOOKS["Museo"] = {
	walls = { { M.Limestone, rgb(232, 224, 206) } },
	corner = { M.Marble, rgb(244, 240, 232) },
	trim = rgb(250, 248, 240),
	roof = "almenas",
	band = true,
	columns = true,
	bigSign = "MUSEO",
	signBack = rgb(230, 222, 204),
	signText = rgb(80, 64, 40),
	flags = rgb(40, 90, 170),
}
LOOKS["Torre de la tele"] = {
	walls = { { M.Metal, rgb(230, 230, 234) }, { M.Metal, rgb(200, 50, 50) } },
	corner = { M.Metal, rgb(200, 50, 50) },
	trim = rgb(255, 255, 255),
	roof = "azotea",
	band = true,
	spire = rgb(220, 60, 60),
	top = { "Antena", "Antena" },
	lit = 0.3,
}
LOOKS["Casino"] = {
	walls = { { M.Plaster, rgb(70, 20, 80) } },
	corner = { M.Marble, rgb(48, 16, 58) },
	trim = rgb(255, 210, 80),
	roof = "azotea",
	band = true,
	neon = rgb(255, 210, 60),
	bigSign = "🎰 CASINO",
	bulbs = true,
	signBack = rgb(120, 20, 40),
	signText = rgb(255, 230, 120),
	neonSign = { "777", rgb(255, 60, 60) },
	shop = "★ ENTRADA ★",
	awning = "ToldoRojo",
	lit = 0.6,
}
-- Detalles extra en algunos de los de antes
LOOKS["Rascacielos de acero"].spire = rgb(180, 186, 196)
LOOKS["Torre de cristal"].lit = 0.35
LOOKS["Megatorre"].spire = rgb(60, 220, 255)
LOOKS["Hotel"].bulbs = true

local STYLE_LOOKS = {
	ladrillo = LOOKS["Bloque de pisos"],
	acero = LOOKS["Rascacielos de acero"],
	cristal = LOOKS["Torre de cristal"],
	piedra = LOOKS["Fortaleza"],
	oro = LOOKS["Palacio dorado"],
}

--[[
	Estilos de rebirth (Config.RebirthThemes): cambian los materiales y colores de cualquier
	edificio, pero no su forma. band = material de las franjas entre plantas
	floors = suelos, deck = azotea, glass = cristales de las ventanas
]]
local THEMES = {
	neon = {
		walls = { { M.SmoothPlastic, rgb(44, 40, 78) }, { M.SmoothPlastic, rgb(30, 48, 82) } },
		corner = { M.Metal, rgb(26, 26, 46) },
		trim = rgb(255, 70, 200),
		band = M.Neon,
		roofColor = rgb(56, 36, 96),
		roofMaterial = M.SmoothPlastic,
		curtain = { rgb(70, 60, 150), rgb(40, 90, 160) },
		neon = rgb(60, 220, 255),
		floors = rgb(70, 66, 100),
		deck = rgb(44, 42, 66),
		glass = { rgb(255, 220, 130), rgb(110, 240, 255), rgb(255, 130, 220) },
	},
	hielo = {
		walls = { { M.Ice, rgb(96, 176, 226) }, { M.Ice, rgb(120, 196, 236) } },
		corner = { M.Glacier, rgb(150, 210, 242) },
		trim = rgb(238, 250, 255),
		band = M.Snow,
		roofColor = rgb(246, 250, 255),
		roofMaterial = M.Snow,
		curtain = { rgb(150, 214, 244), rgb(176, 228, 250) },
		floors = rgb(206, 226, 238),
		deck = rgb(240, 246, 252),
		glass = { rgb(140, 206, 240), rgb(170, 224, 250) },
	},
	lava = {
		walls = { { M.Basalt, rgb(74, 62, 62) }, { M.Basalt, rgb(90, 66, 58) } },
		corner = { M.CrackedLava, rgb(255, 104, 34) },
		trim = rgb(255, 112, 30),
		band = M.Neon,
		roofColor = rgb(58, 48, 50),
		roofMaterial = M.Basalt,
		curtain = { rgb(220, 84, 30), rgb(255, 140, 50) },
		floors = rgb(84, 70, 68),
		deck = rgb(60, 52, 52),
		glass = { rgb(255, 150, 50), rgb(255, 196, 90) },
	},
	oro = {
		walls = { { M.Foil, rgb(255, 206, 84) }, { M.Plaster, rgb(255, 232, 176) } },
		corner = { M.Foil, rgb(236, 166, 44) },
		trim = rgb(255, 248, 226),
		band = M.Foil,
		roofColor = rgb(222, 156, 36),
		roofMaterial = M.Foil,
		curtain = { rgb(255, 214, 110), rgb(255, 228, 150) },
		floors = rgb(240, 222, 180),
		deck = rgb(228, 190, 104),
		glass = { rgb(255, 236, 180), rgb(160, 206, 226) },
	},
}

-- Edificios raros (Config.RareBuildings): se pintan encima de lo ya construido,
-- con brillos alrededor y un cartel. El gigante solo tiene plantas de más.
local RARE_PAINT = {
	embrujado = function(part: BasePart, i: number)
		part.Material = M.Slate
		part.Color = i % 4 == 0 and rgb(70, 100, 72) or rgb(66, 54, 92)
	end,
	caramelo = function(part: BasePart, i: number)
		part.Material = M.SmoothPlastic
		part.Color = ({ rgb(255, 95, 170), rgb(255, 250, 252), rgb(80, 220, 170) })[i % 3 + 1]
	end,
	arcoiris = function(part: BasePart)
		part.Material = M.SmoothPlastic
		part.Color = Color3.fromHSV((part.Position.Y / 7 + part.Position.X / 13) % 1, 0.75, 1)
	end,
}
local function makeRare(building, rare)
	local paint = RARE_PAINT[rare.id]
	if paint then
		local i = 0
		for part in pairs(building.parts) do
			i += 1
			if part.Name ~= "window" and part.Name ~= "tnt" and part.Name ~= "gold" and part.Name ~= "goldwall" then
				paint(part, i)
			end
		end
	end
	local cf, size = building.model:GetBoundingBox()
	local box = Instance.new("Part")
	box.Name = "Raro"
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	box.Transparency = 1
	box.Size = size + Vector3.new(4, 0, 4)
	box.CFrame = cf
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Shape = Enum.ParticleEmitterShape.Box
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(rare.color)
	sparkles.LightEmission = 1
	sparkles.Rate = 26
	sparkles.Lifetime = NumberRange.new(1.5, 2.5)
	sparkles.Speed = NumberRange.new(1, 3)
	sparkles.Size = NumberSequence.new(1.6, 0)
	sparkles.Parent = box
	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromScale(16, 4)
	sign.StudsOffset = Vector3.new(0, size.Y / 2 + 2.5, 0)
	sign.MaxDistance = 250
	sign.LightInfluence = 0
	sign.Parent = box
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.LuckiestGuy
	text.TextScaled = true
	text.TextColor3 = rare.color
	text.TextStrokeTransparency = 0
	text.Text = rare.icon .. " ¡RARO: " .. rare.name .. "! x" .. rare.reward
	text.Parent = sign
	box.Parent = building.model
end

-- Aspecto de un contrato con el estilo de rebirth del dueño encima
local function themedLook(look, theme)
	if not theme then
		return look
	end
	local themed = table.clone(look)
	for _, field in ipairs({ "walls", "corner", "trim", "roofColor", "roofMaterial", "neon" }) do
		themed[field] = theme[field]
	end
	themed.curtain = look.curtain and theme.curtain
	themed.domes = look.domes and theme.trim
	themed.flags = look.flags and theme.trim
	return themed
end

-- Cristales: casi todos reflejan el cielo y algunos tienen la luz encendida
local GLASS_COLORS = { rgb(120, 170, 200), rgb(120, 170, 200), rgb(96, 146, 180), rgb(255, 214, 140) }

-- Función que paga los bloques rotos (la pone ToolService). Se usa para la TNT en cadena.
local rewardHandler: ((Player, number, number) -> ())? = nil
-- Da el premio del cofre de obra (la pone ToolService)
local chestHandler: ((Player, any) -> string)? = nil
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

-- Abre el cofre de obra y le da el premio al jugador
local function openChest(player: Player)
	local chest = current.chest
	if not chest then
		return
	end
	current.chest = nil
	local position = chest.model:GetPivot().Position
	for _, part in ipairs(chest.parts) do
		current.extras[part] = nil
	end
	chest.model:Destroy()
	if chestHandler and player.Parent == Players then
		Remotes.Effects:FireClient(player, "chest", position, chestHandler(player, current.contract))
	end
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
	for _, trim in ipairs(part:GetChildren()) do
		if trim:IsA("BasePart") then
			TweenService:Create(trim, TweenInfo.new(0.6), { Transparency = 1 }):Play()
		end
	end
	local tween = TweenService:Create(part, TweenInfo.new(0.6), { Transparency = 1 })
	tween.Completed:Connect(function()
		part:Destroy()
	end)
	tween:Play()
end

-- Crea un edificio para un contrato. theme = estilo de rebirth (o nil), withChest = con cofre
local function build(contract, plot, theme, withChest: boolean)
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
	local look = themedLook(LOOKS[contract.name] or STYLE_LOOKS[contract.style] or STYLE_LOOKS.ladrillo, theme)
	local glassColors = theme and theme.glass or GLASS_COLORS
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
			parts[a].links[b] = w
			parts[b].links[a] = w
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
		broken = {}, -- [jugador] = bloques que ha roto (para repartir la paga en equipo)
		completed = false,
		lastPercent = -1,
		supportDirty = false,
		fragments = 0,
		plot = plot,
		chest = chest,
	}
	for part in pairs(parts) do
		partBuilding[part] = building
	end
	for part in pairs(extras) do
		partBuilding[part] = building
	end
	return building
end

-- Equipos (FriendService): helping[ayudante] = dueño de la obra en la que ayuda
local helping: { [Player]: Player } = {}

function BuildingService.SetHelping(player: Player, owner: Player?)
	helping[player] = owner
end

function BuildingService.HelpingWho(player: Player): Player?
	return helping[player]
end

-- ¿Va en equipo? (ayuda a alguien, o alguien le ayuda): cobra el extra Config.Crew.Bonus
function BuildingService.InCrew(player: Player): boolean
	if helping[player] then
		return true
	end
	for _, owner in pairs(helping) do
		if owner == player then
			return true
		end
	end
	return false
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
		-- La paga que se enseña es la de verdad: con sus rebirths y sus amigos
		local reward = current.contract.reward * DataService.GetMoneyMultiplier(player)
		Remotes.BuildingProgress:FireClient(player, current.contract.name, percent, reward, current.rebirths)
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
	local profile = DataService.Get(owner)
	local rebirths = profile and profile.rebirths or 0
	local style = Config.RebirthTheme(rebirths)
	local withChest = math.random() < Config.Chest.Chance
	-- Con cada rebirth, el mismo contrato es más duro (Config.RebirthHardness)
	local contract = Config.ContractFor(index, rebirths)
	-- A veces, por sorpresa, sale un edificio raro (nunca el primero de todos)
	local R = Config.RareBuildings
	-- El modo pruebas pide uno concreto solo para su jugador (atributo PruebaRaro)
	local forced = owner:GetAttribute("PruebaRaro")
	owner:SetAttribute("PruebaRaro", nil)
	local rare = forced and R.List[forced] or profile and profile.earned > 0 and math.random() < R.Chance and R.List[math.random(1, #R.List)] or nil
	if rare then
		contract.reward = math.floor(contract.reward * rare.reward)
		contract.blockMoney = (contract.blockMoney or 1) * rare.reward
		contract.floors += rare.floors or 0
	end
	use(build(contract, plot, style and THEMES[style.id], withChest))
	if rare then
		makeRare(current, rare)
		contract.name ..= " · " .. rare.name -- después de construir: el aspecto va por el nombre
		Remotes.Notify:FireClient(owner, rare.icon .. " ¡EDIFICIO RARO! " .. contract.name .. ": paga x" .. rare.reward)
	end
	plot.building = current
	current.rebirths = rebirths
	current.index = index
	current.goldBonus = math.floor(current.contract.reward * Config.GoldBonusShare)
	-- Cinemática de presentación del nuevo edificio (solo para el dueño)
	local height = contract.floors * (B.WallHeight * B.WallBlocksPerFloor + B.SlabHeight)
	Remotes.Effects:FireClient(owner, "newcontract", plot.center, contract.name, contract.reward * DataService.GetMoneyMultiplier(owner), height, rebirths)
	if current.chest then
		Remotes.Notify:FireClient(owner, "🎁 ¡Hay un COFRE escondido en la planta baja!")
	end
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
	local paidTo = {} -- [jugador] = lo que ha cobrado
	-- En equipo: el dueño cobra el contrato entero y cada ayudante su parte según los
	-- bloques que ha roto (con menos de Config.Crew.MinShare no cobra). Todos, con el extra.
	local owner = current.plot.owner
	local total, helped = 0, false
	for player, count in pairs(current.broken) do
		total += count
		helped = helped or player ~= owner
	end
	for player in pairs(current.contributors) do
		if player.Parent == Players then
			local share = player == owner and 1 or (current.broken[player] or 0) / math.max(total, 1)
			if share < Config.Crew.MinShare then
				continue
			end
			local amount = contract.reward * share * (helped and 1 + Config.Crew.Bonus or 1)
			-- Lo que cobra de verdad (ya multiplicado por sus rebirths)
			local paid = DataService.AddMoney(player, amount)
			paidTo[player] = paid
			local index = current.index
			if DataService.CompleteContract(player, index) then
				local profile = DataService.Get(player)
				local nextContract = Config.Contracts[index + 1]
				local text = "⬆️ +" .. Config.FormatMoney(paid) .. " $ · ¡Ahora eres " .. Config.GetRank(profile.level) .. "!"
				if nextContract then
					text ..= " Nuevo contrato: " .. nextContract.name
				end
				Remotes.Notify:FireClient(player, text)
			else
				Remotes.Notify:FireClient(
					player,
					"¡Contrato completado: " .. contract.name .. "! +" .. Config.FormatMoney(paid) .. " $"
				)
			end
		end
	end

	-- ¡Derrumbe final! Todo lo que queda en pie se viene abajo
	local finished = current
	local center = finished.model.PrimaryPart.Position
	for _, player in ipairs(audience(finished)) do
		Remotes.Effects:FireClient(player, "complete", center, contract.name, paidTo[player] or contract.reward)
	end
	for part in pairs(finished.parts) do
		local outward = part.Position - center
		outward = Vector3.new(outward.X, 0, outward.Z)
		local push = (outward.Magnitude > 0.1 and outward.Unit or Vector3.zero) * math.random(10, 25)
		detach(part, push + Vector3.new(0, math.random(5, 15), 0))
	end
	-- El cofre que nadie ha abierto se abre con el derrumbe
	if finished.chest and finished.plot.owner then
		openChest(finished.plot.owner)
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
-- El daño es tool.damage o, en los explosivos, tool.power × la resistencia del edificio.
-- Devuelve: bloques soltados, bloques dorados soltados.
-- ¿Se puede romper aún? (bloque entero, mueble o cofre; no escombros, trozos ni cimientos)
function BuildingService.IsAlive(part: BasePart): boolean
	local building = partBuilding[part]
	if not building or building.completed then
		return false
	end
	local info = building.parts[part]
	return (info ~= nil and info.hp > 0) or building.extras[part] ~= nil
end

function BuildingService.Damage(player: Player, position: Vector3, tool, direction: Vector3): (number, number)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { plotFolder }
	local hits = workspace:GetPartBoundsInRadius(position, tool.radius, params)
	local broken = 0
	local gold = 0
	local glass = false
	local touchedOwn = false
	local chestOwner = nil -- edificio cuyo cofre se ha golpeado
	local damage = tool.damage
	-- El primer golpe de un jugador nuevo siempre rompe algo: que la primera vez sea redonda
	local profile = DataService.Get(player)
	local boost = profile and not tool.explosive and profile.earned == 0 and profile.rebirths == 0 and 20 or 1
	for _, part in ipairs(hits) do
		local building = partBuilding[part]
		if not building or building.completed then
			continue
		end
		-- Solo el dueño (y su equipo) puede demoler su obra
		if building.plot.owner ~= player and helping[player] ~= building.plot.owner then
			continue
		end
		use(building)
		lastDamaged = building
		touchedOwn = true
		if tool.power then
			damage = tool.power * (building.contract.toughness or 1)
		end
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
			if damagePart(part, damage * boost, push) then
				broken += 1
				current.broken[player] = (current.broken[player] or 0) + 1
				if name == "window" then
					glass = true
				elseif name == "gold" then
					gold += 1
					Remotes.Effects:FireAllClients("gold", partPosition, player.DisplayName, current.goldBonus * DataService.GetMoneyMultiplier(player))
				end
			end
		elseif current.extras[part] and current.extras[part].chest then
			chestOwner = building
		elseif current.extras[part] then
			breakFurniture(part, push)
		end
	end
	if chestOwner and chestOwner.chest then
		use(chestOwner)
		local chest = current.chest
		chest.hits -= tool.explosive and chest.hits or 1
		if chest.hits <= 0 then
			openChest(player)
		else
			Remotes.Effects:FireClient(player, "chesthit", chest.model:GetPivot().Position)
		end
	end
	if touchedOwn and not tool.explosive then
		Remotes.Effects:FireAllClients("hit", position, broken, glass, player.UserId, damage, tool.crit, tool.look and tool.look.hit and tool.id)
	end
	return broken, gold
end

-- ¿Puede un obrero de este jugador golpear esta pieza?
function BuildingService.IsWorkerTarget(player: Player, part: BasePart): boolean
	local building = partBuilding[part]
	if not building or building.completed or building.plot.owner ~= player then
		return false
	end
	local info = building.parts[part]
	-- La TNT y el bloque dorado se los dejan al jugador
	return info ~= nil and info.hp > 0 and #info.welds > 0 and part.Name ~= "tnt" and part.Name ~= "gold"
end

-- Bloque de la fachada más cercano para un obrero, y dónde se pone para picarlo.
-- taken = bloques que ya están picando sus compañeros; stands = dónde están ellos
-- Devuelve { part, stand, length = lo que anda, center, ring } o nil
function BuildingService.FindWorkerTarget(player: Player, from: Vector3, taken, stands)
	local building = nil
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			building = plot.building
		end
	end
	if not building then
		return nil
	end
	local center = building.plot.center
	local halfX = building.contract.width * B.CellSize / 2
	local halfZ = building.contract.depth * B.CellSize / 2
	local ring = Vector3.new(halfX + 2.8, 0, halfZ + 2.8) -- por donde andan, alrededor
	local best, bestCost = nil, math.huge
	for part in pairs(building.parts) do
		if taken[part] or not BuildingService.IsWorkerTarget(player, part) then
			continue
		end
		local offset = part.Position - center
		local gapX, gapZ = halfX - math.abs(offset.X), halfZ - math.abs(offset.Z)
		if math.min(gapX, gapZ) > B.CellSize / 2 + 0.1 then
			continue -- está por dentro
		end
		-- Se pone fuera, delante de la cara que da a la calle
		local stand, side
		if gapX < gapZ then
			side = Vector3.new(0, 0, offset.Z > 0 and -3 or 3)
			stand = center + Vector3.new(math.sign(offset.X) * ring.X, 0, offset.Z)
		else
			side = Vector3.new(offset.X > 0 and -3 or 3, 0, 0)
			stand = center + Vector3.new(offset.X, 0, math.sign(offset.Z) * ring.Z)
		end
		-- Lo alto cuesta mucho más: primero lo que tienen a mano
		local extra = math.max(0, offset.Y - 4) * 12
		if (stand - from).Magnitude + extra >= bestCost then
			continue
		end
		-- Y cada uno en su sitio, sin meterse dentro de un compañero
		for _, other in ipairs(stands) do
			if (stand - other).Magnitude < 2.5 then
				stand += side -- se pone a su lado
				extra += 15
			end
		end
		local _, length = Config.WorkerRoute(center, ring, from, stand)
		if length + extra < bestCost then
			best = { part = part, stand = stand, length = length, center = center, ring = ring }
			bestCost = length + extra
		end
	end
	return best
end

-- Golpe de un obrero a un solo bloque. Devuelve el dinero que vale si lo rompe.
function BuildingService.WorkerHit(player: Player, part: BasePart, damage: number): number
	if not BuildingService.IsWorkerTarget(player, part) then
		return 0
	end
	local building = partBuilding[part]
	use(building)
	building.contributors[player] = true
	building.lastHitter = building.lastHitter or player
	local inward = (building.plot.center - part.Position) * Vector3.new(1, 0, 1)
	local push = ((inward.Magnitude > 0.1 and inward.Unit or Vector3.zAxis) + Vector3.new(0, 0.3, 0)) * 30
	if damagePart(part, damage, push) then
		building.broken[player] = (building.broken[player] or 0) + 1
		return building.contract.blockMoney or 1
	end
	return 0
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

-- Escribe el cartel de la parcela: foto y nombre del dueño, o "libre"
local function setSign(plot, player: Player?)
	for _, sign in ipairs(plot.signs) do
		local profile = player and DataService.Get(player)
		local stars = profile and profile.rebirths > 0 and string.rep("★", math.min(profile.rebirths, 5)) .. " " or ""
		sign.header.Text = player and stars .. "OBRA DE" or "PARCELA " .. plot.index
		sign.name.Text = player and player.DisplayName or "LIBRE"
		sign.photo.Visible = player ~= nil
		sign.photo.Image = player and "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150" or ""
		sign.name.Position = player and UDim2.fromScale(0.28, 0.38) or UDim2.fromScale(0.05, 0.38)
		sign.name.Size = player and UDim2.fromScale(0.68, 0.54) or UDim2.fromScale(0.9, 0.54)
	end
end

-- Decoración de la obra: conos, vallas y cartel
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
	setSign(plot, nil)

	deco.Parent = workspace
end

-- power 2 rompe cualquier pared, también otra TNT: por eso se encadenan
local TNT_BLAST = { power = 2, radius = 7, force = 90, explosive = true }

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

function BuildingService.SetChestHandler(handler)
	chestHandler = handler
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
			setSign(plot, player)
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
			setSign(plot, nil)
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
				building.contract.reward * DataService.GetMoneyMultiplier(player),
				building.rebirths
			)
		end
	end
end

function BuildingService.Start()
	Adornos.Load()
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
