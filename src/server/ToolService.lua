--[[
	ToolService: crea las herramientas (mazos), las da a los jugadores,
	comprueba los golpes y gestiona la tienda.

	Seguridad: el cliente solo dice "he golpeado hacia este punto".
	El servidor comprueba que tenga la herramienta, que respete el tiempo
	entre golpes y que esté cerca, y hace él mismo el rayo (raycast).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local BuildingService = require(script.Parent.BuildingService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local ToolService = {}

local lastSwing = {} -- lastSwing[player] = os.clock() del último golpe

-- Construye el modelo de un mazo con piezas simples
local function createTool(cfg)
	local tool = Instance.new("Tool")
	tool.Name = cfg.name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = "Daño " .. cfg.damage .. " · Radio " .. cfg.radius
	tool:SetAttribute("ToolId", cfg.id)
	tool.Grip = CFrame.new(0, -1.4, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.35, 4, 0.35)
	handle.Material = Enum.Material.Wood
	handle.Color = Color3.fromRGB(110, 75, 45)
	handle.CanCollide = false
	handle.Parent = tool

	local head = Instance.new("Part")
	head.Name = "Cabeza"
	head.Size = Vector3.new(1, 1, 2)
	head.Material = Enum.Material.Metal
	head.Color = cfg.color
	head.CanCollide = false
	head.Massless = true
	head.CFrame = handle.CFrame * CFrame.new(0, 2, 0)
	head.Parent = tool

	local w = Instance.new("WeldConstraint")
	w.Part0 = handle
	w.Part1 = head
	w.Parent = handle

	return tool
end

local function containsTool(container: Instance?, toolId: string): boolean
	if not container then
		return false
	end
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("Tool") and child:GetAttribute("ToolId") == toolId then
			return true
		end
	end
	return false
end

--[[
	Da al jugador todas las herramientas que tiene compradas.
	- StarterGear: Roblox copia esto a la mochila cada vez que reaparece.
	- Backpack: para que las tenga ya, sin esperar a reaparecer.
]]
function ToolService.GiveOwnedTools(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local starterGear = player:FindFirstChild("StarterGear")
	local backpack = player:FindFirstChild("Backpack")
	for _, cfg in ipairs(Config.Tools) do
		if profile.tools[cfg.id] then
			if starterGear and not containsTool(starterGear, cfg.id) then
				createTool(cfg).Parent = starterGear
			end
			local inHand = containsTool(player.Character, cfg.id)
			if backpack and not inHand and not containsTool(backpack, cfg.id) then
				createTool(cfg).Parent = backpack
			end
		end
	end
end

local function onSwing(player: Player, target)
	-- Nunca te fíes de lo que manda el cliente: compruébalo todo
	if typeof(target) ~= "Vector3" or target ~= target then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local head = character and character:FindFirstChild("Head")
	if not humanoid or humanoid.Health <= 0 or not head then
		return
	end
	local equipped = character:FindFirstChildOfClass("Tool")
	local toolId = equipped and equipped:GetAttribute("ToolId")
	local cfg = toolId and Config.GetTool(toolId)
	local profile = DataService.Get(player)
	if not cfg or not profile or not profile.tools[cfg.id] then
		return
	end

	local now = os.clock()
	if lastSwing[player] and now - lastSwing[player] < cfg.cooldown * 0.85 then
		return
	end
	lastSwing[player] = now

	local origin = head.Position
	local offset = target - origin
	if offset.Magnitude < 0.1 then
		return
	end
	local direction = offset.Unit

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { BuildingService.GetFolder() }
	local result = workspace:Raycast(origin, direction * cfg.range, params)
	if result then
		BuildingService.Damage(player, result.Position, cfg, direction)
	end
end

local function onBuy(player: Player, toolId)
	if type(toolId) ~= "string" then
		return false, "Petición no válida"
	end
	local cfg = Config.GetTool(toolId)
	local profile = DataService.Get(player)
	if not cfg or not profile then
		return false, "Herramienta no encontrada"
	end
	if profile.tools[cfg.id] then
		return false, "Ya la tienes"
	end
	if not DataService.SpendMoney(player, cfg.price) then
		return false, "No tienes suficiente dinero"
	end
	DataService.GiveTool(player, cfg.id)
	ToolService.GiveOwnedTools(player)
	return true, "¡Has comprado " .. cfg.name .. "!"
end

function ToolService.Start()
	Remotes.SwingTool.OnServerEvent:Connect(onSwing)
	Remotes.BuyTool.OnServerInvoke = onBuy

	Players.PlayerRemoving:Connect(function(player)
		lastSwing[player] = nil
	end)
end

return ToolService
