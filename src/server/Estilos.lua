--[[
	Estilos: el ASPECTO de cada edificio (materiales, colores y qué adornos lleva).
	Aquí no se construye nada: son las listas que consulta Construccion.

	- LOOKS: el aspecto de cada contrato, por su nombre (Config.Contracts)
	- THEMES: los estilos de rebirth, por su id (Config.RebirthThemes)
	- MakeRare: pinta encima un edificio raro (Config.RareBuildings)
]]

local Estilos = {}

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
LOOKS["Gran Teatro"] = {
	walls = { { M.Plaster, rgb(70, 20, 80) } },
	corner = { M.Marble, rgb(48, 16, 58) },
	trim = rgb(255, 210, 80),
	roof = "azotea",
	band = true,
	neon = rgb(255, 210, 60),
	bigSign = "🎭 TEATRO",
	bulbs = true,
	signBack = rgb(120, 20, 40),
	signText = rgb(255, 230, 120),
	neonSign = { "SHOW", rgb(255, 60, 60) },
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

-- rare = una entrada de Config.RareBuildings.List
function Estilos.MakeRare(building, rare)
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

-- Aspecto con el que se construye un contrato (theme = lo que devuelve Estilos.Theme, o nil)
function Estilos.Look(contract, theme)
	return themedLook(LOOKS[contract.name] or STYLE_LOOKS[contract.style] or STYLE_LOOKS.ladrillo, theme)
end

-- Estilo de rebirth por su id (nil si no hay)
function Estilos.Theme(id: string?)
	return id and THEMES[id] or nil
end

-- Colores de los cristales de las ventanas
function Estilos.Glass(theme): { Color3 }
	return theme and theme.glass or GLASS_COLORS
end

return Estilos
