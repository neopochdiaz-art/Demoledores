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

-- Si el sitio está vacío, crea un suelo y un punto de aparición
local function setupWorld()
	if not workspace:FindFirstChild("Baseplate") then
		local base = Instance.new("Part")
		base.Name = "Baseplate"
		base.Anchored = true
		base.Size = Vector3.new(400, 4, 400)
		base.CFrame = CFrame.new(0, -2, 0)
		base.Material = Enum.Material.Grass
		base.Color = Color3.fromRGB(90, 140, 80)
		base.TopSurface = Enum.SurfaceType.Smooth
		base.Parent = workspace
	end
	if not workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
		local spawn = Instance.new("SpawnLocation")
		spawn.Anchored = true
		spawn.Size = Vector3.new(8, 1, 8)
		spawn.CFrame = CFrame.new(0, 0.5, 0)
		spawn.Parent = workspace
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
	local best = Instance.new("IntValue")
	best.Name = "Mejor combo"
	best.Value = profile.bestCombo
	best.Parent = leaderstats
	leaderstats.Parent = player
end

-- Copia los datos a lo que ve el jugador (tabla de puntos y atributos para la interfaz)
local function syncPlayer(player: Player, profile)
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		leaderstats.Dinero.Value = profile.money
		leaderstats.Rango.Value = Config.GetRank(profile.level)
		leaderstats["Mejor combo"].Value = profile.bestCombo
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
	player:SetAttribute("Workers", table.concat(profile.workers, ","))
	player:SetAttribute("Level", profile.level)
	player:SetAttribute("Rank", Config.GetRank(profile.level))
	player:SetAttribute("Earned", profile.earned)
	for _, item in ipairs(Config.Consumables) do
		player:SetAttribute("Item_" .. item.id, profile.items[item.id] or 0)
	end
end

local function onPlayerAdded(player: Player)
	local profile = DataService.Load(player)
	if not profile then
		return
	end
	setupLeaderstats(player, profile)
	syncPlayer(player, profile)
	BuildingService.AssignPlot(player)
	BuildingService.SendProgressTo(player)

	ToolService.RefreshTools(player)
	RewardService.Sync(player)
	QuestService.Sync(player)
	AchievementService.Sync(player)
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
		target = BuildingService.GetPlotEntrance(player)
	elseif where == "shop" then
		local position = Config.Shop.Position + Vector3.new(-20, 4, 0)
		target = CFrame.lookAt(position, Config.Shop.Position + Vector3.new(0, 4, 0))
	end
	if target then
		character:PivotTo(target)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	lastTeleport[player] = nil
	BuildingService.ReleasePlot(player)
end)
BuildingService.Start()
ToolService.Start()
ShopService.Start()
LeaderboardService.Start()
StatService.Start()
RewardService.Start(ToolService.RefreshTools)
QuestService.Start(ToolService.RefreshTools)
AchievementService.Start()
EventService.Start()
WorkerService.Start()
-- Tras un rebirth: obra nueva desde el primer contrato y mochila nueva
StatService.OnRebirth(function(player: Player)
	BuildingService.ReleasePlot(player)
	BuildingService.AssignPlot(player)
	BuildingService.SendProgressTo(player)
	ToolService.RefreshTools(player)
end)

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
