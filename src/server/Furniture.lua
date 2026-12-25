--[[
	Furniture: muebles sencillos hechos con pocas piezas (para que vaya bien en móvil).
	Cada mueble se construye encima de un punto del suelo y sus piezas van soldadas
	entre sí. BuildingService lo suelda a la losa de debajo, así cae con ella.
]]

local Furniture = {}

local WOOD = Color3.fromRGB(140, 95, 60)
local DARK_WOOD = Color3.fromRGB(90, 60, 40)

local WOOD_PHYSICS = PhysicalProperties.new(0.7, 0.5, 0.1)

-- Crea una pieza. offset es la posición del CENTRO de la pieza respecto al suelo.
local function piece(parent, base: CFrame, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material?)
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = base * CFrame.new(offset)
	p.Color = color
	p.Material = material or Enum.Material.Wood
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CustomPhysicalProperties = WOOD_PHYSICS
	p.Name = "mueble"
	p.Parent = parent
	return p
end

-- Cofre de obra (Config.Chest). Devuelve el modelo y sus piezas, soldadas entre sí.
function Furniture.BuildChest(parent, base: CFrame): (Model, { BasePart })
	local GOLD = Color3.fromRGB(255, 200, 50)
	local m = Instance.new("Model")
	m.Name = "Cofre"
	local parts = {
		piece(m, base, Vector3.new(3, 1.5, 2), Vector3.new(0, 0.75, 0), Color3.fromRGB(150, 84, 44), Enum.Material.WoodPlanks),
		piece(m, base, Vector3.new(3.1, 0.7, 2.1), Vector3.new(0, 1.85, 0), Color3.fromRGB(176, 100, 52), Enum.Material.WoodPlanks),
		piece(m, base, Vector3.new(0.35, 2.3, 2.2), Vector3.new(-1.1, 1.15, 0), GOLD, Enum.Material.Foil),
		piece(m, base, Vector3.new(0.35, 2.3, 2.2), Vector3.new(1.1, 1.15, 0), GOLD, Enum.Material.Foil),
		piece(m, base, Vector3.new(0.6, 0.7, 2.3), Vector3.new(0, 1.4, 0), GOLD, Enum.Material.Foil),
	}
	for i, p in ipairs(parts) do
		p.Name = "cofre"
		if i > 1 then
			local w = Instance.new("WeldConstraint")
			w.Part0 = parts[1]
			w.Part1 = p
			w.Parent = p
		end
	end
	m.PrimaryPart = parts[1]
	-- El contorno se ve a través de las paredes
	local glow = Instance.new("Highlight")
	glow.FillColor = GOLD
	glow.FillTransparency = 0.6
	glow.OutlineColor = Color3.fromRGB(255, 240, 160)
	glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	glow.Parent = m
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 12
	light.Brightness = 2
	light.Parent = parts[1]
	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromOffset(120, 34)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
	sign.AlwaysOnTop = true
	sign.MaxDistance = 90
	sign.Parent = parts[1]
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.LuckiestGuy
	text.TextScaled = true
	text.TextColor3 = GOLD
	text.TextStrokeTransparency = 0
	text.Text = "🎁 COFRE"
	text.Parent = sign
	m.Parent = parent
	return m, parts
end

local builders = {}

builders.Mesa = function(m, b)
	return {
		piece(m, b, Vector3.new(3, 0.3, 2), Vector3.new(0, 2.65, 0), WOOD),
		piece(m, b, Vector3.new(0.3, 2.5, 1.8), Vector3.new(-1.3, 1.25, 0), DARK_WOOD),
		piece(m, b, Vector3.new(0.3, 2.5, 1.8), Vector3.new(1.3, 1.25, 0), DARK_WOOD),
	}
end

builders.Silla = function(m, b)
	return {
		piece(m, b, Vector3.new(1.4, 0.3, 1.4), Vector3.new(0, 1.65, 0), WOOD),
		piece(m, b, Vector3.new(1.4, 1.6, 0.25), Vector3.new(0, 2.6, -0.6), WOOD),
		piece(m, b, Vector3.new(0.4, 1.5, 0.4), Vector3.new(0, 0.75, 0), DARK_WOOD),
	}
end

builders.Cama = function(m, b)
	local sheet = ({
		Color3.fromRGB(80, 120, 200),
		Color3.fromRGB(200, 80, 90),
		Color3.fromRGB(90, 170, 110),
	})[math.random(1, 3)]
	return {
		piece(m, b, Vector3.new(2.6, 1, 3.6), Vector3.new(0, 0.5, 0), DARK_WOOD),
		piece(m, b, Vector3.new(2.4, 0.5, 3.4), Vector3.new(0, 1.25, 0), sheet, Enum.Material.Fabric),
		piece(m, b, Vector3.new(1.6, 0.35, 0.8), Vector3.new(0, 1.67, -1.2), Color3.new(1, 1, 1), Enum.Material.Fabric),
	}
end

builders["Sofá"] = function(m, b)
	local color = ({
		Color3.fromRGB(120, 60, 50),
		Color3.fromRGB(60, 80, 120),
		Color3.fromRGB(100, 100, 100),
	})[math.random(1, 3)]
	return {
		piece(m, b, Vector3.new(3.2, 1.2, 1.5), Vector3.new(0, 0.6, 0), color, Enum.Material.Fabric),
		piece(m, b, Vector3.new(3.2, 1.4, 0.4), Vector3.new(0, 1.9, -0.55), color, Enum.Material.Fabric),
	}
end

builders["Lámpara"] = function(m, b)
	local pole = piece(m, b, Vector3.new(0.3, 4, 0.3), Vector3.new(0, 2, 0), Color3.fromRGB(60, 60, 60), Enum.Material.Metal)
	local shade = piece(m, b, Vector3.new(1.2, 1, 1.2), Vector3.new(0, 4.4, 0), Color3.fromRGB(255, 230, 170), Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 210, 150)
	light.Range = 16
	light.Brightness = 1
	light.Parent = shade
	return { pole, shade }
end

builders["Estantería"] = function(m, b)
	return {
		piece(m, b, Vector3.new(3, 5, 0.8), Vector3.new(0, 2.5, -1.4), DARK_WOOD),
		piece(m, b, Vector3.new(2.6, 0.8, 0.3), Vector3.new(0, 3.6, -0.85), Color3.fromRGB(180, 60, 60), Enum.Material.SmoothPlastic),
		piece(m, b, Vector3.new(2.6, 0.8, 0.3), Vector3.new(0, 1.6, -0.85), Color3.fromRGB(60, 120, 180), Enum.Material.SmoothPlastic),
	}
end

builders.Tele = function(m, b)
	return {
		piece(m, b, Vector3.new(2.6, 1.2, 1), Vector3.new(0, 0.6, -1.3), DARK_WOOD),
		piece(m, b, Vector3.new(2.4, 1.4, 0.2), Vector3.new(0, 1.9, -1.4), Color3.fromRGB(15, 15, 20), Enum.Material.Glass),
	}
end

builders.Nevera = function(m, b)
	return {
		piece(m, b, Vector3.new(1.6, 4.5, 1.6), Vector3.new(0, 2.25, -1), Color3.fromRGB(235, 235, 240), Enum.Material.SmoothPlastic),
	}
end

local KINDS = {}
for name in pairs(builders) do
	table.insert(KINDS, name)
end
table.sort(KINDS) -- orden fijo para que math.random sea reproducible

--[[
	Construye un mueble al azar.
	floorCFrame: punto del suelo (centro de la celda, a ras de suelo)
	againstWall: si es true no lo gira (la espalda del mueble mira hacia -Z de floorCFrame)
	forcedKind: nombre de un mueble concreto; si falta, se elige al azar
	Devuelve la lista de piezas; la primera es la base.
]]
function Furniture.BuildRandom(parent: Instance, floorCFrame: CFrame, againstWall: boolean?, forcedKind: string?)
	local kind = forcedKind or KINDS[math.random(1, #KINDS)]
	local turns = againstWall and 0 or math.random(0, 3)
	local rotated = floorCFrame * CFrame.Angles(0, math.rad(90 * turns), 0)
	local parts = builders[kind](parent, rotated)
	for i = 2, #parts do
		local w = Instance.new("WeldConstraint")
		w.Part0 = parts[1]
		w.Part1 = parts[i]
		w.Parent = parts[1]
	end
	return parts
end

return Furniture
