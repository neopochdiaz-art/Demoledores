--[[
	Effects: todo lo que hace que demoler se SIENTA bien.
	- Polvo, chispas y trozos al golpear
	- Sonidos de golpe, cristal, escombros y explosión
	- Temblor de cámara (más fuerte cuanto más cerca estás)
	- Combos y dinero flotando
	- Celebración con confeti al completar un contrato

	El servidor manda los eventos por Remotes.Effects; aquí solo se dibujan.
]]

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Pets = require(ReplicatedStorage.Shared:WaitForChild("Pets"))
local PetModels = require(ReplicatedStorage.Shared:WaitForChild("PetModels"))
local Ui = require(ReplicatedStorage.Shared:WaitForChild("Ui"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
-- Móvil: el centro de la pantalla se queda libre para jugar. Los carteles van en una tira
-- pequeña arriba (la misma de los avisos de Hud), de uno en uno
local isTouch = Ui.isTouch

local YELLOW = Color3.fromRGB(255, 200, 40)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

------------------------------------------------------------------
-- Utilidades
------------------------------------------------------------------

-- Un punto invisible en el mundo donde poner partículas y sonidos
local function anchorAt(position: Vector3, lifetime: number)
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

local function burst(parent: Instance, props, count: number)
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
local function inMyArea(position: Vector3): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	return plotAt(position) == plotAt(root.Position)
end

local function playSound(parent: Instance, soundId: string, volume: number, speed: number?)
	if parent:IsA("BasePart") and not inMyArea(parent.Position) then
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

local function dust(attachment: Attachment, size: number, count: number)
	burst(attachment, {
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

local function chunks(attachment: Attachment, color: Color3, count: number)
	burst(attachment, {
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
-- Temblor de cámara
------------------------------------------------------------------

local shake = 0

local function addShake(amount: number, position: Vector3?)
	if position and not inMyArea(position) then
		return
	end
	if position then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			local distance = (root.Position - position).Magnitude
			amount *= math.clamp(1 - distance / 90, 0, 1)
		end
	end
	shake = math.min(2.5, math.max(shake, amount))
end

RunService.RenderStepped:Connect(function(dt)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	if shake > 0.01 then
		humanoid.CameraOffset = Vector3.new(
			(math.random() - 0.5) * shake,
			(math.random() - 0.5) * shake,
			(math.random() - 0.5) * shake
		)
		shake *= math.exp(-dt * 8)
	elseif humanoid.CameraOffset ~= Vector3.zero then
		shake = 0
		humanoid.CameraOffset = Vector3.zero
	end
end)

------------------------------------------------------------------
-- Interfaz de combos, dinero flotante y celebración
------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresEfectos"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function makeLabel(props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.LuckiestGuy
	l.TextScaled = true
	l.TextColor3 = YELLOW
	l.TextStrokeTransparency = 0
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = gui
	return l
end

-- En pantallas pequeñas (móvil) los carteles grandes se encogen
local function fit(): number
	local camera = workspace.CurrentCamera
	return camera and math.clamp(camera.ViewportSize.Y / 620, 0.6, 1) or 1
end

-- Dónde va la tira de arriba en el móvil (px): centro, ancho y altura. La mide Hud
local function band(): (number, number, number)
	local place = player:GetAttribute("AvisosPx")
	if typeof(place) == "Vector3" then
		return place.X, place.Y, place.Z
	end
	local size = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800, 360)
	return size.X / 2, math.min(320, size.X * 0.4), size.Y * 0.15
end

local comboLabel = makeLabel({
	Size = UDim2.fromOffset(260, 60),
	Position = UDim2.new(0.5, 0, 0.72, 0),
	Visible = false,
	Rotation = -4,
})
local comboScale = Instance.new("UIScale")
comboScale.Parent = comboLabel
local comboToken = 0

-- Móvil: si llega un aviso (Hud) mientras se ve el combo, el combo se quita: van en el mismo sitio
if isTouch then
	player:GetAttributeChangedSignal("Aviso"):Connect(function()
		if player:GetAttribute("Aviso") and comboLabel.Visible then
			comboLabel.Visible = false
			player:SetAttribute("ComboVisible", nil)
		end
	end)
end

local MULTIPLIER_COLORS = {
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(255, 220, 60),
	Color3.fromRGB(255, 150, 40),
	Color3.fromRGB(255, 70, 50),
	Color3.fromRGB(220, 80, 255),
}

local function showCombo(count: number, multiplier: number, money: number)
	-- Con los ojos cerrados también se nota: cuanto más combo, más agudo
	playSound(game:GetService("SoundService"), Config.Sounds.Sparkle, 0.35, math.min(1.6, 0.9 + multiplier * 0.1))
	-- Dinero flotando hacia arriba (en el móvil no: ya sale junto al contador)
	if not isTouch then
		local float = makeLabel({
			Size = UDim2.fromOffset(160, 40),
			Position = UDim2.new(0.5 + (math.random() - 0.5) * 0.12, 0, 0.62, 0),
			Text = "+" .. Config.FormatMoney(money) .. " $",
			TextColor3 = Color3.fromRGB(120, 255, 120),
		})
		TweenService:Create(float, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = float.Position - UDim2.fromScale(0, 0.12),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		Debris:AddItem(float, 1.1)
	end

	if count < (isTouch and 5 or 3) then
		return
	end
	if isTouch then
		if player:GetAttribute("Aviso") or player:GetAttribute("Cartel") then
			comboLabel.Visible = false
			player:SetAttribute("ComboVisible", nil)
			return
		end
		player:SetAttribute("ComboVisible", true) -- Hud esconde el objetivo: es el mismo sitio
		local x, _, y = band()
		comboLabel.Position = UDim2.fromOffset(x, y + 14)
	end
	comboLabel.Text = "COMBO " .. count .. (multiplier > 1 and ("  x" .. multiplier) or "")
	comboLabel.TextColor3 = MULTIPLIER_COLORS[math.clamp(multiplier, 1, #MULTIPLIER_COLORS)]
	comboLabel.Visible = true
	-- En el móvil, más pequeño: no tapa al personaje ni al edificio
	local size = fit() * (isTouch and 0.7 or 1)
	comboScale.Scale = 1.4 * size
	TweenService:Create(comboScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = size,
	}):Play()
	comboToken += 1
	local myToken = comboToken
	task.delay(Config.Combo.Window, function()
		if comboToken == myToken then
			comboLabel.Visible = false
			player:SetAttribute("ComboVisible", nil)
		end
	end)
end

-- Monedas que vuelan desde el último bloque roto hasta el contador de dinero
local lastHit: Vector3? = nil

local function flyCoins(multiplier: number)
	local target = player.PlayerGui:FindFirstChild("Dinero", true)
	if not lastHit or not target then
		return
	end
	local point, visible = workspace.CurrentCamera:WorldToScreenPoint(lastHit)
	if not visible then
		return
	end
	local finish = UDim2.fromOffset(target.AbsolutePosition.X + 18, target.AbsolutePosition.Y + target.AbsoluteSize.Y / 2)
	for i = 1, player:GetAttribute("Ligero") and 2 or isTouch and 3 or math.clamp(multiplier + 2, 3, 8) do
		local coin = Instance.new("Frame")
		coin.AnchorPoint = Vector2.new(0.5, 0.5)
		coin.Size = UDim2.fromOffset(24, 24)
		coin.Position = UDim2.fromOffset(point.X, point.Y)
		coin.BackgroundColor3 = Color3.fromRGB(255, 205, 50)
		coin.ZIndex = 5
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = coin
		local edge = Instance.new("UIStroke")
		edge.Thickness = 2
		edge.Color = Color3.fromRGB(190, 120, 20)
		edge.Parent = coin
		local symbol = Instance.new("TextLabel")
		symbol.BackgroundTransparency = 1
		symbol.Size = UDim2.fromScale(1, 1)
		symbol.Font = Enum.Font.LuckiestGuy
		symbol.TextSize = 18
		symbol.TextColor3 = Color3.fromRGB(150, 90, 10)
		symbol.Text = "$"
		symbol.ZIndex = 6
		symbol.Parent = coin
		coin.Parent = gui
		-- Primero saltan hacia fuera y luego van al contador
		TweenService:Create(coin, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(point.X + math.random(-80, 80), point.Y + math.random(-70, 30)),
		}):Play()
		task.delay(0.22 + i * 0.03, function()
			TweenService:Create(coin, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = finish,
				Size = UDim2.fromOffset(14, 14),
			}):Play()
		end)
		Debris:AddItem(coin, 0.62 + i * 0.03)
	end
end

-- Por encima de las ventanas: destellos, confeti y el mazo nuevo
local partyGui = Instance.new("ScreenGui")
partyGui.Name = "DemoledoresFiesta"
partyGui.ResetOnSpawn = false
partyGui.ScreenInsets = Enum.ScreenInsets.None
partyGui.DisplayOrder = 50
partyGui.Parent = player.PlayerGui

local function flash(color: Color3, strength: number)
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1 - strength
	f.Parent = partyGui
	TweenService:Create(f, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	Debris:AddItem(f, 0.6)
end

local CONFETTI = {
	Color3.fromRGB(255, 80, 80),
	Color3.fromRGB(255, 205, 60),
	Color3.fromRGB(80, 200, 255),
	Color3.fromRGB(130, 235, 110),
	Color3.fromRGB(200, 120, 255),
}
local function confetti(count: number)
	for i = 1, player:GetAttribute("Ligero") and math.ceil(count / 3) or count do
		local piece = Instance.new("Frame")
		piece.BorderSizePixel = 0
		piece.BackgroundColor3 = CONFETTI[i % #CONFETTI + 1]
		piece.Size = UDim2.fromOffset(math.random(7, 12), math.random(10, 18))
		local x = math.random()
		piece.Position = UDim2.fromScale(x, -0.05 - math.random() * 0.25)
		piece.Rotation = math.random(0, 360)
		piece.Parent = partyGui
		local time = 1.6 + math.random() * 1.2
		TweenService:Create(piece, TweenInfo.new(time, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
			Position = UDim2.fromScale(x + (math.random() - 0.5) * 0.25, 1.1),
			Rotation = piece.Rotation + math.random(-540, 540),
		}):Play()
		Debris:AddItem(piece, time)
	end
end

-- Premio en grande, girando, con su nombre: un mazo recién comprado o una mascota fusionada
local prizeShow: Frame? = nil
local function showPrize(heading: string, prizeName: string, color: Color3, model: Model?, isPet: boolean?)
	if prizeShow then
		prizeShow:Destroy()
	end
	local size = fit()
	local holder = Instance.new("Frame")
	prizeShow = holder
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.54) -- debajo del aviso de compra
	holder.Size = UDim2.fromOffset(340, 340)
	holder.BackgroundTransparency = 1
	holder.Parent = partyGui
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = holder

	local glow = Instance.new("Frame")
	glow.Size = UDim2.fromScale(1, 1)
	glow.BackgroundColor3 = color
	glow.BackgroundTransparency = 0.15
	glow.Parent = holder
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = glow
	local edge = Instance.new("UIStroke")
	edge.Thickness = 6
	edge.Color = YELLOW
	edge.Parent = glow

	local view = Instance.new("ViewportFrame")
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(180, 180, 190)
	view.LightColor = Color3.fromRGB(255, 245, 230)
	view.LightDirection = Vector3.new(-1, -1, -0.6)
	view.Parent = holder
	if model and isPet then
		PetModels.Photo(view, model)
	elseif model then
		model:PivotTo(CFrame.new())
		model.Parent = view
		local center, bounds = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 40
		camera.CFrame = CFrame.lookAt(center.Position + Vector3.new(0, 0.6, bounds.Magnitude * 1.6), center.Position)
		camera.Parent = view
		view.CurrentCamera = camera
	end
	local title = makeLabel({ Size = UDim2.fromOffset(420, 56), Position = UDim2.fromScale(0.5, 0.02), Text = heading, Rotation = -4 })
	title.Parent = holder
	local name = makeLabel({ Size = UDim2.fromOffset(380, 44), Position = UDim2.fromScale(0.5, 0.97), Text = prizeName, TextColor3 = Color3.new(1, 1, 1) })
	name.Parent = holder

	flash(YELLOW, 0.3)
	confetti(60)
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = size }):Play()
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if not holder.Parent or t > 2 then
			connection:Disconnect()
			return
		end
		if model then
			model:PivotTo(isPet and CFrame.Angles(0, math.rad(-24) + t * 3.6, 0) or CFrame.Angles(0, t * 5, math.rad(-25)))
		end
	end)
	task.delay(1.6, function()
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
	end)
	Debris:AddItem(holder, 1.9)
end
local function newHammer(cfg)
	local previews = ReplicatedStorage:FindFirstChild("MazosVista")
	local source = previews and previews:FindFirstChild(cfg.id)
	showPrize("¡MAZO NUEVO!", cfg.name, cfg.rebirths > 0 and Color3.fromRGB(110, 60, 190) or Color3.fromRGB(38, 44, 70), source and source:Clone())
end

-- Los carteles grandes salen de uno en uno, para que no se pisen
local bannerFreeAt = 0

-- Móvil: un cartel pequeño en la tira de arriba. Si en 6 s no le toca, ya no sale
local function strip(text: string, color: Color3)
	task.spawn(function()
		local limit = os.clock() + 6
		while os.clock() < bannerFreeAt or player:GetAttribute("Aviso") do
			if os.clock() > limit then
				return
			end
			task.wait(0.15)
		end
		bannerFreeAt = os.clock() + 2
		player:SetAttribute("Cartel", true) -- los avisos de Hud esperan
		comboLabel.Visible = false
		local x, width, y = band()
		local label = makeLabel({ Size = UDim2.fromOffset(width, 40 * fit()), Position = UDim2.fromOffset(x, y + 14), Text = text, TextColor3 = color })
		TweenService:Create(label, TweenInfo.new(0.3, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 1.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		Debris:AddItem(label, 2)
		task.wait(2)
		if os.clock() >= bannerFreeAt - 0.05 then
			player:SetAttribute("Cartel", nil)
		end
	end)
end

-- far = no estás en la obra (los obreros la han acabado solos)
local function celebrate(center: Vector3, name: string, reward: number, far: boolean)
	bannerFreeAt = os.clock() + 3
	-- Gran nube de polvo y confeti
	local p, attachment = anchorAt(center + Vector3.new(0, 6, 0), 6)
	dust(attachment, 4, 60)
	flash(Color3.new(1, 1, 1), 0.45)
	-- Estallidos por todo el edificio, uno detrás de otro
	task.spawn(function()
		for i = 1, 7 do
			local angle = i * 2.4
			local at = center + Vector3.new(math.cos(angle) * 9, 2 + i * 2.2, math.sin(angle) * 9)
			local boom, spot = anchorAt(at, 4)
			dust(spot, 3.5, 18)
			chunks(spot, i % 2 == 0 and Color3.fromRGB(150, 110, 90) or Color3.fromRGB(190, 185, 175), 24)
			playSound(boom, Config.Sounds.Break, 0.9, 0.7 + math.random() * 0.2)
			addShake(1.4, center)
			task.wait(0.16)
		end
		-- Y una ola de polvo a ras de suelo
		local _, ground = anchorAt(center + Vector3.new(0, 1, 0), 5)
		burst(ground, {
			Texture = SMOKE,
			Color = ColorSequence.new(Color3.fromRGB(205, 190, 170)),
			Size = NumberSequence.new(5, 12),
			Transparency = NumberSequence.new(0.35, 1),
			Lifetime = NumberRange.new(1.6, 2.4),
			Speed = NumberRange.new(28, 40),
			EmissionDirection = Enum.NormalId.Right,
			SpreadAngle = Vector2.new(0, 180),
			Drag = 1.5,
			Rotation = NumberRange.new(0, 360),
		}, 50)
	end)
	local _, high = anchorAt(center + Vector3.new(0, 30, 0), 6)
	burst(high, {
		Texture = SPARK,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 220, 60)),
			ColorSequenceKeypoint.new(0.66, Color3.fromRGB(80, 200, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 255, 120)),
		}),
		Size = NumberSequence.new(0.8),
		Lifetime = NumberRange.new(2, 3.5),
		Speed = NumberRange.new(20, 40),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -25, 0),
		Drag = 1,
		RotSpeed = NumberRange.new(-200, 200),
	}, 160)
	playSound(p, Config.Sounds.Debris, 1.5, 0.8)
	playSound(p, Config.Sounds.Win, 0.9, 1)
	addShake(2, center)

	-- Cartel gigante. En el móvil, más pequeño y encima de la barra de herramientas; y si
	-- estás lejos (sin cinemática), en la tira de arriba
	if isTouch and far then
		bannerFreeAt = os.clock()
		strip("¡DEMOLIDO! +" .. Config.FormatMoney(reward) .. " $", YELLOW)
		return
	end
	local size = fit() * (isTouch and 0.65 or 1)
	local height = isTouch and 0.58 or size < 1 and 0.54 or 0.4
	-- En el móvil, en medio del hueco entre los botones de la izquierda y los de la derecha
	-- (en medio de la pantalla, la "¡" pisaba los botones de la izquierda)
	local across = isTouch and UDim.new(0, (band())) or UDim.new(0.5, 0)
	local banner = makeLabel({
		Size = UDim2.fromOffset(600, 110),
		Position = UDim2.new(across, UDim.new(height, 0)),
		Text = "¡DEMOLIDO!",
		Rotation = -6,
	})
	local sub = makeLabel({
		Size = UDim2.fromOffset(500 * size, 40 * size),
		Position = UDim2.new(across, UDim.new(height, 75 * size)),
		Text = name .. " · +" .. Config.FormatMoney(reward) .. " $",
		TextColor3 = Color3.new(1, 1, 1),
	})
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = banner
	TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = size }):Play()
	task.delay(2.5, function()
		for _, l in ipairs({ banner, sub }) do
			TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		Debris:AddItem(banner, 0.6)
		Debris:AddItem(sub, 0.6)
	end)
end

------------------------------------------------------------------
-- Cinemáticas: la cámara se mueve sola un momento, con franjas negras de cine
------------------------------------------------------------------

local cinemaGui = Instance.new("ScreenGui")
cinemaGui.Name = "DemoledoresCine"
cinemaGui.ScreenInsets = Enum.ScreenInsets.None -- de borde a borde, también en móviles con muesca
local HIDDEN_IN_CINEMA = { "DemoledoresProgreso", "DemoledoresMenu" }
cinemaGui.DisplayOrder = -1 -- por detrás de la interfaz, para no taparla
cinemaGui.ResetOnSpawn = false
cinemaGui.Parent = player:WaitForChild("PlayerGui")

local bars = {}
for i, anchor in ipairs({ 0, 1 }) do
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BorderSizePixel = 0
	f.AnchorPoint = Vector2.new(0, anchor)
	f.Position = UDim2.fromScale(0, anchor)
	f.Size = UDim2.fromScale(1, 0)
	f.Parent = cinemaGui
	bars[i] = f
end
local cinemaTitle = makeLabel({
	Size = UDim2.fromOffset(700, 80),
	Position = UDim2.fromScale(0.5, 0.82),
	Text = "",
	Visible = false,
})
cinemaTitle.Parent = cinemaGui
local cinemaSub = makeLabel({
	Size = UDim2.fromOffset(600, 36),
	Position = UDim2.new(0.5, 0, 0.82, 55),
	Text = "",
	TextColor3 = Color3.new(1, 1, 1),
	Visible = false,
})
cinemaSub.Parent = cinemaGui

-- Botón para saltarse la cinemática de la tienda
local skipButton = Ui.button(cinemaGui, "SALTAR", Ui.Colors.red, { Size = UDim2.fromOffset(128, 48), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.97, 0.5), Visible = false }).button

local function caption(title: string, subtitle: string?)
	local size = fit()
	cinemaTitle.Size = UDim2.fromOffset(700 * size, 80 * size)
	cinemaSub.Size = UDim2.fromOffset(600 * size, 36 * size)
	cinemaSub.Position = UDim2.new(0.5, 0, 0.82, 55 * size)
	cinemaTitle.Text = title
	cinemaSub.Text = subtitle or ""
	for _, l in ipairs({ cinemaTitle, cinemaSub }) do
		l.Visible = true
		l.TextTransparency = 1
		TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	end
end

local cinemaToken = 0
local cinemaSkip = false

-- Mueve la cámara siguiendo path(t) (t de 0 a 1) durante duration segundos.
-- path recibe el tiempo suavizado y, detrás, el tiempo tal cual.
local function playCinematic(duration: number, path: (number, number) -> CFrame, title: string?, subtitle: string?)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	cinemaToken += 1
	local myToken = cinemaToken
	cinemaSkip = false
	camera.CameraType = Enum.CameraType.Scriptable
	player:SetAttribute("Cine", true) -- Hud esconde sus botones
	GuiService.TouchControlsEnabled = false -- en el móvil, sin joystick encima del título
	-- Sin la barra de stamina ni los botones, para que no pisen el título
	for _, name in ipairs(HIDDEN_IN_CINEMA) do
		local hidden = player.PlayerGui:FindFirstChild(name)
		if hidden then
			hidden.Enabled = false
		end
	end
	for _, b in ipairs(bars) do
		TweenService:Create(b, TweenInfo.new(0.4), { Size = UDim2.fromScale(1, 0.1) }):Play()
	end
	if title then
		caption(title, subtitle)
	else
		cinemaTitle.Visible = false
		cinemaSub.Visible = false
	end
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if cinemaToken ~= myToken then
			connection:Disconnect()
			return
		end
		local t = cinemaSkip and 1 or math.clamp((os.clock() - start) / duration, 0, 1)
		-- Suavizado: arranca y frena despacio
		local eased = t * t * (3 - 2 * t)
		camera.CFrame = path(eased, t)
		-- Con la calidad gráfica baja solo se dibuja lo que está cerca del Focus
		camera.Focus = camera.CFrame * CFrame.new(0, 0, -30)
		if t >= 1 then
			connection:Disconnect()
			camera.CameraType = Enum.CameraType.Custom
			-- Si ha reaparecido a mitad, la cámara seguía mirando al personaje viejo
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				camera.CameraSubject = humanoid
			end
			for _, name in ipairs(HIDDEN_IN_CINEMA) do
				local hidden = player.PlayerGui:FindFirstChild(name)
				if hidden then
					hidden.Enabled = true
				end
			end
			player:SetAttribute("Cine", nil)
			GuiService.TouchControlsEnabled = true
			cinemaTitle.Visible = false
			cinemaSub.Visible = false
			for _, b in ipairs(bars) do
				TweenService:Create(b, TweenInfo.new(0.4), { Size = UDim2.fromScale(1, 0) }):Play()
			end
		end
	end)
end

-- Al derrumbarse: la cámara gira alrededor del edificio que se cae
local function collapseCinematic(center: Vector3)
	local startAngle = math.random() * math.pi * 2
	playCinematic(4, function(t)
		local angle = startAngle + t * math.rad(120)
		local radius = 58 - t * 12
		-- Desde arriba: más abajo, los árboles tapan el derrumbe
		local eye = center + Vector3.new(math.cos(angle) * radius, 44 - t * 8, math.sin(angle) * radius)
		return CFrame.lookAt(eye, center + Vector3.new(0, 8, 0))
	end) -- sin título: ya sale el cartel "¡DEMOLIDO!"
end

local function shopOpen(): boolean
	local egg = player.PlayerGui:FindFirstChild("DemoledoresHuevo") -- abriendo huevos
	return Ui.windowOpen() or egg ~= nil and egg.Enabled
end

-- ¿Estás en tu obra? Los obreros la terminan solos: si estás de compras, la cámara no se va
local function nearPlot(center: Vector3): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and ((root.Position - center) * Vector3.new(1, 0, 1)).Magnitude < 60
end

-- La primera vez que entras en la tienda: lo justo para comprar tu primer mazo, y a jugar.
-- (Explosivos, obreros y el piso de rebirth tienen su cartel, y del piso se avisa al abrirse.)
-- Cada plano: de dónde a dónde va la cámara, qué mira, título y explicación
-- (posiciones desde el centro de la tienda; la puerta está en -X)
local SHOP_STEP = 2.8
local SHOP_TOUR = {
	{ Vector3.new(-27, 20, 16), Vector3.new(-24, 16, -14), Vector3.new(14, 12, 0), "¡LA TIENDA!", "Aquí compras mazos más fuertes" },
	{ Vector3.new(-6, 10, -12), Vector3.new(0, 9, -15), Vector3.new(-6, 7, -32), "MAZOS", "Cuanto mejor es el mazo, más rápido demueles" },
	{ Vector3.new(-17, 7.4, -20), Vector3.new(-18, 6.6, -22), Vector3.new(-25, 4.4, -28.5), "EL CATÁLOGO DE PACO", "Habla con Paco para ver y comprar los " .. #Config.Hammers .. " mazos" },
}

local function shopTour()
	-- Si hay otra cinemática o la bienvenida, espera a que acabe
	local limit = os.clock() + 20
	while player:GetAttribute("Cine") or workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable do
		if os.clock() > limit then
			return
		end
		task.wait(0.2)
	end
	player:SetAttribute("Ventana", "cine") -- cierra las ventanas abiertas
	local controls
	pcall(function()
		controls = require(player.PlayerScripts.PlayerModule):GetControls()
		controls:Disable()
	end)
	ProximityPromptService.Enabled = false
	skipButton.Visible = true
	local center = Config.Shop.Position
	local shown = 0
	playCinematic(SHOP_STEP * #SHOP_TOUR, function(_, t)
		local at = math.min(t * #SHOP_TOUR, #SHOP_TOUR - 0.001)
		local i = math.floor(at) + 1
		local shot = SHOP_TOUR[i]
		if i ~= shown then
			shown = i
			caption(shot[4], shot[5])
		end
		-- Tu personaje no sale: taparía la cámara
		for _, item in ipairs(player.Character and player.Character:GetDescendants() or {}) do
			if item:IsA("BasePart") then
				item.LocalTransparencyModifier = 1
			end
		end
		return CFrame.lookAt(center + shot[1]:Lerp(shot[2], at % 1), center + shot[3])
	end)
	player:SetAttribute("Cine", "tienda") -- Hud esconde también el dinero y el contrato
	local myToken = cinemaToken
	while player:GetAttribute("Cine") and cinemaToken == myToken do
		task.wait(0.1)
	end
	for _, item in ipairs(player.Character and player.Character:GetDescendants() or {}) do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 0
		end
	end
	skipButton.Visible = false
	ProximityPromptService.Enabled = true
	if controls then
		controls:Enable()
	end
end
skipButton.Activated:Connect(function()
	cinemaSkip = true
end)
-- Nuevo contrato: la cámara baja desde el cielo hasta el edificio nuevo
local function newContractCinematic(center: Vector3, name: string, reward: number, height: number, rebirths: number?)
	playSound(game:GetService("SoundService"), Config.Sounds.LevelUp, 0.45, 1.15)
	local theme = Config.RebirthTheme(rebirths or 0)
	local style = theme and Config.RebirthStars(rebirths) .. " ESTILO " .. theme.name .. "  ·  " or ""
	playCinematic(3.5, function(t)
		-- Empieza lejos y alto, y acaba de frente, cerca y a media altura
		local angle = math.rad(35) * t
		local radius = 100 - t * 45
		local eyeHeight = height + 60 - t * (height * 0.5 + 50)
		local eye = center + Vector3.new(math.sin(angle) * radius, eyeHeight, math.cos(angle) * radius)
		return CFrame.lookAt(eye, center + Vector3.new(0, height * 0.45, 0))
	end, "NUEVO CONTRATO: " .. string.upper(name), style .. "Recompensa: " .. Config.FormatMoney(reward) .. " $")
end

-- Número de daño que salta del punto del golpe (solo los tuyos)
local function damageNumber(position: Vector3, damage: number, broke: boolean, crit: boolean?)
	if isTouch and not broke and not crit then
		return -- en el móvil, solo los golpes que rompen algo
	end
	local size = isTouch and 0.6 or 1
	local point, visible = workspace.CurrentCamera:WorldToScreenPoint(position)
	if not visible then
		return
	end
	local start = UDim2.fromOffset(point.X + math.random(-40, 40) * size, point.Y - 20)
	local l = makeLabel({
		Size = crit and UDim2.fromOffset(190, 84) or broke and UDim2.fromOffset(120, 54) or UDim2.fromOffset(90, 38),
		Position = start,
		Rotation = math.random(-10, 10),
		TextColor3 = crit and YELLOW or broke and Color3.fromRGB(255, 120, 50) or Color3.new(1, 1, 1),
		-- 12 → "12", 1.04 → "1", 2.5 → "2.5"
		Text = (string.format(damage < 10 and "%.1f" or "%.0f", damage):gsub("%.0$", "")) .. (broke and "!" or ""),
	})
	local scale = Instance.new("UIScale")
	scale.Scale = 1.6 * size
	scale.Parent = l
	TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = size }):Play()
	TweenService:Create(l, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = start - UDim2.fromOffset(0, 70 * size),
	}):Play()
	TweenService:Create(l, TweenInfo.new(0.35, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.45), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(l, 0.9)
	if crit and not isTouch then
		local title = makeLabel({
			Size = UDim2.fromOffset(170, 34),
			Position = start - UDim2.fromOffset(0, 55),
			Text = "¡CRÍTICO!",
			TextColor3 = Color3.fromRGB(255, 110, 60),
			Rotation = -6,
		})
		TweenService:Create(title, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = start - UDim2.fromOffset(0, 130),
		}):Play()
		TweenService:Create(title, TweenInfo.new(0.35, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.45), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		Debris:AddItem(title, 0.9)
	end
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

local function hammerHit(position: Vector3, hammerId: string, mine: boolean)
	local cfg = Config.GetTool(hammerId)
	local look = cfg and cfg.look
	if not look or not look.hit then
		return
	end
	local color = look.glow or look.head
	local colors = look.rainbow and RAINBOW_HIT or ColorSequence.new(color)
	local p, attachment = anchorAt(position, 2)
	local kind = look.hit
	if kind == "fuego" then
		burst(attachment, { Texture = FIRE, Color = ColorSequence.new(Color3.fromRGB(255, 210, 90), Color3.fromRGB(255, 60, 20)), LightEmission = 1, Size = NumberSequence.new(2.2, 0), Lifetime = NumberRange.new(0.3, 0.6), Speed = NumberRange.new(6, 14), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, 12, 0) }, 16)
		burst(attachment, { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(255, 170, 60)), LightEmission = 1, Size = NumberSequence.new(0.35, 0), Lifetime = NumberRange.new(0.5, 1), Speed = NumberRange.new(10, 22), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -20, 0) }, 14)
	elseif kind == "rayo" then
		lightning(position, color)
		burst(attachment, { Texture = SPARK, Color = colors, LightEmission = 1, Size = NumberSequence.new(0.6, 0), Lifetime = NumberRange.new(0.15, 0.35), Speed = NumberRange.new(20, 35), SpreadAngle = Vector2.new(180, 180) }, 18)
		if mine then
			playSound(p, Config.Sounds.Explosion, 0.15, 2.2)
		end
	elseif kind == "hielo" then
		chunks(attachment, Color3.fromRGB(190, 230, 255), 10)
		burst(attachment, { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(220, 245, 255)), LightEmission = 0.6, Size = NumberSequence.new(0.5, 0.2), Lifetime = NumberRange.new(0.6, 1.2), Speed = NumberRange.new(4, 10), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -6, 0) }, 20)
		if mine then
			playSound(p, Config.Sounds.Glass, 0.35, 1.4)
		end
	elseif kind == "agua" then
		burst(attachment, { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(120, 200, 255)), Transparency = NumberSequence.new(0.3, 1), Size = NumberSequence.new(0.8, 2.4), Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(10, 18), SpreadAngle = Vector2.new(60, 60), Acceleration = Vector3.new(0, -40, 0), EmissionDirection = Enum.NormalId.Top }, 16)
		burst(attachment, { Texture = SPARK, Color = colors, LightEmission = 1, Size = NumberSequence.new(0.3, 0), Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(12, 20), SpreadAngle = Vector2.new(70, 70), Acceleration = Vector3.new(0, -45, 0), EmissionDirection = Enum.NormalId.Top }, 14)
	elseif kind == "oscuro" then
		burst(attachment, { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(40, 0, 60), Color3.fromRGB(10, 0, 20)), Transparency = NumberSequence.new(0.2, 1), Size = NumberSequence.new(1, 4), Lifetime = NumberRange.new(0.5, 0.9), Speed = NumberRange.new(3, 8), SpreadAngle = Vector2.new(180, 180) }, 12)
		burst(attachment, { Texture = SPARK, Color = colors, LightEmission = 1, Size = NumberSequence.new(0.7, 0), Lifetime = NumberRange.new(0.3, 0.6), Speed = NumberRange.new(14, 26), SpreadAngle = Vector2.new(180, 180) }, 18)
	else -- estrellas y arcoíris
		burst(attachment, { Texture = SPARK, Color = kind == "arcoiris" and RAINBOW_HIT or colors, LightEmission = 1, Size = NumberSequence.new(0.9, 0), Lifetime = NumberRange.new(0.4, 0.9), Speed = NumberRange.new(12, 26), SpreadAngle = Vector2.new(180, 180), Rotation = NumberRange.new(0, 360) }, 24)
	end
	-- Los mazos de rebirth además abren una onda de su color
	if cfg.rebirths > 0 then
		shockRing(position, color, 6 + math.min(cfg.rebirths, 20) * 0.4)
	end
end

------------------------------------------------------------------
-- Eventos del servidor
------------------------------------------------------------------

-- El PRIMER bloque que rompe un jugador nuevo: a lo grande, para que se le quede.
-- Una sola vez: golpe de cámara, confeti dorado, "¡CRAAAC!" y campanita.
local firstDone = false
local function firstBreak(position: Vector3, part: BasePart, attachment: Attachment)
	if firstDone then
		return
	end
	firstDone = true
	if (player:GetAttribute("Level") or 1) > 1 or (player:GetAttribute("Rebirths") or 0) > 0 or (player:GetAttribute("Earned") or 0) > 60 then
		return -- ya ha jugado antes
	end
	local camera = workspace.CurrentCamera
	local fov = camera.FieldOfView
	camera.FieldOfView = fov - 9
	TweenService:Create(camera, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { FieldOfView = fov }):Play()
	addShake(1.4, position)
	for _, color in ipairs({ YELLOW, Color3.fromRGB(255, 110, 150), Color3.fromRGB(90, 200, 255) }) do
		burst(attachment, {
			Texture = SPARK,
			Color = ColorSequence.new(color),
			LightEmission = 0.8,
			Size = NumberSequence.new(1.1, 0),
			Lifetime = NumberRange.new(0.6, 1.1),
			Speed = NumberRange.new(16, 34),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -30, 0),
		}, 16)
	end
	playSound(part, Config.Sounds.Break, 1, 0.75)
	playSound(part, Config.Sounds.Sparkle, 0.7, 1.2)
	local label = makeLabel({
		Size = UDim2.fromOffset(460, 110),
		Position = isTouch and UDim2.new(0, (band()), 0.58, 0) or UDim2.fromScale(0.5, 0.36),
		Rotation = -6,
		Text = "¡CRAAAC!",
	})
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = label
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit() * (isTouch and 0.7 or 1) }):Play()
	TweenService:Create(label, TweenInfo.new(0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.9), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(label, 1.4)
end

Remotes.Effects.OnClientEvent:Connect(function(kind: string, ...)
	if kind == "hit" then
		local position: Vector3, broken: number, glass: boolean, hitter: number?, damage: number?, crit: boolean?, hammerId: string? = ...
		if hitter == player.UserId and damage then
			damageNumber(position, damage, broken > 0, crit)
			lastHit = position
		end
		local p, attachment = anchorAt(position, 3)
		dust(attachment, 0.8, 6 + broken * 4)
		chunks(attachment, glass and Color3.fromRGB(180, 220, 240) or Color3.fromRGB(150, 110, 90), 6 + broken * 3)
		burst(attachment, {
			Texture = SPARK,
			Color = ColorSequence.new(YELLOW),
			Size = NumberSequence.new(0.3, 0),
			Lifetime = NumberRange.new(0.15, 0.3),
			Speed = NumberRange.new(15, 25),
			SpreadAngle = Vector2.new(60, 60),
		}, 8)
		playSound(p, Config.Sounds.Hit, 0.8)
		if glass then
			playSound(p, Config.Sounds.Glass, 0.7)
		end
		if broken > 0 then
			playSound(p, Config.Sounds.Break, 0.6 + 0.1 * broken)
		end
		addShake(0.25 + broken * 0.12, position)
		if broken > 0 and hitter == player.UserId then
			firstBreak(position, p, attachment)
		end
		if crit then
			burst(attachment, {
				Texture = SPARK,
				Color = ColorSequence.new(Color3.fromRGB(255, 220, 80)),
				LightEmission = 1,
				Size = NumberSequence.new(0.9, 0),
				Lifetime = NumberRange.new(0.3, 0.6),
				Speed = NumberRange.new(18, 32),
				SpreadAngle = Vector2.new(180, 180),
			}, 24)
			if hitter == player.UserId then
				playSound(p, Config.Sounds.Sparkle, 0.5, 1.5)
				addShake(0.9, position)
			end
		end
		if hammerId and (hitter == player.UserId or not player:GetAttribute("Ligero")) then
			hammerHit(position, hammerId, hitter == player.UserId)
		end
	elseif kind == "worker" then
		-- Golpe de un obrero: más flojo y bajito que el tuyo
		local userId, _, _, target, swinging = ...
		if not swinging or (userId ~= player.UserId and player:GetAttribute("Ligero")) then
			return
		end
		task.wait(Config.WorkerRules.SwingDelay)
		local p, attachment = anchorAt(target, 2)
		dust(attachment, 0.5, 4)
		chunks(attachment, Color3.fromRGB(150, 110, 90), 4)
		playSound(p, Config.Sounds.Hit, 0.3)
	elseif kind == "dust" then
		local position: Vector3, size: number = ...
		local p, attachment = anchorAt(position, 3)
		dust(attachment, size, 8)
		if math.random() < 0.5 then
			playSound(p, Config.Sounds.Debris, 0.5)
		end
	elseif kind == "explosion" then
		local position: Vector3, radius: number = ...
		local p, attachment = anchorAt(position, 4)
		burst(attachment, {
			Texture = FIRE,
			Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 60, 20)),
			LightEmission = 1,
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, radius * 0.4),
				NumberSequenceKeypoint.new(1, radius * 0.9),
			}),
			Transparency = NumberSequence.new(0, 1),
			Lifetime = NumberRange.new(0.4, 0.8),
			Speed = NumberRange.new(10, 30),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 4,
		}, 40)
		dust(attachment, radius * 0.35, 40)
		chunks(attachment, Color3.fromRGB(90, 80, 70), 30)
		local flash = Instance.new("PointLight")
		flash.Color = Color3.fromRGB(255, 170, 80)
		flash.Range = radius * 4
		flash.Brightness = 4
		flash.Parent = p
		TweenService:Create(flash, TweenInfo.new(0.6), { Brightness = 0 }):Play()
		playSound(p, Config.Sounds.Explosion, 2)
		addShake(2.5, position)
	elseif kind == "gold" then
		local position: Vector3, who: string, bonus: number = ...
		local p, attachment = anchorAt(position, 4)
		burst(attachment, {
			Texture = SPARK,
			Color = ColorSequence.new(Color3.fromRGB(255, 220, 80)),
			LightEmission = 1,
			Size = NumberSequence.new(1, 0),
			Lifetime = NumberRange.new(0.8, 1.5),
			Speed = NumberRange.new(10, 25),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -20, 0),
		}, 60)
		playSound(p, Config.Sounds.Sparkle, 1, 1)
		-- El letrero, solo para quien lo rompe y quien está cerca: con 8 jugadores, los bloques
		-- dorados de otras obras te taparían la pantalla una y otra vez
		local camera = workspace.CurrentCamera
		if who ~= Players.LocalPlayer.DisplayName and camera and (camera.CFrame.Position - position).Magnitude > 90 then
			return
		end
		if isTouch then
			if who == Players.LocalPlayer.DisplayName then
				strip("⭐ ¡BLOQUE DORADO! +" .. Config.FormatMoney(bonus) .. " $", YELLOW)
			end
			return
		end
		local label = makeLabel({
			Size = UDim2.fromOffset(520, 50),
			Position = UDim2.fromScale(0.5, 0.44), -- más arriba que el dinero, para no pisarlo
			Text = "⭐ " .. who .. " rompió el BLOQUE DORADO +" .. Config.FormatMoney(bonus) .. " $",
		})
		TweenService:Create(label, TweenInfo.new(2.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.fromScale(0.5, 0.4),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		Debris:AddItem(label, 2.6)
	elseif kind == "chesthit" then
		local position: Vector3 = ...
		local p, attachment = anchorAt(position + Vector3.new(0, 1.5, 0), 2)
		chunks(attachment, Color3.fromRGB(255, 205, 70), 12)
		playSound(p, Config.Sounds.Sparkle, 0.5, 1.4)
	elseif kind == "chest" then
		local position: Vector3, prize: string = ...
		local p, attachment = anchorAt(position + Vector3.new(0, 2, 0), 4)
		burst(attachment, {
			Texture = SPARK,
			Color = ColorSequence.new(Color3.fromRGB(255, 220, 80)),
			LightEmission = 1,
			Size = NumberSequence.new(1.2, 0),
			Lifetime = NumberRange.new(1, 2),
			Speed = NumberRange.new(14, 30),
			SpreadAngle = Vector2.new(50, 50),
			Acceleration = Vector3.new(0, -25, 0),
		}, 90)
		playSound(p, Config.Sounds.Sparkle, 1, 1)
		playSound(p, Config.Sounds.Cash, 0.9, 1)
		if isTouch then
			strip("🎁 ¡COFRE! " .. prize, YELLOW)
			return
		end
		local banner = makeLabel({
			Size = UDim2.fromOffset(520, 60),
			Position = UDim2.fromScale(0.5, fit() < 1 and 0.8 or 0.64), -- debajo de "¡DEMOLIDO!"
			Text = "🎁 ¡COFRE! " .. prize,
		})
		local scale = Instance.new("UIScale")
		scale.Scale = 0
		scale.Parent = banner
		TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		TweenService:Create(banner, TweenInfo.new(0.5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 2.5), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		Debris:AddItem(banner, 3.1)
	elseif kind == "combo" then
		showCombo(...)
		flyCoins((select(2, ...)))
	elseif kind == "complete" then
		local center: Vector3 = ...
		local _, name: string, reward: number = ...
		celebrate(center, name, reward, not nearPlot(center))
		if nearPlot(center) and not shopOpen() then
			collapseCinematic(center)
		end
	elseif kind == "newcontract" then
		-- Al entrar, si hay regalo del día sale su ventana (Progress) y no la presentación
		local limit = os.clock() + 3
		while player:GetAttribute("DailyReady") == nil and os.clock() < limit do
			task.wait(0.1)
		end
		if player:GetAttribute("DailyReady") and not player:GetAttribute("RegaloVisto") then
			return
		end
		-- Ni en la bienvenida, ni lejos de la obra, ni con una ventana abierta
		if not Config.IsNewcomer(player) and nearPlot((...)) and not shopOpen() then
			newContractCinematic(...)
		end
	elseif kind == "shoptour" then
		shopTour()
	elseif kind == "buy" then
		local toolId = ...
		local cfg = toolId and Config.GetTool(toolId)
		if cfg and cfg.kind == "hammer" then
			newHammer(cfg)
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			local _, attachment = anchorAt(root.Position, 3)
			burst(attachment, {
				Texture = SPARK,
				Color = ColorSequence.new(YELLOW),
				LightEmission = 1,
				Size = NumberSequence.new(0.6, 0),
				Lifetime = NumberRange.new(0.6, 1),
				Speed = NumberRange.new(8, 16),
				SpreadAngle = Vector2.new(180, 180),
			}, 40)
			playSound(root, Config.Sounds.Cash, 0.9, 1)
		end
	elseif kind == "fused" then
		local id, v, made = ...
		showPrize(made > 1 and "¡" .. made .. " FUSIONES!" or "¡FUSIÓN!", Pets.FullName(id, v), v == 1 and Color3.fromRGB(170, 104, 12) or Color3.fromRGB(150, 50, 170), PetModels.BuildPet(Pets.Get(id), v), true)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			playSound(root, Config.Sounds.LevelUp, 0.8, 1.1)
		end
	elseif kind == "nobuy" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			playSound(root, Config.Sounds.Hit, 0.6, 0.6)
		end
	elseif kind == "lift" then
		playSound(game:GetService("SoundService"), Config.Sounds.Hit, 0.25, 0.6)
		-- "+1 💪" flotando al levantar la pesa (más con una pesa mejor)
		local float = makeLabel({
			Size = UDim2.fromOffset(120, 36),
			Position = UDim2.new(0.5 + (math.random() - 0.5) * 0.1, 0, 0.6, 0),
			Text = "+" .. (...) .. " 💪",
			TextColor3 = Color3.fromRGB(255, 150, 90),
		})
		TweenService:Create(float, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = float.Position - UDim2.fromScale(0, 0.1),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		Debris:AddItem(float, 1)
	elseif kind == "statup" or kind == "rebirth" or kind == "golden" or kind == "achievement" or kind == "lucky" or kind == "eggcomplete" or kind == "petjackpot" then
		-- De uno en uno, y ni encima de una cinemática ni de un aviso (Hud): espera su turno.
		-- (Comprobar y apuntar el turno va sin esperas entre medias: dos no salen a la vez)
		-- Móvil: la Resistencia sube sola corriendo, no hace falta decirlo. Y si hay cola, lo viejo no sale
		if isTouch and kind == "statup" and (...) == "Resistencia" then
			return
		end
		local small = isTouch and kind ~= "rebirth"
		local waitUntil = os.clock() + (small and 10 or 30)
		while (os.clock() < bannerFreeAt or player:GetAttribute("Cine") or player:GetAttribute("Aviso")) and os.clock() < waitUntil do
			task.wait(0.15)
		end
		if small and os.clock() >= waitUntil then
			return
		end
		bannerFreeAt = os.clock() + (kind == "rebirth" and 4 or 2.2)
		player:SetAttribute("Cartel", true) -- y los avisos esperan a que se vaya este
		local text
		local color = kind == "rebirth" and Color3.fromRGB(120, 230, 255) or Color3.fromRGB(255, 170, 60)
		if kind == "lucky" then
			text, color = "🍀 ¡HORA DE LA SUERTE! x" .. (...) .. " 🍀", Color3.fromRGB(130, 255, 120)
		elseif kind == "eggcomplete" then
			text, color = "📖 ¡" .. (...) .. " COMPLETO!  +" .. Pets.IndexBonus * 100 .. " % 💰", Color3.fromRGB(150, 255, 130)
		elseif kind == "petjackpot" then
			-- Lo ve todo el servidor: a alguien le ha salido una mítica o una secreta
			local userId, who, id = ...
			local cfg = Pets.Get(id)
			local rarity = Pets.Rarities[cfg.rarity]
			text, color = "🎉 " .. who .. ": ¡" .. cfg.name .. "! (" .. rarity.name .. ")", rarity.color
			if userId == player.UserId or not isTouch then
				flash(rarity.color, 0.3)
				confetti(rarity.order >= 6 and 140 or 60)
			end
		elseif kind == "golden" then
			text = "🌟 ¡HORA DORADA! DINERO x" .. (...) .. " 🌟"
		elseif kind == "achievement" then
			local name, reward = ...
			text = "🏆 " .. name .. "  +" .. Config.FormatMoney(reward) .. " $"
		elseif kind == "statup" then
			local statName, level = ...
			local info = Config.Stats.Info[statName]
			text = (info and info.icon or "⭐") .. " ¡" .. string.upper(statName) .. " NIVEL " .. level .. "!"
		else
			text = "🔁 ¡REBIRTH " .. (...) .. "!"
		end
		local banner = makeLabel({
			-- Los logros son largos: más anchos, para que quepan en una línea
			Size = (kind == "achievement" or kind == "petjackpot" or kind == "eggcomplete") and UDim2.fromOffset(680, 46) or UDim2.fromOffset(520, 70),
			Position = UDim2.new(0.5, 0, fit() < 1 and 0.4 or 0.32, 0),
			Text = text,
			TextColor3 = color,
		})
		if small then
			local x, width, y = band()
			comboLabel.Visible = false
			banner.Size = UDim2.fromOffset(width / fit(), 40) -- la escala (fit) lo deja en su sitio
			banner.Position = UDim2.fromOffset(x, y + 14)
		end
		local scale = Instance.new("UIScale")
		scale.Scale = 0.3
		scale.Parent = banner
		TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit() }):Play()
		local stay = kind == "rebirth" and 3.6 or 1.8
		task.delay(stay, function()
			TweenService:Create(banner, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end)
		Debris:AddItem(banner, stay + 0.5)
		task.delay(stay + 0.4, function()
			if os.clock() >= bannerFreeAt - 0.05 then -- si no viene otro detrás
				player:SetAttribute("Cartel", nil)
			end
		end)
		if kind == "rebirth" then
			-- Debajo: lo que cambia (más dinero, pero edificios más duros)
			local rebirths = ...
			local sub = makeLabel({
				Size = UDim2.fromOffset(620, 36),
				Position = UDim2.new(0.5, 0, (fit() < 1 and 0.4 or 0.32) + 0.09, 0),
				Text = "💰 Dinero x" .. Config.MoneyMultiplier(rebirths) .. "   ·   🏚️ Edificios x" .. Config.RebirthHardness(rebirths) .. " más duros",
				TextColor3 = Color3.fromRGB(255, 225, 120),
			})
			task.delay(stay, function()
				TweenService:Create(sub, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			end)
			Debris:AddItem(sub, stay + 0.5)
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			local _, attachment = anchorAt(root.Position, 3)
			burst(attachment, {
				Texture = SPARK,
				Color = ColorSequence.new(color),
				LightEmission = 1,
				Size = NumberSequence.new(0.7, 0),
				Lifetime = NumberRange.new(0.6, 1.2),
				Speed = NumberRange.new(10, 22),
				SpreadAngle = Vector2.new(180, 180),
			}, kind == "rebirth" and 160 or 50)
			if kind == "rebirth" then
				-- Tres oleadas de fuegos artificiales de colores
				flash(Color3.fromRGB(150, 235, 255), 0.5)
				addShake(2)
				for wave = 1, 3 do
					task.delay((wave - 1) * 0.7, function()
						confetti(wave == 1 and 160 or 90)
						local spot = root.Position + Vector3.new(math.random(-6, 6), 8 + wave * 3, math.random(-6, 6))
						local _, sky = anchorAt(spot, 3)
						burst(sky, {
							Texture = SPARK,
							Color = ColorSequence.new(Color3.fromHSV(math.random(), 0.6, 1)),
							LightEmission = 1,
							Size = NumberSequence.new(1.1, 0),
							Lifetime = NumberRange.new(0.8, 1.6),
							Speed = NumberRange.new(18, 34),
							SpreadAngle = Vector2.new(180, 180),
						}, 140)
						playSound(root, Config.Sounds.Sparkle, 0.7, 0.8 + wave * 0.15)
					end)
				end
			end
			playSound(root, (kind == "rebirth" or kind == "golden") and Config.Sounds.LevelUp or Config.Sounds.Sparkle, 0.8, 1)
		end
	end
end)
