--[[
	PetModels: los DIBUJOS de las mascotas y de los huevos (solo piezas, sin assets).

	- PetModels.BuildPet(cfg, v): mascota con cabezón, ojos grandes y cuerpo pequeño. Mira a -Z.
	  v = variante: 1 dorada, 2 arcoíris (cambia de color al moverse).
	- PetModels.BuildEgg(egg): huevo con el dibujo de su tema (manchas, rayas, grietas...).
	- PetModels.Rig / Animate: mueve patas, alas y cola de una mascota.
	- PetModels.Photo: pone un modelo en un ViewportFrame, bien encuadrado.
]]

local PetModels = {}

local C = Color3.fromRGB
local M = Enum.Material
local V = Vector3.new
local WHITE, BLACK = C(255, 255, 255), C(22, 20, 28)
local GOLD, ORANGE, PINK = C(255, 205, 60), C(255, 160, 40), C(255, 150, 175)

------------------------------------------------------------------
-- Piezas
------------------------------------------------------------------

-- kind: "ball" (elipsoide del tamaño que sea), "block", "cyl" (cilindro a lo largo de X) o "wedge"
local function add(model: Model, name: string, kind: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): BasePart
	local p = Instance.new(kind == "wedge" and "WedgePart" or "Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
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

-- Cambia el tamaño de un modelo. ScaleTo encoge también las mallas: se vería el doble
function PetModels.Scale(model: Model, scale: number)
	model:ScaleTo(scale)
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("SpecialMesh") then
			item.Scale = Vector3.one
		end
	end
end

-- Triángulo de pie (dos cuñas). cf = centro, la punta hacia arriba
local function triangle(model, name: string, width: number, height: number, depth: number, cf: CFrame, color: Color3, material)
	for _, side in ipairs({ -1, 1 }) do
		add(model, name, "wedge", V(depth, height, width / 2), cf * CFrame.new(side * width / 4, 0, 0) * CFrame.Angles(0, math.rad(-90 * side), 0), color, material)
	end
end

local function newModel(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	local root = add(model, "Raiz", "block", V(0.2, 0.2, 0.2), CFrame.new(), WHITE)
	root.Transparency = 1
	model.PrimaryPart = root
	return model
end

-- Materiales que en una cara quedan feos: el cuerpo va liso y el material, en los detalles
local ROUGH = {
	[M.Neon] = true, [M.Glass] = true, [M.Ice] = true, [M.CrackedLava] = true,
	[M.DiamondPlate] = true, [M.Basalt] = true, [M.Slate] = true, [M.Concrete] = true, [M.Wood] = true,
}
local function skin(material)
	return ROUGH[material] and M.SmoothPlastic or material or M.SmoothPlastic
end

local function luminance(color: Color3): number
	return color.R * 0.3 + color.G * 0.59 + color.B * 0.11
end

-- Polvo de estrellas alrededor (en el mundo; en las fotos no se ve)
local function aura(part: BasePart, color: Color3, rate: number, size: number)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color, WHITE)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, size), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.8, 1.4)
	e.Speed = NumberRange.new(1, 2)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = rate
	e.LockedToPart = true
	e.Parent = part
end

------------------------------------------------------------------
-- Mascotas
------------------------------------------------------------------

local HEAD = V(0, 0.72, 0) -- centro de la cabeza
local HALF = V(1.2, 1.04, 1.06) -- y sus semiejes

-- Punto de la cara: x, y desde el centro de la cabeza. Mira hacia fuera
local function onHead(x: number, y: number, out: number?, half: Vector3?): CFrame
	local h = half or HALF
	local nx, ny = x / h.X, y / h.Y
	local nz = -math.sqrt(math.max(0.03, 1 - nx * nx - ny * ny))
	local normal = V(nx / h.X, ny / h.Y, nz / h.Z).Unit
	return CFrame.lookAlong(HEAD + V(x, y, nz * h.Z) + normal * (out or 0), normal)
end

-- Ojo grande y brillante: negro, un reflejo grande, otro pequeño y el iris abajo
local function eye(p, at: CFrame, w: number, h: number, iris: Color3)
	if p.dark then
		add(p.model, "Ojo", "ball", V(w + 0.16, h + 0.16, 0.16), at, WHITE)
	end
	add(p.model, "Ojo", "ball", V(w, h, 0.2), at * CFrame.new(0, 0, -0.03), BLACK)
	add(p.model, "Ojo", "ball", V(w * 0.74, h * 0.42, 0.1), at * CFrame.new(0, -h * 0.22, -0.1), iris)
	add(p.model, "Ojo", "ball", V(w * 0.42, w * 0.42, 0.1), at * CFrame.new(-w * 0.13, h * 0.2, -0.12), WHITE)
	add(p.model, "Ojo", "ball", V(w * 0.2, w * 0.2, 0.08), at * CFrame.new(w * 0.2, -h * 0.16, -0.13), WHITE)
end
local function eyes(p, x: number?, y: number?, w: number?, h: number?, out: number?)
	for _, side in ipairs({ -1, 1 }) do
		eye(p, onHead(side * (x or 0.5), y or 0.02, out), w or 0.5, h or 0.66, p.iris)
	end
end
local function cheeks(p, x: number?, y: number?)
	for _, side in ipairs({ -1, 1 }) do
		add(p.model, "Mofletes", "ball", V(0.34, 0.2, 0.1), onHead(side * (x or 0.8), y or -0.32), PINK)
	end
end
-- Hocico de dos bolitas con nariz (perro, gato, conejo...)
local function muzzle(p, size: number, noseColor: Color3, color: Color3?)
	for _, side in ipairs({ -1, 1 }) do
		add(p.model, "Hocico", "ball", V(0.5, 0.4, 0.4) * size, onHead(side * 0.18 * size, -0.4), color or p.light)
	end
	add(p.model, "Nariz", "ball", V(0.3, 0.2, 0.2) * size, onHead(0, -0.24, 0.17 * size), noseColor)
end
local function head(p, color: Color3?, half: Vector3?)
	add(p.model, "Cabeza", "ball", (half or HALF) * 2, CFrame.new(HEAD), color or p.body, p.skin)
end

-- Cuerpo a cuatro patas
local function quad(p, legColor: Color3?, pawColor: Color3?, bellyColor: Color3?)
	add(p.model, "Cuerpo", "ball", V(1.4, 1.3, 1.7), CFrame.new(0, -0.55, 0.4), p.body, p.skin)
	add(p.model, "Tripa", "ball", V(1.05, 1, 1.2), CFrame.new(0, -0.6, 0.1), bellyColor or p.light)
	for i, at in ipairs({ V(-0.42, -1.14, -0.12), V(0.42, -1.14, -0.12), V(-0.42, -1.14, 0.86), V(0.42, -1.14, 0.86) }) do
		add(p.model, "Pata" .. i, "ball", V(0.54, 0.84, 0.58), CFrame.new(at), legColor or p.body, p.skin)
		add(p.model, "Pata" .. i, "ball", V(0.58, 0.32, 0.7), CFrame.new(at + V(0, -0.28, -0.06)), pawColor or p.light)
	end
end
-- Cuerpo de pie, con bracitos
local function biped(p, limb: Color3?, bellyColor: Color3?, arms: boolean?)
	add(p.model, "Cuerpo", "ball", V(1.5, 1.45, 1.3), CFrame.new(0, -0.6, 0.12), p.body, p.skin)
	add(p.model, "Tripa", "ball", V(1.12, 1.12, 1), CFrame.new(0, -0.64, -0.1), bellyColor or p.light)
	for i, side in ipairs({ -1, 1 }) do
		if arms ~= false then
			add(p.model, "Brazo", "ball", V(0.42, 0.82, 0.46), CFrame.new(side * 0.76, -0.5, -0.12) * CFrame.Angles(math.rad(25), 0, math.rad(28 * side)), limb or p.body, p.skin)
		end
		add(p.model, "Pata" .. i, "ball", V(0.6, 0.4, 0.84), CFrame.new(side * 0.4, -1.28, -0.16), limb or p.body, p.skin)
	end
end

-- Orejas: puntiagudas (dos triángulos) o redondas
local function pointedEars(p, w: number, h: number, outer: Color3, inner: Color3, tip: Color3?)
	for _, side in ipairs({ -1, 1 }) do
		local base = CFrame.new(side * 0.66, HEAD.Y + 0.82, 0) * CFrame.Angles(math.rad(6), math.rad(-12 * side), math.rad(-20 * side))
		triangle(p.model, "Oreja", w, h, 0.3, base * CFrame.new(0, h * 0.28, 0), outer, p.skin)
		triangle(p.model, "Oreja", w * 0.6, h * 0.62, 0.1, base * CFrame.new(0, h * 0.2, -0.15), inner)
		if tip then
			triangle(p.model, "Oreja", w * 0.42, h * 0.42, 0.34, base * CFrame.new(0, h * 0.585, 0), tip)
		end
	end
end
local function roundEars(p, size: number, outer: Color3, inner: Color3)
	for _, side in ipairs({ -1, 1 }) do
		local at = CFrame.new(side * 0.84, HEAD.Y + 0.8, 0)
		add(p.model, "Oreja", "ball", V(size, size, size * 0.55), at, outer, p.skin)
		add(p.model, "Oreja", "ball", V(size * 0.6, size * 0.6, 0.2), at * CFrame.new(0, 0, -size * 0.22), inner)
	end
end

-- Cola de bolas que se va curvando hacia arriba
local function tail(p, count: number, size: number, color: Color3, tip: Color3?, curl: number?, material)
	local at = CFrame.new(0, -0.5, 1.15) * CFrame.Angles(math.rad(35), 0, 0)
	for i = 1, count do
		add(p.model, "Cola", "ball", V(size, size, size * 1.5), at, i == count and tip or color, material or p.skin)
		at = at * CFrame.Angles(math.rad(curl or 18), 0, 0) * CFrame.new(0, 0, size * 0.72)
	end
end

-- Alas de plumas (tres plumas en abanico) o de murciélago (membrana con huesos)
local function featherWings(p, size: number, color: Color3, tips: Color3, material)
	for _, side in ipairs({ -1, 1 }) do
		local name = side < 0 and "AlaI" or "AlaD"
		for k = 1, 3 do
			local turn = CFrame.new(side * 0.6, -0.25, 0.5) * CFrame.Angles(0, math.rad(-18 * side), math.rad((38 - k * 26) * side))
			local long = (1.75 - k * 0.28) * size
			add(p.model, name, "ball", V(long, 0.46 * size, 0.2), turn * CFrame.new(side * long * 0.46, 0, k * 0.05), k == 1 and color or color:Lerp(tips, (k - 1) / 2), material)
		end
	end
end
local function batWings(p, size: number, bone: Color3, skinColor: Color3)
	for _, side in ipairs({ -1, 1 }) do
		local name = side < 0 and "AlaI" or "AlaD"
		local base = CFrame.new(side * 0.55, -0.1, 0.55) * CFrame.Angles(0, math.rad(-16 * side), math.rad(24 * side))
		add(p.model, name, "ball", V(2 * size, 0.2, 0.22), base * CFrame.new(side * size, 0.08, 0), bone)
		for k = 0, 2 do
			local w, h = 1.05 * size, (1.3 - k * 0.24) * size
			triangle(p.model, name, w, h, 0.09, base * CFrame.new(side * (0.4 + k * 0.56) * size, -h / 2 + 0.08, k * 0.03) * CFrame.Angles(0, 0, math.rad(180)), skinColor, p.trim)
		end
	end
end

local function beak(p, size: number, color: Color3)
	add(p.model, "Pico", "ball", V(0.52, 0.3, 0.62) * size, onHead(0, -0.22, 0.12), color)
	add(p.model, "Pico", "ball", V(0.4, 0.2, 0.42) * size, onHead(0, -0.36, 0.06), color:Lerp(BLACK, 0.2))
end
local function spikes(p, color: Color3, size: number)
	for i, at in ipairs({ { 0.98, -0.35, -22 }, { 1.12, 0.1, 5 }, { 0.92, 0.55, 35 } }) do
		local cf = CFrame.new(0, HEAD.Y + at[1], at[2]) * CFrame.Angles(math.rad(at[3]), math.rad(90), 0)
		triangle(p.model, "Puas", 0.62 * size, (0.66 - i * 0.04) * size, 0.2, cf, color, p.trim)
	end
	triangle(p.model, "Puas", 0.45, 0.45, 0.18, CFrame.new(0, 0.1, 1.05) * CFrame.Angles(math.rad(50), math.rad(90), 0), color, p.trim)
end
local function horns(p, color: Color3, length: number, material)
	for _, side in ipairs({ -1, 1 }) do
		local at = CFrame.new(side * 0.52, HEAD.Y + 0.88, 0.05) * CFrame.Angles(math.rad(18), 0, math.rad(-24 * side))
		for k = 0, 2 do
			add(p.model, "Cuerno", "ball", V(0.34 - k * 0.08, length * 0.6, 0.34 - k * 0.08), at, color, material)
			at = at * CFrame.new(0, length * 0.32, 0) * CFrame.Angles(math.rad(10), 0, math.rad(8 * side))
		end
	end
end
local function crown(model, at: CFrame, size: number, gem: Color3)
	add(model, "Corona", "cyl", V(0.3, 1, 1) * size, at * CFrame.Angles(0, 0, math.rad(90)), GOLD, M.Foil)
	for k = 0, 4 do
		local turn = at * CFrame.Angles(0, math.rad(k * 72), 0) * CFrame.new(0, 0.3 * size, -0.43 * size)
		triangle(model, "Corona", 0.42 * size, 0.42 * size, 0.1, turn, GOLD, M.Foil)
		add(model, "Corona", "ball", V(0.14, 0.14, 0.14) * size, turn * CFrame.new(0, 0.24 * size, 0), gem, M.Neon)
	end
end

local DRAW = {}

function DRAW.perro(p)
	quad(p)
	head(p)
	add(p.model, "Mancha", "ball", V(0.86, 1, 0.16), onHead(0.52, 0.06, -0.05), p.accent) -- mancha en un ojo
	eyes(p)
	muzzle(p, 1.15, BLACK)
	add(p.model, "Lengua", "ball", V(0.26, 0.4, 0.14), onHead(0, -0.64, 0.1), C(255, 105, 130))
	for _, side in ipairs({ -1, 1 }) do -- orejas caídas
		add(p.model, "Oreja", "ball", V(0.4, 1.15, 0.7), CFrame.new(side * 1.16, HEAD.Y + 0.12, 0.02) * CFrame.Angles(0, 0, math.rad(14 * side)), p.accent, p.skin)
	end
	add(p.model, "Collar", "cyl", V(0.2, 1.24, 1.24), CFrame.new(0, -0.2, 0.12) * CFrame.Angles(math.rad(-12), 0, math.rad(90)), C(225, 50, 60))
	add(p.model, "Placa", "ball", V(0.3, 0.3, 0.12), CFrame.new(0, -0.36, -0.54), GOLD, M.Foil)
	tail(p, 3, 0.34, p.body, p.accent, 24)
end

function DRAW.gato(p)
	quad(p)
	head(p)
	eyes(p, 0.52, 0.02, 0.52, 0.64)
	muzzle(p, 0.85, PINK)
	cheeks(p)
	pointedEars(p, 0.92, 0.95, p.body, PINK)
	for _, x in ipairs({ -0.26, 0, 0.26 }) do -- rayas de la frente
		add(p.model, "Raya", "ball", V(0.14, x == 0 and 0.46 or 0.34, 0.08), onHead(x, 0.66), p.accent, p.trim)
	end
	for _, side in ipairs({ -1, 1 }) do
		for k = 0, 1 do
			add(p.model, "Bigote", "block", V(0.62, 0.035, 0.035), CFrame.new(side * 1.12, HEAD.Y - 0.3 - k * 0.16, -0.72) * CFrame.Angles(0, math.rad(24 * side), math.rad((8 - k * 16) * side)), p.dark and WHITE or BLACK)
		end
	end
	tail(p, 5, 0.28, p.body, p.accent, 26)
end

function DRAW.pollito(p)
	add(p.model, "Cuerpo", "ball", V(1.6, 1.5, 1.5), CFrame.new(0, -0.6, 0.15), p.body, p.skin)
	add(p.model, "Tripa", "ball", V(1.2, 1.15, 1.1), CFrame.new(0, -0.64, -0.1), p.light)
	head(p)
	eyes(p, 0.54, 0.08, 0.46, 0.58)
	beak(p, 0.95, ORANGE)
	cheeks(p, 0.82, -0.26)
	for k = -1, 1 do -- cresta de pelitos
		add(p.model, "Cresta", "ball", V(0.22, 0.6, 0.22), CFrame.new(k * 0.18, HEAD.Y + 1.15, 0) * CFrame.Angles(0, 0, math.rad(-26 * k)), p.accent, p.trim)
	end
	featherWings(p, 0.62, p.accent, p.light)
	for i, side in ipairs({ -1, 1 }) do
		add(p.model, "Pata" .. i, "ball", V(0.56, 0.26, 0.8), CFrame.new(side * 0.36, -1.38, -0.12), ORANGE)
	end
end

function DRAW.conejo(p)
	quad(p)
	head(p)
	eyes(p)
	muzzle(p, 0.95, PINK)
	cheeks(p)
	add(p.model, "Dientes", "block", V(0.24, 0.24, 0.08), onHead(0, -0.64, 0.1), WHITE)
	for _, side in ipairs({ -1, 1 }) do -- orejas largas, una un poco doblada
		local at = CFrame.new(side * 0.42, HEAD.Y + 1.5, 0.1) * CFrame.Angles(math.rad(6), 0, math.rad((side < 0 and 8 or -20)))
		add(p.model, "Oreja", "ball", V(0.52, 1.75, 0.34), at, p.body, p.skin)
		add(p.model, "Oreja", "ball", V(0.3, 1.3, 0.16), at * CFrame.new(0, -0.04, -0.13), PINK)
	end
	add(p.model, "Cola", "ball", V(0.72, 0.72, 0.72), CFrame.new(0, -0.4, 1.28), WHITE)
end

function DRAW.osito(p)
	biped(p)
	head(p)
	roundEars(p, 0.78, p.body, p.accent)
	eyes(p, 0.48, 0.06, 0.42, 0.54)
	add(p.model, "Hocico", "ball", V(0.86, 0.62, 0.5), onHead(0, -0.38), p.light)
	add(p.model, "Nariz", "ball", V(0.36, 0.24, 0.2), onHead(0, -0.24, 0.24), BLACK)
	add(p.model, "Boca", "ball", V(0.06, 0.2, 0.06), onHead(0, -0.46, 0.25), BLACK)
	cheeks(p)
	for _, side in ipairs({ -1, 1 }) do -- lazo
		triangle(p.model, "Lazo", 0.5, 0.42, 0.18, CFrame.new(side * 0.24, -0.16, -0.64) * CFrame.Angles(0, 0, math.rad(90 * side)), p.accent, p.trim)
	end
	add(p.model, "Lazo", "ball", V(0.22, 0.22, 0.22), CFrame.new(0, -0.16, -0.68), p.accent, p.trim)
end

function DRAW.cerdito(p)
	quad(p, nil, p.deep)
	head(p)
	eyes(p, 0.54, 0.12, 0.42, 0.54)
	add(p.model, "Hocico", "cyl", V(0.36, 0.74, 0.74), onHead(0, -0.28, 0.12) * CFrame.Angles(0, math.rad(90), 0), p.snout)
	for _, side in ipairs({ -1, 1 }) do
		add(p.model, "Nariz", "ball", V(0.14, 0.24, 0.1), onHead(0, -0.28, 0.31) * CFrame.new(side * 0.15, 0, 0), p.snout:Lerp(BLACK, 0.55))
		-- Orejas dobladas hacia delante
		triangle(p.model, "Oreja", 0.72, 0.68, 0.2, CFrame.new(side * 0.7, HEAD.Y + 0.86, -0.25) * CFrame.Angles(math.rad(-48), 0, math.rad(-18 * side)), p.snout)
	end
	cheeks(p, 0.86, -0.3)
	for k = 0, 5 do -- cola en espiral
		local a = k * 1.15
		add(p.model, "Cola", "ball", V(0.17, 0.17, 0.2), CFrame.new(math.cos(a) * 0.16, -0.35 + math.sin(a) * 0.16, 1.22 + k * 0.08), p.snout)
	end
end

function DRAW.rana(p)
	local half = V(1.34, 0.86, 1.08)
	biped(p, p.body)
	head(p, nil, half)
	for _, side in ipairs({ -1, 1 }) do -- ojos saltones encima de la cabeza
		local at = CFrame.new(side * 0.62, HEAD.Y + 0.84, -0.22)
		add(p.model, "Bulto", "ball", V(0.86, 0.86, 0.8), at, p.body, p.skin)
		eye(p, at * CFrame.Angles(0, math.rad(-10 * side), 0) * CFrame.new(0, 0.02, -0.36), 0.52, 0.58, p.iris)
		add(p.model, "Nariz", "ball", V(0.08, 0.08, 0.06), onHead(side * 0.14, 0.1, 0, half), BLACK)
		add(p.model, "Boca", "ball", V(0.16, 0.16, 0.08), onHead(side * 0.64, -0.12, 0, half), p.deep)
	end
	for k = -4, 4 do -- sonrisa de lado a lado
		add(p.model, "Boca", "ball", V(0.2, 0.09, 0.08), onHead(k * 0.15, -0.3 + k * k * 0.011, 0, half), p.deep)
	end
	cheeks(p, 0.94, -0.22)
	for i, at in ipairs({ { 0.5, 0.5 }, { -0.35, 0.62 }, { 0.05, 0.7 } }) do
		add(p.model, "Mancha", "ball", V(0.26, 0.2, 0.08), CFrame.new(at[1], HEAD.Y + 0.75, at[2]) * CFrame.Angles(math.rad(-65), 0, i), p.accent, p.trim)
	end
end

function DRAW.slime(p)
	-- Una gota gorda medio transparente, con burbujas dentro
	local drop = add(p.model, "Cabeza", "ball", V(2.9, 2.3, 2.6), CFrame.new(0, -0.3, 0), p.body)
	drop.Transparency = 0.22
	add(p.model, "Cuerpo", "ball", V(3.3, 0.9, 3), CFrame.new(0, -1.15, 0), p.body)
	add(p.model, "Punta", "ball", V(1, 1.1, 1), CFrame.new(0.06, 0.82, 0) * CFrame.Angles(0, 0, math.rad(-14)), p.body)
	add(p.model, "Punta", "ball", V(0.46, 0.5, 0.46), CFrame.new(0.28, 1.34, 0), p.body)
	add(p.model, "Nucleo", "ball", V(1.1, 0.9, 1), CFrame.new(0, -0.5, 0.35), p.accent, M.Neon)
	for _, side in ipairs({ -1, 1 }) do
		eye(p, CFrame.new(side * 0.52, -0.2, -1.22) * CFrame.Angles(0, math.rad(-22 * side), 0), 0.54, 0.72, p.iris)
		add(p.model, "Mofletes", "ball", V(0.34, 0.2, 0.1), CFrame.new(side * 0.94, -0.62, -1.02) * CFrame.Angles(0, math.rad(-42 * side), 0), PINK)
	end
	add(p.model, "Boca", "ball", V(0.4, 0.26, 0.12), CFrame.new(0, -0.64, -1.26), C(120, 30, 50))
	add(p.model, "Brillo", "ball", V(0.6, 0.34, 0.1), CFrame.new(-0.6, 0.48, -0.86) * CFrame.Angles(math.rad(40), math.rad(25), math.rad(25)), WHITE)
	for i, at in ipairs({ V(1.35, -0.2, -0.3), V(-1.3, 0.3, 0.2), V(0.9, 0.7, 0.3) }) do
		add(p.model, "Burbuja", "ball", V(0.3, 0.3, 0.3) * (1.1 - i * 0.15), CFrame.new(at), p.light)
	end
end

function DRAW.buho(p)
	biped(p, p.body, p.light, false)
	head(p)
	for _, side in ipairs({ -1, 1 }) do
		add(p.model, "Disco", "ball", V(1.06, 1.12, 0.22), onHead(side * 0.48, 0.08, -0.02), p.light)
		triangle(p.model, "Oreja", 0.5, 0.85, 0.24, CFrame.new(side * 0.74, HEAD.Y + 1.06, 0) * CFrame.Angles(0, 0, math.rad(-30 * side)), p.accent, p.trim)
		for k = 0, 1 do -- cejas
			add(p.model, "Ceja", "ball", V(0.5, 0.14, 0.12), onHead(side * (0.34 + k * 0.3), 0.62 + k * 0.08, 0.04) * CFrame.Angles(0, 0, math.rad(-22 * side)), p.accent, p.trim)
		end
	end
	eyes(p, 0.48, 0.06, 0.62, 0.7)
	add(p.model, "Pico", "ball", V(0.3, 0.46, 0.4), onHead(0, -0.34, 0.1), ORANGE)
	featherWings(p, 0.9, p.body, p.accent)
	for k = 0, 4 do -- plumas del pecho
		add(p.model, "Plumas", "ball", V(0.24, 0.16, 0.1), CFrame.new((k % 3 - 1) * 0.3 + (k > 2 and 0.15 or 0), -0.55 - math.floor(k / 3) * 0.28, -0.58), p.accent)
	end
end

function DRAW.zorro(p)
	quad(p, nil, BLACK:Lerp(p.body, 0.25), WHITE)
	head(p)
	for _, side in ipairs({ -1, 1 }) do -- carrillos blancos
		add(p.model, "Carrillo", "ball", V(0.95, 0.72, 0.3), onHead(side * 0.62, -0.42, -0.04), WHITE)
	end
	eyes(p, 0.5, 0.08, 0.46, 0.58)
	add(p.model, "Hocico", "ball", V(0.56, 0.42, 0.72), onHead(0, -0.36, 0.1), WHITE)
	add(p.model, "Nariz", "ball", V(0.26, 0.2, 0.22), onHead(0, -0.26, 0.42), BLACK)
	pointedEars(p, 1.02, 1.25, p.body, p.light, BLACK:Lerp(p.body, 0.2))
	-- Cola enorme y peluda con la punta blanca
	for i, t in ipairs({ { V(0, -0.35, 1.5), 0.62, 35 }, { V(0, 0.08, 1.95), 0.86, 52 }, { V(0, 0.68, 2.15), 0.78, 75 } }) do
		add(p.model, "Cola", "ball", V(t[2], t[2], t[2] * 1.3), CFrame.new(t[1]) * CFrame.Angles(math.rad(t[3]), 0, 0), i == 3 and WHITE or p.body, p.skin)
	end
end

function DRAW.panda(p)
	local dark = BLACK:Lerp(p.deep, 0.22)
	local white = WHITE:Lerp(p.body, 0.08)
	p.dark = false
	add(p.model, "Cuerpo", "ball", V(1.55, 1.5, 1.35), CFrame.new(0, -0.6, 0.12), white, p.skin)
	add(p.model, "Banda", "ball", V(1.62, 0.6, 1.4), CFrame.new(0, -0.22, 0.12), dark)
	for i, side in ipairs({ -1, 1 }) do
		add(p.model, "Brazo", "ball", V(0.48, 0.9, 0.5), CFrame.new(side * 0.78, -0.5, -0.16) * CFrame.Angles(math.rad(25), 0, math.rad(26 * side)), dark)
		add(p.model, "Pata" .. i, "ball", V(0.66, 0.46, 0.9), CFrame.new(side * 0.42, -1.26, -0.16), dark)
	end
	head(p, white)
	roundEars(p, 0.76, dark, p.body)
	for _, side in ipairs({ -1, 1 }) do
		add(p.model, "Antifaz", "ball", V(0.76, 0.96, 0.16), onHead(side * 0.54, 0, -0.02) * CFrame.Angles(0, 0, math.rad(22 * side)), dark)
		eye(p, onHead(side * 0.5, 0.04, 0.05), 0.4, 0.52, p.iris)
	end
	add(p.model, "Nariz", "ball", V(0.3, 0.2, 0.18), onHead(0, -0.28, 0.04), BLACK)
	add(p.model, "Boca", "ball", V(0.06, 0.18, 0.06), onHead(0, -0.44, 0.02), BLACK)
	cheeks(p, 0.82, -0.4)
	-- Caña de bambú con el color del huevo
	local cane = CFrame.new(0.92, -0.35, -0.62) * CFrame.Angles(0, 0, math.rad(72))
	add(p.model, "Bambu", "cyl", V(1.5, 0.2, 0.2), cane, p.accentVivid, p.trim)
	add(p.model, "Bambu", "ball", V(0.5, 0.1, 0.24), cane * CFrame.new(0.7, 0.16, 0) * CFrame.Angles(0, 0, math.rad(40)), C(90, 200, 90))
end

function DRAW.robot(p)
	-- Cabeza de caja con pantalla, ojos encendidos y antena
	local at = CFrame.new(HEAD)
	local metal = p.skin == M.SmoothPlastic and M.Metal or p.skin
	add(p.model, "Cabeza", "block", V(2.1, 1.6, 1.7), at, p.body, metal)
	for _, side in ipairs({ -1, 1 }) do
		add(p.model, "Borde", "cyl", V(0.24, 1.1, 1.1), at * CFrame.new(side * 1.14, 0, 0), p.accentVivid, p.trim)
		add(p.model, "Tornillo", "cyl", V(0.3, 0.44, 0.44), at * CFrame.new(side * 1.26, 0, 0), C(225, 228, 238), M.Metal)
	end
	add(p.model, "Marco", "block", V(1.86, 1.2, 0.16), at * CFrame.new(0, -0.02, -0.84), p.light)
	add(p.model, "Visor", "block", V(1.7, 1.04, 0.16), at * CFrame.new(0, -0.02, -0.88), C(18, 22, 38))
	local glow = luminance(p.accentVivid) > 0.35 and p.accentVivid or C(90, 235, 255)
	for _, side in ipairs({ -1, 1 }) do
		add(p.model, "Ojo", "ball", V(0.42, 0.56, 0.1), at * CFrame.new(side * 0.42, 0.06, -0.97), glow, M.Neon)
		add(p.model, "Ojo", "ball", V(0.16, 0.16, 0.06), at * CFrame.new(side * 0.42 - 0.07, 0.18, -1.02), WHITE, M.Neon)
	end
	for k = -2, 2 do
		add(p.model, "Boca", "ball", V(0.12, 0.08, 0.06), at * CFrame.new(k * 0.11, -0.32 + k * k * 0.018, -0.97), glow, M.Neon)
	end
	if p.rarity ~= "Legendario" then
		add(p.model, "Antena", "cyl", V(0.5, 0.12, 0.12), at * CFrame.new(0, 1.02, 0) * CFrame.Angles(0, 0, math.rad(90)), C(150, 155, 170), M.Metal)
		add(p.model, "Antena", "ball", V(0.36, 0.36, 0.36), at * CFrame.new(0, 1.4, 0), glow, M.Neon)
	end
	add(p.model, "Cuerpo", "block", V(1.3, 1, 1.05), CFrame.new(0, -0.62, 0.08), p.body, metal)
	add(p.model, "Pecho", "ball", V(0.46, 0.46, 0.14), CFrame.new(0, -0.55, -0.46), glow, M.Neon)
	for i, side in ipairs({ -1, 1 }) do
		add(p.model, "Brazo", "cyl", V(0.7, 0.3, 0.3), CFrame.new(side * 0.86, -0.6, 0) * CFrame.Angles(0, 0, math.rad(70 * side)), C(150, 155, 170), M.Metal)
		add(p.model, "Brazo", "ball", V(0.42, 0.42, 0.42), CFrame.new(side * 1, -0.94, 0), p.accentVivid)
		add(p.model, "Pata" .. i, "block", V(0.5, 0.42, 0.8), CFrame.new(side * 0.38, -1.32, -0.06), p.accentVivid)
	end
end

function DRAW.murcielago(p)
	add(p.model, "Cuerpo", "ball", V(1.25, 1.25, 1.15), CFrame.new(0, -0.55, 0.15), p.body, p.skin)
	add(p.model, "Tripa", "ball", V(0.9, 0.95, 0.85), CFrame.new(0, -0.58, -0.06), p.light)
	head(p)
	pointedEars(p, 1.05, 1.35, p.body, p.accent)
	eyes(p, 0.5, 0.06, 0.56, 0.68)
	add(p.model, "Nariz", "ball", V(0.24, 0.16, 0.14), onHead(0, -0.28, 0.02), p.deep)
	for _, side in ipairs({ -1, 1 }) do -- colmillos
		triangle(p.model, "Colmillo", 0.16, 0.26, 0.08, onHead(side * 0.2, -0.58, 0.04) * CFrame.Angles(0, 0, math.rad(180)), WHITE)
	end
	for k = -2, 2 do
		add(p.model, "Boca", "ball", V(0.16, 0.07, 0.07), onHead(k * 0.13, -0.5 + k * k * 0.014), p.deep)
	end
	cheeks(p)
	batWings(p, 1.15, p.body, p.accentVivid)
	for i, side in ipairs({ -1, 1 }) do
		add(p.model, "Pata" .. i, "ball", V(0.34, 0.3, 0.46), CFrame.new(side * 0.28, -1.16, 0), p.deep)
	end
end

function DRAW.pinguino(p)
	p.dark = false
	add(p.model, "Cuerpo", "ball", V(1.6, 1.6, 1.4), CFrame.new(0, -0.6, 0.12), p.body, p.skin)
	add(p.model, "Tripa", "ball", V(1.24, 1.36, 1.1), CFrame.new(0, -0.62, -0.1), WHITE)
	head(p)
	for _, side in ipairs({ -1, 1 }) do -- cara blanca en forma de corazón
		add(p.model, "Cara", "ball", V(1, 1.16, 0.24), onHead(side * 0.4, -0.06, -0.02), WHITE)
		add(p.model, side < 0 and "AlaI" or "AlaD", "ball", V(0.3, 1.15, 0.6), CFrame.new(side * 0.92, -0.55, 0.1) * CFrame.Angles(0, 0, math.rad(24 * side)), p.body, p.skin)
	end
	add(p.model, "Cara", "ball", V(1, 0.6, 0.24), onHead(0, -0.46, -0.04), WHITE)
	eyes(p, 0.46, 0.06, 0.42, 0.54, 0.12) -- por delante de la cara blanca (si no, la tapa y parecen cerrados)
	beak(p, 0.8, ORANGE)
	cheeks(p, 0.76, -0.34)
	for i, side in ipairs({ -1, 1 }) do
		add(p.model, "Pata" .. i, "ball", V(0.62, 0.28, 0.9), CFrame.new(side * 0.38, -1.38, -0.16), ORANGE)
	end
	-- Bufanda
	add(p.model, "Bufanda", "cyl", V(0.34, 1.5, 1.5), CFrame.new(0, -0.16, 0.06) * CFrame.Angles(0, 0, math.rad(90)), p.accentVivid, p.trim)
	add(p.model, "Bufanda", "block", V(0.36, 0.8, 0.14), CFrame.new(0.42, -0.6, -0.68) * CFrame.Angles(math.rad(-6), 0, math.rad(10)), p.accentVivid, p.trim)
end

local function dragonFace(p)
	head(p)
	eyes(p, 0.56, 0.12, 0.54, 0.68)
	add(p.model, "Hocico", "ball", V(1.1, 0.66, 0.8), onHead(0, -0.4, 0.02), p.light)
	for _, side in ipairs({ -1, 1 }) do
		add(p.model, "Nariz", "ball", V(0.12, 0.14, 0.1), onHead(side * 0.2, -0.28, 0.4), p.deep)
		triangle(p.model, "Colmillo", 0.16, 0.2, 0.1, onHead(side * 0.3, -0.62, 0.34) * CFrame.Angles(0, 0, math.rad(180)), WHITE)
	end
	cheeks(p, 0.92, -0.24)
end

function DRAW.dino(p)
	biped(p)
	dragonFace(p)
	spikes(p, p.accentVivid, 1.15)
	for _, at in ipairs({ { 0.72, 0.58 }, { -0.66, 0.66 }, { -0.9, 0.36 } }) do
		add(p.model, "Mancha", "ball", V(0.34, 0.28, 0.1), onHead(at[1], at[2]), p.accentVivid, p.trim)
	end
	tail(p, 4, 0.62, p.body, nil, 10)
end

function DRAW.dragon(p)
	quad(p, nil, p.deep)
	dragonFace(p)
	horns(p, p.gold, 0.85, p.trim)
	spikes(p, p.accentVivid, 0.8)
	batWings(p, 1.5, p.body, p.accentVivid)
	tail(p, 4, 0.46, p.body, nil, 16)
	triangle(p.model, "Cola", 0.85, 0.75, 0.2, CFrame.new(0, 0.42, 2.45) * CFrame.Angles(math.rad(40), 0, 0), p.accentVivid, p.trim)
end

function DRAW.unicornio(p)
	local rainbow = { C(255, 120, 170), C(255, 190, 90), C(120, 225, 160), C(110, 190, 255), C(185, 130, 255) }
	quad(p, nil, p.gold)
	head(p)
	eyes(p, 0.54, 0.06, 0.52, 0.68)
	add(p.model, "Hocico", "ball", V(0.96, 0.62, 0.56), onHead(0, -0.42), p.light)
	for _, side in ipairs({ -1, 1 }) do
		add(p.model, "Nariz", "ball", V(0.1, 0.12, 0.08), onHead(side * 0.18, -0.34, 0.26), p.deep)
	end
	cheeks(p, 0.88, -0.28)
	pointedEars(p, 0.55, 0.75, p.body, PINK)
	for k = 0, 4 do -- cuerno en espiral
		add(p.model, "Cuerno", "ball", V(0.46 - k * 0.08, 0.36, 0.46 - k * 0.08), CFrame.new(0, HEAD.Y + 1.02 + k * 0.23, -0.5 - k * 0.1) * CFrame.Angles(math.rad(-24), 0, math.rad(12)), k % 2 == 0 and GOLD or C(255, 240, 180), M.Neon)
	end
	for k, color in ipairs(rainbow) do -- crines de colores
		local a = math.rad(-12 + k * 26)
		add(p.model, "Crin", "ball", V(0.52, 0.66, 0.6), CFrame.new(0.1, HEAD.Y + math.cos(a) * 1.06, math.sin(a) * 1.06), color, p.trim)
		add(p.model, "Cola", "ball", V(0.4, 0.4, 0.74), CFrame.new((k - 3) * 0.12, -0.3 - k * 0.1, 1.35 + k * 0.07) * CFrame.Angles(math.rad(-38), 0, 0), color, p.trim)
	end
	featherWings(p, 0.95, WHITE, p.accentVivid)
end

function DRAW.fenix(p)
	local fire = { C(255, 235, 110), C(255, 160, 40), C(255, 80, 40) }
	add(p.model, "Cuerpo", "ball", V(1.4, 1.35, 1.5), CFrame.new(0, -0.58, 0.2), p.body, p.skin)
	add(p.model, "Tripa", "ball", V(1.05, 1.05, 1.1), CFrame.new(0, -0.6, -0.04), fire[1])
	head(p)
	eyes(p, 0.52, 0.06, 0.5, 0.64)
	beak(p, 0.9, GOLD)
	cheeks(p, 0.84, -0.28)
	for k = -2, 2 do -- cresta de fuego
		local h = 1.25 - math.abs(k) * 0.26
		add(p.model, "Cresta", "ball", V(0.34, h, 0.34), CFrame.new(k * 0.24, HEAD.Y + 0.9 + h * 0.3, 0.05 + math.abs(k) * 0.08) * CFrame.Angles(math.rad(14), 0, math.rad(-16 * k)), fire[math.abs(k) + 1], M.Neon)
	end
	featherWings(p, 1.35, p.accentVivid, fire[3], M.Neon)
	for k = -1, 1 do -- cola de plumas largas
		add(p.model, "Cola", "ball", V(0.36, 0.24, 1.7), CFrame.new(k * 0.4, -0.6, 1.6) * CFrame.Angles(math.rad(16), math.rad(16 * k), 0), fire[k == 0 and 1 or 2], M.Neon)
		add(p.model, "Cola", "ball", V(0.4, 0.4, 0.4), CFrame.new(k * 0.64, -0.82, 2.35), fire[3], M.Neon)
	end
	for i, side in ipairs({ -1, 1 }) do
		add(p.model, "Pata" .. i, "ball", V(0.44, 0.26, 0.66), CFrame.new(side * 0.32, -1.32, 0), GOLD)
	end
end

local WINGED = { pollito = true, buho = true, murcielago = true, dragon = true, unicornio = true, fenix = true }

-- Lo que no cambia de color en las doradas y arcoíris: si no, la cara no se entiende
local FACE = { Raiz = true, Ojo = true, Nariz = true, Boca = true, Lengua = true, Dientes = true, Ceja = true, Mofletes = true, Visor = true, Antifaz = true }
local GOLD_DARK, GOLD_LIGHT = C(236, 142, 8), C(255, 222, 70)

local function rainbow(at: number, t: number): Color3
	return Color3.fromHSV((at * 0.16 + t * 0.25) % 1, 0.62, 1)
end

-- Pinta un modelo entero de dorado o de arcoíris
local function paint(model: Model, v: number)
	for _, part in ipairs(model:GetChildren()) do
		if part:IsA("BasePart") and not FACE[part.Name] then
			if v == 1 then
				part.Color = GOLD_DARK:Lerp(GOLD_LIGHT, math.clamp(luminance(part.Color) * 1.15, 0.2, 1))
				part.Material = M.SmoothPlastic
				part.Reflectance = 0.22
			else
				part.Color = rainbow(part.Position.Y + part.Position.X * 0.6, 0)
				part.Material = M.SmoothPlastic
			end
		end
	end
end

function PetModels.BuildPet(cfg, v: number?): Model
	local model = newModel(cfg.id)
	local body, accent = cfg.body, cfg.accent
	-- Detalles que no se pierden cuando el color de acento es casi igual que el cuerpo
	local vivid = accent
	if math.abs(luminance(accent) - luminance(body)) < 0.12 then
		vivid = luminance(body) > 0.5 and accent:Lerp(BLACK, 0.35) or accent:Lerp(WHITE, 0.45)
	end
	local h, s = accent:ToHSV()
	local p = {
		model = model,
		body = body,
		accent = vivid,
		accentVivid = vivid,
		light = body:Lerp(WHITE, 0.62),
		deep = body:Lerp(BLACK, 0.55),
		snout = body:Lerp(PINK, 0.55),
		iris = s > 0.25 and Color3.fromHSV(h, 0.75, 1) or C(110, 170, 255),
		gold = GOLD,
		skin = skin(cfg.material),
		-- Las raras brillan (si el color es casi blanco no: deslumbraría)
		trim = cfg.material == M.Neon and luminance(vivid) < 0.78 and M.Neon or M.SmoothPlastic,
		dark = luminance(body) < 0.3,
		rarity = cfg.rarity,
	}
	DRAW[cfg.shape](p)
	if cfg.rarity == "Legendario" then
		local top = cfg.shape == "robot" and 1.66 or 1.78
		crown(model, CFrame.new(0, top, 0.05) * CFrame.Angles(math.rad(8), 0, 0), 0.95, vivid)
		aura(model.PrimaryPart, GOLD, 5, 0.6)
	elseif cfg.rarity == "Mitico" then
		aura(model.PrimaryPart, vivid, 12, 0.9)
	elseif cfg.rarity == "Secreto" then
		-- Corona y un anillo de luz alrededor
		crown(model, CFrame.new(0, cfg.shape == "robot" and 1.66 or 1.82, 0.05), 1.15, vivid)
		for k = 0, 17 do
			local a = k / 18 * math.pi * 2
			local at = CFrame.Angles(math.rad(12), 0, math.rad(-14)) * CFrame.new(math.sin(a) * 1.95, -0.1, math.cos(a) * 1.95)
			add(model, "Anillo", "ball", V(0.3, 0.12, 0.3), at, k % 3 == 0 and WHITE or vivid, M.Neon)
		end
		aura(model.PrimaryPart, vivid, 22, 1.1)
	end
	-- Bolas de luz que giran alrededor: 2 en las legendarias y 3 en las míticas
	local orbs = cfg.rarity == "Legendario" and 2 or cfg.rarity == "Mitico" and 3 or 0
	for k = 1, orbs do
		local a = k / orbs * math.pi * 2
		add(model, "Orbe", "ball", V(0.3, 0.3, 0.3), CFrame.new(math.sin(a) * 1.75, 0.1, math.cos(a) * 1.75), cfg.rarity == "Legendario" and GOLD_LIGHT or vivid, M.Neon)
	end
	if cfg.rarity == "Epico" then
		aura(model.PrimaryPart, vivid, 3, 0.5)
	end
	if v and v > 0 then
		paint(model, v)
		aura(model.PrimaryPart, v == 1 and GOLD or C(255, 140, 240), 14, 0.9)
		model:SetAttribute("Arcoiris", v == 2 or nil)
	end
	-- Las especiales brillan: luz propia y un aro de luz en el suelo (en las arcoíris, también cambia de color)
	local special = (v and v > 0) or cfg.rarity == "Secreto" or cfg.rarity == "Mitico"
	if special then
		local color = v == 1 and GOLD_LIGHT or v == 2 and C(255, 140, 240) or vivid
		local ring = add(model, "AroLuz", "cyl", V(0.08, 2.6, 2.6), CFrame.new(0, -1.5, 0.3) * CFrame.Angles(0, 0, math.rad(90)), color, M.Neon)
		ring.Transparency = 0.55
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 7
		light.Brightness = 1.4
		light.Parent = model.PrimaryPart
		if v == 2 or cfg.rarity == "Secreto" then
			-- Estrellitas de todos los colores que se quedan atrás al andar
			local e = Instance.new("ParticleEmitter")
			e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			e.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, C(255, 90, 90)),
				ColorSequenceKeypoint.new(0.33, C(255, 230, 80)),
				ColorSequenceKeypoint.new(0.66, C(80, 220, 255)),
				ColorSequenceKeypoint.new(1, C(200, 100, 255)),
			})
			e.LightEmission = 1
			e.Size = NumberSequence.new(0.5, 0)
			e.Lifetime = NumberRange.new(0.8, 1.2)
			e.Speed = NumberRange.new(0.5, 1.5)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Rate = 10
			e.Parent = model.PrimaryPart
		end
	end
	model:SetAttribute("Vuela", WINGED[cfg.shape] or false)
	return model
end

------------------------------------------------------------------
-- Movimiento
------------------------------------------------------------------

-- Lista de piezas con su sitio, para moverlas todas de golpe con BulkMoveTo
-- Qué piezas mueve la cabeza: todo lo que está por encima del cuello, menos esto
local NOT_HEAD = { Raiz = true, Cuerpo = true, Tripa = true, AlaI = true, AlaD = true, Cola = true, Brazo = true, Collar = true, Placa = true, Bufanda = true, AroLuz = true, Orbe = true, Anillo = true, Pecho = true, Nucleo = true, Disco = true }

function PetModels.Rig(model: Model)
	local head = model:FindFirstChild("Cabeza") ~= nil -- las que son todo cuerpo no giran la cabeza
	local rig = { heads = {}, sides = {}, parts = {}, offsets = {}, names = {}, cframes = {}, scale = model:GetScale(), flies = model:GetAttribute("Vuela"), rainbow = model:GetAttribute("Arcoiris"), nextColor = 0 }
	local pivot = model:GetPivot()
	for _, part in ipairs(model:GetChildren()) do
		if part:IsA("BasePart") then
			table.insert(rig.parts, part)
			table.insert(rig.offsets, pivot:ToObjectSpace(part.CFrame))
			table.insert(rig.names, part.Name)
			local at = rig.offsets[#rig.offsets].Position / rig.scale
			table.insert(rig.heads, head and at.Y > 0 and not NOT_HEAD[part.Name] and string.sub(part.Name, 1, 4) ~= "Pata")
			table.insert(rig.sides, at.X < 0 and -1 or 1)
		end
	end
	return rig
end

-- Mueve los colores de una mascota arcoíris
function PetModels.Rainbow(rig, t: number)
	for i, part in ipairs(rig.parts) do
		if not FACE[rig.names[i]] then
			local at = rig.offsets[i].Position / rig.scale
			part.Color = rainbow(at.Y + at.X * 0.6, t)
		end
	end
end

-- Calcula dónde va cada pieza (en rig.cframes) con la mascota en cf
local RING_TILT = CFrame.Angles(math.rad(12), 0, math.rad(-14)) -- el anillo de las secretas
local function pose(rig, cf: CFrame, t: number, speed: number)
	local s = rig.scale
	local function hinge(at: Vector3, turn: CFrame): CFrame
		return CFrame.new(at * s) * turn * CFrame.new(-at * s)
	end
	local flap = math.sin(t * (rig.flies and 11 or 5)) * (rig.flies and 0.55 or 0.2)
	local step = math.sin(t * 13) * 0.6 * speed
	local turns = {
		AlaI = hinge(V(-0.55, -0.2, 0.5), CFrame.Angles(0, 0, -flap)),
		AlaD = hinge(V(0.55, -0.2, 0.5), CFrame.Angles(0, 0, flap)),
		Cola = hinge(V(0, -0.5, 1), CFrame.Angles(0, math.sin(t * 6) * 0.35, 0)),
		Pata1 = hinge(V(0, -0.8, -0.1), CFrame.Angles(step, 0, 0)),
		Pata2 = hinge(V(0, -0.8, -0.1), CFrame.Angles(-step, 0, 0)),
		Pata3 = hinge(V(0, -0.8, 0.86), CFrame.Angles(-step, 0, 0)),
		Pata4 = hinge(V(0, -0.8, 0.86), CFrame.Angles(step, 0, 0)),
		Orbe = CFrame.new(0, math.sin(t * 2) * 0.18 * s, 0) * CFrame.Angles(0, t * 2.4, 0), -- las bolas de luz dan vueltas
		Anillo = RING_TILT * CFrame.Angles(0, t * 1.6, 0) * RING_TILT:Inverse(),
	}
	-- La cabeza mira a los lados cuando está quieta y cabecea al andar
	local calm = 1 - speed
	local neck = hinge(V(0, -0.15, 0.1), CFrame.Angles(math.sin(t * 2.3) * 0.05 * calm + math.sin(t * 13) * 0.07 * speed, math.sin(t * 0.9) * 0.28 * calm, math.sin(t * 0.55) ^ 3 * 0.18 * calm))
	-- Orejas: botan al andar y, quieta, dan un tironcito de vez en cuando
	local ears, arms = {}, {}
	for _, side in ipairs({ -1, 1 }) do
		local twitch = math.max(0, math.sin(t * 1.7 + side)) ^ 24 * math.sin(t * 30) * 0.22 * calm
		ears[side] = neck * hinge(V(side * 0.7, 1.35, 0), CFrame.Angles(0, 0, side * (math.sin(t * 13) * 0.14 * speed + twitch)))
		arms[side] = hinge(V(side * 0.7, -0.3, 0), CFrame.Angles(side * step * 0.8 + math.sin(t * 2.3) * 0.08 * calm, 0, 0))
	end
	-- Parpadeo: los ojos se meten un instante dentro de la cabeza
	local eyes = t % 3.4 < 0.11 and neck * CFrame.new(0, 0, 0.32 * s) or neck

	if rig.rainbow and t > rig.nextColor then -- unas 8 veces por segundo
		rig.nextColor = t + 0.12
		PetModels.Rainbow(rig, t)
	end
	for i, offset in ipairs(rig.offsets) do
		local name = rig.names[i]
		local turn = turns[name]
		if name == "Brazo" then
			turn = arms[rig.sides[i]]
		elseif rig.heads[i] then
			turn = name == "Oreja" and ears[rig.sides[i]] or name == "Ojo" and eyes or neck
		end
		rig.cframes[i] = turn and cf * turn * offset or cf * offset
	end
end

-- Coloca la mascota en cf. speed = 0 quieta, 1 andando
function PetModels.Animate(rig, cf: CFrame, t: number, speed: number)
	pose(rig, cf, t, speed)
	workspace:BulkMoveTo(rig.parts, rig.cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Lo mismo para una mascota que está en un ViewportFrame (al abrir huevos)
function PetModels.AnimatePhoto(rig, cf: CFrame, t: number, speed: number)
	pose(rig, cf, t, speed)
	for i, part in ipairs(rig.parts) do
		part.CFrame = rig.cframes[i]
	end
end

------------------------------------------------------------------
-- Huevos
------------------------------------------------------------------

-- El huevo son dos elipsoides: uno ancho abajo y otro alto arriba
local LOW = { radius = 1.55, height = 1.45, y = -0.45 }
local HIGH = { radius = 1.42, height = 1.85, y = 0.15 }
local function radiusAt(shape, y: number): number
	return shape.radius * math.sqrt(math.max(0, 1 - ((y - shape.y) / shape.height) ^ 2))
end
-- Punto de la cáscara a una altura y un ángulo (0 = delante). Mira hacia fuera
local function onEgg(angle: number, y: number, out: number?): CFrame
	local shape = radiusAt(LOW, y) > radiusAt(HIGH, y) and LOW or HIGH
	local r = radiusAt(shape, y)
	local dir = V(math.sin(angle), 0, -math.cos(angle))
	local normal = (dir * (r / shape.radius ^ 2) + V(0, (y - shape.y) / shape.height ^ 2, 0)).Unit
	return CFrame.lookAlong(dir * r + V(0, y, 0) + normal * (out or 0), normal)
end
local function eggRadius(y: number): number
	return math.max(radiusAt(LOW, y), radiusAt(HIGH, y))
end
local UP = CFrame.Angles(0, 0, math.rad(90)) -- un cilindro de pie

local DECORATE = {}

local function eachAround(count: number, fn)
	for k = 0, count - 1 do
		fn(k * math.pi * 2 / count, k)
	end
end
local function band(e, y: number, height: number, color: Color3, material)
	add(e.model, "Banda", "cyl", V(height, eggRadius(y) * 2 + 0.07, eggRadius(y) * 2 + 0.07), CFrame.new(0, y, 0) * UP, color, material)
end

function DECORATE.manchas(e)
	for k = 0, 15 do
		local size = ({ 0.85, 0.5, 0.66 })[k % 3 + 1]
		add(e.model, "Mancha", "ball", V(size, size, 0.16), onEgg(k * 2.4, -1.35 + k * 0.19), k % 4 == 3 and e.light or e.accent, e.trim)
	end
end
function DECORATE.rayas(e)
	for i, y in ipairs({ -1.05, -0.45, 0.15, 0.75, 1.3 }) do
		band(e, y, 0.24, i % 2 == 1 and e.accent or e.light, i % 2 == 1 and e.trim or nil)
	end
end
function DECORATE.zigzag(e)
	band(e, -0.1, 0.16, e.light)
	eachAround(9, function(a)
		triangle(e.model, "Pico", 0.98, 0.62, 0.12, onEgg(a, 0.28, -0.01), e.accent, e.trim)
		triangle(e.model, "Pico", 0.98, 0.62, 0.12, onEgg(a, -0.48, -0.01) * CFrame.Angles(0, 0, math.rad(180)), e.accent, e.trim)
	end)
	eachAround(5, function(a)
		add(e.model, "Punto", "ball", V(0.26, 0.26, 0.12), onEgg(a + 0.3, 1.15), e.light)
	end)
end
function DECORATE.estrellas(e)
	for k = 0, 11 do
		local at = onEgg(k * 2.4 + 0.25, -1.15 + k * 0.235, 0.02)
		local size = k % 2 == 0 and 0.46 or 0.3
		for turn = 0, 1 do
			add(e.model, "Estrella", "block", V(size, size, 0.08), at * CFrame.Angles(0, 0, math.rad(turn * 45)), e.accent, e.trim)
		end
	end
end
function DECORATE.glaseado(e)
	-- Cobertura que chorrea, con virutas de colores
	add(e.model, "Glaseado", "ball", V(2.96, 3.1, 2.96), CFrame.new(0, 0.58, 0), e.accent)
	eachAround(9, function(a, k)
		local long = ({ 0.95, 0.6, 1.25 })[k % 3 + 1]
		add(e.model, "Gota", "ball", V(0.62, long, 0.36), onEgg(a, 0.2 - long * 0.28, -0.04), e.accent)
	end)
	local candy = { C(255, 90, 120), C(255, 215, 70), C(90, 200, 255), C(130, 235, 130) }
	for k = 0, 11 do
		add(e.model, "Viruta", "ball", V(0.3, 0.11, 0.11), onEgg(k * 2.4, 0.62 + k * 0.1, 0.1) * CFrame.Angles(0, 0, k * 1.3), candy[k % 4 + 1])
	end
end
function DECORATE.cristales(e)
	for k = 0, 10 do
		local at = onEgg(k * 2.4, -1 + k * 0.23)
		local long = k % 2 == 0 and 0.95 or 0.65
		for turn = 0, 1 do
			add(e.model, "Cristal", "block", V(0.34, 0.34, long), at * CFrame.Angles(math.rad(k % 3 * 10 - 10), 0, math.rad(turn * 45)) * CFrame.new(0, 0, -long * 0.18), turn == 0 and e.accent or e.light, e.trim)
		end
	end
end
function DECORATE.grietas(e)
	eachAround(6, function(a, k)
		local y, angle = -1.2 + k % 2 * 0.3, a
		for step = 1, 5 do
			local side = step % 2 == 0 and 1 or -1
			local from = onEgg(angle, y, 0)
			angle += side * 0.2
			y += 0.42
			local to = onEgg(angle, y, 0)
			add(e.model, "Grieta", "block", V(0.2 - step * 0.018, 0.1, (to.Position - from.Position).Magnitude + 0.08), CFrame.lookAt((from.Position + to.Position) / 2, to.Position, from.LookVector), e.accent, M.Neon)
		end
	end)
end
function DECORATE.escamas(e)
	for row = 0, 4 do
		eachAround(8, function(a)
			local at = onEgg(a + row % 2 * math.pi / 8, 1.25 - row * 0.52) * CFrame.Angles(math.rad(14), 0, 0)
			add(e.model, "Escama", "ball", V(1.02 - math.abs(row - 2.6) * 0.12, 0.74, 0.2), at, row % 2 == 0 and e.accent or e.accent:Lerp(e.color, 0.5), e.trim == M.Neon and row % 2 == 0 and M.Neon or nil)
		end)
	end
end
function DECORATE.placas(e)
	band(e, -0.3, 0.5, e.accent, e.metal)
	band(e, 0.95, 0.24, e.accent, e.metal)
	eachAround(10, function(a)
		add(e.model, "Remache", "ball", V(0.26, 0.26, 0.2), onEgg(a, -0.3, 0.05), e.light, M.Metal)
	end)
	eachAround(4, function(a) -- correas de arriba abajo
		for k = 0, 2 do
			add(e.model, "Correa", "block", V(0.3, 0.5, 0.1), onEgg(a, 0.12 + k * 0.4, 0), e.accent, e.metal)
		end
	end)
end
function DECORATE.ladrillos(e)
	for row = 0, 5 do
		local y = -1.25 + row * 0.48
		local count = row == 0 and 6 or row >= 5 and 5 or 8
		eachAround(count, function(a, k)
			add(e.model, "Ladrillo", "block", V(eggRadius(y) * 5.4 / count, 0.36, 0.2), onEgg(a + row % 2 * math.pi / count, y, 0), e.color:Lerp((k + row) % 3 == 0 and BLACK or WHITE, 0.14))
		end)
	end
end
function DECORATE.llamas(e)
	eachAround(8, function(a)
		triangle(e.model, "Llama", 1.15, 1.7, 0.16, onEgg(a, -0.45, 0.02), e.accent, e.trim)
		triangle(e.model, "Llama", 0.6, 0.9, 0.2, onEgg(a, -0.72, 0.05), e.light, e.trim)
	end)
end
function DECORATE.espiral(e)
	for k = 0, 33 do
		add(e.model, "Espiral", "ball", V(0.46 - k * 0.005, 0.3, 0.16), onEgg(k * 0.42, -1.45 + k * 0.095), k % 2 == 0 and e.accent or e.light, e.trim)
	end
end

-- Adornos de los huevos de rebirth
local TOP = {}
function TOP.corona(e)
	crown(e.model, CFrame.new(0, 2.02, 0), 1.35, C(255, 60, 100))
end
function TOP.cuernos(e)
	for _, side in ipairs({ -1, 1 }) do
		local at = CFrame.new(side * 0.85, 1.5, 0) * CFrame.Angles(0, 0, math.rad(-42 * side))
		for k = 0, 3 do
			add(e.model, "Cuerno", "ball", V(0.56 - k * 0.12, 0.66, 0.56 - k * 0.12), at, e.accent, k > 1 and M.Neon or nil)
			at = at * CFrame.new(0, 0.36, 0) * CFrame.Angles(0, 0, math.rad(20 * side))
		end
	end
end
function TOP.alas(e)
	for _, side in ipairs({ -1, 1 }) do
		for k = 1, 4 do
			local long = 2.3 - k * 0.32
			local turn = CFrame.new(side * 1.15, 0.1, 0.35) * CFrame.Angles(0, math.rad(-20 * side), math.rad((62 - k * 26) * side))
			add(e.model, "Ala", "ball", V(long, 0.58, 0.24), turn * CFrame.new(side * long * 0.46, 0, k * 0.05), e.light:Lerp(e.accent, (k - 1) / 3), e.trim)
		end
	end
end
function TOP.halo(e)
	TOP.alas(e)
	eachAround(14, function(a)
		add(e.model, "Halo", "ball", V(0.36, 0.2, 0.36), CFrame.new(math.sin(a) * 0.9, 2.6, math.cos(a) * 0.9), GOLD, M.Neon)
	end)
end
function TOP.anillo(e)
	eachAround(30, function(a, k)
		local at = CFrame.Angles(math.rad(14), 0, math.rad(16)) * CFrame.new(math.sin(a) * 2.35, 0, math.cos(a) * 2.35)
		add(e.model, "Anillo", "ball", V(0.5, 0.14, 0.5), at, k % 3 == 0 and WHITE or e.accent, M.Neon)
	end)
end
function TOP.antena(e)
	for _, side in ipairs({ -1, 1 }) do
		add(e.model, "Antena", "cyl", V(0.9, 0.14, 0.14), CFrame.new(side * 0.5, 2.15, 0) * CFrame.Angles(0, 0, math.rad(90 - 22 * side)), C(150, 155, 170), M.Metal)
		add(e.model, "Antena", "ball", V(0.36, 0.36, 0.36), CFrame.new(side * 0.68, 2.62, 0), e.accent, M.Neon)
	end
	eachAround(3, function(a)
		add(e.model, "Panel", "block", V(0.7, 0.5, 0.12), onEgg(a, 0.45, 0.02), e.accent, M.Neon)
	end)
end

-- Dibujo (y adorno) de cada huevo, en el mismo orden que Pets.Eggs
local STYLES = {
	{ "ladrillos" }, { "espiral" }, { "rayas" }, { "grietas" }, { "manchas" },
	{ "glaseado" }, { "placas" }, { "escamas" }, { "llamas" }, { "zigzag" },
	{ "estrellas" }, { "glaseado" }, { "cristales" }, { "rayas" }, { "estrellas" },
	{ "escamas" }, { "glaseado" }, { "zigzag" }, { "grietas" }, { "cristales" },
	{ "estrellas" }, { "escamas" }, { "placas" }, { "espiral" }, { "manchas" },
	{ "grietas" }, { "cristales" }, { "zigzag" }, { "espiral" }, { "escamas" },
	{ "llamas", "alas" }, { "manchas", "cuernos" }, { "placas", "cuernos" }, { "zigzag", "cuernos" }, { "rayas", "antena" },
	{ "estrellas", "halo" }, { "grietas", "cuernos" }, { "placas", "corona" }, { "estrellas", "anillo" }, { "cristales", "anillo" },
}

function PetModels.BuildEgg(egg): Model
	local model = newModel(egg.id)
	local accent = egg.accent
	if math.abs(luminance(accent) - luminance(egg.color)) < 0.1 then
		accent = luminance(egg.color) > 0.5 and accent:Lerp(BLACK, 0.3) or accent:Lerp(WHITE, 0.4)
	end
	local e = {
		model = model,
		color = egg.color,
		accent = accent,
		light = egg.color:Lerp(WHITE, 0.6),
		trim = egg.material == M.Neon and M.Neon or egg.material == M.CrackedLava and M.Neon or nil,
		metal = (egg.material == M.Foil or egg.material == M.Metal) and egg.material or M.Metal,
	}
	local shell = skin(egg.material)
	for _, shape in ipairs({ LOW, HIGH }) do
		add(model, "Cascara", "ball", V(shape.radius, shape.height, shape.radius) * 2, CFrame.new(0, shape.y, 0), egg.color, shell)
	end
	local style = STYLES[egg.index] or STYLES[5]
	DECORATE[style[1]](e)
	if style[2] then
		TOP[style[2]](e)
	end
	-- Brillo de la cáscara
	for _, shine in ipairs({ { -0.62, 1.05, V(0.34, 0.66, 0.1) }, { -0.8, 0.45, V(0.2, 0.26, 0.1) } }) do
		add(model, "Brillo", "ball", shine[3], onEgg(shine[1], shine[2], 0.09) * CFrame.Angles(0, 0, math.rad(18)), WHITE).Transparency = 0.25
	end
	if egg.rebirths > 0 then
		aura(model.PrimaryPart, accent, 14, 1.2)
	end
	return model
end

-- Una grieta de luz que baja en zigzag por la cáscara (which = 1, 2, 3...: cada una en su sitio)
function PetModels.Crack(egg: Model, which: number, color: Color3)
	local pivot, scale = egg:GetPivot(), egg:GetScale()
	local angle = ({ 0.1, -0.75, 0.85, -0.3, 0.5 })[(which - 1) % 5 + 1]
	local y = 1.35 - (which % 3) * 0.25
	local from = onEgg(angle, y, 0.05).Position
	for k = 1, 4 do
		angle += (k + which) % 2 == 0 and 0.24 or -0.24
		y -= 0.36
		local to = onEgg(angle, y, 0.05).Position
		local at = CFrame.lookAt((from + to) / 2, to)
		local part = add(egg, "Grieta", "block", V(0.13, 0.13, (to - from).Magnitude + 0.1) * scale, pivot * CFrame.new(at.Position * scale) * at.Rotation, color, M.Neon)
		part.CastShadow = false
		from = to
	end
end

------------------------------------------------------------------
-- Fotos
------------------------------------------------------------------

-- Pone un modelo en un ViewportFrame. secret = solo la silueta. Devuelve el modelo
function PetModels.Photo(viewport: ViewportFrame, model: Model, secret: boolean?): Model
	viewport:ClearAllChildren()
	viewport.Ambient = C(175, 175, 190)
	viewport.LightColor = C(255, 250, 240)
	viewport.LightDirection = V(0.6, -1, 1)
	viewport.ImageColor3 = secret and C(12, 10, 24) or WHITE
	model:PivotTo(CFrame.Angles(0, math.rad(-24), 0))
	model.Parent = viewport
	local center, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 26
	local distance = math.max(size.Y, math.min(size.X, size.Y * 1.35)) * 0.5 / math.tan(math.rad(13)) * 1.12 + size.Z * 0.3
	local middle = center.Position
	camera.CFrame = CFrame.lookAt(middle + V(0, distance * 0.14, -distance), middle)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return model
end

-- Foto de un premio de verdad, para que el icono sea lo que te dan: un huevo (de Pets.Eggs) o un
-- mazo (de Config.Hammers). Solo se rehace si ha cambiado
function PetModels.PrizePhoto(viewport: ViewportFrame, prize)
	if viewport:GetAttribute("Premio") == prize.id then
		return
	end
	if prize.kind ~= "hammer" then
		PetModels.Photo(viewport, PetModels.BuildEgg(prize))
	else
		local previews = game:GetService("ReplicatedStorage"):FindFirstChild("MazosVista")
		local source = previews and previews:FindFirstChild(prize.id)
		if not source then
			return -- aún no ha llegado: se prueba otra vez en el siguiente repaso
		end
		local model = source:Clone()
		PetModels.Photo(viewport, model)
		-- En diagonal y de lado, como en el catálogo
		model:PivotTo(CFrame.Angles(0, 0, math.rad(-38)) * CFrame.Angles(0, math.rad(58), 0))
		local center, size = model:GetBoundingBox()
		local distance = math.max(size.X, size.Y, size.Z) * 2.1
		viewport.CurrentCamera.CFrame = CFrame.lookAt(center.Position + V(0, 0.3, distance), center.Position)
	end
	viewport:SetAttribute("Premio", prize.id)
end

return PetModels
