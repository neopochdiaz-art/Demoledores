--[[
	Particulas (cliente): las piezas con las que se dibujan los efectos: polvo, trozos,
	chispas, ondas, rayos y sonidos en un punto del mundo. Qué se dibuja y cuándo lo
	decide Effects.client.lua.

	Los efectos que salen sin parar (cada golpe, tuyo o de un obrero) usan "spot": puntos
	que se REUTILIZAN en vez de crear y borrar una pieza, sus emisores y sus sonidos en
	cada golpe. Los que salen de vez en cuando (explosión, celebración) usan anchorAt y burst.

	Colores (idea de los guiones de color de Pixar): el golpe normal echa chispas casi
	blancas; el dorado se guarda para lo que vale más: crítico, bloque dorado y cofre.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Config = require(script.Parent.Config)

local Particulas = {}
local player = Players.LocalPlayer
local isTouch = game:GetService("UserInputService").TouchEnabled

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
Particulas.SMOKE, Particulas.SPARK, Particulas.FIRE = SMOKE, SPARK, FIRE

-- Un punto invisible en el mundo donde poner partículas y sonidos
function Particulas.anchorAt(position: Vector3, lifetime: number)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(position)
	p.Parent = workspace
	Debris:AddItem(p, lifetime)
	local attachment = Instance.new("Attachment")
	attachment.Parent = p
	return p, attachment
end

function Particulas.burst(parent: Instance, props, count: number)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	-- Modo ligero (Ajustes): un tercio de las partículas
	e:Emit(player:GetAttribute("Ligero") and math.ceil(count / 3) or count)
	return e
end

-- ¿En qué parcela está este punto? (nil = fuera de las parcelas)
local PLOT_MARGIN = Config.Building.PlotHalfSize + 8
local function plotAt(position: Vector3): number?
	for i, center in ipairs(Config.Building.PlotPositions) do
		if math.abs(position.X - center.X) <= PLOT_MARGIN and math.abs(position.Z - center.Z) <= PLOT_MARGIN then
			return i
		end
	end
	return nil
end

-- Solo se oye (y tiembla) lo que pasa en la parcela donde estás tú
function Particulas.inMyArea(position: Vector3): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	return plotAt(position) == plotAt(root.Position)
end

function Particulas.playSound(parent: Instance, soundId: string, volume: number, speed: number?)
	if parent:IsA("BasePart") and not Particulas.inMyArea(parent.Position) then
		return
	end
	if player:GetAttribute("Volumen") == 0 then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = soundId
	-- "Volumen" lo pone el menú de ajustes (Progress.client.lua), solo en este jugador
	s.Volume = volume * Config.SoundVolume * (player:GetAttribute("Volumen") or 1)
	s.PlaybackSpeed = speed or (0.9 + math.random() * 0.2)
	s.RollOffMaxDistance = 250
	s.Parent = parent
	s:Play()
	-- Se borra al acabar: los que suenan en tu personaje se iban acumulando
	Debris:AddItem(s, 8)
end

function Particulas.dust(attachment: Attachment, size: number, count: number)
	Particulas.burst(attachment, {
		Texture = SMOKE,
		Color = ColorSequence.new(Color3.fromRGB(200, 185, 165)),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size),
			NumberSequenceKeypoint.new(1, size * 3),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(1, 2),
		Speed = NumberRange.new(3, 9),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
		Acceleration = Vector3.new(0, 2, 0),
		RotSpeed = NumberRange.new(-40, 40),
		Rotation = NumberRange.new(0, 360),
	}, count)
end

function Particulas.chunks(attachment: Attachment, color: Color3, count: number)
	Particulas.burst(attachment, {
		Texture = "rbxasset://textures/particles/explosion01_core_main.dds",
		Color = ColorSequence.new(color),
		Size = NumberSequence.new(0.35),
		Lifetime = NumberRange.new(0.6, 1.2),
		Speed = NumberRange.new(12, 22),
		SpreadAngle = Vector2.new(70, 70),
		Acceleration = Vector3.new(0, -60, 0),
		RotSpeed = NumberRange.new(-300, 300),
		Rotation = NumberRange.new(0, 360),
	}, count)
end

------------------------------------------------------------------
-- Puntos reutilizables
------------------------------------------------------------------

-- A partir de aquí no se dibujan los golpes de los demás: no se ven y gastan igual
local FAR = isTouch and 90 or 150

-- ¿Se vería algo aquí? Los tuyos (mine) se dibujan siempre
function Particulas.worthDrawing(position: Vector3, mine: boolean?): boolean
	if mine then
		return true
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return false
	end
	local offset = position - camera.CFrame.Position
	local distance = offset.Magnitude
	return distance < FAR and (distance < 20 or offset:Dot(camera.CFrame.LookVector) > 0)
end

local GROW = { dust = 3 } -- el polvo crece x3 mientras se desvanece
local KINDS = {
	dust = {
		Texture = SMOKE,
		Color = ColorSequence.new(Color3.fromRGB(200, 185, 165)),
		Transparency = NumberSequence.new(0.3, 1),
		Lifetime = NumberRange.new(1, 2),
		Speed = NumberRange.new(3, 9),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
		Acceleration = Vector3.new(0, 2, 0),
		RotSpeed = NumberRange.new(-40, 40),
		Rotation = NumberRange.new(0, 360),
	},
	chunks = {
		Texture = "rbxasset://textures/particles/explosion01_core_main.dds",
		Size = NumberSequence.new(0.35),
		Lifetime = NumberRange.new(0.6, 1.2),
		Speed = NumberRange.new(12, 22),
		SpreadAngle = Vector2.new(70, 70),
		Acceleration = Vector3.new(0, -60, 0),
		RotSpeed = NumberRange.new(-300, 300),
		Rotation = NumberRange.new(0, 360),
	},
	sparks = { -- golpe normal: blanco cálido
		Texture = SPARK,
		Color = ColorSequence.new(Color3.fromRGB(255, 244, 222)),
		Size = NumberSequence.new(0.3, 0),
		Lifetime = NumberRange.new(0.15, 0.3),
		Speed = NumberRange.new(15, 25),
		SpreadAngle = Vector2.new(60, 60),
	},
	crit = {
		Texture = SPARK,
		Color = ColorSequence.new(Color3.fromRGB(255, 220, 80)),
		LightEmission = 1,
		Size = NumberSequence.new(0.9, 0),
		Lifetime = NumberRange.new(0.3, 0.6),
		Speed = NumberRange.new(18, 32),
		SpreadAngle = Vector2.new(180, 180),
	},
}

local SPOT_LIFE = 2.2 -- lo que tarda en irse la última mota de polvo (2 s) y un poco más
local MAX_SPOTS = isTouch and 16 or 32
local spots = {}

local holder: Part? = nil
local function newAttachment(): Attachment
	if not holder then
		local p = Instance.new("Part")
		p.Name = "PuntosEfectos"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Transparency = 1
		p.Size = Vector3.one * 0.2
		p.CFrame = CFrame.new()
		p.Parent = workspace
		holder = p
	end
	local attachment = Instance.new("Attachment")
	attachment.Parent = holder
	return attachment
end

-- Un punto libre puesto en position. Si están todos en uso, el que lleva más tiempo
function Particulas.spot(position: Vector3)
	local now = os.clock()
	local best = nil
	for _, spot in ipairs(spots) do
		if not best or spot.since < best.since then
			best = spot
		end
	end
	if not best or (now - best.since < SPOT_LIFE and #spots < MAX_SPOTS) then
		best = { attachment = newAttachment(), emitters = {}, since = now }
		table.insert(spots, best)
	end
	best.since = now
	best.attachment.WorldPosition = position
	return best
end

-- kind = una de KINDS. color y size, si cambian de una vez a otra
function Particulas.emit(spot, kind: string, count: number, color: Color3?, size: number?)
	local emitter = spot.emitters[kind]
	if not emitter then
		emitter = Instance.new("ParticleEmitter")
		emitter.Rate = 0
		for k, v in pairs(KINDS[kind]) do
			emitter[k] = v
		end
		emitter.Parent = spot.attachment
		spot.emitters[kind] = emitter
	end
	if color then
		emitter.Color = ColorSequence.new(color)
	end
	if size then
		emitter.Size = NumberSequence.new(size, size * (GROW[kind] or 1))
	end
	emitter:Emit(player:GetAttribute("Ligero") and math.ceil(count / 3) or count)
end

-- Sonidos en un punto del mundo, también reutilizados. Con muchos a la vez se corta el más viejo
local MAX_VOICES = 5 -- del mismo sonido
local voices = {} -- voices[id] = { { sound, attachment, since } }
function Particulas.soundAt(position: Vector3, soundId: string, volume: number, speed: number?)
	local setting = player:GetAttribute("Volumen") or 1
	if setting == 0 or not Particulas.inMyArea(position) then
		return
	end
	local list = voices[soundId]
	if not list then
		list = {}
		voices[soundId] = list
	end
	local best = nil
	for _, voice in ipairs(list) do
		if not voice.sound.IsPlaying then
			best = voice
			break
		end
		if not best or voice.since < best.since then
			best = voice
		end
	end
	if not best or (best.sound.IsPlaying and #list < MAX_VOICES) then
		local attachment = newAttachment()
		local sound = Instance.new("Sound")
		sound.SoundId = soundId
		sound.RollOffMaxDistance = 250
		sound.Parent = attachment
		best = { sound = sound, attachment = attachment, since = 0 }
		table.insert(list, best)
	end
	best.since = os.clock()
	best.attachment.WorldPosition = position
	best.sound.Volume = volume * Config.SoundVolume * setting
	best.sound.PlaybackSpeed = speed or (0.9 + math.random() * 0.2)
	best.sound.TimePosition = 0
	best.sound:Play()
end

------------------------------------------------------------------
-- Efecto propio de cada mazo bueno al golpear (Config: look.hit)
------------------------------------------------------------------

local RAINBOW_HIT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 60)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 255, 120)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(80, 160, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 90, 255)),
})

local function effectPart(color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	return p
end

-- Anillo de onda que se abre donde golpeas
local function shockRing(position: Vector3, color: Color3, size: number)
	local ring = effectPart(color)
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = 0.25
	ring.Size = Vector3.new(0.15, 1, 1)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = Vector3.new(0.15, size, size), Transparency = 1 }):Play()
	Debris:AddItem(ring, 0.4)
end

-- Rayo que cae del cielo en zigzag
local function lightning(position: Vector3, color: Color3)
	local from = position + Vector3.new(math.random(-4, 4), 28, math.random(-4, 4))
	local last = from
	for k = 1, 6 do
		local point = k == 6 and position or from:Lerp(position, k / 6) + Vector3.new(math.random(-15, 15) / 10, 0, math.random(-15, 15) / 10)
		local bolt = effectPart(color)
		bolt.Size = Vector3.new(0.3, 0.3, (point - last).Magnitude)
		bolt.CFrame = CFrame.lookAt((last + point) / 2, point)
		bolt.Parent = workspace
		TweenService:Create(bolt, TweenInfo.new(0.25), { Transparency = 1 }):Play()
		Debris:AddItem(bolt, 0.3)
		last = point
	end
end

function Particulas.hammerHit(position: Vector3, hammerId: string, mine: boolean)
	local cfg = Config.GetTool(hammerId)
	local look = cfg and cfg.look
	if not look or not look.hit then
		return
	end
	local color = look.glow or look.head
	local colors = look.rainbow and RAINBOW_HIT or ColorSequence.new(color)
	local p, attachment = Particulas.anchorAt(position, 2)
	local kind = look.hit
	if kind == "fuego" then
		Particulas.burst(attachment, { Texture = FIRE, Color = ColorSequence.new(Color3.fromRGB(255, 210, 90), Color3.fromRGB(255, 60, 20)), LightEmission = 1, Size = NumberSequence.new(2.2, 0), Lifetime = NumberRange.new(0.3, 0.6), Speed = NumberRange.new(6, 14), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, 12, 0) }, 16)
		Particulas.burst(attachment, { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(255, 170, 60)), LightEmission = 1, Size = NumberSequence.new(0.35, 0), Lifetime = NumberRange.new(0.5, 1), Speed = NumberRange.new(10, 22), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -20, 0) }, 14)
	elseif kind == "rayo" then
		lightning(position, color)
		Particulas.burst(attachment, { Texture = SPARK, Color = colors, LightEmission = 1, Size = NumberSequence.new(0.6, 0), Lifetime = NumberRange.new(0.15, 0.35), Speed = NumberRange.new(20, 35), SpreadAngle = Vector2.new(180, 180) }, 18)
		if mine then
			Particulas.playSound(p, Config.Sounds.Explosion, 0.15, 2.2)
		end
	elseif kind == "hielo" then
		Particulas.chunks(attachment, Color3.fromRGB(190, 230, 255), 10)
		Particulas.burst(attachment, { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(220, 245, 255)), LightEmission = 0.6, Size = NumberSequence.new(0.5, 0.2), Lifetime = NumberRange.new(0.6, 1.2), Speed = NumberRange.new(4, 10), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -6, 0) }, 20)
		if mine then
			Particulas.playSound(p, Config.Sounds.Glass, 0.35, 1.4)
		end
	elseif kind == "agua" then
		Particulas.burst(attachment, { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(120, 200, 255)), Transparency = NumberSequence.new(0.3, 1), Size = NumberSequence.new(0.8, 2.4), Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(10, 18), SpreadAngle = Vector2.new(60, 60), Acceleration = Vector3.new(0, -40, 0), EmissionDirection = Enum.NormalId.Top }, 16)
		Particulas.burst(attachment, { Texture = SPARK, Color = colors, LightEmission = 1, Size = NumberSequence.new(0.3, 0), Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(12, 20), SpreadAngle = Vector2.new(70, 70), Acceleration = Vector3.new(0, -45, 0), EmissionDirection = Enum.NormalId.Top }, 14)
	elseif kind == "oscuro" then
		Particulas.burst(attachment, { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(40, 0, 60), Color3.fromRGB(10, 0, 20)), Transparency = NumberSequence.new(0.2, 1), Size = NumberSequence.new(1, 4), Lifetime = NumberRange.new(0.5, 0.9), Speed = NumberRange.new(3, 8), SpreadAngle = Vector2.new(180, 180) }, 12)
		Particulas.burst(attachment, { Texture = SPARK, Color = colors, LightEmission = 1, Size = NumberSequence.new(0.7, 0), Lifetime = NumberRange.new(0.3, 0.6), Speed = NumberRange.new(14, 26), SpreadAngle = Vector2.new(180, 180) }, 18)
	else -- estrellas y arcoíris
		Particulas.burst(attachment, { Texture = SPARK, Color = kind == "arcoiris" and RAINBOW_HIT or colors, LightEmission = 1, Size = NumberSequence.new(0.9, 0), Lifetime = NumberRange.new(0.4, 0.9), Speed = NumberRange.new(12, 26), SpreadAngle = Vector2.new(180, 180), Rotation = NumberRange.new(0, 360) }, 24)
	end
	-- Los mazos de rebirth además abren una onda de su color
	if cfg.rebirths > 0 then
		shockRing(position, color, 6 + math.min(cfg.rebirths, 20) * 0.4)
	end
end

return Particulas
