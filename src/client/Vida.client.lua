--[[
	Vida (cliente): los detalles que hacen que el mapa parezca vivo y reaccione a ti.
	- Los árboles cercanos se mecen con el viento; si pasas rozando uno, se sacude y suelta hojas.
	- Los arbustos también se sacuden si los rozas, y sueltan unas hojas.
	- Mariposas alrededor de los arbustos con flores más cercanos (en móvil, menos).
	- Al correr levantas un poco de polvo con los pies.
	- Palomas en los caminos que salen volando cuando te acercas y vuelven cuando te vas.
	- Partículas suaves en la montaña de huevos (luciérnagas abajo, magia arriba).
	- Sonido de ambiente: pájaros, mar y fuente (Config.Ambience).
	- La META: una columna de luz dorada en el sitio al que te conviene ir AHORA (atributo
	  "Meta", lo pone Hud.client.lua). El dorado en movimiento se reserva para eso, y solo hay
	  una a la vez: así el ojo va solo (idea de los guiones de color de Pixar).

	Todo es de este jugador (no pasa por la red), solo se mueve lo que está cerca y las
	piezas van juntas en una llamada a BulkMoveTo. En móvil hay menos de todo.
	Coches, gente, barcos y globos están en World.client.lua.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Pets = require(Shared:WaitForChild("Pets"))
local Ui = require(Shared:WaitForChild("Ui"))

local player = Players.LocalPlayer
local world = workspace:WaitForChild("Mundo")
local random = Random.new()

local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local GOLD = Color3.fromRGB(255, 205, 60)

local folder = Instance.new("Folder")
folder.Name = "Vida"
folder.Parent = workspace

-- Lo que se mueve en este fotograma
local parts, cframes = {}, {}
local function move(part: BasePart, cf: CFrame)
	table.insert(parts, part)
	table.insert(cframes, cf)
end

local function newPart(size: Vector3, color: Color3, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = folder
	return p
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

------------------------------------------------------------------
-- Árboles: viento, sacudida y hojas
------------------------------------------------------------------

local TREE_DISTANCE = 75
local MAX_TREES = Ui.isTouch and 4 or 10
local TOUCH_DISTANCE = 6 -- a esta distancia del tronco se sacude

local MAX_BUSHES = Ui.isTouch and 2 or 5
local TOUCH_BUSH = 4 -- los arbustos son más pequeños

local trees = {} -- [modelo] = { base, leaves = { { part, home } }, phase, shake, nextShake }
local swaying = {} -- los más cercanos: los únicos que se mueven

local leafSpot = newPart(Vector3.new(6, 1, 6), Color3.new(1, 1, 1), { Transparency = 1 })
local leafEmitter = Instance.new("ParticleEmitter")
leafEmitter.Texture = SPARK
leafEmitter.Rate = 0
leafEmitter.Lifetime = NumberRange.new(1.2, 2)
leafEmitter.Speed = NumberRange.new(2, 5)
leafEmitter.SpreadAngle = Vector2.new(180, 180)
leafEmitter.Acceleration = Vector3.new(0, -7, 0)
leafEmitter.RotSpeed = NumberRange.new(-180, 180)
leafEmitter.Size = NumberSequence.new(0.7, 0.3)
leafEmitter.Parent = leafSpot

-- Vale para árboles (copa de 3 bolas; el tronco es el apoyo) y arbustos (todo son bolas)
local function readTree(model: Instance)
	local bush = model.Name == "Arbusto"
	local info = { bush = bush, touch = bush and TOUCH_BUSH or TOUCH_DISTANCE, leaves = {}, phase = random:NextNumber(0, 6), shake = 0, nextShake = 0 }
	for _, part in ipairs(model:GetChildren()) do
		if part:IsA("Part") and part.Shape == Enum.PartType.Ball then
			table.insert(info.leaves, { part = part, home = part.CFrame })
		elseif part:IsA("BasePart") then
			info.base = flat(part.Position)
		end
	end
	if bush and info.leaves[1] then
		info.base = info.leaves[1].home.Position * Vector3.new(1, 0, 1) -- la bola grande
		info.flowers = #info.leaves > 2
	end
	return info.base and #info.leaves >= (bush and 2 or 3) and info or nil -- (si aún no ha cargado entero, otra vez será)
end

local function restTree(info)
	for _, leaf in ipairs(info.leaves) do
		if leaf.part.Parent then
			leaf.part.CFrame = leaf.home
		end
	end
end

-- Los árboles y arbustos del mapa no cambian: se apuntan una vez (y los que lleguen después,
-- al llegar), en vez de repasar toda la carpeta cada segundo
local plants = {}
local function watch(container: Instance)
	local function add(model: Instance)
		if model.Name == "Arbol" or model.Name == "Arbusto" then
			table.insert(plants, model)
		end
	end
	for _, model in ipairs(container:GetDescendants()) do
		add(model)
	end
	container.DescendantAdded:Connect(add)
	container.DescendantRemoving:Connect(function(model)
		local at = table.find(plants, model)
		if at then
			table.remove(plants, at)
			if trees[model] then
				swaying[trees[model]] = nil
				trees[model] = nil
			end
		end
	end)
end
for _, name in ipairs({ "Naturaleza", "Plaza" }) do
	task.spawn(function()
		local container = world:WaitForChild(name, 60)
		if container then
			watch(container)
		end
	end)
end

local flowerSpot: Vector3? = nil -- el arbusto con flores más cercano: ahí van las mariposas

-- Cada segundo: qué árboles y arbustos son los más cercanos
local function pickTrees(position: Vector3)
	local near = {}
	for _, model in ipairs(plants) do
		local info = trees[model]
		if not info then
			info = readTree(model)
			trees[model] = info
		end
		local distance = info and (info.base - flat(position)).Magnitude
		if distance and distance < TREE_DISTANCE then
			table.insert(near, { info = info, distance = distance })
		end
	end
	table.sort(near, function(a, b)
		return a.distance < b.distance
	end)
	local chosen = {}
	local left = { [true] = MAX_BUSHES, [false] = MAX_TREES } -- [¿arbusto?] = cuántos quedan
	flowerSpot = nil
	for _, item in ipairs(near) do
		local info = item.info
		if info.flowers and not flowerSpot and item.distance < 55 then
			flowerSpot = info.leaves[1].home.Position
		end
		if left[info.bush] > 0 then
			left[info.bush] -= 1
			chosen[info] = true
		end
	end
	for info in pairs(swaying) do
		if not chosen[info] then
			restTree(info)
		end
	end
	swaying = chosen
end

local function updateTrees(now: number, dt: number, position: Vector3?, walking: boolean)
	for info in pairs(swaying) do
		if position and walking and now > info.nextShake and (info.base - flat(position)).Magnitude < info.touch then
			info.nextShake = now + 4
			info.shake = 1
			leafSpot.Position = info.leaves[1].home.Position
			leafEmitter.Color = ColorSequence.new(info.leaves[1].part.Color)
			leafEmitter:Emit(math.ceil((Ui.isTouch and 6 or 12) * (info.bush and 0.5 or 1)))
		end
		info.shake = math.max(0, info.shake - dt * 1.4)
		if info.bush and info.shake == 0 then
			-- El viento apenas mueve un arbusto: quieto, no gasta. Al acabar la sacudida, a su sitio
			if info.moving then
				info.moving = false
				restTree(info)
			end
			continue
		end
		info.moving = true
		local wind = math.sin(now * 1.1 + info.phase) * 0.016 + math.sin(now * 2.3 + info.phase) * 0.006
		local shake = math.sin(now * 24) * 0.07 * info.shake
		local turn = CFrame.new(info.base) * CFrame.Angles(wind * 0.6 + shake, 0, wind + shake) * CFrame.new(-info.base)
		for _, leaf in ipairs(info.leaves) do
			move(leaf.part, turn * leaf.home)
		end
	end
end

------------------------------------------------------------------
-- Palomas
------------------------------------------------------------------

local SCARE_DISTANCE = 13
local BACK_DISTANCE = 38
local FLY_TIME = 2.6
local HIDDEN = CFrame.new(0, -200, 0)

-- Caminos por donde no pasean los peatones (WorldService)
local egg = Pets.ShopPosition
local flocks = {}
local fountain = Config.Center.Fountain
for _, center in ipairs({ Vector3.new(-84, 0.3, fountain.Z), Vector3.new(84, 0.3, -fountain.Z), Vector3.new(0, 0.3, 82), Vector3.new(0, 0.3, -82) }) do
	local flock = { center = center, state = "suelo", since = 0, birds = {} }
	for i = 1, Ui.isTouch and 2 or 4 do
		local grey = i % 3 == 0 and Color3.fromRGB(240, 240, 245) or Color3.fromRGB(150, 158, 180)
		local a = i * 2.4
		table.insert(flock.birds, {
			body = newPart(Vector3.new(0.6, 0.6, 1.1), grey),
			head = newPart(Vector3.new(0.4, 0.4, 0.4), grey:Lerp(Color3.fromRGB(70, 90, 130), 0.5)),
			wings = { newPart(Vector3.new(0.9, 0.1, 0.7), grey), newPart(Vector3.new(0.9, 0.1, 0.7), grey) },
			home = CFrame.new(center + Vector3.new(math.cos(a) * (1.4 + i * 0.35), 0.45, math.sin(a) * (1.4 + i * 0.35))) * CFrame.Angles(0, a * 1.7, 0),
			phase = i * 1.9,
			away = Vector3.zero,
		})
	end
	table.insert(flocks, flock)
end

local wingSound = nil

local function placeBird(bird, cf: CFrame, flap: number, peck: number)
	move(bird.body, cf)
	move(bird.head, cf * CFrame.Angles(-peck, 0, 0) * CFrame.new(0, 0.38, -0.55))
	for k, side in ipairs({ 1, -1 }) do
		move(bird.wings[k], cf * CFrame.Angles(0, 0, flap * side) * CFrame.new(side * 0.6, 0.15, 0))
	end
end

local function updateFlocks(now: number, position: Vector3?)
	for _, flock in ipairs(flocks) do
		local distance = position and (position - flock.center).Magnitude or math.huge
		if flock.state == "suelo" and distance < SCARE_DISTANCE and position then
			flock.state, flock.since = "vuela", now
			for i, bird in ipairs(flock.birds) do
				local away = flat(bird.home.Position - position)
				away = away.Magnitude > 0.1 and away.Unit or Vector3.xAxis
				bird.away = CFrame.Angles(0, (i - 3) * 0.3, 0):VectorToWorldSpace(away) * 34 + Vector3.new(0, 24 + i * 2, 0)
			end
			if wingSound then
				wingSound(flock.center)
			end
		elseif flock.state == "vuela" and now - flock.since > FLY_TIME then
			flock.state, flock.since = "fuera", now
			for _, bird in ipairs(flock.birds) do
				placeBird(bird, HIDDEN, 0, 0)
			end
		elseif flock.state == "fuera" and now - flock.since > 9 and distance > BACK_DISTANCE then
			flock.state, flock.since = "vuelve", now
		elseif flock.state == "vuelve" and now - flock.since > FLY_TIME then
			flock.state, flock.since = "suelo", now
		end

		if flock.state == "vuela" or flock.state == "vuelve" then
			local t = math.clamp((now - flock.since) / FLY_TIME, 0, 1)
			local out = flock.state == "vuela" and t ^ 1.3 or (1 - t) ^ 1.3
			for _, bird in ipairs(flock.birds) do
				local heading = flat(bird.away) * (flock.state == "vuela" and 1 or -1)
				local cf = CFrame.lookAlong(bird.home.Position + bird.away * out, heading)
				placeBird(bird, cf, math.sin(now * 26 + bird.phase) * 0.9, 0)
			end
		elseif flock.state == "suelo" and distance < 110 then
			for _, bird in ipairs(flock.birds) do
				-- Picotea a ratos
				local peck = math.max(0, math.sin(now * 1.3 + bird.phase)) ^ 6 * (0.6 + math.sin(now * 14) * 0.4)
				placeBird(bird, bird.home * CFrame.Angles(-peck * 0.35, 0, 0), 0.12, peck)
			end
		end
	end
end

------------------------------------------------------------------
-- Mariposas: revolotean sobre el arbusto con flores más cercano y se apartan de ti
------------------------------------------------------------------

local butterflies = {}
-- (nada de dorado: es el color de la META)
for i, color in ipairs({ Color3.fromRGB(255, 150, 200), Color3.fromRGB(150, 205, 255), Color3.fromRGB(245, 245, 255) }) do
	if i == 1 or not Ui.isTouch then
		table.insert(butterflies, {
			wings = { newPart(Vector3.new(0.45, 0.05, 0.5), color, { Position = HIDDEN.Position }), newPart(Vector3.new(0.45, 0.05, 0.5), color, { Position = HIDDEN.Position }) },
			position = nil :: Vector3?,
			phase = i * 2.1,
		})
	end
end

local function updateButterflies(now: number, dt: number, position: Vector3?)
	for _, fly in ipairs(butterflies) do
		if not flowerSpot or not position then
			if fly.position then
				fly.position = nil
				move(fly.wings[1], HIDDEN)
				move(fly.wings[2], HIDDEN)
			end
			continue
		end
		local a = now * 0.9 + fly.phase
		local goal = flowerSpot + Vector3.new(math.cos(a) * 2.6, 2.6 + math.sin(now * 1.7 + fly.phase) * 0.9, math.sin(a * 1.3) * 2.6)
		if (position - goal).Magnitude < 6 then
			goal += Vector3.new(0, 4, 0) -- si te acercas, suben
		end
		local at = fly.position
		if not at or (at - goal).Magnitude > 40 then
			at = goal -- otro arbusto lejos: aparece allí
		end
		local step = (goal - at) * math.min(1, dt * 2.2)
		fly.position = at + step
		local heading = flat(step)
		if heading.Magnitude > 0.001 then
			fly.heading = heading.Unit
		end
		local cf = CFrame.lookAlong(fly.position, fly.heading or Vector3.zAxis)
		local flap = 0.35 + math.sin(now * 17 + fly.phase) * 0.8
		for k, side in ipairs({ 1, -1 }) do
			move(fly.wings[k], cf * CFrame.Angles(0, 0, flap * side) * CFrame.new(side * 0.24, 0, 0))
		end
	end
end

------------------------------------------------------------------
-- Polvo en los pies al correr
------------------------------------------------------------------

local RUN_SPEED = 20 -- más rápido que andando (16)
local feetSpot = newPart(Vector3.new(1.4, 0.2, 1.4), Color3.new(1, 1, 1), { Transparency = 1 })
local feet = Instance.new("ParticleEmitter")
feet.Texture = "rbxasset://textures/particles/smoke_main.dds"
feet.Color = ColorSequence.new(Color3.fromRGB(214, 200, 180))
feet.Rate = 0
feet.Lifetime = NumberRange.new(0.35, 0.6)
feet.Speed = NumberRange.new(1, 2.5)
feet.SpreadAngle = Vector2.new(60, 60)
feet.Size = NumberSequence.new(0.5, 1.6)
feet.Transparency = NumberSequence.new(0.6, 1)
feet.Rotation = NumberRange.new(0, 360)
feet.Parent = feetSpot
local nextPuff = 0

local function updateFeet(now: number, root: BasePart?)
	if not root or now < nextPuff then
		return
	end
	local velocity = root.AssemblyLinearVelocity
	-- Solo por el suelo: ni saltando ni cayendo
	if flat(velocity).Magnitude > RUN_SPEED and math.abs(velocity.Y) < 3 and not player:GetAttribute("Ligero") then
		nextPuff = now + 0.22
		feetSpot.Position = root.Position - Vector3.new(0, 2.8, 0)
		feet:Emit(2)
	end
end

------------------------------------------------------------------
-- Montaña de huevos: magia alrededor del nido y luciérnagas al pie
------------------------------------------------------------------

local emitters = {}
local summit = Pets.Mountain.Base + Pets.Mountain.Height
for _, air in ipairs({
	{ at = egg + Vector3.new(0, summit + 2, 0), box = Vector3.new(16, 3, 16), color = Color3.fromRGB(200, 140, 255), rise = 1.4 },
	{ at = egg + Vector3.new(0, summit + 6, 0), box = Vector3.new(9, 8, 9), color = Color3.fromRGB(170, 225, 255), rise = 0.6 },
	{ at = Pets.MountainPath(0.25) + Vector3.new(0, 4, 0), box = Vector3.new(26, 5, 10), color = Color3.fromRGB(200, 255, 120), rise = 0.4 },
	{ at = Pets.MountainPath(0.75) + Vector3.new(0, 4, 0), box = Vector3.new(26, 5, 10), color = Color3.fromRGB(200, 255, 120), rise = 0.4 },
}) do
	local spot = newPart(air.box, air.color, { Transparency = 1 })
	spot.Position = air.at
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK
	e.Color = ColorSequence.new(air.color)
	e.LightEmission = 0.8
	e.Rate = Ui.isTouch and 3 or 7
	e.Lifetime = NumberRange.new(3, 5)
	e.Speed = NumberRange.new(0.2, 0.8)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, air.rise * 0.4, 0)
	e.Size = NumberSequence.new(0.4)
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.2),
		NumberSequenceKeypoint.new(0.8, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Enabled = false
	e.Parent = spot
	table.insert(emitters, e)
end

------------------------------------------------------------------
-- La META: la única columna de luz dorada del mapa
------------------------------------------------------------------

-- Delante de la puerta de cada sitio
local PLACES = {
	tienda = Config.Shop.Position + Vector3.new(-Config.Shop.Size.X / 2 - 7, 0, 0),
}
local UP = CFrame.Angles(0, 0, math.rad(90))
local column = newPart(Vector3.new(60, 5, 5), GOLD, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Transparency = 1 })
local ring = newPart(Vector3.new(0.25, 9, 9), GOLD, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Transparency = 1 })
local shown = 0 -- 0 = apagada, 1 = encendida del todo

local resting = true -- apagada del todo: no hay nada que escribir

local function updateGoal(now: number, dt: number, position: Vector3?)
	local place = PLACES[player:GetAttribute("Meta") or ""]
	local wanted = 0
	if place and position and not player:GetAttribute("Cine") then
		-- De cerca se apaga: ya has llegado
		wanted = math.clamp((flat(place - position).Magnitude - 14) / 14, 0, 1)
		column.CFrame = CFrame.new(place + Vector3.new(0, 30, 0)) * UP
		ring.CFrame = CFrame.new(place + Vector3.new(0, 0.4, 0)) * UP
	end
	if wanted == 0 and shown < 0.02 then
		if not resting then
			resting, shown = true, 0
			column.Transparency, ring.Transparency = 1, 1
		end
		return
	end
	resting = false
	shown += (wanted - shown) * math.min(1, dt * 4)
	local pulse = 0.5 + 0.5 * math.sin(now * 2.6)
	local visible = shown > 0.02
	column.Transparency = visible and 1 - shown * (0.22 + 0.1 * pulse) or 1
	ring.Transparency = visible and 1 - shown * (0.55 + 0.25 * pulse) or 1
	local size = 8 + pulse * 2
	ring.Size = Vector3.new(0.25, size, size)
end

------------------------------------------------------------------
-- Sonido de ambiente (Config.Ambience; un id vacío = sin ese sonido)
------------------------------------------------------------------

local seaZ = world:GetAttribute("SeaZ") or 194
local ambience = {}
local function addAmbience(id: string?, volume: number, position: Vector3?, range: number?)
	if not id or id == "" then
		return nil
	end
	local spot = position and newPart(Vector3.one, GOLD, { Transparency = 1, Position = position }) or folder
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Looped = true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 12
	sound.RollOffMaxDistance = range or 100
	sound.Parent = spot
	table.insert(ambience, { sound = sound, volume = volume })
	return spot
end
addAmbience(Config.Ambience.Birds, 0.12)
for _, x in ipairs({ -fountain.X, fountain.X }) do
	for _, z in ipairs({ -fountain.Z, fountain.Z }) do
		addAmbience(Config.Ambience.Fountain, 0.3, Vector3.new(x, 3, z), 50)
	end
end
local seaSpot = addAmbience(Config.Ambience.Sea, 0.4, Vector3.new(0, 2, seaZ), 130)

local function refreshVolume()
	local setting = player:GetAttribute("Volumen") or 1
	for _, item in ipairs(ambience) do
		item.sound.Volume = item.volume * Config.SoundVolume * setting
		if setting > 0 and not item.sound.IsPlaying then
			item.sound:Play()
		elseif setting == 0 then
			item.sound:Stop()
		end
	end
end
player:GetAttributeChangedSignal("Volumen"):Connect(refreshVolume)
refreshVolume()

if Config.Ambience.Wings ~= "" then
	local spot = newPart(Vector3.one, GOLD, { Transparency = 1 })
	local sound = Instance.new("Sound")
	sound.SoundId = Config.Ambience.Wings
	sound.RollOffMaxDistance = 60
	sound.Parent = spot
	wingSound = function(position: Vector3)
		spot.Position = position
		sound.Volume = 0.5 * Config.SoundVolume * (player:GetAttribute("Volumen") or 1)
		sound:Play()
	end
end

------------------------------------------------------------------

local clock, nextCheck, accumulated = 0, 0, 0
local STEP = Ui.isTouch and 1 / 30 or 1 / 60
RunService.PreRender:Connect(function(dt)
	accumulated += dt
	if accumulated < STEP * 0.9 then
		return
	end
	dt, accumulated = math.min(accumulated, 0.1), 0
	clock += dt
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local position = root and root.Position
	if position and clock > nextCheck then
		nextCheck = clock + 1
		pickTrees(position)
		local near = (position - egg).Magnitude < 85
		for _, e in ipairs(emitters) do
			e.Enabled = near
		end
		if seaSpot and seaSpot:IsA("BasePart") then
			seaSpot.Position = Vector3.new(position.X, 2, seaZ) -- el mar suena desde su orilla más cercana
		end
	end
	table.clear(parts)
	table.clear(cframes)
	updateTrees(clock, dt, position, root ~= nil and flat(root.AssemblyLinearVelocity).Magnitude > 4)
	updateFlocks(clock, position)
	updateButterflies(clock, dt, position)
	updateFeet(clock, root)
	updateGoal(clock, dt, position)
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
