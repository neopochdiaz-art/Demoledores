--[[
	Adornos: ventanas, balcones, toldos, tejados... de los edificios.

	Cada adorno es UNA sola pieza (varias cajas unidas con UnionAsync al arrancar el
	servidor), así un edificio con mucho detalle sigue teniendo pocas piezas.

	Los adornos se pegan a un bloque del edificio y son hijos suyos: no chocan, no
	pesan, caen con él y desaparecen con él. No cuentan para el porcentaje demolido.

	En todas las plantillas: X = ancho, Y = alto y la calle está hacia -Z.
]]

local ServerStorage = game:GetService("ServerStorage")

local Adornos = {}

local templates = {}

-- Van pegados a la fachada: su sombra no se nota y hay decenas en cada edificio
local FLAT = { MarcoBajo = true, MarcoAlto = true, MarcoTienda = true, MarcoCortina = true, Jardinera = true, AirePared = true }

local M = Enum.Material
local WHITE = Color3.fromRGB(240, 238, 230)
local IRON = Color3.fromRGB(42, 44, 48)

local function box(size: Vector3, at: Vector3 | CFrame, color: Color3?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = if typeof(at) == "Vector3" then CFrame.new(at) else at
	p.Color = color or WHITE
	p.Material = M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function tube(height: number, diameter: number, at: Vector3, color: Color3): Part
	local p = box(Vector3.new(height, diameter, diameter), CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2), color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Guarda una plantilla. paint = true: al colocarla se pinta entera de un color
local pending = 0
local function create(name: string, pieces: { Part }, holes: { Part }?, paint: boolean?)
	local ok, result = pcall(function()
		local first = table.remove(pieces, 1) :: Part
		first.Parent = ServerStorage -- UnionAsync pide que la primera esté en el juego
		if #pieces > 0 then
			local whole = first:UnionAsync(pieces, Enum.CollisionFidelity.Box, Enum.RenderFidelity.Automatic)
			first:Destroy()
			first = whole
			first.Parent = ServerStorage
		end
		if holes then
			local carved = first:SubtractAsync(holes, Enum.CollisionFidelity.Box, Enum.RenderFidelity.Automatic)
			first:Destroy()
			first = carved
		end
		first.Parent = nil
		return first
	end)
	if not ok then
		warn("[Demoledores] No se pudo crear el adorno", name, result)
		return
	end
	if result:IsA("UnionOperation") then
		result.UsePartColor = paint == true
	end
	result.Name = name
	result.Anchored = false
	result.CanTouch = false
	if FLAT[name] then
		result.CastShadow = false
	end
	templates[name] = { part = result, offset = result.CFrame }
end

-- Las uniones se hacen a la vez para que el servidor arranque antes
local function save(name: string, pieces: { Part }, holes: { Part }?, paint: boolean?)
	pending += 1
	task.spawn(function()
		create(name, pieces, holes, paint)
		pending -= 1
	end)
end

-- Crea todas las plantillas (tarda un momento: se llama una vez al arrancar)
function Adornos.Load()
	-- Bloques de pared con hueco: la ventana ocupa la mitad de arriba de un bloque
	-- y la de abajo del siguiente
	save("MuroBajo", { box(Vector3.new(4, 4, 1), Vector3.zero) }, { box(Vector3.new(2.6, 2.4, 2), Vector3.new(0, 1, 0)) }, true)
	save("MuroAlto", { box(Vector3.new(4, 4, 1), Vector3.zero) }, { box(Vector3.new(2.6, 2.6, 2), Vector3.new(0, -0.9, 0)) }, true)
	save("MuroTienda", { box(Vector3.new(4, 4, 1), Vector3.zero) }, { box(Vector3.new(3.4, 3, 2), Vector3.new(0, 0.1, 0)) }, true)

	-- Marcos
	save("MarcoBajo", {
		box(Vector3.new(0.28, 2.2, 0.45), Vector3.new(-1.35, 0.9, -0.45)),
		box(Vector3.new(0.28, 2.2, 0.45), Vector3.new(1.35, 0.9, -0.45)),
		box(Vector3.new(3.5, 0.3, 0.8), Vector3.new(0, -0.33, -0.65)),
		box(Vector3.new(0.14, 2.2, 0.2), Vector3.new(0, 0.9, -0.2)),
		box(Vector3.new(2.6, 0.14, 0.2), Vector3.new(0, 1.2, -0.2)),
	}, nil, true)
	save("MarcoAlto", {
		box(Vector3.new(0.28, 2.4, 0.45), Vector3.new(-1.35, -0.8, -0.45)),
		box(Vector3.new(0.28, 2.4, 0.45), Vector3.new(1.35, -0.8, -0.45)),
		box(Vector3.new(3.5, 0.45, 0.7), Vector3.new(0, 0.6, -0.6)),
		box(Vector3.new(3.1, 0.2, 0.9), Vector3.new(0, 0.9, -0.65)),
		box(Vector3.new(0.14, 2.4, 0.2), Vector3.new(0, -0.8, -0.2)),
		box(Vector3.new(2.6, 0.14, 0.2), Vector3.new(0, -0.9, -0.2)),
	}, nil, true)
	save("MarcoTienda", {
		box(Vector3.new(0.25, 3.2, 0.4), Vector3.new(-1.72, 0.1, -0.5)),
		box(Vector3.new(0.25, 3.2, 0.4), Vector3.new(1.72, 0.1, -0.5)),
		box(Vector3.new(3.7, 0.25, 0.4), Vector3.new(0, 1.65, -0.5)),
		box(Vector3.new(3.9, 0.3, 0.7), Vector3.new(0, -1.5, -0.6)),
		box(Vector3.new(0.12, 3, 0.2), Vector3.new(0, 0.1, -0.2)),
	}, nil, true)
	-- Muro cortina: perfiles finos delante de un bloque de cristal
	save("MarcoCortina", {
		box(Vector3.new(0.3, 4, 0.4), Vector3.new(-1.85, 0, -0.55)),
		box(Vector3.new(0.3, 4, 0.4), Vector3.new(1.85, 0, -0.55)),
		box(Vector3.new(0.14, 4, 0.25), Vector3.new(0, 0, -0.52)),
		box(Vector3.new(4, 0.2, 0.3), Vector3.new(0, 1.9, -0.53)),
	}, nil, true)

	-- Puerta abierta con su marco. El origen es el bloque de techo que hay encima
	local wood = Color3.fromRGB(105, 66, 42)
	save("Puerta", {
		box(Vector3.new(0.5, 8, 1.3), Vector3.new(-1.75, -4.5, -1.55)),
		box(Vector3.new(0.5, 8, 1.3), Vector3.new(1.75, -4.5, -1.55)),
		box(Vector3.new(4.6, 0.5, 1.7), Vector3.new(0, -1.9, -1.75)),
		box(Vector3.new(3, 1.2, 0.7), Vector3.new(0, -1.1, -1.5)),
		box(Vector3.new(0.2, 6, 2.8), Vector3.new(-1.4, -5.4, 0.5), wood),
		box(Vector3.new(0.3, 1.8, 1.8), Vector3.new(-1.4, -4, 0.5), Color3.fromRGB(130, 85, 55)),
		box(Vector3.new(0.3, 1.8, 1.8), Vector3.new(-1.4, -6.8, 0.5), Color3.fromRGB(130, 85, 55)),
		box(Vector3.new(0.6, 0.25, 0.25), Vector3.new(-1.4, -5.4, 1.6), Color3.fromRGB(225, 180, 80)),
	})

	-- Balcón con barandilla. El origen es el bloque de suelo de esa planta
	local balcony = {
		box(Vector3.new(4.6, 0.4, 2.2), Vector3.new(0, 0.2, -3.05), Color3.fromRGB(205, 200, 190)),
		box(Vector3.new(4.6, 0.18, 0.18), Vector3.new(0, 3, -4.05), IRON),
		box(Vector3.new(0.18, 0.18, 2.1), Vector3.new(-2.2, 3, -3), IRON),
		box(Vector3.new(0.18, 0.18, 2.1), Vector3.new(2.2, 3, -3), IRON),
	}
	for i = -4, 4 do
		table.insert(balcony, box(Vector3.new(0.1, 2.7, 0.1), Vector3.new(i * 0.54, 1.65, -4.05), IRON))
	end
	for _, side in ipairs({ -2.2, 2.2 }) do
		table.insert(balcony, box(Vector3.new(0.1, 2.7, 0.1), Vector3.new(side, 1.65, -3.4), IRON))
		table.insert(balcony, box(Vector3.new(0.1, 2.7, 0.1), Vector3.new(side, 1.65, -2.7), IRON))
	end
	save("Balcon", balcony)

	-- Toldos de rayas
	for name, color in pairs({
		ToldoRojo = Color3.fromRGB(200, 50, 45),
		ToldoVerde = Color3.fromRGB(45, 125, 85),
		ToldoAzul = Color3.fromRGB(45, 95, 165),
	}) do
		local awning = {}
		for i = 0, 4 do
			local x = -1.64 + i * 0.82
			local stripe = i % 2 == 0 and color or WHITE
			table.insert(awning, box(Vector3.new(0.83, 0.12, 2.5), CFrame.new(x, -1.1, -1.6) * CFrame.Angles(math.rad(-24), 0, 0), stripe))
			table.insert(awning, box(Vector3.new(0.83, 0.55, 0.1), Vector3.new(x, -1.85, -2.72), stripe))
		end
		save(name, awning)
	end

	-- Jardinera de ventana con flores
	local planter = { box(Vector3.new(2.9, 0.5, 0.7), Vector3.new(0, -0.75, -0.9), Color3.fromRGB(120, 75, 50)) }
	local petals = { Color3.fromRGB(230, 80, 110), Color3.fromRGB(250, 205, 80), Color3.fromRGB(245, 245, 245) }
	for i = 0, 5 do
		local x = -1.2 + i * 0.48
		table.insert(planter, box(Vector3.new(0.5, 0.45, 0.6), Vector3.new(x, -0.35, -0.9), Color3.fromRGB(70, 125 + i % 2 * 20, 60)))
		table.insert(planter, box(Vector3.new(0.24, 0.24, 0.24), Vector3.new(x, -0.05 + i % 2 * 0.1, -1.05), petals[i % 3 + 1]))
	end
	save("Jardinera", planter)

	-- Aire acondicionado de pared y de azotea
	local grey, dark = Color3.fromRGB(215, 218, 220), Color3.fromRGB(60, 64, 70)
	local fan = box(Vector3.new(0.1, 1, 1), CFrame.new(-0.35, 0, -1.36) * CFrame.Angles(0, math.pi / 2, 0), dark)
	fan.Shape = Enum.PartType.Cylinder
	save("AirePared", {
		box(Vector3.new(2, 1.4, 0.8), Vector3.new(0, 0, -0.95), grey),
		fan,
		box(Vector3.new(0.35, 1, 0.08), Vector3.new(0.6, 0, -1.36), dark),
		box(Vector3.new(2, 0.12, 1), Vector3.new(0, -0.8, -0.9), dark),
	})
	save("AireAzotea", {
		box(Vector3.new(3.2, 2, 2.6), Vector3.new(0, 1.7, 0), grey),
		box(Vector3.new(3.3, 0.25, 2.7), Vector3.new(0, 0.62, 0), dark),
		tube(0.25, 1.9, Vector3.new(0, 2.75, 0), dark),
		box(Vector3.new(2.8, 0.14, 2.7), Vector3.new(0, 1.3, 0), dark),
		box(Vector3.new(2.8, 0.14, 2.7), Vector3.new(0, 1.7, 0), dark),
		box(Vector3.new(2.8, 0.14, 2.7), Vector3.new(0, 2.1, 0), dark),
	})

	-- Depósito de agua de madera, como los de Nueva York
	local plank, hoop = Color3.fromRGB(140, 98, 66), Color3.fromRGB(70, 60, 55)
	local tank = {
		tube(4, 3.8, Vector3.new(0, 4.5, 0), plank),
		tube(0.2, 3.95, Vector3.new(0, 3.3, 0), hoop),
		tube(0.2, 3.95, Vector3.new(0, 4.6, 0), hoop),
		tube(0.2, 3.95, Vector3.new(0, 5.9, 0), hoop),
		tube(0.5, 4.2, Vector3.new(0, 6.7, 0), hoop),
		tube(0.5, 2.8, Vector3.new(0, 7.1, 0), hoop),
		tube(0.5, 1.4, Vector3.new(0, 7.5, 0), hoop),
	}
	for _, x in ipairs({ -1.2, 1.2 }) do
		for _, z in ipairs({ -1.2, 1.2 }) do
			table.insert(tank, box(Vector3.new(0.35, 2.4, 0.35), Vector3.new(x, 1.5, z), IRON))
		end
	end
	save("Deposito", tank)

	-- Antena
	save("Antena", {
		box(Vector3.new(0.3, 9, 0.3), Vector3.new(0, 5, 0), Color3.fromRGB(200, 60, 50)),
		box(Vector3.new(0.34, 2, 0.34), Vector3.new(0, 4, 0), WHITE),
		box(Vector3.new(0.34, 2, 0.34), Vector3.new(0, 8, 0), WHITE),
		box(Vector3.new(2.6, 0.12, 0.12), Vector3.new(0, 7, 0), IRON),
		box(Vector3.new(1.8, 0.12, 0.12), Vector3.new(0, 8, 0), IRON),
		box(Vector3.new(1.4, 0.5, 1.4), Vector3.new(0, 0.7, 0), dark),
	})

	-- Murete de azotea con remate, y almenas de castillo. Origen: bloque del techo
	save("Antepecho", {
		box(Vector3.new(4, 1.7, 0.5), Vector3.new(0, 1.3, -1.75)),
		box(Vector3.new(4.02, 0.3, 0.95), Vector3.new(0, 2.25, -1.75)),
		box(Vector3.new(4.02, 1, 0.45), Vector3.new(0, 0, -2.15)),
		box(Vector3.new(4.02, 0.3, 0.8), Vector3.new(0, 0.45, -2.3)),
	}, nil, true)
	save("Almena", {
		box(Vector3.new(4, 1.5, 0.9), Vector3.new(0, 1.2, -1.85)),
		box(Vector3.new(2, 1.5, 0.9), Vector3.new(0, 2.6, -1.85)),
		box(Vector3.new(4.02, 0.5, 1.3), Vector3.new(0, 0.2, -2.05)),
	}, nil, true)

	-- Chimenea
	save("Chimenea", {
		box(Vector3.new(1.8, 7, 1.8), Vector3.new(0, 3.5, 0), Color3.fromRGB(150, 80, 62)),
		box(Vector3.new(2.2, 0.4, 2.2), Vector3.new(0, 6.9, 0), Color3.fromRGB(110, 60, 50)),
		box(Vector3.new(0.8, 0.8, 0.8), Vector3.new(0, 7.3, 0), dark),
	})

	-- Tramo de valla de obra: postes y dos tablas a rayas
	local barrier = {
		box(Vector3.new(0.35, 3.6, 0.35), Vector3.new(-3, 1.8, 0), dark),
		box(Vector3.new(1.2, 0.25, 1.6), Vector3.new(-3, 0.13, 0), dark),
	}
	for i = 0, 7 do
		local x = -2.84 + i * 0.81
		for row, y in ipairs({ 1.4, 2.9 }) do
			local orange = (i + row) % 2 == 0
			table.insert(barrier, box(Vector3.new(0.82, 0.9, 0.2), Vector3.new(x, y, -0.2), orange and Color3.fromRGB(255, 130, 30) or WHITE))
		end
	end
	save("Valla", barrier)

	-- Cono de tráfico
	local orange = Color3.fromRGB(255, 105, 25)
	save("Cono", {
		box(Vector3.new(1.9, 0.2, 1.9), Vector3.new(0, 0.1, 0), dark),
		tube(0.6, 1.4, Vector3.new(0, 0.5, 0), orange),
		tube(0.6, 1.1, Vector3.new(0, 1.1, 0), WHITE),
		tube(0.6, 0.8, Vector3.new(0, 1.7, 0), orange),
		tube(0.5, 0.5, Vector3.new(0, 2.2, 0), orange),
	})

	local start = os.clock()
	while pending > 0 and os.clock() - start < 20 do
		task.wait()
	end
end

-- Copia de una plantilla para usarla como bloque del edificio (nil si no existe)
function Adornos.Block(name: string): BasePart?
	local template = templates[name]
	return template and template.part:Clone()
end

-- Copia suelta, para decorar (nil si no existe)
function Adornos.Place(parent: Instance, name: string, cframe: CFrame): BasePart?
	local template = templates[name]
	if not template then
		return nil
	end
	local part = template.part:Clone()
	part.CFrame = cframe * template.offset
	part.Parent = parent
	return part
end

-- Deja una pieza lista como adorno de un bloque y la pega a él
function Adornos.Glue(host: BasePart, part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = host
	weld.Part1 = part
	weld.Parent = part
	part.Parent = host
	return part
end

-- Pega una plantilla a un bloque. cframe = origen de la plantilla
function Adornos.Attach(host: BasePart, name: string, cframe: CFrame, color: Color3?, material: Enum.Material?): BasePart?
	local template = templates[name]
	if not template then
		return nil
	end
	local part = template.part:Clone()
	part.CFrame = cframe * template.offset
	if color then
		part.Color = color
	end
	if material then
		part.Material = material
	end
	return Adornos.Glue(host, part)
end

return Adornos
