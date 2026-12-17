--[[
	Workers (cliente): los obreros que has contratado.
	1) Sus avatares: te siguen y van a picar el bloque que dice el servidor
	   (WorkerService). Son solo dibujo: cada jugador los mueve en su pantalla.
	2) La ventana para contratarlos, que se abre en la tienda (atributo OpenWorkers).
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local characters = ReplicatedStorage:WaitForChild("Personas")
local hammers = ReplicatedStorage:WaitForChild("MazosVista", 60)

local player = Players.LocalPlayer

------------------------------------------------------------------
-- Avatares
------------------------------------------------------------------

local VIEW_DISTANCE = 170 -- más lejos no se dibujan
-- A los lados: detrás taparían la cámara
local FORMATION = { Vector3.new(-4.5, 0, 2), Vector3.new(4.5, 0, 2), Vector3.new(-8.5, 0, 3.5), Vector3.new(8.5, 0, 3.5) }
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
			nextWall = 0,
			room = 1, -- parte de la formación que cabe antes de la pared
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

-- El servidor manda a un obrero a un bloque (o le dice que golpee).
-- center y ring: centro y medidas del edificio, para rodearlo
Remotes.Effects.OnClientEvent:Connect(function(kind: string, userId, slot, stand, target, swinging, center, ring)
	if kind ~= "worker" then
		return
	end
	local owner = Players:GetPlayerByUserId(userId)
	local worker = owner and crews[owner] and crews[owner][slot]
	if not worker then
		return
	end
	worker.stand, worker.target, worker.center, worker.ring = stand, target, center, ring
	if swinging then
		worker.busyUntil = os.clock() + 2.5
		-- Si aún no ha llegado, no golpea al aire
		if ((worker.position - stand) * Vector3.new(1, 0, 1)).Magnitude < 2 then
			worker.swing:Play(0.05)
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
local wallParams = RaycastParams.new()
wallParams.RespectCanCollide = true
wallParams.FilterType = Enum.RaycastFilterType.Exclude

local FLAT = Vector3.new(1, 0, 1)
local SHOP_HALF = Config.Shop.Size / 2

local function insideShop(position: Vector3): boolean
	local offset = position - Config.Shop.Position
	return math.abs(offset.X) < SHOP_HALF.X + 2 and math.abs(offset.Z) < SHOP_HALF.Z + 1
end

-- Dónde se pone un obrero cuando va contigo
local function followGoal(worker, slot: number, crew, ownerRoot: BasePart, now: number): Vector3
	if insideShop(ownerRoot.Position) then
		-- Dentro no caben: esperan al lado de la puerta
		return Config.Shop.Position + Vector3.new(-SHOP_HALF.X - 6, 0, 8 + slot * 3)
	end
	local offset = CFrame.lookAlong(Vector3.zero, crew.heading):VectorToWorldSpace(FORMATION[slot])
	-- Si hay una pared en medio, se queda en tu lado
	if now >= worker.nextWall then
		worker.nextWall = now + 0.2
		local hit = workspace:Raycast(ownerRoot.Position, offset, wallParams)
		worker.room = hit and math.max(0.2, (hit.Distance - 1.5) / offset.Magnitude) or 1
	end
	return ownerRoot.Position + offset * worker.room
end

local function moveWorker(worker, slot: number, crew, ownerRoot: BasePart, now: number, dt: number)
	local working = now < worker.busyUntil
	local goal = working and worker.stand or followGoal(worker, slot, crew, ownerRoot, now)
	if crew.jumped or ((goal - worker.position) * FLAT).Magnitude > 70 then
		worker.position = goal -- te has teletransportado
		worker.nextRay = 0
	end
	-- Camino hasta el sitio, rodeando el edificio en vez de atravesarlo
	local nextPoint, distance = goal, ((goal - worker.position) * FLAT).Magnitude
	if worker.center and distance > 1 then
		local route, length = Config.WorkerRoute(worker.center, worker.ring, worker.position, goal)
		nextPoint, distance = route[1], length
	end
	-- Espera a que te alejes un poco antes de andar, para que no tiemble
	if distance > (working and 0.5 or 4) then
		worker.moving = true
	elseif distance < (working and 0.2 or 0.8) then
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
		local facing = ((working and worker.target or ownerRoot.Position) - worker.position) * FLAT
		if facing.Magnitude > 0.5 then
			worker.look = facing.Unit
		end
	end
	-- Pies en el suelo (sin subirse a los escombros ni a los mostradores)
	if now >= worker.nextRay then
		worker.nextRay = now + 0.2
		local top = working and 4 or ownerRoot.Position.Y - 0.5
		local hit = workspace:Raycast(Vector3.new(worker.position.X, top, worker.position.Z), Vector3.new(0, -30, 0), groundParams)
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

RunService.Heartbeat:Connect(function(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	local ignore = { folder } -- si no, se subían encima de sí mismos
	for _, owner in ipairs(Players:GetPlayers()) do
		if owner.Character then
			table.insert(ignore, owner.Character)
		end
	end
	wallParams.FilterDescendantsInstances = ignore
	ignore = table.clone(ignore)
	table.insert(ignore, workspace:FindFirstChild("Obras"))
	groundParams.FilterDescendantsInstances = ignore
	for _, owner in ipairs(Players:GetPlayers()) do
		local key = owner:GetAttribute("Workers") or ""
		local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
		-- En modo ligero solo se ven los tuyos
		local hidden = owner ~= player and player:GetAttribute("Ligero")
		if key == "" or hidden or not root or (root.Position - camera.CFrame.Position).Magnitude > VIEW_DISTANCE then
			if crews[owner] then
				removeCrew(owner)
			end
			continue
		end
		if not crews[owner] or crews[owner].key ~= key then
			createCrew(owner, key, root.Position - Vector3.new(0, 3, 0))
			crews[owner].heading = (root.CFrame.LookVector * FLAT + Vector3.new(0, 0, 0.001)).Unit
		end
		local crew = crews[owner]
		-- La formación mira hacia donde andas, no hacia donde giras: así no dan
		-- vueltas a tu alrededor cada vez que te mueves un poco
		local velocity = root.AssemblyLinearVelocity * FLAT
		if velocity.Magnitude > 4 then
			local turned = crew.heading:Lerp(velocity.Unit, 1 - math.exp(-3 * dt))
			crew.heading = turned.Magnitude > 0.05 and turned.Unit or velocity.Unit
		end
		crew.jumped = crew.last ~= nil and (root.Position - crew.last).Magnitude > 25
		crew.last = root.Position
		for slot, worker in ipairs(crew) do
			moveWorker(worker, slot, crew, root, now, dt)
		end
	end
end)
Players.PlayerRemoving:Connect(removeCrew)

------------------------------------------------------------------
-- Ventana para contratar
------------------------------------------------------------------

local GOLD = Color3.fromRGB(255, 200, 40)
local RED = Color3.fromRGB(220, 70, 70)
local GREY = Color3.fromRGB(90, 90, 100)
local BLUE = Color3.fromRGB(80, 150, 230)
local TITLE_FONT = Enum.Font.LuckiestGuy

local function decorate(frame: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(10, 10, 14)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
end

local function gradient(frame: GuiObject, top: Color3, bottom: Color3)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(top, bottom)
	g.Rotation = 90
	g.Parent = frame
	return g
end

local function label(parent, text: string, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextScaled = true
	l.Text = text
	for k, v in pairs(props) do
		l[k] = v
	end
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Transparency = 0.3
	stroke.Parent = l
	l.Parent = parent
	return l
end

local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresObreros"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")
local uiScale = Instance.new("UIScale")
uiScale.Parent = gui
local function fitScreen()
	local camera = workspace.CurrentCamera
	if camera then
		local size = camera.ViewportSize
		uiScale.Scale = math.clamp(math.min((size.Y - 58) / 420, size.X / 800), 0.5, 1.1)
	end
end
fitScreen()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScreen)
end

local window = Instance.new("Frame")
window.Size = UDim2.fromOffset(770, 400)
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.BackgroundColor3 = Color3.new(1, 1, 1)
gradient(window, Color3.fromRGB(52, 52, 70), Color3.fromRGB(24, 24, 32))
decorate(window, 18)
window.Parent = gui
local windowScale = Instance.new("UIScale")
windowScale.Parent = window
label(window, "👷 CONTRATA OBREROS", {
	Size = UDim2.fromOffset(380, 38),
	Position = UDim2.fromOffset(20, 12),
	Font = TITLE_FONT,
	TextColor3 = GOLD,
	TextXAlignment = Enum.TextXAlignment.Left,
})
local moneyLabel = label(window, "", {
	Size = UDim2.fromOffset(270, 24),
	Position = UDim2.new(1, -345, 0, 20),
	TextColor3 = Color3.fromRGB(140, 255, 140),
	TextXAlignment = Enum.TextXAlignment.Right,
})
local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(44, 44)
close.Position = UDim2.new(1, -56, 0, 10)
close.BackgroundColor3 = Color3.new(1, 1, 1)
close.Text = ""
gradient(close, RED, Color3.fromRGB(150, 45, 45))
decorate(close, 10)
close.Parent = window
label(close, "X", { Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.16), Font = TITLE_FONT })
label(window, "Van contigo y golpean tu obra cuando estás en ella. Tu Fuerza los hace más fuertes.", {
	Size = UDim2.new(1, -40, 0, 18),
	Position = UDim2.fromOffset(20, 56),
	Font = Enum.Font.GothamMedium,
	TextXAlignment = Enum.TextXAlignment.Left,
})
local teamLabel = label(window, "", {
	Size = UDim2.new(1, -40, 0, 20),
	Position = UDim2.new(0, 20, 1, -32),
	TextColor3 = Color3.fromRGB(255, 225, 140),
})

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

local cards = {}
local function refresh()
	local money = player:GetAttribute("Money") or 0
	local list, weakest = myWorkers()
	local full = #list >= Config.MaxWorkers(player)
	moneyLabel.Text = "💰 " .. Config.FormatMoney(money) .. " $"
	local names = {}
	for _, tier in ipairs(list) do
		table.insert(names, Config.Workers[tier].name)
	end
	teamLabel.Text = "TU EQUIPO " .. #list .. "/" .. Config.MaxWorkers(player) .. (#list > 0 and ":  " .. table.concat(names, " · ") or "")
	for tier, card in ipairs(cards) do
		local price = Config.FormatMoney(card.cfg.price) .. " $"
		local color
		card.note.Text = ""
		if full and tier <= weakest then
			card.text.Text, color = "EQUIPO LLENO", GREY
		else
			card.text.Text = price
			color = money < card.cfg.price and RED or full and BLUE or GOLD
			if full then
				card.note.Text = "Sustituye a: " .. Config.Workers[weakest].name
			end
		end
		card.gradient.Color = ColorSequence.new(color, color:Lerp(Color3.new(), 0.35))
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
	local card = Instance.new("Frame")
	card.Size = UDim2.fromOffset(140, 270)
	card.Position = UDim2.fromOffset(17 + (tier - 1) * 149, 86)
	card.BackgroundColor3 = Color3.new(1, 1, 1)
	gradient(card, Color3.fromRGB(62, 62, 80), Color3.fromRGB(34, 34, 44))
	decorate(card, 12)
	card.Parent = window
	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.new(1, -14, 0, 134)
	viewport.Position = UDim2.fromOffset(7, 7)
	viewport.BackgroundColor3 = cfg.color:Lerp(Color3.fromRGB(60, 66, 84), 0.65)
	viewport.Ambient = Color3.fromRGB(170, 170, 180)
	viewport.LightColor = Color3.fromRGB(255, 245, 230)
	viewport.LightDirection = Vector3.new(1, -1, 0.6)
	viewport.Parent = card
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = viewport
	label(card, cfg.name, {
		Size = UDim2.new(1, -12, 0, 22),
		Position = UDim2.fromOffset(6, 146),
		Font = TITLE_FONT,
		TextColor3 = cfg.color,
	})
	label(card, "💥 " .. cfg.damage .. " + " .. cfg.share * 100 .. " % de tu mazo", {
		Size = UDim2.new(1, -12, 0, 18),
		Position = UDim2.fromOffset(6, 172),
	})
	local note = label(card, "", {
		Size = UDim2.new(1, -10, 0, 14),
		Position = UDim2.fromOffset(5, 196),
		Font = Enum.Font.Gotham,
		TextColor3 = Color3.fromRGB(255, 190, 130),
	})
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, -14, 0, 44)
	button.Position = UDim2.new(0, 7, 1, -51)
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	button.Text = ""
	button.AutoButtonColor = true
	local g = gradient(button, GOLD, GOLD)
	decorate(button, 10)
	button.Parent = card
	local text = label(button, "", { Size = UDim2.new(1, -10, 1, -14), Position = UDim2.fromOffset(5, 8), Font = TITLE_FONT })
	button.Activated:Connect(function()
		hire(cfg.id)
	end)
	cards[tier] = { cfg = cfg, viewport = viewport, text = text, note = note, gradient = g }
end

-- Las fotos se hacen la primera vez que abres la ventana
local photographed = false
local function takePhotos()
	if photographed then
		return
	end
	photographed = true
	for _, card in ipairs(cards) do
		local world = Instance.new("WorldModel")
		world.Parent = card.viewport
		local character = buildAvatar(card.cfg)
		character:PivotTo(CFrame.Angles(0, math.rad(180 + 18), 0))
		character.Parent = world
		local animator = character.Humanoid:FindFirstChildOfClass("Animator")
		for _, a in ipairs({ IDLE, HOLD }) do
			local track = animator:LoadAnimation(a)
			track.Looped = true
			track:Play()
		end
		local camera = Instance.new("Camera")
		camera.FieldOfView = 40
		camera.CFrame = CFrame.lookAt(Vector3.new(0, 1.2, 11.5), Vector3.new(0, 0.9, 0)) -- que quepa el mazo
		camera.Parent = card.viewport
		card.viewport.CurrentCamera = camera
	end
end

local function hide()
	gui.Enabled = false
end
close.Activated:Connect(hide)
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt:GetAttribute("OpenWorkers") and not gui.Enabled then
		takePhotos()
		refresh()
		player:SetAttribute("Ventana", "obreros")
		gui.Enabled = true
		windowScale.Scale = 0.7
		TweenService:Create(windowScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end)
player.AttributeChanged:Connect(function(name)
	if name == "Ventana" and player:GetAttribute("Ventana") ~= "obreros" then
		hide()
	elseif gui.Enabled and (name == "Money" or name == "Workers" or name == "Pases") then
		refresh()
	end
end)
-- Si te alejas de la tienda, se cierra sola
RunService.Heartbeat:Connect(function()
	if gui.Enabled then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root or (root.Position - Config.Shop.Position).Magnitude > 45 then
			hide()
		end
	end
end)
