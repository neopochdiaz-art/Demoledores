--[[
	Workers (cliente): los obreros que has contratado.
	1) Sus avatares: se quedan en tu obra y van a picar el bloque que dice el servidor
	   (WorkerService). Son solo dibujo: cada jugador los mueve en su pantalla.
	2) La ventana para contratarlos, que se abre en la tienda (atributo OpenWorkers).
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local characters = ReplicatedStorage:WaitForChild("Personas")
for _, model in ipairs(characters:GetChildren()) do
	Config.FixHelmet(model)
end
local hammers = ReplicatedStorage:WaitForChild("MazosVista", 60)

local player = Players.LocalPlayer

------------------------------------------------------------------
-- Avatares
------------------------------------------------------------------

local VIEW_DISTANCE = 170 -- más lejos no se dibujan
local FADE_DISTANCE = 9 -- más cerca de la cámara se ven transparentes

local function animation(id: string): Animation
	local a = Instance.new("Animation")
	a.AnimationId = id
	return a
end
local IDLE = animation("rbxassetid://507766388")
local RUN = animation("rbxassetid://913376220")
local HOLD = animation("rbxassetid://507768375") -- brazo levantado con la herramienta
local SWING = animation("rbxassetid://522635514")

local folder = Instance.new("Folder")
folder.Name = "ObrerosContratados"
folder.Parent = workspace

-- Avatar con su mazo en la mano
local function buildAvatar(cfg): Model
	local character = characters:WaitForChild(cfg.avatar):Clone()
	character.Name = cfg.name
	Config.PaintHelmet(character, cfg.color) -- cada rango, su color de casco
	character:ScaleTo(0.85) -- algo más bajitos que tú, para que no tapen
	character.HumanoidRootPart.Anchored = true
	local humanoid = character.Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.EvaluateStateMachine = false -- si no, vuelve a chocar con los jugadores
	local hand = character:FindFirstChild("RightHand")
	local grip = hand and hand:FindFirstChild("RightGripAttachment")
	local source = hammers and hammers:FindFirstChild(cfg.hammer)
	if grip and source then
		local hammer = source:Clone()
		hammer:ScaleTo(0.7)
		hammer:PivotTo(hand.CFrame * grip.CFrame * CFrame.new(0, 1.1, 0))
		for _, item in ipairs(hammer:GetDescendants()) do
			if item:IsA("BasePart") then
				local joint = Instance.new("WeldConstraint")
				joint.Part0 = hand
				joint.Part1 = item
				joint.Parent = item
				item.Anchored = false
			elseif item:IsA("Light") or item:IsA("Trail") then
				item:Destroy()
			end
		end
		hammer.Parent = character
	end
	-- Los de rango alto se notan: más grandes, con brillo y chispas de su color
	local rank = table.find(Config.Workers, cfg) or 1
	if rank >= 4 then
		character:ScaleTo(0.85 + (rank - 4) * 0.05)
		local root = character.HumanoidRootPart
		local light = Instance.new("PointLight")
		light.Color = cfg.color
		light.Brightness = 0.8 + (rank - 4) * 0.6
		light.Range = 7 + (rank - 4) * 2
		light.Parent = root
		local aura = Instance.new("ParticleEmitter")
		aura.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		aura.Color = ColorSequence.new(cfg.color)
		aura.LightEmission = 1
		aura.Size = NumberSequence.new(0.6, 0)
		aura.Lifetime = NumberRange.new(0.8, 1.4)
		aura.Speed = NumberRange.new(1, 3)
		aura.SpreadAngle = Vector2.new(180, 180)
		aura.Acceleration = Vector3.new(0, 3, 0)
		aura.Rate = ({ 8, 16, 28 })[rank - 3] or 28
		aura.Parent = root
	end
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
		end
	end
	return character
end

local crews = {} -- crews[player] = { key = "1,1,3", [puesto] = obrero }
local lastStands = {} -- lastStands[player][puesto]: dónde picaba, para verlo allí al volver

local function removeCrew(owner: Player)
	local crew = crews[owner]
	crews[owner] = nil
	for _, worker in ipairs(crew or {}) do
		worker.character:Destroy()
	end
end

local function createCrew(owner: Player, key: string, position: Vector3)
	removeCrew(owner)
	local crew = { key = key }
	for text in string.gmatch(key, "%d+") do
		local cfg = Config.Workers[tonumber(text)]
		local character = buildAvatar(cfg)
		local root, humanoid = character.HumanoidRootPart, character.Humanoid
		character.Parent = folder

		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(4.4, 0.75)
		gui.StudsOffsetWorldSpace = Vector3.new(0, 1.9, 0)
		gui.MaxDistance = 45
		gui.Parent = character.Head
		local name = Instance.new("TextLabel")
		name.Size = UDim2.fromScale(1, 1)
		name.BackgroundTransparency = 1
		name.Font = Enum.Font.FredokaOne
		name.TextScaled = true
		name.TextColor3 = cfg.color
		name.TextStrokeTransparency = 0.2
		name.Text = cfg.name
		name.Parent = gui

		local animator = humanoid:FindFirstChildOfClass("Animator")
		local function load(a: Animation, priority, looped: boolean)
			local track = animator:LoadAnimation(a)
			track.Priority = priority
			track.Looped = looped
			return track
		end
		local worker = {
			tier = tonumber(text),
			character = character,
			root = root,
			sign = gui,
			height = humanoid.HipHeight + root.Size.Y / 2,
			position = position,
			look = Vector3.zAxis,
			moving = false,
			faded = false,
			busyUntil = 0,
			nextRay = 0,
			ground = position.Y,
			idle = load(IDLE, Enum.AnimationPriority.Idle, true),
			run = load(RUN, Enum.AnimationPriority.Movement, true),
			hold = load(HOLD, Enum.AnimationPriority.Action, true),
			swing = load(SWING, Enum.AnimationPriority.Action3, false),
		}
		worker.idle:Play()
		worker.hold:Play()
		table.insert(crew, worker)
	end
	crews[owner] = crew
end

-- A lo alto no llegan con el mazo: lanzan un ladrillo
local function throwBrick(from: Vector3, to: Vector3)
	local brick = Instance.new("Part")
	brick.Name = "Ladrillo"
	brick.Size = Vector3.new(1.1, 0.7, 0.7)
	brick.Color = Color3.fromRGB(170, 80, 60)
	brick.Material = Enum.Material.Brick
	brick.Anchored = true
	brick.CanCollide = false
	brick.CanQuery = false
	brick.CanTouch = false
	brick.CFrame = CFrame.new(from)
	brick.Parent = folder
	local tween = TweenService:Create(brick, TweenInfo.new(Config.WorkerRules.SwingDelay, Enum.EasingStyle.Linear), {
		CFrame = CFrame.new(to) * CFrame.Angles(4, 2, 0),
	})
	tween.Completed:Once(function()
		brick:Destroy()
	end)
	tween:Play()
end

-- Chispas de colores (al contratar y en los golpes de los de rango alto)
local sparkPart = Instance.new("Part")
sparkPart.Name = "ChispasObreros"
sparkPart.Size = Vector3.one
sparkPart.Transparency = 1
sparkPart.Anchored = true
sparkPart.CanCollide = false
sparkPart.CanQuery = false
sparkPart.CanTouch = false
sparkPart.Parent = folder
local sparks = Instance.new("ParticleEmitter")
sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
sparks.LightEmission = 1
sparks.Rate = 0
sparks.Size = NumberSequence.new(0.6, 0)
sparks.Lifetime = NumberRange.new(0.3, 0.7)
sparks.SpreadAngle = Vector2.new(180, 180)
sparks.Acceleration = Vector3.new(0, -30, 0)
sparks.Parent = sparkPart
local function sparkAt(position: Vector3, color: Color3, count: number, speed: number?)
	sparkPart.CFrame = CFrame.new(position)
	sparks.Color = ColorSequence.new(color)
	sparks.Speed = NumberRange.new((speed or 16) * 0.6, speed or 16)
	sparks:Emit(count)
end

-- Llega un obrero nuevo: columna de luz y chispas de su color
local function arrival(worker)
	local cfg = Config.Workers[worker.tier]
	local beam = Instance.new("Part")
	beam.Shape = Enum.PartType.Cylinder
	beam.Size = Vector3.new(30, 4, 4)
	beam.CFrame = CFrame.new(worker.position + Vector3.new(0, 12, 0)) * CFrame.Angles(0, 0, math.rad(90))
	beam.Color = cfg.color
	beam.Material = Enum.Material.Neon
	beam.Transparency = 0.35
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Parent = folder
	TweenService:Create(beam, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { Size = Vector3.new(30, 0.2, 0.2), Transparency = 1 }):Play()
	game:GetService("Debris"):AddItem(beam, 1.3)
	sparkAt(worker.position + Vector3.new(0, 2, 0), cfg.color, 30 + worker.tier * 8, 26)
	local sound = Instance.new("Sound")
	sound.SoundId = Config.Sounds.Sparkle
	sound.Volume = 0.6 * (player:GetAttribute("Volumen") or 1)
	sound.PlaybackSpeed = 1.2
	sound.Parent = beam
	sound:Play()
end

-- Día de paga: "+X $" que sube desde cada obrero tuyo (en pantalla: en el mundo no se veía)
local payGui = Instance.new("ScreenGui")
payGui.Name = "DemoledoresPaga"
payGui.ResetOnSpawn = false
payGui.IgnoreGuiInset = true
payGui.DisplayOrder = -1 -- por debajo de la barra y los avisos
payGui.Parent = player:WaitForChild("PlayerGui")
local function payday(total: number)
	local crew = crews[player]
	local camera = workspace.CurrentCamera
	if not crew or #crew == 0 or player:GetAttribute("Cine") or not camera then
		return
	end
	-- Un solo cartel con el total, encima del equipo (tres juntos se pisaban)
	local sum = Vector3.zero
	for _, worker in ipairs(crew) do
		sum += (worker.character:FindFirstChild("Head") or worker.root).Position
	end
	do
		local point, visible = camera:WorldToViewportPoint(sum / #crew + Vector3.new(0, 1.2, 0))
		if visible and point.Z < 90 then
			local start = UDim2.fromOffset(point.X - 70, point.Y - 16)
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromOffset(140, 32)
			label.Position = start
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.FredokaOne
			label.TextScaled = true
			label.TextColor3 = Color3.fromRGB(140, 255, 110)
			label.TextStrokeTransparency = 0.1
			label.Text = "👷 +" .. Config.FormatMoney(math.floor(total)) .. " $"
			label.Parent = payGui
			-- "Clinc" de caja: se oye que cobras aunque no mires
			local sound = Instance.new("Sound")
			sound.SoundId = Config.Sounds.Cash
			sound.Volume = 0.25 * (player:GetAttribute("Volumen") or 1)
			sound.PlaybackSpeed = 1.25
			sound.Parent = label
			sound:Play()
			TweenService:Create(label, TweenInfo.new(1.4, Enum.EasingStyle.Quad), { Position = start - UDim2.fromOffset(0, 32) }):Play()
			TweenService:Create(label, TweenInfo.new(0.5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.9), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			game:GetService("Debris"):AddItem(label, 1.5)
		end
	end
end

-- El servidor manda a un obrero a un bloque (o le dice que golpee).
-- center y ring: centro y medidas del edificio, para rodearlo
Remotes.Effects.OnClientEvent:Connect(function(kind: string, userId, slot, stand, target, swinging, center, ring)
	if kind == "workerpay" then
		payday(userId)
		return
	elseif kind ~= "worker" then
		return
	end
	local owner = Players:GetPlayerByUserId(userId)
	if not owner then
		return
	end
	lastStands[owner] = lastStands[owner] or {}
	lastStands[owner][slot] = stand
	local worker = crews[owner] and crews[owner][slot]
	if not worker then
		return
	end
	worker.stand, worker.target, worker.center, worker.ring = stand, target, center, ring
	if swinging then
		worker.busyUntil = os.clock() + 2.5
		-- Si aún no ha llegado, no golpea al aire
		if ((worker.position - stand) * Vector3.new(1, 0, 1)).Magnitude < 2 then
			worker.swing:Play(0.05)
			if worker.tier >= 4 then
				task.delay(Config.WorkerRules.SwingDelay, sparkAt, target, Config.Workers[worker.tier].color, 6 + worker.tier * 2)
			end
			if target.Y - worker.position.Y > 7 then
				throwBrick(worker.position + Vector3.new(0, 5, 0), target)
			end
		end
	else
		local _, length = Config.WorkerRoute(center, ring, worker.position, stand)
		worker.busyUntil = os.clock() + length / Config.WorkerRules.Speed + 2.5
	end
end)

local groundParams = RaycastParams.new()
groundParams.RespectCanCollide = true
groundParams.FilterType = Enum.RaycastFilterType.Exclude

local FLAT = Vector3.new(1, 0, 1)
-- Dónde espera un obrero cuando no hay nada que picar: delante de la obra, en la entrada
local function idleGoal(slot: number, center: Vector3): Vector3
	return center * FLAT + Vector3.new((slot - 2) * 4, 0, -math.sign(center.Z) * (Config.Building.PlotHalfSize - 4))
end
local function moveWorker(worker, slot: number, center: Vector3, now: number, dt: number)
	local working = now < worker.busyUntil
	local goal = working and worker.stand or idleGoal(slot, center)
	if ((goal - worker.position) * FLAT).Magnitude > 70 then
		worker.position = goal -- parcela nueva
		worker.nextRay = 0
	end
	-- Camino hasta el sitio, rodeando el edificio en vez de atravesarlo
	local nextPoint, distance = goal, ((goal - worker.position) * FLAT).Magnitude
	if worker.center and distance > 1 then
		local route, length = Config.WorkerRoute(worker.center, worker.ring, worker.position, goal)
		nextPoint, distance = route[1], length
	end
	if distance > 0.5 then
		worker.moving = true
	elseif distance < 0.2 then
		worker.moving = false
	end
	local offset = (nextPoint - worker.position) * FLAT
	if worker.moving and offset.Magnitude > 0.01 then
		local speed = math.clamp(distance * 2, working and Config.WorkerRules.Speed or 9, 45)
		worker.position += offset.Unit * math.min(offset.Magnitude, speed * dt)
		worker.look = offset.Unit
		if not worker.run.IsPlaying then
			worker.run:Play(0.15)
		end
		worker.run:AdjustSpeed(math.clamp(speed / 16, 0.7, 2))
	else
		if worker.run.IsPlaying then
			worker.run:Stop(0.15)
		end
		local facing = ((working and worker.target or center) - worker.position) * FLAT
		if facing.Magnitude > 0.5 then
			worker.look = facing.Unit
		end
	end
	-- Pies en el suelo (sin subirse a los escombros ni a los mostradores)
	if now >= worker.nextRay then
		worker.nextRay = now + 0.2
		local hit = workspace:Raycast(Vector3.new(worker.position.X, 4, worker.position.Z), Vector3.new(0, -30, 0), groundParams)
		worker.ground = hit and hit.Position.Y or 0
	end
	local blend = 1 - math.exp(-12 * dt)
	worker.position = Vector3.new(worker.position.X, worker.position.Y + (worker.ground - worker.position.Y) * blend, worker.position.Z)
	local place = CFrame.lookAlong(worker.position + Vector3.new(0, worker.height, 0), worker.look)
	worker.root.CFrame = CFrame.new(place.Position) * worker.root.CFrame.Rotation:Lerp(place.Rotation, blend)
	-- Dos distancias distintas: en el límite parpadeaban
	local away = (place.Position - workspace.CurrentCamera.CFrame.Position).Magnitude
	local faded = away < (worker.faded and FADE_DISTANCE + 1.5 or FADE_DISTANCE)
	if faded ~= worker.faded then
		worker.faded = faded
		worker.sign.Enabled = not faded
		for _, part in ipairs(worker.character:GetDescendants()) do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = faded and 0.8 or 0
			end
		end
	end
end

local nextIgnore = 0
local seenKeys = {} -- lo último visto de cada equipo, para saber si alguien es nuevo
RunService.Heartbeat:Connect(function(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	local owners = Players:GetPlayers()
	-- Lo que el rayo del suelo no mira: dos veces por segundo basta
	if now >= nextIgnore then
		nextIgnore = now + 0.5
		local ignore = { folder } -- si no, se subían encima de sí mismos
		for _, owner in ipairs(owners) do
			if owner.Character then
				table.insert(ignore, owner.Character)
			end
		end
		table.insert(ignore, workspace:FindFirstChild("Obras"))
		groundParams.FilterDescendantsInstances = ignore
	end
	for _, owner in ipairs(owners) do
		local key = owner:GetAttribute("Workers") or ""
		if key == "" and owner == player then
			seenKeys[owner] = ""
		end
		local center = owner:GetAttribute("PlotCenter") -- están en la obra, esté donde esté su dueño
		-- En modo ligero solo se ven los tuyos
		local hidden = owner ~= player and player:GetAttribute("Ligero")
		if key == "" or hidden or not center or (center - camera.CFrame.Position).Magnitude > VIEW_DISTANCE then
			if crews[owner] then
				removeCrew(owner)
			end
			continue
		end
		if not crews[owner] or crews[owner].key ~= key then
			local before = seenKeys[owner] and select(2, string.gsub(seenKeys[owner], "%d+", "")) or -1
			seenKeys[owner] = key
			createCrew(owner, key, center)
			for slot, worker in ipairs(crews[owner]) do
				local stand = lastStands[owner] and lastStands[owner][slot]
				if not stand or ((stand - center) * FLAT).Magnitude > 45 then
					stand = idleGoal(slot, center) -- no hay sitio guardado, o es de otra parcela
				end
				worker.position = stand
			end
			-- Recién contratado (no al entrar al juego): que se note
			local newest = crews[owner][#crews[owner]]
			if before >= 0 and #crews[owner] > before and newest then
				task.defer(arrival, newest)
			end
		end
		-- Los de otras obras, vistos de lejos, se mueven uno de cada 3 fotogramas (con el tiempo
		-- junto, así van igual de rápido)
		local crew = crews[owner]
		crew.waited = (crew.waited or 0) + dt
		crew.skipped = (crew.skipped or 0) + 1
		local far = (center - camera.CFrame.Position).Magnitude > 80
		if not far or crew.skipped >= 3 then
			for slot, worker in ipairs(crew) do
				moveWorker(worker, slot, center, now, crew.waited)
			end
			crew.waited, crew.skipped = 0, 0
		end
	end
end)
Players.PlayerRemoving:Connect(function(owner)
	removeCrew(owner)
	seenKeys[owner] = nil
	lastStands[owner] = nil
end)

------------------------------------------------------------------
-- Ventana para contratar
------------------------------------------------------------------

local window = Ui.window({
	id = "obreros",
	gui = "DemoledoresObreros",
	size = Vector2.new(880, 520),
	title = "OBREROS",
	icon = "casco",
	color = Ui.Colors.yellow,
	near = { Config.Shop.Position, 45 },
})
local moneyLabel = Ui.pill(window.header, "moneda", { Size = UDim2.fromOffset(190, 34), Position = UDim2.new(1, -250, 0, 13) })
local incomeLabel = Ui.pill(window.header, "casco", { Size = UDim2.fromOffset(170, 34), Position = UDim2.new(1, -448, 0, 13) })
incomeLabel.TextColor3 = Color3.fromRGB(150, 255, 130)
Ui.text(window.body, "Un refuerzo: golpean tu obra aunque no estés y te dan un sueldo. Puedes repetir rango y despedir.", { Size = UDim2.new(1, -40, 0, 24), Position = UDim2.fromOffset(20, 10) })
-- Abajo: tu equipo (huecos usados) y un botón por obrero para despedirlo
local teamLabel = Ui.text(window.body, "", { Size = UDim2.fromOffset(170, 40), Position = UDim2.new(0, 14, 1, -48), TextColor3 = Ui.Colors.yellow, TextXAlignment = Enum.TextXAlignment.Left })
local teamRow = Ui.new("Frame", window.body, { Size = UDim2.new(1, -196, 0, 44), Position = UDim2.new(0, 188, 1, -50), BackgroundTransparency = 1 })
Ui.new("UIListLayout", teamRow, { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center })
local fireButtons = {}
local confirmSlot, confirmUntil = nil, 0

-- Niveles que tienes, y el más flojo (a quien sustituye uno nuevo si está lleno)
local function myWorkers()
	local list, weakest = {}, math.huge
	for text in string.gmatch(player:GetAttribute("Workers") or "", "%d+") do
		local tier = tonumber(text)
		table.insert(list, tier)
		weakest = math.min(weakest, tier)
	end
	return list, weakest
end

-- Sueldo por minuto, ya con tus multiplicadores de dinero
local function perMinute(income: number): string
	local multiplier = (player:GetAttribute("MoneyMultiplier") or 1) * (1 + (player:GetAttribute("BonusMascotas") or 0) + (player:GetAttribute("BonusColeccion") or 0))
	return "+" .. Ui.short(income * 60 / Config.WorkerRules.PayEvery * multiplier) .. " $/min"
end

local cards = {}
local function refresh()
	local money = player:GetAttribute("Money") or 0
	local list, weakest = myWorkers()
	local max = Config.MaxWorkers(player)
	local full = #list >= max
	moneyLabel.Text = Ui.short(money) .. " $"
	local names, income = {}, 0
	for _, tier in ipairs(list) do
		table.insert(names, Config.Workers[tier].name)
		income += Config.Workers[tier].income
	end
	incomeLabel.Text = perMinute(income)
	local rebirths = player:GetAttribute("Rebirths") or 0
	local nextAt = nil
	for _, at in ipairs(Config.WorkerRules.ExtraAtRebirths) do
		nextAt = nextAt or at > rebirths and at or nil
	end
	teamLabel.Text = "TU EQUIPO " .. #list .. "/" .. max .. (nextAt and "\n+1 hueco con " .. nextAt .. " rebirth" .. (nextAt == 1 and "" or "s") or "")
	-- Un botón por obrero: pulsar = DESPEDIR?, pulsar otra vez (3 s) = despedido
	for _, b in ipairs(fireButtons) do
		b.button:Destroy()
	end
	table.clear(fireButtons)
	local width = math.min(150, math.floor(640 / math.max(1, #list)) - 6)
	for slot, tier in ipairs(list) do
		local asking = confirmSlot == slot and os.clock() < confirmUntil
		local b = Ui.button(teamRow, asking and "¿DESPEDIR?" or Config.Workers[tier].name .. " ❌", asking and Ui.Colors.red or Ui.Colors.dark, { Size = UDim2.fromOffset(width, 40), LayoutOrder = slot }, function()
			if confirmSlot == slot and os.clock() < confirmUntil then
				confirmSlot = nil
				pcall(function()
					Remotes:WaitForChild("FireWorker"):InvokeServer(slot)
				end)
			else
				confirmSlot, confirmUntil = slot, os.clock() + 3
				refresh()
				task.delay(3.1, function()
					if window.gui.Enabled then
						refresh()
					end
				end)
			end
		end)
		table.insert(fireButtons, b)
	end
	for tier, card in ipairs(cards) do
		local cfg = card.cfg
		local price = Config.WorkerPrice(tier, list)
		local copies = 0
		for _, t in ipairs(list) do
			copies += t == tier and 1 or 0
		end
		card.income.Text = perMinute(cfg.income)
		card.note.Text = copies > 0 and "Tienes " .. copies .. " · otro: x" .. Config.WorkerRules.CopyCost or ""
		if rebirths < (cfg.rebirths or 0) then
			card.button.set("🔒 " .. cfg.rebirths .. " REBIRTH" .. (cfg.rebirths == 1 and "" or "S"), Ui.Colors.grey)
		elseif full then
			card.button.set("EQUIPO LLENO", Ui.Colors.grey)
		else
			card.button.set(Ui.short(price) .. " $", Ui.buyColor(money >= price))
		end
	end
end

local hiring = false
local function hire(id: string)
	if hiring then
		return
	end
	hiring = true
	pcall(function()
		Remotes:WaitForChild("HireWorker"):InvokeServer(id)
	end)
	task.wait(0.4) -- un doble clic no sustituye a dos obreros
	hiring = false
end

for tier, cfg in ipairs(Config.Workers) do
	local share = 1 / #Config.Workers
	local card = Ui.panel(window.body, cfg.color:Lerp(Color3.fromRGB(70, 90, 190), 0.45), 16, { Size = UDim2.new(share, -10, 1, -104), Position = UDim2.new((tier - 1) * share, 5, 0, 40) })
	Ui.outline(card, 3)
	local viewport = Ui.new("ViewportFrame", card, {
		Size = UDim2.new(1, -10, 0, 160),
		Position = UDim2.fromOffset(5, 5),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 180),
		LightColor = Color3.fromRGB(255, 245, 230),
		LightDirection = Vector3.new(1, -1, 0.6),
	})
	Ui.text(card, cfg.name, { Size = UDim2.new(1, -12, 0, 26), Position = UDim2.fromOffset(6, 166), Font = Ui.TITLE })
	cards[tier] = {
		cfg = cfg,
		viewport = viewport,
		income = Ui.text(card, "", { Size = UDim2.new(1, -12, 0, 26), Position = UDim2.fromOffset(6, 194), Font = Ui.TITLE, TextColor3 = Color3.fromRGB(160, 255, 130) }),
		note = Ui.text(card, "", { Size = UDim2.new(1, -10, 0, 18), Position = UDim2.fromOffset(5, 246), TextColor3 = Color3.fromRGB(255, 225, 150) }),
		button = Ui.button(card, "", Ui.Colors.green, { Size = UDim2.new(1, -12, 0, 46), Position = UDim2.new(0, 6, 1, -52) }, function()
			hire(cfg.id)
		end),
	}
	Ui.text(card, "💥 " .. cfg.damage .. " + " .. math.floor(cfg.share * 100 + 0.5) .. " % de tu mazo", { Size = UDim2.new(1, -12, 0, 20), Position = UDim2.fromOffset(6, 223) })
end

-- Las fotos se hacen la primera vez que abres la ventana
local photographed = false
local function takePhotos()
	if photographed then
		return
	end
	photographed = true
	for _, card in ipairs(cards) do
		local world = Ui.new("WorldModel", card.viewport)
		local character = buildAvatar(card.cfg)
		character:PivotTo(CFrame.Angles(0, math.rad(180 + 18), 0))
		character.Parent = world
		local animator = character.Humanoid:FindFirstChildOfClass("Animator")
		for _, a in ipairs({ IDLE, HOLD }) do
			local track = animator:LoadAnimation(a)
			track.Looped = true
			track:Play()
		end
		-- Que quepa el mazo
		card.viewport.CurrentCamera = Ui.new("Camera", card.viewport, { FieldOfView = 40, CFrame = CFrame.lookAt(Vector3.new(0, 0.6, 9), Vector3.new(0, 0.75, 0)) })
	end
end

function window.onOpen()
	takePhotos()
	refresh()
end
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt:GetAttribute("OpenWorkers") then
		window.open()
	end
end)
player.AttributeChanged:Connect(function(name)
	if window.gui.Enabled and (name == "Money" or name == "Workers" or name == "Pases" or name == "Rebirths") then
		refresh()
	end
end)