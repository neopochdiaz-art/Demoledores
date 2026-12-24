--[[
	Vida (cliente): los detalles que hacen que el mapa parezca vivo y reaccione a ti.
	- Los árboles cercanos se mecen con el viento; si pasas rozando uno, se sacude y suelta hojas.
	- Palomas en los caminos que salen volando cuando te acercas y vuelven cuando te vas.
	- Partículas suaves en cada zona de la plaza de huevos (luciérnagas, nieve, ascuas, magia).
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

local function readTree(model: Instance)
	local info = { leaves = {}, phase = random:NextNumber(0, 6), shake = 0, nextShake = 0 }
	for _, part in ipairs(model:GetChildren()) do
		if part:IsA("Part") and part.Shape == Enum.PartType.Ball then
			table.insert(info.leaves, { part = part, home = part.CFrame })
		elseif part:IsA("BasePart") then
			info.base = flat(part.Position)
		end
	end
	return info.base and #info.leaves >= 3 and info or nil -- (si aún no ha cargado entero, otra vez será)
end

local function restTree(info)
	for _, leaf in ipairs(info.leaves) do
		if leaf.part.Parent then
			leaf.part.CFrame = leaf.home
		end
	end
end

-- Cada segundo: qué árboles son los más cercanos
local function pickTrees(position: Vector3)
	local nature = world:FindFirstChild("Naturaleza")
	if not nature then
		return
	end
	local near = {}
	for _, model in ipairs(nature:GetChildren()) do
		if model.Name == "Arbol" then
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
	end
	table.sort(near, function(a, b)
		return a.distance < b.distance
	end)
	local chosen = {}
	for i = 1, math.min(MAX_TREES, #near) do
		chosen[near[i].info] = true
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
		if position and walking and now > info.nextShake and (info.base - flat(position)).Magnitude < TOUCH_DISTANCE then
			info.nextShake = now + 4
			info.shake = 1
			leafSpot.Position = info.leaves[1].home.Position
			leafEmitter.Color = ColorSequence.new(info.leaves[1].part.Color)
			leafEmitter:Emit(Ui.isTouch and 6 or 12)
		end
		info.shake = math.max(0, info.shake - dt * 1.4)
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
-- Plaza de huevos: el aire de cada zona
------------------------------------------------------------------

local AIR = {
	BOSQUE = { color = Color3.fromRGB(200, 255, 120), y = 4, rise = 0.4, size = 0.35 }, -- luciérnagas
	HIELO = { color = Color3.fromRGB(255, 255, 255), y = 13, rise = -2.2, size = 0.4 }, -- nieve
	["VOLCÁN"] = { color = Color3.fromRGB(255, 130, 40), y = 1, rise = 2.6, size = 0.4 }, -- ascuas
	REBIRTH = { color = Color3.fromRGB(200, 140, 255), y = 1, rise = 1.4, size = 0.45 }, -- magia
}
local emitters = {}
for _, sector in ipairs(Pets.Sectors) do
	local air = AIR[sector.name]
	if air then
		local angle = math.rad(sector.angle + 45)
		local spot = newPart(Vector3.new(16, 1, 16), air.color, { Transparency = 1 })
		spot.Position = egg + Vector3.new(math.cos(angle) * 17, air.y, math.sin(angle) * 17)
		local e = Instance.new("ParticleEmitter")
		e.Texture = SPARK
		e.Color = ColorSequence.new(air.color)
		e.LightEmission = 0.8
		e.Rate = Ui.isTouch and 3 or 7
		e.Lifetime = NumberRange.new(3, 5)
		e.Speed = NumberRange.new(0.2, 0.8)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = Vector3.new(0, air.rise * 0.4, 0)
		e.Size = NumberSequence.new(air.size)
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

local function updateGoal(now: number, dt: number, position: Vector3?)
	local place = PLACES[player:GetAttribute("Meta") or ""]
	local wanted = 0
	if place and position and not player:GetAttribute("Cine") then
		-- De cerca se apaga: ya has llegado
		wanted = math.clamp((flat(place - position).Magnitude - 14) / 14, 0, 1)
		column.CFrame = CFrame.new(place + Vector3.new(0, 30, 0)) * UP
		ring.CFrame = CFrame.new(place + Vector3.new(0, 0.4, 0)) * UP
	end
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
	updateGoal(clock, dt, position)
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
