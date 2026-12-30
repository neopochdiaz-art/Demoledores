--[[
	Stands: los puestos de venta (VIP y explosivos en la tienda, suerte junto a los huevos).
	Todos tienen el mismo estilo: tarima con borde de luz, toldo de rayas con ondas, cartel con
	marco dorado y bombillas, y un adorno arriba que dice qué se vende. Aquí solo está el
	dibujo; lo que se vende y los botones los pone cada servicio.
	"at" = suelo del centro del puesto, mirando hacia el cliente.
]]

local Stands = {}

local GOLD, CREAM, NAVY = Color3.fromRGB(255, 200, 60), Color3.fromRGB(255, 246, 228), Color3.fromRGB(46, 38, 84)
local BULB = Color3.fromRGB(255, 240, 180)
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- cilindro de pie

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, props): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function text(parent: Instance, words: string, y: number, height: number, font: Enum.Font, color: Color3)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromScale(0.04, y)
	l.Size = UDim2.fromScale(0.92, height)
	l.Font = font
	l.TextScaled = true
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.3
	l.Text = words
	l.Parent = parent
end

local function surface(target: Part): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.Parent = target
	return gui
end

-- Lo de arriba no choca ni estorba a la cámara: nadie se sube al toldo
local AIR = { CanCollide = false, CanQuery = false, CanTouch = false }
local function air(props)
	local all = table.clone(AIR)
	for k, v in pairs(props or {}) do
		all[k] = v
	end
	return all
end

-- El adorno de encima del cartel
local TOPPERS = {
	corona = function(parent, at: CFrame)
		part(parent, "Corona", Vector3.new(2.6, 0.6, 0.7), at * CFrame.new(0, 0.3, 0), GOLD, air())
		for k = -1, 1 do
			local tall = k == 0 and 1.5 or 1.1
			part(parent, "Corona", Vector3.new(0.75, tall, 0.5), at * CFrame.new(k * 0.85, 0.5 + tall / 2, 0) * CFrame.Angles(0, 0, math.rad(-12 * k)), GOLD, air())
			part(parent, "Joya", Vector3.one * 0.6, at * CFrame.new(k * 1.05, 0.7 + tall, 0), k == 0 and Color3.fromRGB(255, 80, 120) or Color3.fromRGB(80, 210, 255), air({ Shape = Enum.PartType.Ball, Material = Enum.Material.Neon }))
		end
	end,
	bomba = function(parent, at: CFrame)
		part(parent, "Bomba", Vector3.one * 2, at * CFrame.new(0, 1, 0), Color3.fromRGB(44, 46, 60), air({ Shape = Enum.PartType.Ball }))
		part(parent, "Bomba", Vector3.new(0.5, 0.8, 0.8), at * CFrame.new(0.45, 1.95, 0) * CFrame.Angles(0, 0, math.rad(65)), Color3.fromRGB(90, 94, 116), air({ Shape = Enum.PartType.Cylinder }))
		part(parent, "Mecha", Vector3.new(0.8, 0.2, 0.2), at * CFrame.new(0.8, 2.4, 0) * CFrame.Angles(0, 0, math.rad(50)), CREAM, air({ Shape = Enum.PartType.Cylinder }))
		part(parent, "Chispa", Vector3.one * 0.6, at * CFrame.new(1.1, 2.75, 0), Color3.fromRGB(255, 170, 40), air({ Shape = Enum.PartType.Ball, Material = Enum.Material.Neon }))
		part(parent, "Brillo", Vector3.new(0.5, 0.3, 0.2), at * CFrame.new(-0.4, 1.5, -0.78), Color3.new(1, 1, 1), air({ Shape = Enum.PartType.Ball }))
	end,
	trebol = function(parent, at: CFrame)
		local green = Color3.fromRGB(70, 205, 95)
		part(parent, "Tallo", Vector3.new(0.3, 1.1, 0.3), at * CFrame.new(0.15, 0.4, 0) * CFrame.Angles(0, 0, math.rad(12)), Color3.fromRGB(45, 150, 70), air())
		for k = 0, 3 do
			local a = math.rad(45 + k * 90)
			part(parent, "Hoja", Vector3.new(1.15, 1.15, 1.15), at * CFrame.new(math.cos(a) * 0.62, 1.55 + math.sin(a) * 0.62, 0), green, air({ Shape = Enum.PartType.Ball }))
		end
		part(parent, "Hoja", Vector3.one * 0.5, at * CFrame.new(0, 1.55, -0.45), Color3.fromRGB(190, 255, 170), air({ Shape = Enum.PartType.Ball, Material = Enum.Material.Neon }))
	end,
}

-- El puesto entero, sin lo que se vende. look = { title, subtitle, accent, topper }
function Stands.Build(parent: Instance, at: CFrame, width: number, look)
	local accent = look.accent
	local half = width / 2
	-- Tarima: se sube andando
	part(parent, "BordeTarima", Vector3.new(width, 0.22, 4.8), at * CFrame.new(0, 0.11, 0), accent, { Material = Enum.Material.Neon })
	part(parent, "Tarima", Vector3.new(width - 0.4, 0.34, 4.4), at * CFrame.new(0, 0.17, 0), NAVY)
	-- Postes, con base y remate dorados
	for _, side in ipairs({ -1, 1 }) do
		local foot = at * CFrame.new(side * (half - 0.35), 0, 1.9)
		part(parent, "Poste", Vector3.new(12.4, 0.5, 0.5), foot * CFrame.new(0, 6.2, 0) * UPRIGHT, CREAM, { Shape = Enum.PartType.Cylinder })
		part(parent, "PiePoste", Vector3.new(0.7, 0.9, 0.9), foot * CFrame.new(0, 0.6, 0) * UPRIGHT, GOLD, { Shape = Enum.PartType.Cylinder })
	end
	-- Toldo de rayas, que cae hacia el cliente, con ondas en el borde
	local stripes = math.floor(width / 1.3 / 2) * 2 + 1 -- impar: acaba igual por los dos lados
	local wide = width / stripes
	local slope = at * CFrame.new(0, 9.1, 0.4) * CFrame.Angles(math.rad(-18), 0, 0)
	for k = 1, stripes do
		local x = (k - (stripes + 1) / 2) * wide
		local color = k % 2 == 1 and accent or CREAM
		part(parent, "Toldo", Vector3.new(wide, 0.25, 3.6), slope * CFrame.new(x, 0, 0), color, air())
		part(parent, "Onda", Vector3.new(0.25, wide, wide), slope * CFrame.new(x, -wide * 0.3, -1.75) * CFrame.Angles(math.rad(18), 0, 0) * CFrame.Angles(0, math.rad(90), 0), color, air({ Shape = Enum.PartType.Cylinder }))
	end
	-- Cartel con marco dorado y bombillas
	local tall = math.min(width * 0.27, 3)
	local sign = at * CFrame.new(0, 9.9 + tall / 2, 1.6)
	part(parent, "MarcoPuesto", Vector3.new(width, tall + 0.6, 0.4), sign * CFrame.new(0, 0, 0.15), GOLD, air())
	local board = part(parent, "CartelPuesto", Vector3.new(width - 0.6, tall, 0.4), sign, NAVY, air())
	local gui = surface(board)
	text(gui, look.title, 0.06, 0.6, Enum.Font.LuckiestGuy, look.color or Color3.fromRGB(255, 220, 90))
	text(gui, look.subtitle, 0.69, 0.25, Enum.Font.FredokaOne, Color3.new(1, 1, 1))
	local bulbs = math.floor(width / 1.6)
	for k = 0, bulbs do
		for _, side in ipairs({ -1, 1 }) do
			part(parent, "Bombilla", Vector3.one * 0.36, sign * CFrame.new((k / bulbs - 0.5) * (width - 0.35), side * (tall / 2 + 0.14), -0.1), BULB, air({ Shape = Enum.PartType.Ball, Material = Enum.Material.Neon }))
		end
	end
	TOPPERS[look.topper](parent, sign * CFrame.new(0, tall / 2 + 0.3, 0.1))
	-- Luz suave sobre lo que se vende
	local light = Instance.new("PointLight")
	light.Range = 11
	light.Brightness = 0.7
	light.Color = Color3.fromRGB(255, 236, 205)
	light.Parent = part(parent, "LuzPuesto", Vector3.new(0.4, 0.4, 0.4), at * CFrame.new(0, 7.8, -1.2), BULB, air({ Transparency = 1 }))
end

-- Peana redonda con aros dorados. Devuelve la peana (para el botón); arriba queda a 2,9 del suelo.
-- Con label, lleva una placa delante con ese texto
function Stands.Plinth(parent: Instance, at: CFrame, accent: Color3, label: string?): Part
	local round = { Shape = Enum.PartType.Cylinder }
	part(parent, "PiePeana", Vector3.new(0.5, 3.7, 3.7), at * CFrame.new(0, 0.25, 0) * UPRIGHT, GOLD, round)
	local base = part(parent, "Peana", Vector3.new(2.5, 3.2, 3.2), at * CFrame.new(0, 1.35, 0) * UPRIGHT, NAVY, round)
	part(parent, "LuzPeana", Vector3.new(0.18, 3.75, 3.75), at * CFrame.new(0, 2.55, 0) * UPRIGHT, accent, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon })
	part(parent, "TapaPeana", Vector3.new(0.26, 3.5, 3.5), at * CFrame.new(0, 2.75, 0) * UPRIGHT, CREAM, round)
	if label then
		part(parent, "MarcoPlaca", Vector3.new(3.5, 1.3, 0.2), at * CFrame.new(0, 1.45, -1.72), GOLD)
		local plate = part(parent, "Placa", Vector3.new(3.3, 1.1, 0.2), at * CFrame.new(0, 1.45, -1.8), NAVY)
		text(surface(plate), label, 0.12, 0.76, Enum.Font.LuckiestGuy, Color3.fromRGB(255, 225, 110))
	end
	return base
end

return Stands
