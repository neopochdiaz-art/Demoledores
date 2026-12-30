--[[
	Icons (cliente): los ICONOS del juego, dibujados con piezas 3D (sin imágenes de fuera).
	Icons.new(parent, nombre, props, contorno) pone el icono en un marco.
	Con contorno = true lleva un borde oscuro gordo, como en los juegos grandes.
]]

local Pets = require(script.Parent.Pets)
local PetModels = require(script.Parent.PetModels)

local Icons = {}

local C = Color3.fromRGB
local M = Enum.Material
local V = Vector3.new
local WHITE, GOLD, GOLD2, DARK = C(255, 255, 255), C(255, 206, 50), C(236, 150, 24), C(44, 40, 66)
local OUTLINE = C(16, 12, 32)

-- kind: "block", "ball", "cyl" (a lo largo de X) o "wedge"
local function add(model: Model, kind: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?)
	local p = Instance.new(kind == "wedge" and "WedgePart" or "Part")
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.Anchored = true
	if kind == "cyl" then
		p.Shape = Enum.PartType.Cylinder
	elseif kind == "ball" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Parent = model
	return p
end
local FRONT = CFrame.Angles(0, math.rad(90), 0) -- cilindro mirando a la cámara
local UP = CFrame.Angles(0, 0, math.rad(90)) -- cilindro de pie
local function turn(degrees: number): CFrame
	return CFrame.Angles(0, 0, math.rad(degrees))
end
local function disc(model, size: number, thick: number, at: Vector3, color: Color3, material)
	return add(model, "cyl", V(thick, size, size), CFrame.new(at) * FRONT, color, material)
end
-- Triángulo plano con la punta hacia arriba
local function triangle(model, width: number, height: number, depth: number, cf: CFrame, color: Color3)
	for _, side in ipairs({ -1, 1 }) do
		add(model, "wedge", V(depth, height, width / 2), cf * CFrame.new(side * width / 4, 0, 0) * CFrame.Angles(0, math.rad(-90 * side), 0), color)
	end
end
-- Dos flechas en círculo
local function cycle(model, color: Color3)
	for half = 0, 1 do
		for k = 0, 8 do
			local a = half * 180 + 18 + k * 15
			add(model, "block", V(0.36, 0.44, 0.4), turn(a) * CFrame.new(0, 1, 0) * turn(90), color)
		end
		triangle(model, 1.05, 0.72, 0.42, turn(half * 180 + 160) * CFrame.new(0, 1, 0) * turn(90), color)
	end
end
local function star(model, color: Color3, size: number, z: number)
	for k = 0, 4 do
		triangle(model, 0.86 * size, 1 * size, 0.4, CFrame.new(0, 0, z) * turn(k * 72) * CFrame.new(0, 0.86 * size, 0), color)
	end
	disc(model, 1.2 * size, 0.4, V(0, 0, z), color)
end

local DRAW = {}

function DRAW.mazo(m)
	local t = turn(-38)
	add(m, "cyl", V(3, 0.32, 0.32), t * CFrame.new(0, -0.5, 0) * UP, C(176, 108, 56))
	add(m, "cyl", V(0.8, 0.42, 0.42), t * CFrame.new(0, -1.6, 0) * UP, C(110, 62, 34))
	add(m, "block", V(1.5, 1.05, 1.05), t * CFrame.new(0, 1, 0), C(250, 72, 72))
	for _, side in ipairs({ -1, 1 }) do
		add(m, "block", V(0.36, 1.25, 1.25), t * CFrame.new(side * 0.86, 1, 0), C(226, 232, 245))
	end
end
function DRAW.trofeo(m)
	add(m, "ball", V(1.9, 2, 1.9), CFrame.new(0, 0.55, 0), GOLD)
	add(m, "cyl", V(0.28, 2.05, 2.05), CFrame.new(0, 1.2, 0) * UP, C(255, 232, 120))
	add(m, "cyl", V(0.8, 0.5, 0.5), CFrame.new(0, -0.7, 0) * UP, GOLD2)
	add(m, "block", V(1.5, 0.42, 1), CFrame.new(0, -1.25, 0), C(128, 70, 44))
	for _, side in ipairs({ -1, 1 }) do
		for k = 0, 6 do
			add(m, "ball", V(0.32, 0.32, 0.32), CFrame.new(side * 0.95, 0.72, 0) * turn(side * -(k * 30)) * CFrame.new(0, 0.56, 0), GOLD2)
		end
	end
	local holder = Instance.new("Model")
	star(holder, WHITE, 0.42, 1)
	for _, part in ipairs(holder:GetChildren()) do
		part.CFrame += V(0, 0.45, 0)
		part.Parent = m
	end
end
function DRAW.regalo(m)
	local t = CFrame.Angles(math.rad(14), math.rad(28), 0)
	add(m, "block", V(2, 1.5, 2), t * CFrame.new(0, -0.55, 0), C(255, 84, 120))
	add(m, "block", V(2.25, 0.5, 2.25), t * CFrame.new(0, 0.42, 0), C(255, 120, 150))
	add(m, "block", V(0.5, 1.56, 2.06), t * CFrame.new(0, -0.55, 0), GOLD)
	add(m, "block", V(2.06, 1.56, 0.5), t * CFrame.new(0, -0.55, 0), GOLD)
	add(m, "block", V(0.52, 0.54, 2.3), t * CFrame.new(0, 0.43, 0), C(255, 226, 90))
	add(m, "block", V(2.3, 0.54, 0.52), t * CFrame.new(0, 0.43, 0), C(255, 226, 90))
	for _, side in ipairs({ -1, 1 }) do
		add(m, "ball", V(1.05, 0.66, 0.5), t * CFrame.new(side * 0.48, 1, 0) * turn(side * 26), GOLD)
	end
	add(m, "ball", V(0.46, 0.46, 0.5), t * CFrame.new(0, 0.86, 0), GOLD2)
end
function DRAW.ticket(m)
	local t = turn(-20)
	add(m, "block", V(2.9, 1.6, 0.3), t, C(176, 104, 255))
	for _, side in ipairs({ -1, 1 }) do
		disc(m, 0.62, 0.42, (t * CFrame.new(side * 1.45, 0, 0)).Position, C(96, 40, 170))
	end
	add(m, "block", V(2.1, 1.1, 0.34), t, C(206, 152, 255))
	for k = 0, 4 do
		triangle(m, 0.36, 0.42, 0.2, t * CFrame.new(0, 0, 0.2) * turn(k * 72) * CFrame.new(0, 0.3, 0), C(255, 236, 110))
	end
	disc(m, 0.46, 0.2, V(0, 0, 0.2), C(255, 236, 110))
end
function DRAW.mision(m)
	local t = turn(8)
	add(m, "block", V(2.2, 2.8, 0.3), t, C(196, 118, 58))
	add(m, "block", V(1.8, 2.3, 0.34), t * CFrame.new(0, -0.12, 0), C(255, 250, 236))
	add(m, "block", V(1, 0.42, 0.5), t * CFrame.new(0, 1.32, 0), C(150, 160, 190))
	for k = 0, 2 do
		local y = 0.55 - k * 0.68
		add(m, "block", V(0.85, 0.2, 0.36), t * CFrame.new(0.3, y, 0.02), C(120, 130, 165))
		add(m, "block", V(0.2, 0.3, 0.4), t * CFrame.new(-0.62, y - 0.04, 0.02) * turn(45), C(60, 200, 90))
		add(m, "block", V(0.2, 0.52, 0.4), t * CFrame.new(-0.4, y + 0.06, 0.02) * turn(-38), C(60, 200, 90))
	end
end
function DRAW.engranaje(m)
	for k = 0, 7 do
		add(m, "block", V(0.62, 0.7, 0.6), turn(k * 45) * CFrame.new(0, 1.2, 0), C(150, 162, 192))
	end
	disc(m, 2.3, 0.6, V(0, 0, 0), C(176, 188, 216))
	disc(m, 1.55, 0.7, V(0, 0, 0), C(214, 224, 244))
	disc(m, 0.9, 0.8, V(0, 0, 0), DARK)
end
function DRAW.mochila(m)
	add(m, "ball", V(2.4, 1.9, 1.5), CFrame.new(0, 0.55, 0), C(255, 120, 56))
	add(m, "block", V(2.2, 2, 1.2), CFrame.new(0, -0.35, 0), C(255, 120, 56))
	add(m, "block", V(1.6, 1, 0.5), CFrame.new(0, -0.75, 0.65), C(255, 166, 84))
	add(m, "block", V(1.6, 0.22, 0.56), CFrame.new(0, -0.3, 0.65), C(190, 70, 24))
	add(m, "block", V(0.34, 0.5, 0.66), CFrame.new(0, -0.45, 0.65), GOLD)
	add(m, "block", V(2.24, 0.26, 1.3), CFrame.new(0, 0.5, 0.02), C(190, 70, 24))
	for _, side in ipairs({ -1, 1 }) do
		add(m, "block", V(0.4, 1.3, 0.9), CFrame.new(side * 1.2, -0.6, 0), C(226, 92, 34))
	end
	add(m, "cyl", V(0.3, 0.9, 0.4), CFrame.new(0, 1.5, 0) * UP, C(190, 70, 24))
end
function DRAW.pesa(m)
	local t = turn(28) * CFrame.Angles(0, math.rad(22), 0)
	add(m, "cyl", V(3.2, 0.36, 0.36), t, C(214, 220, 236))
	for _, side in ipairs({ -1, 1 }) do
		add(m, "cyl", V(0.42, 1.9, 1.9), t * CFrame.new(side * 0.95, 0, 0), C(88, 98, 150))
		add(m, "cyl", V(0.36, 1.35, 1.35), t * CFrame.new(side * 1.32, 0, 0), C(255, 92, 92))
	end
end
function DRAW.rebirth(m)
	cycle(m, C(70, 220, 255))
end
function DRAW.auto(m)
	cycle(m, C(120, 240, 90))
	add(m, "wedge", V(0.4, 0.5, 0.6), CFrame.new(0.05, 0, 0), WHITE)
end
function DRAW.casa(m)
	local t = CFrame.Angles(math.rad(8), math.rad(-24), 0)
	add(m, "block", V(2, 1.5, 1.7), t * CFrame.new(0, -0.6, 0), C(255, 226, 176))
	triangle(m, 2.8, 1.25, 2, t * CFrame.new(0, 0.78, 0), C(240, 78, 70))
	add(m, "block", V(0.6, 0.95, 0.1), t * CFrame.new(-0.35, -0.86, 0.86), C(150, 84, 44))
	add(m, "block", V(0.55, 0.5, 0.1), t * CFrame.new(0.52, -0.5, 0.86), C(110, 210, 255), M.Neon)
	add(m, "block", V(0.36, 0.8, 0.36), t * CFrame.new(0.75, 1, 0), C(190, 90, 66))
end
function DRAW.tienda(m)
	local t = CFrame.Angles(math.rad(10), math.rad(-20), 0)
	add(m, "block", V(2.4, 1.7, 1.2), t * CFrame.new(0, -0.55, 0), C(255, 240, 214))
	add(m, "block", V(1.3, 0.9, 0.1), t * CFrame.new(-0.42, -0.45, 0.62), C(110, 210, 255), M.Neon)
	add(m, "block", V(0.55, 1.2, 0.1), t * CFrame.new(0.78, -0.75, 0.62), C(150, 84, 44))
	for k = 0, 4 do
		local at = t * CFrame.new(-1.08 + k * 0.54, 0.72, 0.5) * CFrame.Angles(math.rad(36), 0, 0)
		local color = k % 2 == 0 and C(250, 76, 84) or WHITE
		add(m, "block", V(0.54, 0.2, 1.3), at, color)
		add(m, "ball", V(0.54, 0.5, 0.22), at * CFrame.new(0, -0.08, 0.64), color)
	end
end
function DRAW.casco(m)
	local t = CFrame.Angles(math.rad(12), math.rad(-26), 0)
	add(m, "ball", V(2.5, 2.3, 2.7), t * CFrame.new(0, 0.05, 0), GOLD)
	add(m, "cyl", V(0.3, 2.8, 2.8), t * CFrame.new(0, -0.25, 0.05) * UP, C(255, 222, 96))
	add(m, "cyl", V(0.22, 2.2, 1.9), t * CFrame.new(0, -0.3, 1.05) * UP, C(255, 222, 96))
	add(m, "ball", V(0.6, 2.5, 2.9), t * CFrame.new(0, 0.12, 0), C(255, 236, 150))
	add(m, "cyl", V(0.8, 2.3, 2.3), t * CFrame.new(0, -0.75, 0) * UP, DARK)
end
function DRAW.candado(m)
	for k = 0, 8 do
		add(m, "block", V(0.36, 0.42, 0.4), CFrame.new(0, 0.5, 0) * turn(-90 + k * 22.5) * CFrame.new(0, 0.78, 0) * turn(90), C(196, 204, 226))
	end
	add(m, "block", V(2.1, 1.6, 0.8), CFrame.new(0, -0.5, 0), GOLD)
	disc(m, 0.55, 0.9, V(0, -0.36, 0), DARK)
	add(m, "block", V(0.24, 0.6, 0.9), CFrame.new(0, -0.7, 0), DARK)
end
function DRAW.suerte(m)
	add(m, "cyl", V(1.5, 0.26, 0.26), CFrame.new(0.35, -1.1, -0.1) * turn(-65), C(40, 150, 60))
	for k = 0, 3 do
		local t = turn(45 + k * 90)
		for _, side in ipairs({ -1, 1 }) do
			add(m, "ball", V(0.95, 1.15, 0.5), t * CFrame.new(side * 0.3, 0.85, 0) * turn(side * -14), k % 2 == 0 and C(86, 224, 96) or C(64, 200, 80))
		end
	end
	disc(m, 0.5, 0.6, V(0, 0, 0), C(190, 255, 170))
end
function DRAW.estrella(m)
	star(m, GOLD, 1, 0)
	star(m, C(255, 236, 130), 0.62, 0.12)
end
function DRAW.corazon(m)
	for _, side in ipairs({ -1, 1 }) do
		add(m, "ball", V(1.55, 1.55, 0.9), CFrame.new(side * 0.58, 0.45, 0), C(255, 70, 96))
	end
	triangle(m, 2.45, 1.75, 0.7, CFrame.new(0, -0.65, 0) * turn(180), C(255, 70, 96))
	add(m, "ball", V(0.5, 0.36, 0.3), CFrame.new(-0.65, 0.7, 0.4) * turn(30), WHITE)
end
function DRAW.rayo(m)
	local t = turn(-8)
	add(m, "wedge", V(0.5, 1.7, 1.15), t * CFrame.new(-0.1, 0.75, 0) * CFrame.Angles(0, math.rad(90), 0), GOLD)
	add(m, "block", V(1.7, 0.5, 0.5), t * CFrame.new(0, 0, 0) * turn(16), GOLD)
	add(m, "wedge", V(0.5, 1.7, 1.15), t * CFrame.new(0.1, -0.75, 0) * turn(180) * CFrame.Angles(0, math.rad(90), 0), C(255, 178, 30))
end
function DRAW.diana(m)
	for k, color in ipairs({ C(250, 70, 80), WHITE, C(250, 70, 80), WHITE, C(250, 70, 80) }) do
		disc(m, 3 - k * 0.52, 0.3 + k * 0.1, V(0, 0, 0), color)
	end
end
function DRAW.amigos(m)
	for i, side in ipairs({ 1, -1 }) do
		local x, z = side * 0.66, i * 0.4
		local color = i == 1 and C(90, 190, 255) or C(255, 170, 60)
		add(m, "ball", V(1.15, 1.2, 1.1), CFrame.new(x, 0.75, z), C(255, 214, 170))
		add(m, "ball", V(1.7, 1.9, 1), CFrame.new(x, -0.85, z), color)
	end
end
function DRAW.libro(m)
	local t = CFrame.Angles(math.rad(-8), math.rad(24), math.rad(-8))
	add(m, "block", V(2.1, 2.7, 0.7), t, C(90, 110, 255))
	add(m, "block", V(1.9, 2.5, 0.5), t * CFrame.new(0.14, -0.02, 0), WHITE)
	add(m, "block", V(2.1, 2.7, 0.16), t * CFrame.new(0, 0, 0.34), C(112, 134, 255))
	add(m, "ball", V(0.95, 0.85, 0.2), t * CFrame.new(0, -0.3, 0.46), GOLD)
	for k = -1, 1 do
		add(m, "ball", V(0.36, 0.46, 0.2), t * CFrame.new(k * 0.42, 0.3 + (k == 0 and 0.14 or 0), 0.46), GOLD)
	end
end
function DRAW.papelera(m)
	add(m, "cyl", V(1.9, 1.8, 1.8), CFrame.new(0, -0.35, 0) * UP, C(236, 240, 250))
	add(m, "cyl", V(0.34, 2.2, 2.2), CFrame.new(0, 0.8, 0) * UP, WHITE)
	add(m, "block", V(0.7, 0.4, 0.4), CFrame.new(0, 1.1, 0), WHITE)
	for k = -1, 1 do
		add(m, "block", V(0.18, 1.3, 0.2), CFrame.new(k * 0.48, -0.35, 0.82), C(120, 130, 165))
	end
end

-- Explosivos: tres cartuchos rojos atados, con su mecha encendida
function DRAW.dinamita(m)
	local t = turn(-14)
	for k = -1, 1 do
		add(m, "cyl", V(2.6, 0.78, 0.78), t * CFrame.new(k * 0.72, -0.15, k == 0 and 0.3 or 0) * UP, C(226, 52, 48))
		add(m, "cyl", V(0.1, 0.8, 0.8), t * CFrame.new(k * 0.72, 1.16, k == 0 and 0.3 or 0) * UP, C(250, 230, 200))
	end
	for _, y in ipairs({ -0.85, 0.55 }) do
		add(m, "block", V(2.3, 0.22, 1.1), t * CFrame.new(0, y, 0.15), C(60, 46, 40))
	end
	add(m, "cyl", V(0.9, 0.12, 0.12), t * CFrame.new(0, 1.6, 0.3) * turn(-20) * UP, C(70, 60, 50))
	add(m, "ball", V(0.6, 0.6, 0.6), t * CFrame.new(0.18, 2.05, 0.3), C(255, 200, 60), M.Neon)
end
-- Bola de demolición con su cadena
function DRAW.bola(m)
	add(m, "ball", V(2.3, 2.3, 2.3), CFrame.new(0.1, -0.45, 0), C(74, 78, 96), M.Metal)
	add(m, "ball", V(0.6, 0.5, 0.5), CFrame.new(-0.45, 0.05, 0.9), C(170, 175, 195))
	for k = 0, 3 do
		add(m, "block", V(0.22, 0.42, 0.22), CFrame.new(0.1, 0.95 + k * 0.38, 0) * CFrame.Angles(0, k * math.rad(90), 0), C(150, 150, 165), M.Metal)
	end
end

-- Iconos que ya existen como modelos del juego
local function special(name: string): Model?
	if name == "huevo" then
		return PetModels.BuildEgg(Pets.Eggs[17])
	elseif name == "mascota" then
		return PetModels.BuildPet({ id = "icono", shape = "perro", rarity = "Comun", body = C(255, 176, 92), accent = C(176, 98, 50), material = M.SmoothPlastic })
	end
	return nil
end

-- La moneda es plana: un círculo dorado con su $
local function coin(parent: Instance, props, outline: boolean?): Frame
	local function circle(to: Instance, size: number, color: Color3): Frame
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.fromScale(size, size)
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
		f.Parent = to
		return f
	end
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	for k, v in pairs(props or {}) do
		holder[k] = v
	end
	local back = circle(holder, 0.94, GOLD2)
	Instance.new("UIAspectRatioConstraint", back)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = outline and 3 or 2
	stroke.Color = OUTLINE
	stroke.Parent = back
	local face = circle(back, 0.8, C(255, 220, 70))
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, 0.54)
	l.Size = UDim2.fromScale(0.9, 0.9)
	l.Font = Enum.Font.LuckiestGuy
	l.TextScaled = true
	l.TextColor3 = C(190, 104, 10)
	l.Text = "$"
	l.Parent = face
	holder.Parent = parent
	return holder
end

local CORNERS = { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) }

function Icons.new(parent: Instance, name: string, props, outline: boolean?): Frame
	if name == "moneda" then
		return coin(parent, props, outline)
	end
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	for k, v in pairs(props or {}) do
		holder[k] = v
	end
	local function view(model: Model, offset: Vector2, order: number): ViewportFrame
		local v = Instance.new("ViewportFrame")
		v.BackgroundTransparency = 1
		v.Size = UDim2.fromScale(1, 1)
		v.Position = UDim2.fromOffset(offset.X, offset.Y)
		v.ZIndex = order
		v.Parent = holder
		return v
	end
	local existing = special(name)
	local function fill(v: ViewportFrame, dark: boolean)
		if existing then
			PetModels.Photo(v, existing:Clone())
		else
			local model = Instance.new("Model")
			DRAW[name](model)
			v.Ambient = C(178, 178, 192)
			v.LightColor = C(255, 250, 240)
			v.LightDirection = V(-0.6, -1, -1)
			model.Parent = v
			local center, size = model:GetBoundingBox()
			local camera = Instance.new("Camera")
			camera.FieldOfView = 24
			local distance = math.max(size.X, size.Y) * 0.5 / math.tan(math.rad(12)) * 1.1 + size.Z * 0.4
			camera.CFrame = CFrame.lookAt(center.Position + V(0, 0, distance), center.Position)
			camera.Parent = v
			v.CurrentCamera = camera
		end
		if dark then
			v.ImageColor3 = OUTLINE
			v.Ambient = Color3.new(0, 0, 0)
			v.LightColor = Color3.new(0, 0, 0)
		end
	end
	if outline then
		for _, corner in ipairs(CORNERS) do
			fill(view(nil :: any, corner * 2, 1), true)
		end
	end
	fill(view(nil :: any, Vector2.zero, 2), false)
	holder.Parent = parent
	return holder
end

return Icons