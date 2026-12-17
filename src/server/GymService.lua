--[[
	GymService: el GIMNASIO DE OBRA (Config.Gym), al oeste del parque.

	- Puestos compartidos (sacos, neumático, sentadilla, dominadas y banca), dos de cada.
	  Con el ProximityPrompt te colocas; cada repetición (Remotes.GymLift) da
	  Fuerza = xp de tu pesa × mult del puesto. Los mejores piden Fuerza o rebirths.
	- Todos ven a todos: el servidor mueve los brazos, la carga y el cuerpo en cada
	  repetición, y saca "+N 💪" encima de cada jugador.
	- Marcador "MÁS FUERTES DEL SERVIDOR", Toño el entrenador y Bruno, que vende pesas
	  (abre la pestaña PESAS del inventario: Gym.client.lua).
	- Atributos del jugador: Puesto (nombre del puesto) y PuestoMult.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local ShopService = require(script.Parent.ShopService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local GymService = {}

local G = Config.Gym
local C = CFrame.new(G.Position) -- +X = la entrada
local RGB = Color3.fromRGB
local M = Enum.Material
local UP = CFrame.Angles(0, 0, math.rad(90)) -- cilindro de pie
local STEEL, YELLOW, ORANGE, DARK = RGB(150, 158, 170), RGB(255, 196, 40), RGB(245, 120, 30), RGB(40, 42, 50)
local TIER = { RGB(120, 200, 110), RGB(90, 170, 255), RGB(255, 196, 40), RGB(255, 120, 60), RGB(190, 90, 255) }

local model = Instance.new("Model")
model.Name = "Gimnasio"

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, props): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = M.SmoothPlastic
	p.Size = size
	p.CFrame = cf
	p.Color = color
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = model
	return p
end
local function tube(a: Vector3, b: Vector3, thick: number?, color: Color3?)
	local length = (b - a).Magnitude
	return part("Tubo", Vector3.new(length, thick or 0.45, thick or 0.45), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), color or STEEL, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
end
local function write(target: BasePart, face: Enum.NormalId, lines, ppm: number?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = ppm or 40
	gui.LightInfluence = 0
	gui.Parent = target
	local labels = {}
	for _, line in ipairs(lines) do
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0.04, line[2])
		l.Size = UDim2.fromScale(0.92, line[3])
		l.Font = Enum.Font.LuckiestGuy
		l.TextScaled = true
		l.TextColor3 = line[4] or Color3.new(1, 1, 1)
		l.TextStrokeTransparency = 0.4
		l.TextXAlignment = line[5] or Enum.TextXAlignment.Center
		l.Text = line[1]
		l.Parent = gui
		table.insert(labels, l)
	end
	return labels
end

------------------------------------------------------------------
-- El recinto
------------------------------------------------------------------

local W, D = G.Size.X, G.Size.Z

local function buildPlace()
	-- Suelo de goma con borde de rayas amarillas y negras
	part("Suelo", Vector3.new(W, 0.4, D), C * CFrame.new(0, 0.2, 0), RGB(46, 48, 56), { Material = M.Rubber })
	for i = 0, math.floor(W / 2) - 1 do
		for _, z in ipairs({ -D / 2 + 0.6, D / 2 - 0.6 }) do
			part("Raya", Vector3.new(2, 0.06, 1.2), C * CFrame.new(-W / 2 + 1 + i * 2, 0.43, z), i % 2 == 0 and YELLOW or DARK, { CastShadow = false })
		end
	end
	part("Pasillo", Vector3.new(W - 4, 0.05, 8), C * CFrame.new(0, 0.43, 0), RGB(70, 74, 86), { CastShadow = false })

	-- Andamios al fondo y a los lados, con tablones y redes
	local function scaffold(from: Vector3, to: Vector3)
		local dir = (to - from).Unit
		local length = (to - from).Magnitude
		local steps = math.floor(length / 6)
		for k = 0, steps do
			local p = from + dir * (length * k / steps)
			tube(p, p + Vector3.new(0, 15, 0))
		end
		for _, y in ipairs({ 0.4, 7.5, 15 }) do
			tube(from + Vector3.new(0, y, 0), to + Vector3.new(0, y, 0))
		end
		local middle = (from + to) / 2
		part("Tablon", Vector3.new(length, 0.4, 2.6), CFrame.lookAt(middle + Vector3.new(0, 7.8, 0), middle + Vector3.new(0, 7.8, 0) + dir) * CFrame.Angles(0, math.rad(90), 0), RGB(176, 126, 70), { Material = M.WoodPlanks })
		part("Red", Vector3.new(length, 6.4, 0.1), CFrame.lookAt(middle + Vector3.new(0, 11.3, 0), middle + Vector3.new(0, 11.3, 0) + dir) * CFrame.Angles(0, math.rad(90), 0), RGB(80, 190, 90), { Transparency = 0.45, CastShadow = false })
	end
	local function at(x: number, z: number): Vector3
		return (C * CFrame.new(x, 0, z)).Position
	end
	scaffold(at(-W / 2, -D / 2), at(-W / 2, D / 2))
	scaffold(at(-W / 2, -D / 2), at(W / 2 - 4, -D / 2))
	scaffold(at(-W / 2, D / 2), at(W / 2 - 4, D / 2))

	-- Arco de vigas en la entrada con el cartel grande
	for _, z in ipairs({ -10, 10 }) do
		part("Columna", Vector3.new(1.4, 17, 1.4), C * CFrame.new(W / 2, 8.5, z), YELLOW, { Material = M.Metal })
		part("Zapata", Vector3.new(2.6, 0.8, 2.6), C * CFrame.new(W / 2, 0.4, z), DARK, { Material = M.Concrete })
	end
	part("Viga", Vector3.new(1.6, 1.6, 24), C * CFrame.new(W / 2, 17.4, 0), YELLOW, { Material = M.Metal })
	local sign = part("Cartel", Vector3.new(0.8, 5.4, 22), C * CFrame.new(W / 2 + 0.2, 13.6, 0), DARK)
	part("MarcoCartel", Vector3.new(0.6, 6.1, 22.7), C * CFrame.new(W / 2 + 0.1, 13.6, 0), ORANGE)
	for _, face in ipairs({ Enum.NormalId.Right, Enum.NormalId.Left }) do
		write(sign, face, { { "💪 GIMNASIO", 0.04, 0.62, YELLOW }, { "¡Entrena tu FUERZA con todos!", 0.68, 0.26 } })
	end

	-- Focos en las esquinas
	for _, corner in ipairs({ { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }) do
		local x, z = corner[1] * (W / 2 - 2), corner[2] * (D / 2 - 2)
		part("Poste", Vector3.new(0.6, 18, 0.6), C * CFrame.new(x, 9, z), DARK, { Material = M.Metal })
		local lamp = part("Foco", Vector3.new(2.4, 1.4, 1), CFrame.lookAt((C * CFrame.new(x, 18, z)).Position, G.Position) * CFrame.Angles(math.rad(-30), 0, 0), RGB(255, 245, 200), { Material = M.Neon })
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Angle = 70
		light.Range = 40
		light.Brightness = 1.4
		light.Color = RGB(255, 240, 210)
		light.Parent = lamp
	end

	-- Bidones, palés y sacos de adorno
	for i, spot in ipairs({ { -21, -18 }, { -19, -18 }, { -21, 18 }, { 20, -19 }, { 22, 19 } }) do
		part("Bidon", Vector3.new(3.2, 2.2, 2.2), C * CFrame.new(spot[1], 1.8, spot[2]) * UP, i % 2 == 0 and RGB(40, 110, 200) or ORANGE, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
	end
	for _, spot in ipairs({ { 18, -19 }, { -17, 19 } }) do
		part("Pale", Vector3.new(4, 0.5, 3.4), C * CFrame.new(spot[1], 0.65, spot[2]), RGB(190, 150, 95), { Material = M.WoodPlanks })
		for k = 0, 2 do
			part("Saco", Vector3.new(1.6, 0.7, 2.8), C * CFrame.new(spot[1] - 1 + (k % 2) * 2, 1.25 + math.floor(k / 2) * 0.7, spot[2]), RGB(222, 215, 198), { Material = M.Fabric })
		end
	end
end

------------------------------------------------------------------
-- Puestos
------------------------------------------------------------------

local stations = {} -- { def, frame, prompt, load, rest, occupant }
local seats = {} -- seats[player] = puesto

-- Dónde va la carga en reposo y en las dos fases de la repetición (en el sistema del puesto)
local function buildStation(def, tier: number, side: number)
	local pos = (C * CFrame.new(def.x, 0, side * 13)).Position
	local frame = CFrame.lookAt(pos, pos + Vector3.new(0, 0, -side)) -- mira al pasillo
	local function local_(cf: CFrame): CFrame
		return frame * cf
	end
	local color = TIER[tier]
	local pad = part("Tarima", Vector3.new(5.6, 0.3, 5.6), local_(CFrame.new(0, 0.55, 0)), color:Lerp(DARK, 0.35), { Material = M.Rubber })
	-- Cartel con el nombre, lo que da y lo que pide
	local plate = part("Placa", Vector3.new(5, 2.2, 0.3), local_(CFrame.new(0, 8.6, 2.7)), DARK)
	tube((local_(CFrame.new(-2.3, 0.6, 2.8))).Position, (local_(CFrame.new(-2.3, 9.6, 2.8))).Position, 0.3, color)
	tube((local_(CFrame.new(2.3, 0.6, 2.8))).Position, (local_(CFrame.new(2.3, 9.6, 2.8))).Position, 0.3, color)
	local need = def.rebirths > 0 and "🔒 " .. def.rebirths .. " rebirth" or def.strength > 1 and "Fuerza " .. def.strength or "¡Para todos!"
	write(plate, Enum.NormalId.Front, { { def.name, 0.04, 0.42, color }, { "x" .. def.mult .. " 💪  ·  " .. need, 0.52, 0.4 } })

	local load, rest, seat
	local function weld(to: BasePart, p: BasePart)
		p.Anchored = false
		p.CanCollide = false
		p.Massless = true
		local w = Instance.new("WeldConstraint")
		w.Part0 = to
		w.Part1 = p
		w.Parent = p
	end
	if def.kind == "sacos" then
		for k = 0, 3 do
			part("Saco", Vector3.new(2.2, 0.8, 1.4), local_(CFrame.new(-2 + (k % 2) * 0.2, 1.1 + k * 0.8, 1.6) * CFrame.Angles(0, math.rad(k * 9), 0)), RGB(222, 215, 198), { Material = M.Fabric })
		end
		rest = CFrame.new(0, 1.15, -1.8)
		load = part("Carga", Vector3.new(2.4, 0.9, 1.4), local_(rest), RGB(230, 222, 205), { Material = M.Fabric })
		seat = { root = CFrame.new(0, 3.1, 0), load = { CFrame.new(0, 5.9, -0.3), CFrame.new(0, 6.9, -0.3) } }
	elseif def.kind == "neumatico" then
		rest = CFrame.new(0, 1.35, -3) * UP
		load = part("Carga", Vector3.new(1.5, 4.6, 4.6), local_(rest), RGB(30, 30, 34), { Shape = Enum.PartType.Cylinder, Material = M.Rubber })
		weld(load, part("Llanta", Vector3.new(1.6, 2.2, 2.2), load.CFrame, STEEL, { Shape = Enum.PartType.Cylinder, Material = M.Metal }))
		seat = { root = CFrame.new(0, 3.1, 0), load = { rest, CFrame.new(0, 2.9, -2.6) * CFrame.Angles(0, math.rad(90), 0) } }
	elseif def.kind == "sentadilla" then
		for _, x in ipairs({ -2.6, 2.6 }) do
			part("Poste", Vector3.new(0.5, 6.4, 0.5), local_(CFrame.new(x, 3.8, 0.6)), YELLOW, { Material = M.Metal })
		end
		rest = CFrame.new(0, 5.1, 0.6)
		load = part("Carga", Vector3.new(6.2, 0.5, 0.6), local_(rest), YELLOW, { Material = M.Metal })
		for _, x in ipairs({ -2.6, 2.6 }) do
			local block = part("Bloque", Vector3.new(0.9, 1.6, 1.6), load.CFrame * CFrame.new(x, 0, 0), RGB(160, 160, 155), { Material = M.Concrete })
			weld(load, block)
		end
		seat = { root = CFrame.new(0, 3.1, 0.6), drop = 1.3, load = { rest * CFrame.new(0, -1.3, 0), rest } }
	elseif def.kind == "dominadas" then
		for _, x in ipairs({ -2.6, 2.6 }) do
			tube((local_(CFrame.new(x, 0.6, 0))).Position, (local_(CFrame.new(x, 9.4, 0))).Position, 0.5)
		end
		load = tube((local_(CFrame.new(-2.9, 8.4, 0))).Position, (local_(CFrame.new(2.9, 8.4, 0))).Position, 0.4, color)
		load.Name = "Carga"
		rest = frame:ToObjectSpace(load.CFrame)
		seat = { root = CFrame.new(0, 5.0, 0), rise = 1.6 }
	else -- banco
		part("Banco", Vector3.new(1.8, 1.4, 5), local_(CFrame.new(0, 1.4, 0.4)), RGB(200, 40, 50), { Material = M.Leather })
		for _, x in ipairs({ -2.4, 2.4 }) do
			part("Poste", Vector3.new(0.4, 4.4, 0.4), local_(CFrame.new(x, 2.9, -0.6)), STEEL, { Material = M.Metal })
		end
		rest = CFrame.new(0, 5, -0.6)
		load = part("Carga", Vector3.new(6, 0.35, 0.35), local_(rest), STEEL, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
		for _, x in ipairs({ -2.2, 2.2 }) do
			local disc = part("Disco", Vector3.new(0.5, 2.2, 2.2), load.CFrame * CFrame.new(x, 0, 0), color, { Shape = Enum.PartType.Cylinder })
			weld(load, disc)
		end
		-- Tumbado boca arriba: la cabeza hacia el fondo del puesto
		seat = { root = CFrame.new(0, 2.7, 0.4) * CFrame.Angles(math.rad(90), 0, 0), load = { CFrame.new(0, 3.9, -0.6), CFrame.new(0, 5.1, -0.6) } }
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Entrenar"
	prompt.ObjectText = def.name .. " · x" .. def.mult
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad
	local station = { def = def, frame = frame, prompt = prompt, load = load, rest = rest, seat = seat }
	table.insert(stations, station)
	return station
end

------------------------------------------------------------------
-- Ponerse, levantar y quitarse
------------------------------------------------------------------

-- Brazos: animaciones de Roblox que ya trae todo avatar (el rig nuevo usa
-- AnimationConstraint y no deja moverlos con C0). Las pista va en el Animator del
-- personaje: la ven todos.
local ANIMATIONS = { lift = "rbxassetid://507770677", hang = "rbxassetid://507765644" } -- celebrar y trepar
local tracks = {} -- tracks[player][nombre]

local function track(player: Player, name: string): AnimationTrack?
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local list = tracks[player]
	if not list or list.animator ~= animator then
		list = { animator = animator }
		tracks[player] = list
	end
	if not list[name] then
		local animation = Instance.new("Animation")
		animation.AnimationId = ANIMATIONS[name]
		local ok, loaded = pcall(animator.LoadAnimation, animator, animation)
		if not ok then
			return nil
		end
		loaded.Priority = Enum.AnimationPriority.Action
		list[name] = loaded
	end
	return list[name]
end

local function stopTracks(player: Player)
	for name, loaded in pairs(tracks[player] or {}) do
		if name ~= "animator" then
			loaded:Stop(0.2)
		end
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function GymService.Leave(player: Player)
	local station = seats[player]
	if not station then
		return
	end
	seats[player] = nil
	station.occupant = nil
	station.prompt.Enabled = true
	station.load.CFrame = station.frame * station.rest
	player:SetAttribute("Puesto", nil)
	player:SetAttribute("PuestoMult", nil)
	local character = player.Character
	local root = rootOf(player)
	if character and root then
		stopTracks(player)
		root.Anchored = false
		character:PivotTo(station.frame * CFrame.new(0, 3.2, -4.5) * CFrame.Angles(0, math.rad(180), 0))
	end
end

local function sit(player: Player, station)
	local def = station.def
	local profile = DataService.Get(player)
	local root = rootOf(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not profile or not root or not humanoid or humanoid.Health <= 0 or station.occupant then
		return
	end
	if profile.rebirths < def.rebirths then
		Remotes.Notify:FireClient(player, "🔒 Necesitas " .. def.rebirths .. " rebirth para este puesto")
		return
	end
	local strength = DataService.GetStatLevel(player, "Fuerza")
	if strength < def.strength then
		Remotes.Notify:FireClient(player, "🔒 Necesitas Fuerza " .. def.strength .. " (tienes " .. strength .. ")")
		return
	end
	GymService.Leave(player)
	seats[player] = station
	station.occupant = player
	station.prompt.Enabled = false
	humanoid:UnequipTools()
	root.Anchored = true
	player.Character:PivotTo(station.frame * station.seat.root)
	if station.seat.rise then -- colgado de la barra
		local hang = track(player, "hang")
		if hang then
			hang.Looped = true
			hang:Play(0.2)
		end
	end
	if station.seat.load then
		station.load.CFrame = station.frame * station.seat.load[station.seat.drop and 2 or 1]
	end
	player:SetAttribute("Puesto", def.name)
	player:SetAttribute("PuestoMult", def.mult)
end

-- "+N 💪" encima del jugador: lo ven todos
local function floatText(root: BasePart, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(110, 34)
	gui.StudsOffset = Vector3.new(math.random(-10, 10) / 10, 3.2, 0)
	gui.MaxDistance = 60
	gui.AlwaysOnTop = false
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.LuckiestGuy
	label.TextScaled = true
	label.TextColor3 = RGB(255, 170, 80)
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = gui
	gui.Parent = root
	TweenService:Create(gui, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { StudsOffset = gui.StudsOffset + Vector3.new(0, 2.2, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1, gui.Destroy, gui)
end

-- Una repetición: baja y sube (la carga, el cuerpo y los brazos)
local function animate(player: Player, station)
	local seat = station.seat
	local root = rootOf(player)
	if not root then
		return
	end
	local down, up = TweenInfo.new(0.22, Enum.EasingStyle.Quad), TweenInfo.new(0.3, Enum.EasingStyle.Back)
	local arms = not seat.rise and track(player, "lift")
	if arms then
		arms:Play(0.08)
		task.delay(0.42, arms.Stop, arms, 0.2)
	end
	local base = station.frame * seat.root
	if seat.drop then -- sentadilla: baja el cuerpo con la viga
		TweenService:Create(root, down, { CFrame = base * CFrame.new(0, -seat.drop, 0) }):Play()
		TweenService:Create(station.load, down, { CFrame = station.frame * seat.load[1] }):Play()
		task.wait(0.24)
		TweenService:Create(root, up, { CFrame = base }):Play()
		TweenService:Create(station.load, up, { CFrame = station.frame * seat.load[2] }):Play()
	elseif seat.rise then -- dominadas: sube el cuerpo hasta la barra
		TweenService:Create(root, up, { CFrame = base * CFrame.new(0, seat.rise, 0) }):Play()
		task.wait(0.3)
		TweenService:Create(root, down, { CFrame = base }):Play()
	else
		TweenService:Create(station.load, up, { CFrame = station.frame * seat.load[2] }):Play()
		task.wait(0.3)
		TweenService:Create(station.load, down, { CFrame = station.frame * seat.load[1] }):Play()
	end
end

local lastRep = {}
local function lift(player: Player)
	local station = seats[player]
	local profile = DataService.Get(player)
	local root = rootOf(player)
	if not station or not profile or not root then
		return
	end
	local now = os.clock()
	if lastRep[player] and now - lastRep[player] < G.RepCooldown * 0.85 then
		return
	end
	lastRep[player] = now
	local weight = Config.GetTool(profile.weight)
	local xp = math.floor((weight and weight.xp or 1) * station.def.mult * 10 + 0.5) / 10
	local level = DataService.AddXp(player, "Fuerza", xp)
	Remotes.Effects:FireClient(player, "lift", xp)
	if level then
		Remotes.Effects:FireClient(player, "statup", "Fuerza", level)
	end
	floatText(root, "+" .. xp .. " 💪")
	task.spawn(animate, player, station)
end

------------------------------------------------------------------
-- Marcador, entrenador y tienda de pesas
------------------------------------------------------------------

local board = nil
local function buildBoard()
	local part_ = part("Marcador", Vector3.new(0.6, 10, 15), C * CFrame.new(-W / 2 + 1.2, 9, 0), DARK)
	part("MarcoMarcador", Vector3.new(0.5, 10.7, 15.7), C * CFrame.new(-W / 2 + 1.1, 9, 0), YELLOW)
	local lines = { { "💪 MÁS FUERTES DEL SERVIDOR", 0.02, 0.13, YELLOW } }
	for i = 1, 8 do
		table.insert(lines, { "", 0.17 + (i - 1) * 0.102, 0.09, i == 1 and YELLOW or Color3.new(1, 1, 1), Enum.TextXAlignment.Left })
	end
	board = write(part_, Enum.NormalId.Right, lines, 30)
end
local function refreshBoard()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if DataService.Get(player) then
			table.insert(list, { player.DisplayName, DataService.GetStatLevel(player, "Fuerza") })
		end
	end
	table.sort(list, function(a, b)
		return a[2] > b[2]
	end)
	for i = 1, 8 do
		local entry = list[i]
		board[i + 1].Text = entry and i .. ". " .. entry[1] .. "  ·  Fuerza " .. entry[2] or ""
	end
end

local function buildPeople()
	-- Toño, el entrenador, junto a la entrada
	ShopService.Shopkeeper("Toño", "Obrero3", (C * CFrame.new(W / 2 - 5, 0.4, -6)).Position, Vector3.new(1, 0, 0), {
		"¡Vamos, que ese saco no se levanta solo!",
		"Más Fuerza = más daño con el mazo 💥",
		"Yo de joven levantaba hormigoneras",
		"¡Una más! ¡Y otra! ¡Y otra!",
		"Mejor pesa = subes más rápido",
		"Si te cansas, bebe agua... y sigue",
		"Los puestos del fondo son para los duros",
	})
	-- Bruno vende pesas, al fondo, detrás de su mostrador
	local counter = part("Mostrador", Vector3.new(3, 3.2, 9), C * CFrame.new(-W / 2 + 7, 2, 0), ORANGE)
	part("Encimera", Vector3.new(3.6, 0.35, 9.6), C * CFrame.new(-W / 2 + 7, 3.75, 0), DARK)
	write(counter, Enum.NormalId.Right, { { "🏋️ PESAS", 0.1, 0.5, YELLOW }, { "¡Sube más rápido!", 0.64, 0.26 } })
	for k = 0, 2 do -- pesas de muestra encima
		local cfg = Config.Weights[k * 6 + 3]
		local bar = part("Muestra", Vector3.new(2.6, 0.2, 0.2), C * CFrame.new(-W / 2 + 7, 4.3, -3 + k * 3) * CFrame.Angles(0, math.rad(90), 0), STEEL, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
		for _, x in ipairs({ -1, 1 }) do
			part("Disco", Vector3.new(0.25, cfg.size * 0.5, cfg.size * 0.5), bar.CFrame * CFrame.new(x * 0.9, 0, 0), cfg.color, { Shape = Enum.PartType.Cylinder, Material = cfg.material or M.SmoothPlastic })
		end
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ver las " .. #Config.Weights .. " pesas"
	prompt.ObjectText = "Bruno, el de las pesas"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OpenWeights", true)
	prompt.Parent = counter
	ShopService.Shopkeeper("Bruno", "Max", (C * CFrame.new(-W / 2 + 3.6, 0.4, 0)).Position, Vector3.new(1, 0, 0), {
		"¿Buscas una pesa mejor?",
		"Tengo " .. #Config.Weights .. " pesas, de hierro a infinita",
		"La pesa multiplica todo lo que entrenas",
		"Las mejores piden rebirths, ¡ojo!",
		"Esta de lava quema, no la toques",
	})
end

-- Quita la hierba del terreno (atraviesa el suelo) y los árboles que caían dentro
local function clearArea()
	local half = Vector3.new(W / 2 + 4, 0, D / 2 + 4)
	local region = Region3.new(G.Position - half - Vector3.new(0, 8, 0), G.Position + half + Vector3.new(0, 4, 0)):ExpandToGrid(4)
	for _, material in ipairs({ Enum.Material.Grass, Enum.Material.LeafyGrass }) do
		workspace.Terrain:ReplaceMaterial(region, 4, material, Enum.Material.Ground)
	end
	local world = workspace:FindFirstChild("Mundo")
	local nature = world and world:WaitForChild("Naturaleza", 30)
	if not nature then
		return
	end
	task.wait(3) -- WorldService la llena poco a poco
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { nature }
	for _, hit in ipairs(workspace:GetPartBoundsInBox(C * CFrame.new(0, 8, 0), Vector3.new(W + 4, 16, D + 4), params)) do
		local top = hit
		while top.Parent and top.Parent ~= nature do
			top = top.Parent
		end
		if top.Parent then
			top:Destroy()
		end
	end
end

function GymService.Start()
	task.spawn(clearArea)
	buildPlace()
	for tier, def in ipairs(G.Stations) do
		for _, side in ipairs({ -1, 1 }) do
			local station = buildStation(def, tier, side)
			station.prompt.Triggered:Connect(function(player)
				sit(player, station)
			end)
		end
	end
	buildBoard()
	model.Parent = workspace
	buildPeople()
	CollectionService:AddTag(model, "Gimnasio")

	local liftRemote = Instance.new("RemoteEvent")
	liftRemote.Name = "GymLift"
	liftRemote.OnServerEvent:Connect(lift)
	liftRemote.Parent = Remotes
	local leaveRemote = Instance.new("RemoteEvent")
	leaveRemote.Name = "GymLeave"
	leaveRemote.OnServerEvent:Connect(GymService.Leave)
	leaveRemote.Parent = Remotes

	local function watch(player: Player)
		player.CharacterRemoving:Connect(function()
			local station = seats[player]
			if station then
				seats[player] = nil
				station.occupant = nil
				station.prompt.Enabled = true
				station.load.CFrame = station.frame * station.rest
				player:SetAttribute("Puesto", nil)
				player:SetAttribute("PuestoMult", nil)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in ipairs(Players:GetPlayers()) do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local station = seats[player]
		if station then
			station.occupant = nil
			station.prompt.Enabled = true
			station.load.CFrame = station.frame * station.rest
		end
		seats[player] = nil
		lastRep[player] = nil
		tracks[player] = nil
	end)
	task.spawn(function()
		while true do
			refreshBoard()
			task.wait(4)
		end
	end)
end

return GymService
