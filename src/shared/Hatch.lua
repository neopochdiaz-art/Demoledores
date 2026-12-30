--[[
	Hatch (cliente): la animación de abrir huevos (de 1 a 8 a la vez). Caen del cielo,
	se abren A TOQUES: cada toque es un golpe que los agrieta más y puede subir el color de
	la rareza; con el último revientan y sale la mascota girando. Si nadie toca, los golpes
	se dan solos. Las Legendarias, Míticas y Secretas tienen suspense y silueta.
	El premio ya lo ha decidido el servidor: los toques son solo la animación.
	De 1 a 3 huevos se abren en el escenario 3D (HatchStage). Esta versión, más corta y
	ligera, es para abrir muchos, en automático o en modo ligero.
	En modo automático va más rápida y sale el botón PARAR.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(script.Parent.Config)
local Pets = require(script.Parent.Pets)
local PetModels = require(script.Parent.PetModels)
local Ui = require(script.Parent.Ui)
local HatchStage = require(script.Parent.HatchStage)

local Hatch = {}
local player = Players.LocalPlayer

local gui = Ui.new("ScreenGui", nil, { Name = "DemoledoresHuevo", DisplayOrder = 15, IgnoreGuiInset = true, ResetOnSpawn = false, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
-- Abriendo huevos cuenta como cinemática (atributo Cine): se esconden la barra de abajo,
-- los botones y los avisos esperan a que acabe
local function setOpen(on: boolean)
	gui.Enabled = on
	if on and not player:GetAttribute("Cine") then
		player:SetAttribute("Cine", "huevo")
	elseif not on and player:GetAttribute("Cine") == "huevo" then
		player:SetAttribute("Cine", nil)
	end
end
-- El fondo ocupa toda la pantalla: cada toque es un golpe al huevo y, con la mascota ya
-- fuera, sirve para pasarla antes
local hurry = false
local taps, used = 0, 0 -- toques dados y toques que ya han sido un golpe
local shade = Ui.new("TextButton", gui, { Size = UDim2.fromScale(1.1, 1.1), Position = UDim2.fromScale(-0.05, -0.05), Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0 })
shade.MouseButton1Down:Connect(function() -- también vale para el dedo
	hurry = true
	taps += 1
end)
-- Todo lo demás va aquí dentro: es lo que tiembla
local stage = Ui.new("Frame", gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 })
local stopped = false
local stopButton = Ui.button(gui, "PARAR", Ui.Colors.red, { Size = UDim2.fromOffset(220, 60), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Visible = false, ZIndex = 8 }, function()
	stopped = true
end)
gui.Parent = player:WaitForChild("PlayerGui")

local hint = Ui.text(stage, "👆 ¡TOCA PARA ROMPERLO!", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.13), Size = UDim2.fromScale(0.6, 0.09), Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, Visible = false, ZIndex = 7 })
local hintScale = Ui.new("UIScale", hint)

-- Espera el siguiente golpe. Si no tocan, se da solo: el primero tarda un poco y los demás
-- van seguidos. Tocando muy deprisa se guarda un toque, no más: así se ve cada golpe
local idle = false
local function waitTap(auto: boolean?)
	local limit = auto and 0.3 or idle and 0.55 or 2.6
	local began = os.clock()
	while taps <= used and os.clock() - began < limit do
		hint.Visible = not auto and not idle and (used == 0 or os.clock() - began > 0.8)
		hintScale.Scale = 1 + math.abs(math.sin(os.clock() * 5)) * 0.1
		task.wait()
	end
	hint.Visible = false
	idle = taps <= used
	if not idle then
		used = math.max(used + 1, taps - 1)
	end
end

local busy = false
function Hatch.isBusy(): boolean
	return busy
end

-- Un círculo de luz suave detrás del huevo (varios círculos, uno encima de otro)
local function glow(parent: Instance, color: Color3)
	local holder = Ui.new("Frame", parent, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0 })
	local discs = {}
	for i = 1, 5 do
		local disc = Ui.new("Frame", holder, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.3 - i * 0.18, 1.3 - i * 0.18), BackgroundColor3 = color, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0 })
		Ui.new("UICorner", disc, { CornerRadius = UDim.new(0.5, 0) })
		discs[i] = disc
	end
	-- Cambia el color y la fuerza (0..1)
	return function(newColor: Color3, power: number, time: number)
		for _, disc in ipairs(discs) do
			TweenService:Create(disc, TweenInfo.new(time), { BackgroundColor3 = newColor, BackgroundTransparency = 1 - 0.16 * power }):Play()
		end
	end
end

-- Rayos de luz que giran detrás de una mascota rara
local function rays(parent: Instance, color: Color3, count: number, size: number)
	local holder = Ui.new("Frame", parent, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(size, size), BackgroundTransparency = 1, ZIndex = 0 })
	for i = 0, count - 1 do
		local ray = Ui.new("Frame", holder, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, i % 2 == 0 and 0.1 or 0.05), Rotation = i * 180 / count, BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 0 })
		Ui.new("UIGradient", ray, { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(1, 1) }) })
	end
	return holder
end

-- Aro que se abre desde el huevo, como una onda
local function shockwave(parent: Instance, color: Color3, size: number)
	local ring = Ui.new("Frame", parent, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.3, 0.3), BackgroundTransparency = 1, ZIndex = 1 })
	Ui.new("UICorner", ring, { CornerRadius = UDim.new(0.5, 0) })
	local stroke = Ui.new("UIStroke", ring, { Color = color, Thickness = 16 })
	local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(ring, info, { Size = UDim2.fromScale(size, size) }):Play()
	TweenService:Create(stroke, info, { Thickness = 0, Transparency = 1 }):Play()
	task.delay(0.7, ring.Destroy, ring)
end

-- Trozos de cáscara que salen volando. Devuelve la función que los mueve (dt)
local function shards(view: ViewportFrame, egg, count: number)
	local list = {}
	for k = 1, count do
		local part = Instance.new("Part")
		part.Anchored = true
		part.Material = Enum.Material.SmoothPlastic
		part.Color = k % 3 == 0 and egg.accent or egg.color
		part.Size = Vector3.new(0.35 + math.random() * 0.5, 0.35 + math.random() * 0.5, 0.12)
		local a = k / count * math.pi * 2
		local out = Vector3.new(math.cos(a), math.random() * 1.6 - 0.4, math.sin(a) * 0.6)
		part.CFrame = CFrame.lookAlong(out, out)
		part.Parent = view
		list[k] = { part = part, speed = out * (5 + math.random() * 4), turn = CFrame.Angles(math.random() * 0.4, math.random() * 0.4, math.random() * 0.4) }
	end
	return function(dt: number)
		for _, shard in ipairs(list) do
			shard.speed += Vector3.new(0, -16 * dt, 0)
			shard.part.CFrame = (shard.part.CFrame + shard.speed * dt) * shard.turn
		end
	end
end

-- Confeti: sale disparado desde el centro y luego cae
local function confetti(color: Color3, count: number)
	for k = 1, count do
		local bit = Ui.new("Frame", stage, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45),
			Size = UDim2.fromOffset(math.random(8, 14), math.random(14, 22)),
			Rotation = math.random(0, 360),
			BackgroundColor3 = k % 4 == 0 and Color3.new(1, 1, 1) or color:Lerp(Color3.fromHSV(math.random(), 0.7, 1), 0.5),
			BorderSizePixel = 0,
			ZIndex = 5,
		})
		local a = math.random() * math.pi * 2
		local x, y = 0.5 + math.cos(a) * (0.12 + math.random() * 0.4), 0.4 + math.sin(a) * (0.1 + math.random() * 0.3)
		local rise = 0.35 + math.random() * 0.25
		TweenService:Create(bit, TweenInfo.new(rise, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromScale(x, y), Rotation = bit.Rotation + math.random(-200, 200) }):Play()
		task.delay(rise, function()
			TweenService:Create(bit, TweenInfo.new(1.4 + math.random(), Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(x + (math.random() - 0.5) * 0.15, 1.1), Rotation = math.random(-720, 720) }):Play()
		end)
		task.delay(3.4, bit.Destroy, bit)
	end
end

-- La pantalla tiembla (solo la animación, no la cámara del juego)
local function quake(power: number, time: number)
	task.spawn(function()
		local start = os.clock()
		while os.clock() - start < time do
			local left = 1 - (os.clock() - start) / time
			stage.Position = UDim2.new(0.5, math.random(-10, 10) * power * left, 0.5, math.random(-10, 10) * power * left)
			RunService.RenderStepped:Wait()
		end
		stage.Position = UDim2.fromScale(0.5, 0.5)
	end)
end

-- Cartel gigante con la rareza: cae de golpe, como un sello
local function rarityBanner(best): TextLabel
	local banner = Ui.text(stage, "¡" .. string.upper(best.name) .. "!", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.1), Size = UDim2.fromScale(0.6, 0.13), Font = Ui.TITLE, TextColor3 = best.color, ZIndex = 6 })
	local stroke = banner:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Thickness = 5
	end
	local pop = Ui.new("UIScale", banner, { Scale = 2.4 })
	TweenService:Create(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	return banner
end

-- Deja ver lo que ha salido. Tocando la pantalla se pasa antes (pero siempre da tiempo a verlo)
local function waitSeen(time: number)
	local shownAt = os.clock()
	repeat
		if os.clock() - shownAt < 0.7 then
			hurry = false -- los toques que sobran de romper el huevo no se saltan la mascota
		end
		task.wait()
	until os.clock() - shownAt >= time or hurry
end

-- Foto en una vista más grande que su hueco: así los saltos y los trozos no salen cortados
local WIDE = 1.6
local function photo(view: ViewportFrame, model: Model): Model
	PetModels.Photo(view, model)
	local camera = view.CurrentCamera :: Camera
	camera.CFrame += (camera.CFrame.Position - model:GetBoundingBox().Position) * (WIDE - 1)
	return model
end

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)

-- results = lo que ha salido: { id, deleted = se ha borrado sola, new = es la primera vez }
-- (el servidor ya las ha guardado). auto = apertura automática. Devuelve si hay que seguir.
-- Cuanto más rara es la mejor mascota, más larga y espectacular es la apertura:
--   de Común a Épica, rápida · de Legendaria para arriba, con suspense y silueta
function Hatch.play(egg, results, auto: boolean?): boolean
	if busy then
		return false
	end
	busy = true
	stopped, hurry = false, false
	taps, used, idle = 0, 0, false
	player:SetAttribute("Ventana", "huevo") -- cierra las ventanas
	setOpen(true)
	stopButton.button.Visible = auto == true
	stopButton.set("PARAR")
	shade.BackgroundColor3 = BLACK
	local best = Pets.Rarities.Comun
	for _, result in ipairs(results) do
		local rarity = Pets.Rarities[Pets.Get(result.id).rarity]
		best = rarity.order > best.order and rarity or best
	end
	local epic = best.order >= 4 -- Legendaria, Mítica o Secreta
	local count = #results

	-- Escenario 3D: cuando se abren pocos con calma, o si en automático sale una muy rara
	if count <= 3 and not player:GetAttribute("Ligero") and (not auto or epic) then
		local items = {}
		for i, result in ipairs(results) do
			local cfg = Pets.Get(result.id)
			items[i] = { cfg = cfg, rarity = Pets.Rarities[cfg.rarity], result = result }
		end
		local banner = nil
		-- PARAR, a la esquina: en el centro de abajo tapaba la rareza y el nombre
		local button = stopButton.button
		button.AnchorPoint, button.Position = Vector2.new(1, 1), UDim2.new(1, -24, 1, -24)
		local called, ok, finish = pcall(HatchStage.play, egg, items, best, {
			root = stage,
			shade = shade,
			waitTap = function()
				waitTap(auto)
			end,
		})
		if ok then
			if best.order >= 3 then
				banner = rarityBanner(best)
			end
			if epic then
				confetti(best.color, best.order >= 5 and 70 or 45)
			end
			waitSeen(epic and 3 or 1.8)
		end
		hint.Visible = false
		if called then
			finish()
		end
		if banner then
			banner:Destroy()
		end
		button.AnchorPoint, button.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -24)
		if called and ok then
			busy = false
			local continue_ = auto == true and not stopped
			setOpen(continue_)
			return continue_
		end
		-- (si el escenario fallara, sigue con la versión corta: nunca se queda colgado)
	end

	shade.BackgroundTransparency = 1
	TweenService:Create(shade, TweenInfo.new(0.25), { BackgroundTransparency = 0.3 }):Play()
	local light = player:GetAttribute("Ligero") or count > 3 -- menos piezas en móviles flojos y al abrir 8

	-- 1) Los huevos caen del cielo y rebotan
	local columns = count <= 3 and count or math.ceil(count / 2)
	local size = count == 1 and 0.56 or count <= 3 and 0.42 or 0.29
	local slots = {}
	for i, result in ipairs(results) do
		local column, row = (i - 1) % columns + 1, math.ceil(i / columns)
		local inRow = row * columns <= count and columns or count - (row - 1) * columns
		local place = UDim2.fromScale(0.5 + (column - (inRow + 1) / 2) * (count <= 3 and 0.28 or 0.22), count <= 3 and 0.44 or 0.24 + (row - 1) * 0.41)
		local slot = Ui.new("Frame", stage, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = place - UDim2.fromScale(0, 0.9),
			Size = UDim2.fromScale(size, size),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			BackgroundTransparency = 1,
		})
		local shine = glow(slot, WHITE)
		local view = Ui.new("ViewportFrame", slot, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(WIDE, WIDE), BackgroundTransparency = 1, ZIndex = 2 })
		local cfg = Pets.Get(result.id)
		slots[i] = {
			slot = slot,
			view = view,
			model = photo(view, PetModels.BuildEgg(egg)),
			scale = Ui.new("UIScale", slot, { Scale = 1 }),
			shine = shine,
			cfg = cfg,
			rarity = Pets.Rarities[cfg.rarity],
		}
		TweenService:Create(slot, TweenInfo.new(auto and 0.25 or 0.55, auto and Enum.EasingStyle.Quad or Enum.EasingStyle.Bounce, Enum.EasingDirection.Out, 0, false, auto and 0 or (i - 1) * 0.05), { Position = place }):Play()
	end
	task.wait(auto and 0.27 or 0.6 + count * 0.05)

	-- 2) Tiemblan cada vez más y se agrietan, un golpe por toque. La luz de las grietas va dando pistas:
	-- blanca, luego azul si es Rara o mejor, y al final su color de verdad
	local function shake(i: number, steps: number, power: number)
		for step = 1, steps do
			for _, s in ipairs(slots) do
				local side = step % 2 == 0 and 1 or -1
				s.model:PivotTo(CFrame.Angles(0, math.rad(-24) + side * power * 0.004, math.rad(side * power * (1 - step / (steps + 1)))))
				s.scale.Scale = 1 + i * 0.05 + step * 0.006
			end
			task.wait(0.03)
		end
	end
	for i = auto and not epic and 3 or 1, 3 do
		if not auto then
			waitTap()
		end
		Ui.sound(Config.Sounds.Hit, 0.5, 0.8 + i * 0.2)
		for _, s in ipairs(slots) do
			local tease = i == 1 and WHITE or i == 2 and (s.rarity.order >= 2 and Pets.Rarities.Raro.color or WHITE) or s.rarity.color
			PetModels.Crack(s.model, i, tease)
			if i >= 2 and not light then
				PetModels.Crack(s.model, i + 2, tease)
			end
			s.shine(tease, i / 3, 0.2)
		end
		if i > 1 then
			Ui.sound(Config.Sounds.Glass, 0.25, 1.5 + i * 0.1)
		end
		shake(i, auto and 8 or 5, 4 + i * 5) -- a toques, más corto: el siguiente golpe no espera
		if auto then
			task.wait(0.2 - i * 0.05)
		end
	end
	if not auto then
		waitTap() -- el último golpe
	end

	-- 3) Suspense: todo se oscurece, late y se llena de rayos
	if epic then
		TweenService:Create(shade, TweenInfo.new(0.5), { BackgroundTransparency = 0.08 }):Play()
		for _, s in ipairs(slots) do
			if s.rarity.order >= 4 then
				s.rays = rays(s.slot, s.rarity.color, light and 5 or 8, 1.7)
				local grow = Ui.new("UIScale", s.rays, { Scale = 0.1 })
				TweenService:Create(grow, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1 }):Play()
			end
		end
		for beat = 1, best.order >= 5 and 4 or 3 do
			Ui.sound(Config.Sounds.Hit, 0.8, 0.45 + beat * 0.08)
			quake(0.25 * beat, 0.2)
			shake(3 + beat, 7, 10 + beat * 4)
			task.wait(0.26 - beat * 0.05)
		end
	end

	-- 4) ¡CRAC! El huevo se hincha y revienta
	for _, s in ipairs(slots) do
		TweenService:Create(s.scale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.4 }):Play()
	end
	task.wait(0.12)
	shade.BackgroundColor3 = best.color:Lerp(WHITE, 0.4)
	shade.BackgroundTransparency = epic and 0 or 0.2
	-- Las raras dejan la pantalla teñida de su color
	local tint = best.order >= 3 and best.color:Lerp(BLACK, 0.6) or BLACK
	TweenService:Create(shade, TweenInfo.new(epic and 0.9 or 0.45), { BackgroundTransparency = epic and 0.15 or 0.3, BackgroundColor3 = tint }):Play()
	Ui.sound(Config.Sounds.Break, 0.6, 1.3)
	if epic then
		Ui.sound(Config.Sounds.Explosion, 0.35, 1.1)
		quake(1.6, 0.5)
	elseif best.order == 3 then
		quake(0.7, 0.3)
	end
	for _, s in ipairs(slots) do
		s.model = photo(s.view, PetModels.BuildPet(s.cfg))
		s.rig = PetModels.Rig(s.model)
		s.home = s.model:GetPivot().Position
		s.shards = shards(s.view, egg, light and 6 or 14)
		s.shine(s.rarity.color, s.rarity.order >= 3 and 1 or 0.4, 0.3)
		shockwave(s.slot, s.rarity.color:Lerp(WHITE, 0.3), s.rarity.order >= 4 and 2.4 or 1.5)
		if s.rarity.order == 3 then
			s.rays = rays(s.slot, s.rarity.color, 6, 1.25)
		end
		if s.rarity.order >= 4 then
			s.view.ImageColor3 = BLACK -- primero, solo la silueta
		end
		s.scale.Scale = 0.2
		TweenService:Create(s.scale, TweenInfo.new(auto and not epic and 0.25 or 0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.05 }):Play()
	end

	-- La mascota sale girando y, al frenar, se queda moviéndose como cuando te sigue
	local start = os.clock()
	local spinTime = epic and 1.1 or 0.6
	local spin = RunService.RenderStepped:Connect(function(dt: number)
		local t = os.clock() - start
		local k = math.clamp(t / spinTime, 0, 1)
		local turn = (1 - k) ^ 3 * math.pi * (epic and 6 or 2)
		-- Un salto al salir y luego saltitos de alegría
		local jump = k < 1 and math.sin(k * math.pi) * 0.7 or math.abs(math.sin((t - spinTime) * 5)) * 0.18
		for _, s in ipairs(slots) do
			local cf = CFrame.new(s.home + Vector3.new(0, jump, 0)) * CFrame.Angles(0, math.rad(-24) + turn + math.sin(t * 2.2) * 0.45 * k, 0)
			PetModels.AnimatePhoto(s.rig, cf, t, 0.35)
			if t < 1.2 then
				s.shards(dt)
			end
			if s.rays then
				s.rays.Rotation = t * 40
			end
		end
	end)

	-- 5) Se descubre quién es
	if epic then
		task.wait(0.75)
		Ui.sound(Config.Sounds.Win, 0.9, 1)
		if best.order >= 5 then
			Ui.sound(Config.Sounds.LevelUp, 0.8, 1)
		end
		for _, s in ipairs(slots) do
			TweenService:Create(s.view, TweenInfo.new(0.25), { ImageColor3 = WHITE }):Play()
			if s.rarity.order >= 4 then
				shockwave(s.slot, WHITE, 2.8)
			end
		end
		confetti(best.color, light and 24 or best.order >= 5 and 70 or 45)
	end
	Ui.sound(Config.Sounds.Sparkle, auto and not epic and 0.5 or 1, 1)
	local banner
	if best.order >= 3 then
		banner = rarityBanner(best)
	end
	for i, s in ipairs(slots) do
		local result = results[i]
		Ui.text(s.slot, s.cfg.name, { Size = UDim2.fromScale(0.98, 0.12), Position = UDim2.fromScale(0.01, 1), Font = Ui.TITLE, TextColor3 = s.rarity.color, ZIndex = 3 })
		local info = Ui.text(s.slot, s.rarity.name .. "  ·  +" .. math.floor(s.cfg.bonus * 100 + 0.5) .. " %", { Size = UDim2.fromScale(1, 0.085), Position = UDim2.fromScale(0, 1.13), ZIndex = 3 })
		if result.deleted then
			info.Text = "Borrada"
			info.TextColor3 = Color3.fromRGB(255, 130, 130)
			s.view.ImageTransparency = 0.45
		end
		if result.new then
			local new = Ui.text(s.slot, "¡NUEVA!", { Size = UDim2.fromScale(0.6, 0.14), Position = UDim2.fromScale(0.56, 0), Rotation = 12, Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, ZIndex = 4 })
			new:FindFirstChildOfClass("UIStroke").Thickness = 3
		end
	end
	waitSeen(epic and 3 or auto and 1 or 2)
	spin:Disconnect()
	if banner then
		banner:Destroy()
	end
	for _, s in ipairs(slots) do
		s.slot:Destroy()
	end
	busy = false
	local continue_ = auto == true and not stopped
	setOpen(continue_) -- en automático sigue abierta hasta el siguiente huevo
	return continue_
end

-- Cierra la pantalla (cuando se acaban los huevos en automático)
function Hatch.hide()
	if not busy then
		setOpen(false)
	end
end

return Hatch