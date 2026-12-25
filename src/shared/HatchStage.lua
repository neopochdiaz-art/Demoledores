--[[
	HatchStage (cliente): el escenario 3D para abrir de 1 a 3 huevos. Una obra de noche,
	con grúa, luna y barriles con luz. Se abre a toques: cada golpe agrieta el huevo y puede
	subir la rareza (blanco, azul, morado, dorado...): cambian la luz del suelo, las grietas y
	los círculos de alrededor. Con el último toque, TU mazo en gigante lo rompe y sale la mascota.
	Lo usa Hatch.lua. Está muy por encima del mapa y solo existe mientras se abre un huevo.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(script.Parent.Config)
local Pets = require(script.Parent.Pets)
local PetModels = require(script.Parent.PetModels)
local Ui = require(script.Parent.Ui)

local HatchStage = {}
local player = Players.LocalPlayer

local ORIGIN = CFrame.new(0, 1400, 0) -- la cámara está en -Z y mira hacia +Z
local EGG_Y = 5 -- altura del centro del huevo
local WHITE = Color3.new(1, 1, 1)
local HITS = 4 -- toques para romperlo: con el último sale la mascota
local M = Enum.Material

local function part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = ORIGIN * cf
	p.Color = color
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end
local UP = CFrame.Angles(0, 0, math.rad(90)) -- cilindro de pie
local CYLINDER = { Shape = Enum.PartType.Cylinder }
local NEON = { Material = M.Neon }

------------------------------------------------------------------
-- El decorado (se hace una vez y se guarda)
------------------------------------------------------------------

local set = nil
local function buildSet()
	local model = Instance.new("Model")
	model.Name = "EscenarioHuevos"
	local night, wall = Color3.fromRGB(9, 11, 26), Color3.fromRGB(20, 24, 48)
	-- Caja de noche: tapa el cielo de verdad
	for _, side in ipairs({ { 0, 60, 0, 140, 2, 140 }, { 0, -1, 0, 140, 2, 140 }, { -70, 30, 0, 2, 64, 140 }, { 70, 30, 0, 2, 64, 140 }, { 0, 30, -70, 140, 64, 2 }, { 0, 30, 70, 140, 64, 2 } }) do
		part(model, Vector3.new(side[4], side[5], side[6]), CFrame.new(side[1], side[2], side[3]), night)
	end
	part(model, Vector3.new(14, 14, 14), CFrame.new(-20, 27, 58), Color3.fromRGB(235, 238, 255), { Shape = Enum.PartType.Ball, Material = M.Neon }) -- luna
	local random = Random.new(5)
	for _ = 1, 34 do -- estrellas
		part(model, Vector3.one * random:NextNumber(0.2, 0.45), CFrame.new(random:NextNumber(-55, 55), random:NextNumber(18, 52), 66), Color3.fromRGB(200, 210, 255), NEON)
	end
	-- Casas a medio derribar, al fondo, con alguna ventana encendida
	for i, x in ipairs({ -44, -31, -18, -5, 9, 23, 37, 49 }) do
		local height = 9 + (i * 5) % 12
		part(model, Vector3.new(11, height, 8), CFrame.new(x, height / 2, 40), wall)
		part(model, Vector3.new(4, 4, 8), CFrame.new(x + (i % 2 * 2 - 1) * 3, height + 1.6, 40), wall)
		for k = 0, 2 do
			if (i + k) % 3 == 0 then
				part(model, Vector3.new(1.3, 1.6, 0.2), CFrame.new(x - 3 + k * 3, height * 0.6, 35.9), Color3.fromRGB(255, 196, 90), NEON)
			end
		end
	end
	-- Grúa
	local yellow = Color3.fromRGB(150, 112, 30)
	part(model, Vector3.new(1.2, 30, 1.2), CFrame.new(20, 15, 32), yellow)
	part(model, Vector3.new(34, 1.2, 1.2), CFrame.new(8, 30, 32), yellow)
	part(model, Vector3.new(0.25, 9, 0.25), CFrame.new(-4, 25.5, 32), yellow)
	part(model, Vector3.new(3.4, 3.4, 3.4), CFrame.new(-4, 20, 32), Color3.fromRGB(40, 44, 60), { Shape = Enum.PartType.Ball })
	-- Suelo redondo, con franjas de obra alrededor
	part(model, Vector3.new(0.6, 44, 44), CFrame.new(0, 0.2, 0) * UP, Color3.fromRGB(58, 62, 84), CYLINDER)
	for i = 0, 31 do
		local a = i / 32 * math.pi * 2
		part(model, Vector3.new(2.35, 0.2, 1.4), CFrame.Angles(0, a, 0) * CFrame.new(0, 0.5, 11.6), i % 2 == 0 and Color3.fromRGB(255, 196, 40) or Color3.fromRGB(28, 28, 34))
	end
	-- Barriles con luz
	for i, at in ipairs({ Vector3.new(-9, 0, 5), Vector3.new(9, 0, 5), Vector3.new(-12, 0, -3), Vector3.new(12, 0, -3) }) do
		part(model, Vector3.new(3, 2.2, 2.2), CFrame.new(at + Vector3.new(0, 2, 0)) * UP, Color3.fromRGB(200, 90, 40), CYLINDER)
		part(model, Vector3.new(0.3, 2.35, 2.35), CFrame.new(at + Vector3.new(0, 2, 0)) * UP, Color3.fromRGB(240, 236, 226), CYLINDER)
		local flame = part(model, Vector3.new(1.3, 1.6, 1.3), CFrame.new(at + Vector3.new(0, 4.1, 0)), Color3.fromRGB(255, 150, 50), { Shape = Enum.PartType.Ball, Material = M.Neon })
		if i <= 2 then
			Ui.new("PointLight", flame, { Color = Color3.fromRGB(255, 160, 80), Range = 16, Brightness = 1.2 })
		end
	end
	-- Aro de luz del suelo: tramos que se encienden uno detrás de otro
	local floorRing = {}
	for i = 0, 35 do
		floorRing[i + 1] = part(model, Vector3.new(1.36, 0.16, 0.4), CFrame.Angles(0, i / 36 * math.pi * 2, 0) * CFrame.new(0, 0.56, -7.6), WHITE, { Material = M.Neon, Transparency = 1 })
	end
	-- Pedestales (hasta 3): hormigón y cuatro vigas amarillas que abrazan el huevo
	local pedestals = {}
	for i = 1, 3 do
		local pedestal = Instance.new("Model")
		part(pedestal, Vector3.new(1.5, 4.4, 4.4), CFrame.new(0, 1.2, 0) * UP, Color3.fromRGB(120, 124, 140), CYLINDER)
		part(pedestal, Vector3.new(0.7, 3.5, 3.5), CFrame.new(0, 2.3, 0) * UP, Color3.fromRGB(150, 154, 170), CYLINDER)
		for k = 0, 3 do
			part(pedestal, Vector3.new(0.4, 1.9, 0.4), CFrame.Angles(0, math.rad(45 + k * 90), 0) * CFrame.new(0, 3.2, 1.5) * CFrame.Angles(math.rad(18), 0, 0), Color3.fromRGB(255, 196, 40), { Name = "Viga" })
		end
		pedestal.WorldPivot = ORIGIN
		pedestals[i] = pedestal
	end
	-- Círculos de luz alrededor del huevo: { pieza, sitio, giro, desde qué rareza salen }
	local halo = {}
	local function ring(count: number, radius: number, long: number, thick: number, speed: number, tier: number)
		for i = 0, count - 1 do
			table.insert(halo, { part = part(model, Vector3.new(long, thick, thick), CFrame.new(0, -50, 0), WHITE, NEON), angle = i / count * math.pi * 2, radius = radius, speed = speed, tier = tier, turn = 0 })
		end
	end
	ring(14, 2.9, 0.8, 0.14, 0.7, 3)
	ring(26, 4.7, 0.7, 0.1, -0.5, 4)
	ring(34, 5.7, 0.55, 0.08, 0.35, 5)
	-- Estrella de vigas: ocho tramos que unen una punta con la tercera siguiente
	for i = 0, 7 do
		local radius = 4.5
		table.insert(halo, { part = part(model, Vector3.new(2 * radius * math.sin(math.pi * 3 / 8), 0.12, 0.12), CFrame.new(0, -50, 0), WHITE, NEON), angle = i / 8 * math.pi * 2, radius = radius * math.cos(math.pi * 3 / 8), speed = 0.25, tier = 4, turn = 0 })
	end
	-- Cristales: rombos que apuntan hacia fuera
	for i = 0, 11 do
		table.insert(halo, { part = part(model, Vector3.new(0.42, 0.42, 0.12), CFrame.new(0, -50, 0), WHITE, NEON), angle = i / 12 * math.pi * 2, radius = i % 3 == 0 and 3.8 or 6.5, speed = i % 3 == 0 and 0.9 or -0.3, tier = i % 3 == 0 and 3 or 4, turn = math.rad(45), bob = i })
	end
	-- Luz y chispas del huevo
	local core = part(model, Vector3.one, CFrame.new(0, EGG_Y, 0), WHITE, { Transparency = 1 })
	local light = Ui.new("PointLight", core, { Range = 26, Brightness = 1.5, Color = WHITE })
	local sparks = Ui.new("ParticleEmitter", core, {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		LightEmission = 1,
		Size = NumberSequence.new(0.45, 0),
		Lifetime = NumberRange.new(0.7, 1.3),
		Speed = NumberRange.new(3, 7),
		SpreadAngle = Vector2.new(180, 180),
		Rate = 0,
	})
	-- Esfera de luz que se abre a cada paso
	local wave = part(model, Vector3.one, CFrame.new(0, EGG_Y, 0), WHITE, { Shape = Enum.PartType.Ball, Material = M.Neon, Transparency = 1 })
	set = { model = model, floorRing = floorRing, pedestals = pedestals, halo = halo, core = core, light = light, sparks = sparks, wave = wave }
	return set
end

------------------------------------------------------------------

local function byOrder(order: number)
	for _, rarity in pairs(Pets.Rarities) do
		if rarity.order == order then
			return rarity
		end
	end
	return Pets.Rarities.Comun
end
-- El color de un paso (el neón muy claro deslumbra: la común va en blanco suave)
local function stepColor(order: number): Color3
	return order <= 1 and Color3.fromRGB(215, 225, 255) or byOrder(order).color
end

-- items = { { cfg = mascota, rarity, result } } (1 a 3). ctx = { root = marco de la interfaz,
-- shade = fondo de color, waitTap = () -> () (espera el siguiente golpe) }
function HatchStage.play(egg, items, best, ctx)
	local s = set or buildSet()
	local camera = workspace.CurrentCamera
	local oldType, oldFov, oldCFrame = camera.CameraType, camera.FieldOfView, camera.CFrame
	local actors = Instance.new("Folder") -- lo de esta apertura
	actors.Name = "HuevosAbriendose"
	local junk = { actors }
	local connection: RBXScriptConnection? = nil
	-- El resto de la pantalla (barra del contrato, dinero, botones, avisos) se esconde:
	-- el escenario ocupa toda la pantalla y lo tapaban
	local hidden = {}
	local own = ctx.root:FindFirstAncestorWhichIsA("ScreenGui")
	for _, screen in ipairs(player.PlayerGui:GetChildren()) do
		if screen:IsA("ScreenGui") and screen ~= own and screen.Enabled then
			screen.Enabled = false
			table.insert(hidden, screen)
		end
	end

	local function run()
		local count = #items
		local gap = 4.6
		local tier = 0 -- paso de rareza en el que está el escenario
		local color = stepColor(1)
		local grow = 0 -- 0..1: cómo de abiertos están los círculos
		local tremble, quake = 0, 0
		local kick, side = 0, 1 -- sacudida de cada golpe, y hacia qué lado
		local broken = false
		local clock = 0
		-- Cámara: ángulo, distancia, altura y a qué altura mira; va suave hacia "goal"
		local view = { angle = 32, distance = 25, height = 11, look = 3.5 }
		local goal = { angle = 0, distance = 13 + (count - 1) * 2.2, height = 5.4, look = EGG_Y - 0.1 }
		local far = goal.distance

		s.model.Parent = workspace
		actors.Parent = workspace
		for _, piece in ipairs(s.floorRing) do
			piece.Transparency = 1
		end
		for _, piece in ipairs(s.halo) do
			piece.part.Transparency = 1
		end
		s.wave.Transparency = 1
		s.light.Color, s.light.Brightness = color, 1
		s.sparks.Color, s.sparks.Rate = ColorSequence.new(color), 4
		for i, pedestal in ipairs(s.pedestals) do
			pedestal.Parent = i <= count and s.model or nil
			for _, beam in ipairs(pedestal:GetChildren()) do
				if beam.Name == "Viga" then
					beam.Transparency = 0
				end
			end
		end
		for i, item in ipairs(items) do
			item.at = ORIGIN * CFrame.new((i - (count + 1) / 2) * gap, EGG_Y, 0)
			s.pedestals[i]:PivotTo(ORIGIN * CFrame.new((i - (count + 1) / 2) * gap, 0, 0))
			item.model = PetModels.BuildEgg(egg)
			item.model:PivotTo(item.at)
			item.model.Parent = actors
		end

		-- Rótulo con la rareza y un punto por cada paso
		local label = Ui.text(ctx.root, "", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.93), Size = UDim2.fromScale(0.5, 0.1), Font = Ui.TITLE, ZIndex = 6, TextTransparency = 1 })
		local dots = Ui.new("Frame", ctx.root, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.97), Size = UDim2.fromScale(0.3, 0.025), BackgroundTransparency = 1, ZIndex = 6 })
		Ui.new("UIListLayout", dots, { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })
		local dot = {}
		for i = 1, 6 do
			dot[i] = Ui.new("Frame", dots, { LayoutOrder = i, Size = UDim2.fromScale(1, 1), SizeConstraint = Enum.SizeConstraint.RelativeYY, BackgroundColor3 = Color3.fromRGB(60, 64, 90), BorderSizePixel = 0, ZIndex = 6 })
			Ui.new("UICorner", dot[i], { CornerRadius = UDim.new(0.5, 0) })
		end
		table.insert(junk, label)
		table.insert(junk, dots)
		ctx.shade.BackgroundTransparency = 1

		-- El mazo del jugador, en gigante
		local previews = ReplicatedStorage:FindFirstChild("MazosVista")
		local source = previews and (previews:FindFirstChild(player:GetAttribute("MazoPuesto") or "") or previews:FindFirstChild(Config.Hammers[1].id))
		local hammer, hammerOffset, hammerLong = nil, CFrame.identity, 8
		local swing = nil -- ángulo del mazo (0 = de pie, 90 = tumbado hacia el huevo)
		if source then
			hammer = source:Clone()
			for _, item in ipairs(hammer:GetDescendants()) do
				if item:IsA("Trail") then
					item:Destroy()
				elseif item:IsA("BasePart") then
					item.Anchored, item.CanCollide, item.CanQuery, item.CanTouch, item.CastShadow = true, false, false, false, false
				end
			end
			local _, size = hammer:GetBoundingBox()
			hammer:ScaleTo(hammer:GetScale() * hammerLong / size.Y)
			local center = hammer:GetBoundingBox()
			hammerOffset = CFrame.new(0, hammerLong / 2, 0) * CFrame.new(center.Position):ToObjectSpace(hammer:GetPivot())
		end

		local shards = {}
		connection = RunService.RenderStepped:Connect(function(dt: number)
			dt = math.min(dt, 0.1)
			clock += dt
			local ease = 1 - math.exp(-5 * dt)
			for key, value in pairs(goal) do
				view[key] += (value - view[key]) * ease
			end
			quake = math.max(0, quake - dt * 2.2)
			kick *= math.exp(-7 * dt)
			grow += (1 - grow) * (1 - math.exp(-9 * dt)) -- los círculos se abren
			local shake = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * quake
			local a = math.rad(view.angle + math.sin(clock * 0.5) * 3)
			local eye = Vector3.new(math.sin(a) * view.distance, view.height, -math.cos(a) * view.distance)
			camera.CFrame = ORIGIN * CFrame.lookAt(eye + shake, Vector3.new(0, view.look, 0) + shake)
			-- En móviles con la calidad baja solo se dibuja lo que está cerca del Focus:
			-- sin esto se ve el cielo en vez del escenario
			camera.Focus = ORIGIN * CFrame.new(0, view.look, 0)
			-- Los huevos flotan y tiemblan
			if not broken then
				for i, item in ipairs(items) do
					local float = math.sin(clock * 2.4 + i) * 0.12 + math.min(tier, 4) * 0.08
					local shiver = tremble + kick
					item.model:PivotTo(item.at * CFrame.new(math.sin(clock * 61) * 0.05 * shiver - side * kick * 0.25, float, kick * 0.35) * CFrame.Angles(-kick * 0.12, math.sin(clock * 1.2 + i) * 0.35, side * kick * 0.22 + math.sin(clock * 47 + i) * 0.07 * shiver))
				end
			end
			-- Los círculos, en vertical detrás del huevo
			local parts, places = {}, {}
			for _, piece in ipairs(s.halo) do
				if tier >= piece.tier then
					local angle = piece.angle + clock * piece.speed
					local radius = piece.radius * grow * (piece.bob and 1 + math.sin(clock * 2 + piece.bob) * 0.04 or 1)
					table.insert(parts, piece.part)
					table.insert(places, ORIGIN * CFrame.new(math.cos(angle) * radius, EGG_Y + math.sin(angle) * radius, 1.6) * CFrame.Angles(0, 0, angle + math.rad(90) + piece.turn))
				end
			end
			for _, shard in ipairs(shards) do
				shard.speed += Vector3.new(0, -26 * dt, 0)
				shard.cf = (shard.cf + shard.speed * dt) * shard.turn
				table.insert(parts, shard.part)
				table.insert(places, shard.cf)
			end
			if #parts > 0 then
				workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
			end
			if hammer and swing then
				hammer:PivotTo(ORIGIN * CFrame.new(hammerLong - 1.2, EGG_Y - 0.6, -0.4) * CFrame.Angles(0, 0, math.rad(swing)) * hammerOffset)
			end
			-- La mascota sale girando y luego se mueve como cuando te sigue
			for i, item in ipairs(items) do
				-- El nombre y "¡NUEVA!" van debajo y encima de su mascota
				if item.box then
					local spot = camera:WorldToViewportPoint(item.at.Position)
					local x = spot.X / math.max(camera.ViewportSize.X, 1)
					item.box.Position = UDim2.fromScale(x, 0.97)
					if item.tag then
						item.tag.Position = UDim2.fromScale(x + (count == 1 and 0.12 or 0.06), 0.3)
					end
				end
				if item.rig then
					local t = clock - item.born
					local k = math.clamp(t / 1, 0, 1)
					local spin = (1 - k) ^ 3 * math.pi * 5
					local hop = k < 1 and math.sin(k * math.pi) * 1.1 or math.abs(math.sin((t - 1) * 5)) * 0.2
					PetModels.Animate(item.rig, item.at * CFrame.new(0, hop - 0.5, 0) * CFrame.Angles(0, math.rad(-14) + spin + math.sin(t * 1.8) * 0.35 * k, 0), clock + i, 0.35)
				end
			end
		end)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = 50

		local function flash(tint: Color3, strength: number, time: number)
			ctx.shade.BackgroundColor3 = tint
			ctx.shade.BackgroundTransparency = 1 - strength
			TweenService:Create(ctx.shade, TweenInfo.new(time), { BackgroundTransparency = 1 }):Play()
		end
		local function wave(size: number)
			s.wave.Color, s.wave.Size, s.wave.Transparency = color, Vector3.one * 3, 0.75 -- más fuerte tapaba toda la pantalla de color
			TweenService:Create(s.wave, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * size, Transparency = 1 }):Play()
		end

		-- Trozos de cáscara que saltan de un huevo
		local function chips(item, amount: number, speed: number)
			for k = 1, amount do
				local size = Vector3.new(0.3 + math.random() * 0.6, 0.3 + math.random() * 0.6, 0.14)
				local out = Vector3.new(math.random() - 0.65, math.random() - 0.1, math.random() - 0.5).Unit
				local piece = part(actors, size, CFrame.identity, k % 3 == 0 and egg.accent or egg.color)
				table.insert(shards, { part = piece, cf = item.at + out, speed = out * (speed + math.random() * 9), turn = CFrame.Angles(math.random() * 0.4, math.random() * 0.4, math.random() * 0.4) })
			end
		end

		-- El escenario sube a la rareza "order"
		local function climb(order: number)
			tier = order
			color = stepColor(order)
			local name = byOrder(order).name
			label.Text = name
			label.TextColor3, label.TextTransparency = color, 0
			for i = 1, 6 do
				dot[i].BackgroundColor3 = i <= order and stepColor(i) or Color3.fromRGB(60, 64, 90)
			end
			s.light.Color, s.light.Brightness = color, 1.2 + order * 0.5
			s.sparks.Color, s.sparks.Rate = ColorSequence.new(color), 4 + order * 7
			s.sparks:Emit(8 + order * 5)
			for _, piece in ipairs(s.floorRing) do
				piece.Color = color
				if order > 1 then
					piece.Transparency = 0
				end
			end
			for _, piece in ipairs(s.halo) do
				piece.part.Color = piece.bob and color:Lerp(WHITE, 0.45) or color
				if order >= piece.tier then
					piece.part.Transparency = 0
				end
			end
			if order > 1 then
				wave(10 + order * 3)
				quake = 0.08 * order
				grow = 0.55
				goal.distance = far - math.min(order, 4) * 0.35 + (order >= 4 and 2.6 or 0) -- los círculos grandes necesitan sitio
				goal.angle = (order % 2 == 0 and 7 or -7)
			end
			if order >= 4 then
				Ui.sound(Config.Sounds.Sparkle, 0.6, 0.8 + order * 0.08)
			end
		end

		-- 1) El aro del suelo se enciende, dando la vuelta
		task.spawn(function()
			for i, piece in ipairs(s.floorRing) do
				piece.Color = stepColor(1)
				piece.Transparency = 0
				if i % 3 == 0 then
					task.wait()
				end
			end
		end)
		climb(1)
		task.wait(0.4)
		-- 2) Un golpe por toque. Los pasos hasta la mejor rareza que ha salido se reparten al azar
		-- entre los golpes: no siempre sube, y nunca pasa de la que toca de verdad
		local rise = {}
		for k = 1, HITS - 1 do
			rise[k] = 0
		end
		for step = 1, best.order - 1 do
			local free = {}
			for k, steps in ipairs(rise) do
				if steps <= (step - 1) // (HITS - 1) then
					table.insert(free, k)
				end
			end
			rise[free[math.random(#free)]] += 1
		end
		for hit = 1, HITS - 1 do
			ctx.waitTap()
			side = -side
			kick = 1 + hit * 0.25
			quake = 0.1 * hit
			tremble = 0.15 * hit
			if rise[hit] > 0 then
				climb(tier + rise[hit])
			else
				s.sparks:Emit(8)
			end
			for _, item in ipairs(items) do
				-- Las grietas de cada huevo solo llegan al color del suyo
				local glow = stepColor(math.min(tier, item.rarity.order))
				PetModels.Crack(item.model, hit * 2 - 1, glow)
				if hit < HITS - 1 or count == 1 then
					PetModels.Crack(item.model, hit * 2, glow)
				end
				for _, crack in ipairs(item.model:GetChildren()) do
					if crack.Name == "Grieta" then
						crack.Color = glow
					end
				end
				chips(item, count == 1 and 5 or 3, 5)
			end
			Ui.sound(Config.Sounds.Hit, 0.7, 0.75 + hit * 0.15)
			Ui.sound(Config.Sounds.Glass, 0.3, 1.1 + hit * 0.12)
			task.wait(0.16) -- que se vea el golpe
		end
		ctx.waitTap()
		-- 3) Tu mazo coge impulso y... ¡CRAC!
		goal.angle, goal.height = -12, 4.2
		if hammer then
			hammer.Parent = actors
			swing = -10
			Ui.sound(Config.Sounds.Swing, 0.6, 0.7)
			local windup = best.order >= 4 and 0.6 or 0.12
			local began = os.clock()
			repeat
				local k = math.min(1, (os.clock() - began) / windup)
				swing = -10 - 38 * (1 - (1 - k) ^ 3)
				tremble = 0.3 + k
				task.wait()
			until k >= 1
			Ui.sound(Config.Sounds.Swing, 0.9, 1)
			began = os.clock()
			repeat
				local k = math.min(1, (os.clock() - began) / 0.13)
				swing = -48 + 134 * k * k
				task.wait()
			until k >= 1
		end
		broken = true
		quake = best.order >= 4 and 1.1 or 0.5
		-- Fogonazo suave, del color de la rareza (nunca blanco puro)
		flash(color:Lerp(WHITE, 0.35), best.order >= 4 and 0.75 or 0.45, best.order >= 4 and 0.7 or 0.4)
		wave(best.order >= 4 and 34 or 18)
		s.sparks:Emit(best.order >= 4 and 90 or 40)
		Ui.sound(Config.Sounds.Break, 0.8, 1.2)
		if best.order >= 4 then
			Ui.sound(Config.Sounds.Explosion, 0.4, 1.1)
		end
		label.Visible = false -- con solo TextTransparency se quedaba el contorno, tapando el nombre
		dots.Visible = false
		-- Las vigas que sujetaban el huevo saltan: si no, atraviesan la mascota
		for i = 1, count do
			for _, beam in ipairs(s.pedestals[i]:GetChildren()) do
				if beam.Name == "Viga" then
					beam.Transparency = 1
				end
			end
		end
		for _, item in ipairs(items) do
			item.model:Destroy()
			chips(item, count == 1 and 22 or 10, 7)
			local pet = PetModels.BuildPet(item.cfg)
			PetModels.Scale(pet, count == 1 and 1.35 or 1.1)
			pet:PivotTo(item.at)
			item.rig = PetModels.Rig(pet)
			item.born = clock
			pet.Parent = actors
			item.pet = pet
			-- Sale hecha de luz y se va descubriendo
			local glow = Ui.new("Highlight", pet, { FillColor = item.rarity.color:Lerp(WHITE, 0.6), OutlineColor = item.rarity.color, FillTransparency = 0, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.Occluded })
			TweenService:Create(glow, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, item.rarity.order >= 4 and 0.75 or 0.1), { FillTransparency = 1, OutlineTransparency = item.rarity.order >= 4 and 0.2 or 1 }):Play()
		end
		goal.angle, goal.height, goal.look = 0, 5.6, EGG_Y + 0.2
		goal.distance = far - 1 + (best.order >= 4 and 1.8 or 0)
		task.delay(0.12, function()
			if hammer then
				hammer:Destroy() -- ya ha hecho su trabajo
				hammer = nil
			end
		end)
		-- El suspense de las raras: un momento solo con la silueta de luz
		if best.order >= 4 then
			task.wait(0.8)
			Ui.sound(Config.Sounds.Win, 0.9, 1)
			if best.order >= 5 then
				Ui.sound(Config.Sounds.LevelUp, 0.8, 1)
			end
			wave(26)
		else
			task.wait(0.15)
		end
		Ui.sound(Config.Sounds.Sparkle, 0.9, 1)

		-- 4) Nombre de cada una, debajo
		-- (en la pantalla, no en carteles 3D: esos no se llegaban a ver)
		local column = count == 1 and 0.6 or 0.15
		for _, item in ipairs(items) do
			local spot = camera:WorldToViewportPoint(item.at.Position) -- luego la sigue (RenderStepped)
			local x = spot.X / math.max(camera.ViewportSize.X, 1)
			local box = Ui.new("Frame", ctx.root, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(x, 0.97), Size = UDim2.fromScale(column, count == 1 and 0.17 or 0.16), BackgroundTransparency = 1, ZIndex = 6 })
			table.insert(junk, box)
			item.box = box
			local name = Ui.text(box, item.cfg.name, { Size = UDim2.fromScale(1, 0.62), Font = Ui.TITLE, TextColor3 = item.rarity.color, MaxVisibleGraphemes = 0, TextWrapped = true, ZIndex = 6 })
			TweenService:Create(name, TweenInfo.new(0.4, Enum.EasingStyle.Linear), { MaxVisibleGraphemes = 60 }):Play()
			local percent = "+" .. math.floor(item.cfg.bonus * 100 + 0.5) .. " %"
			-- Con 3, la rareza no cabe: solo el porcentaje
			local info = Ui.text(box, count == 1 and item.rarity.name .. "  ·  " .. percent or percent, { Size = UDim2.fromScale(1, 0.38), Position = UDim2.fromScale(0, 0.62), ZIndex = 6 })
			if item.result.deleted then
				info.Text = "Borrada"
				info.TextColor3 = Color3.fromRGB(255, 130, 130)
			elseif item.result.new then
				local tag = Ui.text(ctx.root, "¡NUEVA!", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x + (count == 1 and 0.12 or 0.08), 0.3), Size = UDim2.fromScale(0.14, 0.07), Rotation = 10, Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, ZIndex = 6 })
				table.insert(junk, tag)
				item.tag = tag
			end
		end
	end

	local ok, message = pcall(run)
	if not ok then
		warn("HatchStage: " .. tostring(message))
	end
	-- Se llama cuando el jugador ya la ha visto: todo vuelve a su sitio
	return ok, function()
		if connection then
			connection:Disconnect()
		end
		for _, item in ipairs(junk) do
			item:Destroy()
		end
		if set then
			set.model.Parent = nil
		end
		for _, screen in ipairs(hidden) do
			if screen.Parent then
				screen.Enabled = true
			end
		end
		camera.FieldOfView = oldFov
		camera.CFrame = oldCFrame
		camera.CameraType = oldType == Enum.CameraType.Scriptable and Enum.CameraType.Custom or oldType
	end
end

return HatchStage
