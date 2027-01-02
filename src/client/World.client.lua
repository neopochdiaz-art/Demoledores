--[[
	World (cliente): todo lo que se mueve en el paisaje. Coches, peatones, obreros,
	barcos, globos, pájaros, dirigible y el brazo de la grúa.

	Se crea en la pantalla de cada jugador (no pasa por la red) y las piezas que toca
	mover van juntas en una sola llamada a BulkMoveTo. Lo que está lejos se mueve menos
	veces por segundo, y lo que queda detrás de la cámara, muy pocas (ver "due"): así el
	móvil no gasta en lo que no se ve.
	La gente reacciona: te saluda si te paras cerca y celebra cuando derribas tu edificio.
	El decorado fijo está en src/server/WorldService.lua.

	Los coches son modelos de ReplicatedStorage.Modelos (cuerpo + 4 ruedas) y la gente
	son avatares R15 de ReplicatedStorage.Personas. Las dos carpetas están en el sitio.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local world = workspace:WaitForChild("Mundo")
local models = ReplicatedStorage:WaitForChild("Modelos")
local characters = ReplicatedStorage:WaitForChild("Personas")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
-- Móvil: los bocadillos de los obreros, más pequeños y menos a menudo
local smallScreen = game:GetService("UserInputService").TouchEnabled
for _, model in ipairs(characters:GetChildren()) do
	Config.FixHelmet(model)
end

local HALF_X = world:GetAttribute("RoadHalfX")
local Z_MIN = world:GetAttribute("RoadZMin")
local Z_MAX = world:GetAttribute("RoadZMax")
local ROAD_WIDTH = world:GetAttribute("RoadWidth")
local CRANE_TOP = world:GetAttribute("CraneTop")
local SEA_Z = world:GetAttribute("SeaZ")
local SEA_LEVEL = world:GetAttribute("SeaLevel")

local M = Enum.Material
local random = Random.new()

local folder = Instance.new("Folder")
folder.Name = "MundoVivo"
folder.Parent = workspace

local parts = {} -- todas las piezas móviles, por número
-- Las que se mueven en ESTE fotograma
local movedParts, movedCFrames = {}, {}
local function move(id: number, cf: CFrame)
	table.insert(movedParts, parts[id])
	table.insert(movedCFrames, cf)
end

-- ¿Toca mover esto ahora? Cada grupo (un coche, una persona, un globo...) lleva la cuenta
-- de su último fotograma. Cerca, siempre; lejos, uno de cada 2 o 3; detrás de la cámara, uno
-- de cada 10 (su posición se sigue calculando, así que al girarte está en su sitio).
local NEAR, MIDDLE = 90, 240
local frame = 0
local eye, looking = Vector3.zero, Vector3.zAxis -- la cámara en este fotograma
-- reach = lo que sobresale del centro (el brazo de la grúa mide 52)
local function due(group, position: Vector3, reach: number?): boolean
	local offset = position - eye
	local distance = offset.Magnitude
	local every = distance < NEAR and 1 or distance < MIDDLE and 2 or 3
	if smallScreen and distance > NEAR / 2 then
		every += 1
	end
	-- (45 studs de margen: lo grande o pegado a ti puede asomar aunque su centro quede detrás)
	if distance > 45 + (reach or 0) and offset:Dot(looking) < distance * 0.1 then
		every = 10
	end
	if group.moved and frame - group.moved < every then
		return false
	end
	group.moved = frame
	return true
end

-- Crea una pieza móvil y devuelve su número en las listas
local function moving(size: Vector3, color: Color3, material: Enum.Material?, shape: Enum.PartType?): number
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = material or M.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = folder
	table.insert(parts, p)
	return #parts
end

-- Recorrido rectangular con esquinas redondeadas. at(s) da el punto a s studs del inicio
local function makeLoop(halfX: number, zMin: number, zMax: number, radius: number, centerX: number?)
	local cz, halfZ = (zMin + zMax) / 2, (zMax - zMin) / 2
	local sx, sz = (halfX - radius) * 2, (halfZ - radius) * 2
	local arc = radius * math.pi / 2
	local ax, az = halfX - radius, halfZ - radius
	-- { largo, inicio, dirección } para rectas y { largo, centro, ángulo inicial } para curvas
	local segments = {
		{ sx, Vector3.new(-ax, 0, halfZ), Vector3.new(1, 0, 0) },
		{ arc, Vector3.new(ax, 0, az), math.pi / 2 },
		{ sz, Vector3.new(halfX, 0, az), Vector3.new(0, 0, -1) },
		{ arc, Vector3.new(ax, 0, -az), 0 },
		{ sx, Vector3.new(ax, 0, -halfZ), Vector3.new(-1, 0, 0) },
		{ arc, Vector3.new(-ax, 0, -az), -math.pi / 2 },
		{ sz, Vector3.new(-halfX, 0, -az), Vector3.new(0, 0, 1) },
		{ arc, Vector3.new(-ax, 0, az), math.pi },
	}
	local loop = { length = (sx + sz + arc * 2) * 2 }
	function loop.at(s: number, reverse: boolean?): CFrame
		s = (reverse and -s or s) % loop.length
		local position, direction = segments[1][2], Vector3.xAxis
		for _, segment in ipairs(segments) do
			if s <= segment[1] then
				if typeof(segment[3]) == "Vector3" then
					direction = segment[3]
					position = segment[2] + direction * s
				else
					local angle = segment[3] - s / radius
					position = segment[2] + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
					direction = Vector3.new(math.sin(angle), 0, -math.cos(angle))
				end
				break
			end
			s -= segment[1]
		end
		return CFrame.lookAlong(position + Vector3.new(centerX or 0, 0, cz), reverse and -direction or direction)
	end
	return loop
end

---------------------------------------------------------------------------
-- Coches
---------------------------------------------------------------------------

local BLACK = Color3.fromRGB(25, 25, 28)
local GLASS = Color3.fromRGB(120, 165, 190)

-- Coches de bloques, como los de toda la vida en Roblox: chasis, cabina con cristales,
-- 4 ruedas, faros y algún detalle. El punto de apoyo está en el suelo y el morro mira a -Z.
--   len/wid/h = chasis · cab = { largo, alto, sitio en Z } · r = radio de las ruedas
local CAR_COLORS = {
	Color3.fromRGB(200, 40, 40), Color3.fromRGB(30, 110, 200), Color3.fromRGB(245, 245, 240),
	Color3.fromRGB(40, 160, 80), Color3.fromRGB(250, 150, 30), Color3.fromRGB(120, 60, 170), Color3.fromRGB(60, 60, 70),
}
local CARS = {
	Coche = { len = 9, wid = 4.6, h = 1.8, cab = { 4.8, 1.7, 0.6 }, r = 0.95 },
	Taxi = { len = 9, wid = 4.6, h = 1.8, cab = { 4.8, 1.7, 0.6 }, r = 0.95, color = Color3.fromRGB(250, 200, 30), sign = Color3.fromRGB(255, 255, 255) },
	Policia = { len = 9.4, wid = 4.6, h = 1.8, cab = { 5, 1.7, 0.6 }, r = 0.95, color = Color3.fromRGB(245, 245, 245), lights = true },
	Deportivo = { len = 9.5, wid = 4.8, h = 1.3, cab = { 4, 1.3, 1 }, r = 0.9 },
	Todoterreno = { len = 9.6, wid = 5, h = 2.4, cab = { 6, 2, 1 }, r = 1.25 },
	Pickup = { len = 10.5, wid = 4.8, h = 2.2, cab = { 3.8, 2, -1.8 }, r = 1.15 },
	Autobus = { len = 20, wid = 5.6, h = 5.2, cab = { 19, 2.2, 0 }, r = 1.2, color = Color3.fromRGB(230, 70, 50) },
	Camion = { len = 17, wid = 5.6, h = 2.4, cab = { 4, 2.6, -5.8 }, r = 1.3, box = Color3.fromRGB(240, 240, 235) },
}
local function movingCar(name: string)
	local spec = CARS[name] or CARS.Coche
	local car = { pieces = {}, length = spec.len }
	local color = spec.color or CAR_COLORS[random:NextInteger(1, #CAR_COLORS)]
	local function piece(size: Vector3, offset: CFrame, partColor: Color3, material: Enum.Material?, shape: Enum.PartType?, radius: number?)
		local id = moving(size, partColor, material, shape)
		parts[id].CastShadow = radius == nil and size.Magnitude > 3
		table.insert(car.pieces, { id = id, offset = offset, radius = radius })
	end
	local r = spec.r
	local floor = r * 0.7
	piece(Vector3.new(spec.wid, spec.h, spec.len), CFrame.new(0, floor + spec.h / 2, 0), color)
	-- Cabina: cristal con techo del color del coche
	local cabLen, cabH, cabZ = spec.cab[1], spec.cab[2], spec.cab[3]
	local cabY = floor + spec.h + cabH / 2
	piece(Vector3.new(spec.wid - 0.5, cabH, cabLen), CFrame.new(0, cabY, cabZ), GLASS, M.Glass)
	piece(Vector3.new(spec.wid - 0.3, 0.35, cabLen + 0.2), CFrame.new(0, cabY + cabH / 2 + 0.17, cabZ), color)
	if spec.box then -- caja del camión
		piece(Vector3.new(spec.wid, 5, spec.len - cabLen - 1), CFrame.new(0, floor + spec.h + 2.5, cabZ + cabLen / 2 + (spec.len - cabLen - 1) / 2 + 0.5), spec.box)
	end
	if name == "Autobus" then -- franja blanca entre las ventanas y el chasis
		piece(Vector3.new(spec.wid + 0.05, 0.6, spec.len + 0.05), CFrame.new(0, floor + spec.h - 0.6, 0), Color3.fromRGB(250, 250, 245))
	end
	if spec.sign then
		piece(Vector3.new(1.6, 0.6, 0.8), CFrame.new(0, cabY + cabH / 2 + 0.65, cabZ), spec.sign)
	end
	if spec.lights then
		piece(Vector3.new(1.4, 0.45, 0.7), CFrame.new(-0.75, cabY + cabH / 2 + 0.55, cabZ), Color3.fromRGB(255, 40, 40), M.Neon)
		piece(Vector3.new(1.4, 0.45, 0.7), CFrame.new(0.75, cabY + cabH / 2 + 0.55, cabZ), Color3.fromRGB(40, 90, 255), M.Neon)
		piece(Vector3.new(spec.wid + 0.05, 0.6, 3), CFrame.new(0, floor + spec.h * 0.55, 0), Color3.fromRGB(30, 60, 160))
	end
	-- Faros delante y pilotos detrás
	for _, x in ipairs({ -1, 1 }) do
		local side = x * (spec.wid / 2 - 0.7)
		piece(Vector3.new(0.9, 0.5, 0.2), CFrame.new(side, floor + spec.h * 0.6, -spec.len / 2 - 0.05), Color3.fromRGB(255, 250, 210), M.Neon)
		piece(Vector3.new(0.9, 0.5, 0.2), CFrame.new(side, floor + spec.h * 0.6, spec.len / 2 + 0.05), Color3.fromRGB(220, 30, 30), M.Neon)
	end
	-- Ruedas (cilindros: su eje es X, así giran al rodar)
	for _, x in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1, 1 }) do
			piece(Vector3.new(0.9, r * 2, r * 2), CFrame.new(x * (spec.wid / 2 - 0.35), r, z * (spec.len / 2 - r * 1.4)), BLACK, nil, Enum.PartType.Cylinder, r)
		end
	end
	return car
end
-- Dos carriles, cada uno en un sentido (se conduce por la derecha)
local LANE = ROAD_WIDTH / 4
local lanes = {
	{ loop = makeLoop(HALF_X + LANE, Z_MIN - LANE, Z_MAX + LANE, 16), reverse = false, cars = {} },
	{ loop = makeLoop(HALF_X - LANE, Z_MIN + LANE, Z_MAX - LANE, 8), reverse = true, cars = {} },
}
local TRAFFIC = {
	{ "Coche", "Taxi", "Autobus", "Todoterreno", "Deportivo", "Camion", "Pickup", "Taxi" },
	{ "Todoterreno", "Policia", "Camion", "Coche", "Taxi", "Autobus", "Deportivo", "Pickup" },
}
for laneIndex, lane in ipairs(lanes) do
	local kinds = TRAFFIC[laneIndex]
	for i, kind in ipairs(kinds) do
		local car = movingCar(kind)
		car.s = (i - 1) * lane.loop.length / #kinds
		car.speed = 0
		car.maxSpeed = random:NextNumber(24, 34)
		table.insert(lane.cars, car)
	end
end
local function updateCars(dt: number, characterPosition: Vector3?)
	for _, lane in ipairs(lanes) do
		for i, car in ipairs(lane.cars) do
			-- Frena si tiene otro coche o al jugador delante
			local ahead = lane.cars[i % #lane.cars + 1]
			local gap = (ahead.s - car.s) % lane.loop.length - (ahead.length + car.length) / 2
			local target = math.clamp((gap - 6) * 1.5, 0, car.maxSpeed)
			if characterPosition and car.base then
				local relative = car.base:PointToObjectSpace(characterPosition)
				local distance = -relative.Z - car.length / 2
				if math.abs(relative.X) < 4.5 and distance > -2 and distance < 24 then
					target = math.min(target, math.max(0, (distance - 6) * 1.5))
				end
			end
			local change = (target < car.speed and 50 or 14) * dt
			car.speed += math.clamp(target - car.speed, -change, change)
			car.s += car.speed * dt
			local base = lane.loop.at(car.s, lane.reverse) + Vector3.new(0, 0.15, 0)
			car.base = base
			if not due(car, base.Position) then
				continue
			end
			for _, piece in ipairs(car.pieces) do
				local cf = base * piece.offset
				if piece.radius then
					cf *= CFrame.Angles(-car.s / piece.radius, 0, 0) -- la rueda gira lo que avanza
				end
				move(piece.id, cf)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Personas: peatones por la acera y obreros alrededor de la obra
---------------------------------------------------------------------------

local PHRASES = {
	"¡Dale duro!",
	"¡Que se caiga todo!",
	"¡Ojo con la TNT!",
	"¿Has visto el bloque dorado?",
	"¡Menudo golpe!",
	"¡Hoy cae el Rascacielos!",
	"¡Cuidado, que no se caiga todo!",
	"¿Alguien ha visto mi casco?",
	"¡Cinco minutos y seguimos!",
	"Con un obrero trabajas la mitad",
	"¡Qué ganas de derribar algo!",
	"Lola vende huevos muy raros...",
	"¡Entrena en el gimnasio y pega más fuerte!",
	"¡Esa pared no aguanta ni un golpe!",
}

local people = {}

-- Animaciones de Roblox para avatares R15
local WALK = Instance.new("Animation")
WALK.AnimationId = "rbxassetid://913402848"
local WORK = Instance.new("Animation")
WORK.AnimationId = "rbxassetid://522635514"
local ANIMATION_DISTANCE = smallScreen and 110 or 170 -- más lejos, la gente no gasta en animarse
-- Reacciones a lo que haces (las de serie de Roblox)
local WAVE = Instance.new("Animation")
WAVE.AnimationId = "rbxassetid://507770239"
local CHEER = Instance.new("Animation")
CHEER.AnimationId = "rbxassetid://507770677"

-- Los avatares se reparten por orden: primero salen todos antes de repetir
local walkers, workers = {}, {}
for _, character in ipairs(characters:GetChildren()) do
	if not character:GetAttribute("Tendero") then -- Paco y Rosa solo están en la tienda
		table.insert(string.find(character.Name, "Obrero") and workers or walkers, character)
	end
end
local nextWalker, nextWorker = 0, 0

-- info: { loop, s, reverse, height } si pasea, o { place = CFrame } si trabaja quieto
local function addPerson(worker: boolean, info)
	local character
	if worker then
		nextWorker += 1
		character = workers[(nextWorker - 1) % #workers + 1]:Clone()
	else
		nextWalker += 1
		character = walkers[(nextWalker - 1) % #walkers + 1]:Clone()
	end
	local root = character.HumanoidRootPart
	local humanoid = character.Humanoid
	root.Anchored = true
	character.Parent = folder
	table.insert(parts, root)
	info.id = #parts
	info.up = CFrame.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
	info.humanoid = humanoid
	info.speed = random:NextNumber(5, 7)
	info.track = humanoid.Animator:LoadAnimation(info.loop and WALK or WORK)
	info.track.Looped = true
	info.track:Play(0, 1, 0)
	info.track.TimePosition = random:NextNumber(0, 0.6)
	info.animated = false
	if worker then
		-- Bocadillo: de vez en cuando suelta una frase, si hay un jugador cerca
		local gui = Instance.new("BillboardGui")
		-- En el móvil, más pequeño: la pantalla es poca
		gui.Size = if smallScreen then UDim2.fromOffset(140, 26) else UDim2.fromOffset(200, 36)
		gui.StudsOffset = Vector3.new(0, 2.2, 0)
		gui.Enabled = false
		gui.Parent = character.Head
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundColor3 = Color3.new(1, 1, 1)
		text.TextColor3 = Color3.fromRGB(40, 40, 45)
		text.Font = Enum.Font.FredokaOne
		text.TextScaled = true
		text.Parent = gui
		local padding = Instance.new("UIPadding")
		padding.PaddingTop = UDim.new(0.2, 0)
		padding.PaddingBottom = UDim.new(0.2, 0)
		padding.PaddingLeft = UDim.new(0.05, 0)
		padding.PaddingRight = UDim.new(0.05, 0)
		padding.Parent = text
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.4, 0)
		corner.Parent = text
		info.bubble, info.bubbleText = gui, text
		info.talking = false
		info.nextTalk = random:NextNumber(0, 8)
	end
	table.insert(people, info)
end
-- Aceras: peatones en los dos sentidos
local SIDEWALK = ROAD_WIDTH / 2 + 3
local innerWalk = makeLoop(HALF_X - SIDEWALK, Z_MIN + SIDEWALK, Z_MAX - SIDEWALK, 3)
local outerWalk = makeLoop(HALF_X + SIDEWALK, Z_MIN - SIDEWALK, Z_MAX + SIDEWALK, 3)
for i = 1, 6 do
	addPerson(false, { loop = innerWalk, s = i * innerWalk.length / 6, reverse = i % 2 == 0, height = 0.4 })
	addPerson(false, { loop = outerWalk, s = i * outerWalk.length / 6, reverse = i % 2 == 1, height = 0.4 })
end
-- Paseos de la plaza (WorldService): delante de las dos filas de obras y por los laterales.
-- La gente va por la mitad de dentro; los obreros, por la de fuera.
local WALK_Z, WALK_WEST, WALK_EAST = world:GetAttribute("WalkZ") or 87, world:GetAttribute("WalkWest") or -138, world:GetAttribute("WalkEast") or 112
local function walkLoop(offset: number)
	local west, east = WALK_WEST - offset, WALK_EAST + offset
	return makeLoop((east - west) / 2, -WALK_Z - offset, WALK_Z + offset, 4, (east + west) / 2)
end
local plazaWalk = walkLoop(-1.8)
for i = 1, 6 do
	addPerson(false, { loop = plazaWalk, s = i * plazaWalk.length / 6, reverse = i % 2 == 0, height = 0.14 })
end
-- Obreros: tres dan vueltas al almacén de la grúa y dos trabajan con el material
local CRANE_X, CRANE_Z = CRANE_TOP.X, CRANE_TOP.Z
local siteWalk = makeLoop(8, CRANE_Z - 9, CRANE_Z + 9, 3, CRANE_X)
for i = 1, 3 do
	addPerson(true, { loop = siteWalk, s = i * siteWalk.length / 3, reverse = i == 2, height = 0 })
end
-- Y seis pasean por delante de las obras, la plaza y las aceras
local workerWalk = walkLoop(1.8) -- pegado a las parcelas
for i = 1, 4 do
	addPerson(true, { loop = workerWalk, s = (i - 0.5) * workerWalk.length / 4, reverse = i % 2 == 0, height = 0.14 })
end
for i = 1, 2 do
	addPerson(true, { loop = innerWalk, s = (i - 0.4) * innerWalk.length / 2, reverse = i == 1, height = 0.4 })
end
addPerson(true, { place = CFrame.lookAlong(Vector3.new(CRANE_X - 1, 0, CRANE_Z - 15.5), Vector3.new(0, 0, -1)) })
addPerson(true, { place = CFrame.lookAlong(Vector3.new(CRANE_X + 9, 0, CRANE_Z + 13), Vector3.new(0, 0, 1)) })

-- Se para, te mira y hace un gesto; luego sigue su camino
local function gesture(person, animation: Animation, target: Vector3, seconds: number)
	if not folder.Parent then
		return -- modo ligero: la gente está guardada
	end
	local now = os.clock()
	if person.gestureUntil and now < person.gestureUntil then
		return
	end
	person.gestureUntil, person.gestureAt = now + seconds, target
	person.gestures = person.gestures or {}
	local track = person.gestures[animation]
	if not track then
		track = person.humanoid.Animator:LoadAnimation(animation)
		track.Priority = Enum.AnimationPriority.Action
		track.Looped = false
		person.gestures[animation] = track
	end
	if person.loop then
		person.track:AdjustWeight(0.01, 0.2) -- quieto: sin mover las piernas
	end
	track:Play(0.2)
	task.delay(seconds, function()
		track:Stop(0.25)
		person.track:AdjustWeight(1, 0.25)
	end)
end

local GREET_DISTANCE = 14
local CHEER_DISTANCE = 130
local TALK_DISTANCE = 45
local nextGreet = 0
local function updatePeople(dt: number, characterPosition: Vector3?, standing: boolean)
	local now = os.clock()
	for _, person in ipairs(people) do
		local base
		local gesturing = person.gestureUntil ~= nil and now < person.gestureUntil
		if person.loop then
			if not gesturing then
				person.s += person.speed * dt
			end
			base = person.loop.at(person.s, person.reverse) + Vector3.new(0, person.height, 0)
		else
			base = person.place
		end
		local facing = base.LookVector
		if gesturing then
			local toward = (person.gestureAt - base.Position) * Vector3.new(1, 0, 1)
			if toward.Magnitude > 0.5 then
				facing = toward.Unit
			end
		elseif standing and characterPosition and now > nextGreet and now > (person.nextWave or 0)
			and (characterPosition - base.Position).Magnitude < GREET_DISTANCE then
			-- Uno cada vez, y cada persona como mucho una vez por minuto: que sea un detalle
			nextGreet, person.nextWave = now + 6, now + 60
			gesture(person, WAVE, characterPosition, 2.2)
		end
		-- Se gira poco a poco, no de golpe
		local look = (person.look or facing):Lerp(facing, 1 - math.exp(-9 * dt))
		person.look = look.Magnitude > 0.05 and look.Unit or facing
		base = CFrame.lookAlong(base.Position, person.look)
		person.position = base.Position
		if due(person, base.Position) then
			move(person.id, base * person.up)
		end
		local animated = (eye - base.Position).Magnitude < ANIMATION_DISTANCE
		if animated ~= person.animated then
			person.animated = animated
			person.track:AdjustSpeed(if not animated then 0 elseif person.loop then person.speed / 7 else 0.8)
		end
		if person.bubble then
			local near = characterPosition ~= nil and (characterPosition - base.Position).Magnitude < TALK_DISTANCE
			if person.talking and (now > person.quietAt or not near) then
				person.talking = false
				person.bubble.Enabled = false
				person.nextTalk = now + (if smallScreen then random:NextNumber(15, 30) else random:NextNumber(5, 12))
			elseif near and not person.talking and now > person.nextTalk then
				person.talking = true
				person.quietAt = now + 4
				person.bubbleText.Text = PHRASES[random:NextInteger(1, #PHRASES)]
				person.bubble.Enabled = true
			end
		end
	end
end

-- Edificio derribado (tuyo): los que están cerca se giran y lo celebran, no todos a la vez.
-- (El atributo lo pone Effects.client.lua: así no hay otro script escuchando el mismo remoto)
player:GetAttributeChangedSignal("Derribado"):Connect(function()
	local center = player:GetAttribute("Derribado")
	if typeof(center) ~= "Vector3" then
		return
	end
	local count = 0
	for _, person in ipairs(people) do
		if person.position and (person.position - center).Magnitude < CHEER_DISTANCE then
			count += 1
			task.delay(random:NextNumber(0.2, 1.2), gesture, person, CHEER, center, 3)
			if count >= (smallScreen and 5 or 12) then
				break
			end
		end
	end
end)

---------------------------------------------------------------------------
-- Cielo: pájaros y dirigible
---------------------------------------------------------------------------

local birds = {}
for flock = 1, 2 do
	for i = 1, 6 do
		local color = flock == 1 and Color3.fromRGB(245, 245, 245) or Color3.fromRGB(70, 70, 80)
		table.insert(birds, {
			body = moving(Vector3.new(0.7, 0.6, 2.2), color),
			wings = { moving(Vector3.new(2.4, 0.15, 1), color), moving(Vector3.new(2.4, 0.15, 1), color) },
			center = flock == 1 and Vector3.new(0, 42, SEA_Z + 38) or Vector3.new(0, 75, -40),
			radius = 45 + (i % 3) * 6 + flock * 10,
			angle = i * 0.16,
			speed = flock == 1 and 0.28 or -0.22,
			phase = i * 1.3,
		})
	end
end

local function updateBirds(now: number)
	for _, bird in ipairs(birds) do
		local angle = bird.angle + now * bird.speed
		local position = bird.center
			+ Vector3.new(math.cos(angle) * bird.radius, math.sin(now * 0.7 + bird.phase) * 3, math.sin(angle) * bird.radius)
		if not due(bird, position) then
			continue
		end
		local forward = Vector3.new(-math.sin(angle), 0, math.cos(angle)) * math.sign(bird.speed)
		local cf = CFrame.lookAlong(position, forward)
		local flap = math.sin(now * 9 + bird.phase) * 0.7
		move(bird.body, cf)
		for k, direction in ipairs({ 1, -1 }) do
			move(bird.wings[k], cf * CFrame.Angles(0, 0, flap * direction) * CFrame.new(direction * 1.3, 0, 0))
		end
	end
end

-- Dirigible con publicidad que da vueltas a la ciudad
local blimp = {}
do
	local function add(size, offset, color, material)
		local id = moving(size, color, material)
		table.insert(blimp, { id = id, offset = CFrame.new(offset) })
		return parts[id]
	end
	-- Ni el dirigible ni los globos son dorados: el dorado en movimiento es solo de la META
	local balloon = add(Vector3.new(17, 17, 46), Vector3.zero, Color3.fromRGB(236, 240, 246))
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = balloon
	add(Vector3.new(4, 3, 10), Vector3.new(0, -9.5, 0), Color3.fromRGB(60, 60, 70))
	add(Vector3.new(0.6, 14, 7), Vector3.new(0, 0, 19), Color3.fromRGB(220, 60, 50))
	add(Vector3.new(14, 0.6, 7), Vector3.new(0, 0, 19), Color3.fromRGB(220, 60, 50))
	local banner = add(Vector3.new(0.6, 8, 34), Vector3.new(0, -15.5, 0), Color3.fromRGB(30, 30, 35))
	for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 12
		gui.Parent = banner
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.LuckiestGuy
		text.TextScaled = true
		text.TextColor3 = Color3.fromRGB(255, 200, 40)
		text.Text = "¡RÓMPELO TODO!"
		text.Parent = gui
	end
end

local function updateBlimp(now: number)
	local angle = now * 0.035 - 1.9
	local position = Vector3.new(math.cos(angle) * 230, 135 + math.sin(now * 0.4) * 2, math.sin(angle) * 230)
	if not due(blimp, position) then
		return
	end
	local cf = CFrame.lookAlong(position, Vector3.new(-math.sin(angle), 0, math.cos(angle)))
	for _, piece in ipairs(blimp) do
		move(piece.id, cf * piece.offset)
	end
end

---------------------------------------------------------------------------
-- Parte de arriba de la grúa: gira despacio por encima de la obra
---------------------------------------------------------------------------

local ARM = world:GetAttribute("CraneColor") or Color3.fromRGB(226, 142, 74) -- igual que la torre (WorldService)
local crane = {}
for _, piece in ipairs({
	{ Vector3.new(4.5, 1, 4.5), CFrame.new(0, 0.5, 0), Color3.fromRGB(60, 60, 65) },
	{ Vector3.new(2.6, 3.6, 3), CFrame.new(2.4, 2.4, -1.5), GLASS }, -- cabina
	{ Vector3.new(1, 12, 1), CFrame.new(0, 7, 0), ARM }, -- torreta
	{ Vector3.new(0.6, 0.6, 52), CFrame.new(-1, 2, -26), ARM }, -- brazo
	{ Vector3.new(0.6, 0.6, 52), CFrame.new(1, 2, -26), ARM },
	{ Vector3.new(0.5, 0.5, 50), CFrame.new(0, 4, -25), ARM },
	{ Vector3.new(2.4, 0.7, 18), CFrame.new(0, 2, 9), ARM }, -- contrabrazo
	{ Vector3.new(5, 5, 4), CFrame.new(0, 0, 16), Color3.fromRGB(130, 130, 130), M.Concrete }, -- contrapeso
	{ Vector3.new(0.2, 0.2, 41), CFrame.lookAt(Vector3.new(0, 13, 0), Vector3.new(0, 4, -40)) * CFrame.new(0, 0, -20.5), BLACK },
	{ Vector3.new(0.2, 0.2, 18.6), CFrame.lookAt(Vector3.new(0, 13, 0), Vector3.new(0, 2.5, 15)) * CFrame.new(0, 0, -9.2), BLACK },
}) do
	table.insert(crane, { id = moving(piece[1], piece[3], piece[4] or M.Metal), offset = piece[2] })
end
local cable = moving(Vector3.new(0.2, 12, 0.2), BLACK, M.Metal)
local load = moving(Vector3.new(1.4, 1.4, 10), Color3.fromRGB(190, 70, 50), M.Metal)

local function updateCrane(now: number)
	-- Va y viene por encima de la obra
	local top = CFrame.new(CRANE_TOP) * CFrame.Angles(0, math.rad(90) + math.sin(now * 0.12) * 1.2, 0)
	if not due(crane, CRANE_TOP, 55) then
		return
	end
	for _, piece in ipairs(crane) do
		move(piece.id, top * piece.offset)
	end
	local trolley = top * CFrame.new(0, 1.7, -30 + math.sin(now * 0.2) * 12)
	local hang = trolley * CFrame.Angles(math.sin(now * 1.1) * 0.06, 0, math.cos(now * 0.9) * 0.06)
	move(cable, hang * CFrame.new(0, -6, 0))
	move(load, hang * CFrame.new(0, -12.5, 0) * CFrame.Angles(0, now * 0.3, 0))
end

-- La pesa gigante del gimnasio (GymService le pone la etiqueta) se balancea de su cable
local hanging = {}
local function hang(pivot: Instance)
	if pivot:IsA("BasePart") then
		table.insert(parts, pivot)
		table.insert(hanging, { id = #parts, part = pivot, home = pivot:GetAttribute("Reposo") or pivot.CFrame })
	end
end
for _, pivot in ipairs(CollectionService:GetTagged("Balanceo")) do
	hang(pivot)
end
CollectionService:GetInstanceAddedSignal("Balanceo"):Connect(hang)
CollectionService:GetInstanceRemovedSignal("Balanceo"):Connect(function(pivot)
	for i = #hanging, 1, -1 do
		if hanging[i].part == pivot then
			table.remove(hanging, i)
		end
	end
end)

local function updateHanging(now: number)
	for _, item in ipairs(hanging) do
		if due(item, item.home.Position) then
			local t = 0.5 - 0.5 * math.cos(now * math.pi / 4) -- 4 s de ida y 4 de vuelta
			move(item.id, item.home * CFrame.Angles(math.rad(6) * t, math.rad(40) * t, 0))
		end
	end
end

---------------------------------------------------------------------------
-- Barcos de vela en el mar y globos aerostáticos
---------------------------------------------------------------------------

local floaters = {} -- { ids, offsets, place(now) -> CFrame }
local function addFloater(pieces, place)
	local floater = { ids = {}, offsets = {}, place = place }
	for _, piece in ipairs(pieces) do
		table.insert(floater.ids, moving(piece[1], piece[3], piece[4], piece[5]))
		table.insert(floater.offsets, piece[2])
	end
	table.insert(floaters, floater)
end

local WHITE = Color3.fromRGB(245, 243, 238)
for i, color in ipairs({ Color3.fromRGB(205, 60, 50), Color3.fromRGB(45, 110, 180), Color3.fromRGB(230, 135, 85), Color3.fromRGB(60, 150, 110) }) do
	addFloater({
		{ Vector3.new(6, 2.6, 18), CFrame.new(0, 0.6, 0), color },
		{ Vector3.new(4, 2.2, 5), CFrame.new(0, 0.8, -10) * CFrame.Angles(0, math.rad(45), 0), color },
		{ Vector3.new(5, 0.3, 17), CFrame.new(0, 2, 0), Color3.fromRGB(170, 125, 80), M.WoodPlanks },
		{ Vector3.new(0.5, 22, 0.5), CFrame.new(0, 13, -1), Color3.fromRGB(120, 85, 55), M.Wood },
		{ Vector3.new(0.2, 15, 8), CFrame.new(0, 14, 3.6), WHITE, M.Fabric },
		{ Vector3.new(0.2, 10, 5), CFrame.new(0, 11, -4.2), color:Lerp(WHITE, 0.5), M.Fabric },
	}, function(now)
		-- Van de lado a lado del mar y vuelven a salir por el otro extremo
		local direction = i % 2 == 0 and -1 or 1
		local x = ((now * (5 + i) + i * 210) % 800 - 400) * direction
		local rock = CFrame.Angles(math.sin(now * 0.9 + i) * 0.05, 0, math.sin(now * 1.2 + i * 2) * 0.08)
		return CFrame.lookAlong(Vector3.new(x, SEA_LEVEL + math.sin(now + i) * 0.4, SEA_Z + 100 + i * 45), Vector3.new(direction, 0, 0)) * rock
	end)
end
for i, color in ipairs({ Color3.fromRGB(235, 70, 60), Color3.fromRGB(70, 150, 230), Color3.fromRGB(240, 130, 90), Color3.fromRGB(150, 90, 200) }) do
	addFloater({
		{ Vector3.new(26, 26, 26), CFrame.new(0, 0, 0), color, M.Fabric, Enum.PartType.Ball },
		{ Vector3.new(5, 26.4, 26.4), CFrame.Angles(0, 0, math.rad(90)), WHITE, M.Fabric, Enum.PartType.Cylinder },
		{ Vector3.new(9, 7, 9), CFrame.new(0, -13, 0), color:Lerp(WHITE, 0.4), M.Fabric },
		{ Vector3.new(0.2, 8, 0.2), CFrame.new(2, -19, 2), BLACK },
		{ Vector3.new(0.2, 8, 0.2), CFrame.new(-2, -19, -2), BLACK },
		{ Vector3.new(5, 4, 5), CFrame.new(0, -24, 0), Color3.fromRGB(150, 105, 65), M.WoodPlanks },
	}, function(now)
		local angle = i / 4 * math.pi * 2 + now * 0.008
		return CFrame.new(math.cos(angle) * 250, 115 + i * 14 + math.sin(now * 0.3 + i) * 5, math.sin(angle) * 250) * CFrame.Angles(0, now * 0.05, 0)
	end)
end

local function updateFloaters(now: number)
	for _, floater in ipairs(floaters) do
		local cf = floater.place(now)
		if due(floater, cf.Position) then
			for k, id in ipairs(floater.ids) do
				move(id, cf * floater.offsets[k])
			end
		end
	end
end

---------------------------------------------------------------------------

local clock = 0
RunService.PreRender:Connect(function(dt)
	dt = math.min(dt, 0.1) -- si el juego da un tirón, nadie pega un salto
	clock += dt
	frame += 1
	local view = workspace.CurrentCamera.CFrame
	eye, looking = view.Position, view.LookVector
	table.clear(movedParts)
	table.clear(movedCFrames)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local characterPosition = root and root.Position
	updateHanging(clock)
	-- En modo ligero (Progress.client.lua) MundoVivo está fuera del juego: no hay nada que mover
	if folder.Parent then
		updateCars(dt, characterPosition)
		updatePeople(dt, characterPosition, root ~= nil and root.AssemblyLinearVelocity.Magnitude < 3)
		updateBirds(clock)
		updateBlimp(clock)
		updateCrane(clock)
		updateFloaters(clock)
	end
	if #movedParts > 0 then
		workspace:BulkMoveTo(movedParts, movedCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
