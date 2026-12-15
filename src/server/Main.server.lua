--[[
	Main: el punto de entrada del servidor. Arranca todos los servicios
	y prepara a cada jugador cuando entra.
]]

local Players = game:GetService("Players")

local DataService = require(script.Parent.DataService)
local BuildingService = require(script.Parent.BuildingService)
local ToolService = require(script.Parent.ToolService)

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

local function setupLeaderstats(player: Player, profile)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local money = Instance.new("IntValue")
	money.Name = "Dinero"
	money.Value = profile.money
	money.Parent = leaderstats
	local contracts = Instance.new("IntValue")
	contracts.Name = "Contratos"
	contracts.Value = profile.contracts
	contracts.Parent = leaderstats
	leaderstats.Parent = player
end

-- Copia los datos a lo que ve el jugador (tabla de puntos y atributos para la interfaz)
local function syncPlayer(player: Player, profile)
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		leaderstats.Dinero.Value = profile.money
		leaderstats.Contratos.Value = profile.contracts
	end
	player:SetAttribute("Money", profile.money)
	local owned = {}
	for id in pairs(profile.tools) do
		table.insert(owned, id)
	end
	player:SetAttribute("OwnedTools", table.concat(owned, ","))
end

local function onPlayerAdded(player: Player)
	local profile = DataService.Load(player)
	if not profile then
		return
	end
	setupLeaderstats(player, profile)
	syncPlayer(player, profile)
	BuildingService.SendProgressTo(player)

	ToolService.GiveOwnedTools(player)
end

setupWorld()
DataService.Start()
DataService.OnChanged(syncPlayer)
BuildingService.Start()
ToolService.Start()

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
