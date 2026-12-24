--[[
	Main: el punto de entrada del servidor. Arranca todos los servicios
	y prepara a cada jugador cuando entra.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local DataService = require(script.Parent.DataService)
local BuildingService = require(script.Parent.BuildingService)
local ToolService = require(script.Parent.ToolService)
local ShopService = require(script.Parent.ShopService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local WorldService = require(script.Parent.WorldService)
local StatService = require(script.Parent.StatService)
local RewardService = require(script.Parent.RewardService)
local QuestService = require(script.Parent.QuestService)
local EventService = require(script.Parent.EventService)
local AchievementService = require(script.Parent.AchievementService)
local WorkerService = require(script.Parent.WorkerService)
local FriendService = require(script.Parent.FriendService)
local PassService = require(script.Parent.PassService)
local PetService = require(script.Parent.PetService)
local GymService = require(script.Parent.GymService)
local Pets = require(ReplicatedStorage.Shared.Pets)

local spawns = {} -- spawns[-1] y spawns[1]: los dos puntos de aparición (lado de z)

-- Plataforma redonda con el nombre del juego
local function buildSpawnPad(spawn: SpawnLocation)
	local floor = spawn.Position.Y - spawn.Size.Y / 2
	for i, disc in ipairs({ { 14, 0.4, Color3.fromRGB(255, 196, 40) }, { 12.6, 0.5, Color3.fromRGB(38, 44, 64) } }) do
		local pad = Instance.new("Part")
		pad.Name = "Plataforma" .. i
		pad.Anchored = true
		pad.Shape = Enum.PartType.Cylinder
		pad.Size = Vector3.new(disc[2], disc[1], disc[1])
		pad.CFrame = CFrame.new(spawn.Position.X, floor + disc[2] / 2, spawn.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
		pad.Color = disc[3]
		pad.Material = Enum.Material.SmoothPlastic
		pad.Parent = workspace
	end
	local logo = Instance.new("Part")
	logo.Name = "PlataformaLogo"
	logo.Anchored = true
	logo.CanCollide = false
	logo.CanQuery = false
	logo.Transparency = 1
	logo.Size = Vector3.new(11, 0.1, 11)
	logo.CFrame = CFrame.new(spawn.Position.X, floor + 0.5, spawn.Position.Z) * spawn.CFrame.Rotation * CFrame.Angles(0, math.rad(-90), 0)
	logo.Parent = workspace
	local logoGui = Instance.new("SurfaceGui")
	logoGui.Face = Enum.NormalId.Top
	logoGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	logoGui.PixelsPerStud = 40
	logoGui.Parent = logo
	for _, line in ipairs({ { "🔨", 0.12, 0.42 }, { "DEMOLEDORES", 0.56, 0.2 } }) do
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.Position = UDim2.fromScale(0.05, line[2])
		text.Size = UDim2.fromScale(0.9, line[3])
		text.Font = Enum.Font.LuckiestGuy
		text.TextScaled = true
		text.TextColor3 = Color3.fromRGB(255, 196, 40)
		text.Text = line[1]
		text.Parent = logoGui
	end
end

-- Si el sitio está vacío, crea un suelo y un punto de aparición
local function setupWorld()
	if not workspace:FindFirstChild("Baseplate") then
		local base = Instance.new("Part")
		base.Name = "Baseplate"
		base.Anchored = true
		base.Size = Vector3.new(560, 4, 560)
		base.CFrame = CFrame.new(0, -2, 0)
		base.Material = Enum.Material.Grass
		base.Color = Color3.fromRGB(90, 140, 80)
		base.TopSurface = Enum.SurfaceType.Smooth
		base.Parent = workspace
	end
	-- Dos puntos de aparición iguales, uno delante de cada fila de obras, mirando a la montaña de huevos
	local first = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if not first then
		first = Instance.new("SpawnLocation")
		first.Anchored = true
		first.Size = Vector3.new(12, 1, 12)
		first.CFrame = CFrame.new(0, 0.5, 0)
		first.Parent = workspace
	end
	local second = first:Clone()
	second.Parent = first.Parent
	for side, spawn in pairs({ [-1] = first, [1] = second }) do
		spawn.Name = side < 0 and "AparicionSur" or "AparicionNorte"
		local at = Vector3.new(0, first.Position.Y, side * Config.Center.SpawnZ)
		spawn.CFrame = CFrame.lookAt(at, Vector3.new(0, at.Y, 0))
		spawns[side] = spawn
		-- En vez de la placa gris de Roblox, una plataforma redonda de obra
		spawn.Transparency = 1
		spawn.CanCollide = false
		for _, decal in ipairs(spawn:GetChildren()) do
			if decal:IsA("Decal") then
				decal.Transparency = 1
			end
		end
		buildSpawnPad(spawn)
	end
end

-- Al reaparecer, cada uno sale en la plaza que tiene delante de su obra
local function chooseSpawn(player: Player)
	local center = player:GetAttribute("PlotCenter")
	if typeof(center) == "Vector3" then
		player.RespawnLocation = spawns[center.Z < 0 and -1 or 1]
	end
end

-- Ambiente: atardecer con colores cálidos, brillo y rayos de sol
local function setupLighting()
	local Lighting = game:GetService("Lighting")
	Lighting.ClockTime = 16.9
	Lighting.Brightness = 3
	Lighting.ExposureCompensation = 0.3
	Lighting.Ambient = Color3.fromRGB(110, 90, 85)
	Lighting.OutdoorAmbient = Color3.fromRGB(170, 140, 125)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 190, 130)
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 0.5

	local function ensure(className: string, name: string)
		-- Reutiliza el que ya traiga el sitio: dos atmósferas a la vez se anulan
		local existing = Lighting:FindFirstChildOfClass(className)
		if existing then
			return existing
		end
		local effect = Instance.new(className)
		effect.Name = name
		effect.Parent = Lighting
		return effect
	end

	local atmosphere = ensure("Atmosphere", "DemoAtmosfera")
	atmosphere.Density = 0.32
	atmosphere.Haze = 1.5
	atmosphere.Color = Color3.fromRGB(255, 200, 160)
	atmosphere.Decay = Color3.fromRGB(150, 100, 90)

	local bloom = ensure("BloomEffect", "DemoBrillo")
	bloom.Intensity = 0.6
	bloom.Size = 30
	bloom.Threshold = 1.5

	local color = ensure("ColorCorrectionEffect", "DemoColor")
	color.Saturation = 0.15
	color.Contrast = 0.08

	local rays = ensure("SunRaysEffect", "DemoRayos")
	rays.Intensity = 0.08
	rays.Spread = 0.6
end

local function setupLeaderstats(player: Player, profile)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local money = Instance.new("IntValue")
	money.Name = "Dinero"
	money.Value = profile.money
	money.Parent = leaderstats
	local rank = Instance.new("StringValue")
	rank.Name = "Rango"
	rank.Value = Config.GetRank(profile.level)
	rank.Parent = leaderstats
	local rebirths = Instance.new("IntValue")
	rebirths.Name = "Rebirths"
	rebirths.Value = profile.rebirths
	rebirths.Parent = leaderstats
	local strength = Instance.new("IntValue")
	strength.Name = "💪 Fuerza"
	strength.Value = profile.stats.Fuerza.level
	strength.Parent = leaderstats
	leaderstats.Parent = player
end

-- Copia los datos a lo que ve el jugador (tabla de puntos y atributos para la interfaz)
local function syncPlayer(player: Player, profile)
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		leaderstats.Dinero.Value = profile.money
		leaderstats.Rango.Value = Config.GetRank(profile.level)
		leaderstats["💪 Fuerza"].Value = profile.stats.Fuerza.level
		leaderstats.Rebirths.Value = profile.rebirths
	end
	player:SetAttribute("Rebirths", profile.rebirths)
	player:SetAttribute("MoneyMultiplier", Config.MoneyMultiplier(profile.rebirths))
	player:SetAttribute("RebirthCost", Config.RebirthCost(profile.rebirths))
	for _, name in ipairs(Config.Stats.Order) do
		local stat = profile.stats[name]
		player:SetAttribute("Stat_" .. name, stat.level)
		player:SetAttribute("StatXp_" .. name, math.floor(stat.xp))
	end
	player:SetAttribute("Money", profile.money)
	local owned = {}
	for id in pairs(profile.tools) do
		table.insert(owned, id)
	end
	player:SetAttribute("OwnedTools", table.concat(owned, ","))
	local hammer = ToolService.CarriedHammer(profile)
	player:SetAttribute("MazoPuesto", hammer and hammer.id or "")
	-- Sin el pase Obrero, el cuarto se queda en casa
	player:SetAttribute("Workers", table.concat(profile.workers, ",", 1, math.min(#profile.workers, Config.MaxWorkers(player))))
	player:SetAttribute("Level", profile.level)
	player:SetAttribute("Rank", Config.GetRank(profile.level))
	player:SetAttribute("Earned", profile.earned)
	for _, item in ipairs(Config.Consumables) do
		player:SetAttribute("Item_" .. item.id, profile.items[item.id] or 0)
	end
end

-- Desde la entrada de la parcela, el mazo no llega: a unos pasos de la fachada, mirándola
-- (al aparecer la primera vez y con el botón MI OBRA)
local function inFrontOfBuilding(player: Player): CFrame?
	local target = BuildingService.GetPlotEntrance(player)
	local center = player:GetAttribute("PlotCenter")
	if target and typeof(center) == "Vector3" then
		local toward = Vector3.new(center.X, target.Position.Y, center.Z) - target.Position
		if toward.Magnitude > 1 then
			local back = -toward.Unit -- de la obra hacia la entrada
			local front = 0 -- hasta dónde llega la fachada, desde el centro
			for _, part in ipairs(BuildingService.GetFolder():GetDescendants()) do
				local away = part:IsA("BasePart") and part.Position - center
				if away and math.max(math.abs(away.X), math.abs(away.Z)) <= Config.Building.PlotHalfSize then
					local c, s = part.CFrame, part.Size / 2
					local reach = math.abs(c.RightVector:Dot(back)) * s.X + math.abs(c.UpVector:Dot(back)) * s.Y + math.abs(c.LookVector:Dot(back)) * s.Z
					front = math.max(front, away:Dot(back) + reach)
				end
			end
			local distance = (target.Position - Vector3.new(center.X, target.Position.Y, center.Z)).Magnitude
			if front > 0 and front + 7 < distance then
				local stand = Vector3.new(center.X, target.Position.Y, center.Z) + back * (front + 7)
				target = CFrame.lookAt(stand, stand - back)
			end
		end
	end
	return target
end

-- Contrato nuevo: si el edificio nuevo (más grande) aparece encima del jugador, que no se
-- quede encerrado dentro: sale delante de la fachada
local function outOfNewBuilding(building: Instance)
	task.wait(0.5) -- a que tenga sus piezas
	if not building.Parent or not building:IsA("Model") then
		return
	end
	local box, size = building:GetBoundingBox()
	for _, player in ipairs(Players:GetPlayers()) do
		local center = player:GetAttribute("PlotCenter")
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and typeof(center) == "Vector3" then
			local away = box.Position - center
			local inside = box:PointToObjectSpace(root.Position)
			if math.max(math.abs(away.X), math.abs(away.Z)) <= Config.Building.PlotHalfSize
				and math.abs(inside.X) < size.X / 2 + 1 and math.abs(inside.Z) < size.Z / 2 + 1 then
				local target = inFrontOfBuilding(player)
				if target then
					player.Character:PivotTo(target)
				end
			end
		end
	end
end

local function onPlayerAdded(player: Player)
	local profile = DataService.Load(player)
	if not profile then
		return
	end
	setupLeaderstats(player, profile)
	syncPlayer(player, profile)
	player:GetAttributeChangedSignal("PlotCenter"):Connect(function()
		chooseSpawn(player)
	end)
	BuildingService.AssignPlot(player)
	chooseSpawn(player)
	BuildingService.SendProgressTo(player)

	ToolService.RefreshTools(player)
	RewardService.Sync(player)
	QuestService.Sync(player)
	AchievementService.Sync(player)
	PetService.Sync(player)
	WorkerService.Welcome(player) -- después de las mascotas: su bonus cuenta

	-- Jugador nuevo: aparece directamente delante de su primer edificio y, solo la
	-- primera vez, recibe 1 dinamita de regalo. En segundos ya está golpeando.
	if profile.earned == 0 and profile.rebirths == 0 then
		if not profile.starterGift then
			profile.starterGift = true
			DataService.AddItems(player, Config.Consumables[1].id, 1)
			ToolService.RefreshTools(player)
			task.delay(3, function()
				ReplicatedStorage.Remotes.Notify:FireClient(player, "🎁 ¡Regalo de bienvenida: 1 DINAMITA! Está en tu barra de abajo")
			end)
		end
		task.spawn(function()
			local character = player.Character or player.CharacterAdded:Wait()
			local root = character:WaitForChild("HumanoidRootPart", 10)
			local target = root and player.Parent and inFrontOfBuilding(player)
			if target then
				character:PivotTo(target)
			end
		end)
	end
end

setupWorld()
setupLighting()
WorldService.Start()
DataService.Start()
DataService.OnChanged(syncPlayer)
-- Cada parcela construye el siguiente contrato de su dueño
BuildingService.SetContractPicker(function(owner: Player)
	local profile = DataService.Get(owner)
	return math.min(profile and profile.level or 1, #Config.Contracts)
end)

-- Botón "Ir a mi parcela" / "Ir a la tienda"
local lastTeleport = {}
ReplicatedStorage.Remotes.Teleport.OnServerEvent:Connect(function(player: Player, where)
	local now = os.clock()
	if lastTeleport[player] and now - lastTeleport[player] < 2 then
		return
	end
	lastTeleport[player] = now
	local character = player.Character
	if not character then
		return
	end
	local target = nil
	if where == "plot" then
		FriendService.LeaveCrew(player) -- volver a su obra = dejar de ayudar
		target = inFrontOfBuilding(player)
	elseif where == "shop" then
		-- Justo dentro de la puerta, mirando a la escalera (fuera, la cámara chocaba con la fachada)
		local position = Config.Shop.Position + Vector3.new(-Config.Shop.Size.X / 2 + 5, 4, 0)
		target = CFrame.lookAt(position, Config.Shop.Position + Vector3.new(0, 4, 0))
	elseif where == "pets" then
		-- En la montaña, en el camino, delante de tu próximo huevo y 3 pasos a un lado:
		-- la cámara va detrás y, justo enfrente, tu personaje lo taparía
		local profile = DataService.Get(player)
		local _, goal = Pets.EggGoal(profile and profile.money or 0, profile and profile.rebirths or 0)
		local lift = Vector3.new(0, 3.5, 0)
		local turn = Pets.EggTurn(goal)
		local radius = ((Pets.MountainPath(turn, 2) - Pets.ShopPosition) * Vector3.new(1, 0, 1)).Magnitude
		local position = Pets.MountainPath(turn - 3 / (2 * math.pi * radius), 2) + lift
		target = CFrame.lookAt(position, Vector3.new(Pets.ShopPosition.X, position.Y, Pets.ShopPosition.Z))
	elseif where == "gym" then
		local G = Config.Gym
		local position = G.Position + Vector3.new(G.Size.X / 2 + 6, 4, 0)
		target = CFrame.lookAt(position, position - Vector3.xAxis)
	end
	if target then
		GymService.Leave(player) -- si estaba entrenando, se levanta
		character:PivotTo(target)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	lastTeleport[player] = nil
	BuildingService.ReleasePlot(player)
end)
BuildingService.Start()
BuildingService.GetFolder().ChildAdded:Connect(outOfNewBuilding)
ToolService.Start()
ShopService.Start()
LeaderboardService.Start()
StatService.Start()
RewardService.Start(ToolService.RefreshTools)
QuestService.Start(ToolService.RefreshTools)
AchievementService.Start()
EventService.Start()
WorkerService.Start()
FriendService.Start(BuildingService.SendProgressTo) -- la paga que se ve cambia con el bonus
PassService.Start(function(player: Player)
	BuildingService.SendProgressTo(player)
	ToolService.RefreshTools(player) -- por si le ha llegado el Mazo VIP
end)
PetService.Start()
GymService.Start()
require(script.Parent.TestService).Start() -- modo pruebas, solo para el creador
require(script.Parent.ReferralService).Start() -- premio por invitar a un amigo
-- Tras un rebirth: obra nueva desde el primer contrato y mochila nueva
StatService.OnRebirth(function(player: Player)
	BuildingService.ReleasePlot(player)
	BuildingService.AssignPlot(player)
	BuildingService.SendProgressTo(player)
	ToolService.RefreshTools(player)
	-- Premio: huevos del mejor tipo que ya puedes abrir (más cuantos más rebirths) y suerte
	local profile = DataService.Get(player)
	if profile then
		local best = Pets.Eggs[1]
		for _, egg in ipairs(Pets.Eggs) do
			if egg.rebirths <= profile.rebirths then
				best = egg
			end
		end
		local count = math.min(10, 2 + profile.rebirths)
		PetService.GiveEggs(player, best.id, count)
		PetService.GiveLuck(player, 10 * 60)
		task.spawn(DataService.Save, player) -- así sale enseguida en la clasificación mundial
		local news = {}
		for _, hammer in ipairs(Config.Hammers) do
			if hammer.rebirths == profile.rebirths then
				table.insert(news, hammer.name)
			end
		end
		task.delay(4, function()
			ReplicatedStorage.Remotes.Notify:FireClient(player, "🎁 Premio de rebirth: " .. count .. " × " .. best.name .. " y 10 min de SUERTE")
			if profile.rebirths == 1 then
				ReplicatedStorage.Remotes.Notify:FireClient(player, "🔓 ¡Piso de rebirth abierto! Sube por la escalera de la TIENDA")
			end
			if #news > 0 then
				ReplicatedStorage.Remotes.Notify:FireClient(player, "🔨 ¡Nuevo en la TIENDA: " .. table.concat(news, " y ") .. "!")
			end
			ReplicatedStorage.Remotes.Notify:FireClient(player, "⚠️ Edificios x" .. Config.RebirthHardness(profile.rebirths) .. " más duros: ¡entrena FUERZA en el GIMNASIO!")
		end)
	end
end)

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
