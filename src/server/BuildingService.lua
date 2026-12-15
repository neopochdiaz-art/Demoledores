--[[
	BuildingService: construye los edificios bloque a bloque, los rompe,
	calcula cuánto se ha demolido, paga el contrato y limpia los escombros.

	Cómo funciona la física:
	- Cada bloque es una Part NO anclada, unida a sus vecinos con WeldConstraint.
	- La fila de abajo está unida a unos cimientos anclados. Mientras un bloque
	  esté conectado (por soldaduras) a los cimientos, se queda en pie.
	- Al golpear, los bloques pierden vida. Con vida 0 se borran sus
	  soldaduras y caen. Si un trozo entero se queda sin conexión al suelo,
	  Roblox lo hace caer solo (física real).
	- Un trozo que cae rápido rompe lo que golpea (y se rompe él).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local BuildingService = {}

local B = Config.Building
local D = Config.Demolition

local WALL_COLORS = {
	Color3.fromRGB(196, 112, 82), -- ladrillo
	Color3.fromRGB(214, 200, 170), -- beige
	Color3.fromRGB(160, 170, 180), -- gris
	Color3.fromRGB(120, 150, 110), -- verde
}

-- Carpeta de la obra en Workspace
local plotFolder: Folder
-- Estado del edificio actual
local current = nil
--[[
	current = {
		model = Model,
		contract = {...},
		parts = { [Part] = { hp, maxHp, welds = {WeldConstraint}, looseSince, lastImpact } },
		total = number,
		contributors = { [Player] = true },
		completed = boolean,
		lastPercent = number,
	}
]]
local contractIndex = 0

local function makePart(model, size: Vector3, cframe: CFrame, kind: string, color: Color3)
	local part = Instance.new("Part")
	part.Size = size
	part.CFrame = cframe
	part.Anchored = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if kind == "window" then
		part.Material = Enum.Material.Glass
		part.Color = Color3.fromRGB(170, 210, 230)
		part.Transparency = 0.45
	elseif kind == "slab" then
		part.Material = Enum.Material.Concrete
		part.Color = Color3.fromRGB(150, 150, 150)
	else
		part.Material = Enum.Material.Brick
		part.Color = color
	end
	part.Name = kind
	part.Parent = model
	return part
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
	return w
end

-- Suelta un bloque: borra sus soldaduras y le da un empujón
local function detach(part: BasePart, push: Vector3?)
	local info = current and current.parts[part]
	if not info then
		return
	end
	for _, w in ipairs(info.welds) do
		w:Destroy()
	end
	table.clear(info.welds)
	-- El servidor controla la física de los escombros (así el empujón funciona)
	pcall(function()
		part:SetNetworkOwner(nil)
	end)
	if push then
		part:ApplyImpulse(push * part.AssemblyMass)
	end
end

local function damagePart(part: BasePart, amount: number, push: Vector3?)
	local info = current and current.parts[part]
	if not info or info.hp <= 0 then
		return
	end
	info.hp -= amount
	if info.hp <= 0 then
		detach(part, push)
	else
		-- Oscurece el bloque para que se vea que está dañado
		part.Color = part.Color:Lerp(Color3.new(0.15, 0.15, 0.15), 0.35)
	end
end

local function onImpact(part: BasePart, other: BasePart)
	if not current or current.completed then
		return
	end
	local info = current.parts[part]
	if not info then
		return
	end
	local now = os.clock()
	if now - info.lastImpact < 0.3 then
		return
	end
	local velocity = part.AssemblyLinearVelocity
	if velocity.Magnitude < D.ImpactSpeed or part:IsGrounded() then
		return
	end
	info.lastImpact = now
	damagePart(other, 1, velocity * 0.2)
	damagePart(part, 1, nil)
end

-- Desvanece un bloque y lo borra
local function removePart(part: BasePart)
	if current then
		current.parts[part] = nil
	end
	part.CanCollide = false
	part.Anchored = true
	local tween = TweenService:Create(part, TweenInfo.new(0.6), { Transparency = 1 })
	tween.Completed:Connect(function()
		part:Destroy()
	end)
	tween:Play()
end

-- Crea un edificio para un contrato
local function build(contract)
	local model = Instance.new("Model")
	model.Name = contract.name
	local origin = B.PlotPosition
	local cell = B.CellSize
	local wallColor = WALL_COLORS[math.random(1, #WALL_COLORS)]

	-- Cimientos anclados (no se rompen)
	local foundation = Instance.new("Part")
	foundation.Name = "Cimientos"
	foundation.Anchored = true
	foundation.Size = Vector3.new(contract.width * cell + 2, 1, contract.depth * cell + 2)
	foundation.CFrame = CFrame.new(origin + Vector3.new(0, 0.5, 0))
	foundation.Material = Enum.Material.Concrete
	foundation.Color = Color3.fromRGB(90, 90, 90)
	foundation.TopSurface = Enum.SurfaceType.Smooth
	foundation.Parent = model

	local parts = {}
	local grid = {} -- grid["x,y,z"] = part
	local count = 0

	local function key(x, y, z)
		return x .. "," .. y .. "," .. z
	end

	local function add(x, y, z, size, worldY, kind, hp)
		if count >= B.MaxParts then
			return
		end
		local pos = origin
			+ Vector3.new((x - (contract.width - 1) / 2) * cell, worldY + size.Y / 2, (z - (contract.depth - 1) / 2) * cell)
		local part = makePart(model, size, CFrame.new(pos), kind, wallColor)
		grid[key(x, y, z)] = part
		parts[part] = { hp = hp, maxHp = hp, welds = {}, looseSince = nil, lastImpact = 0, y = y }
		count += 1
	end

	local worldY = 1 -- encima de los cimientos
	local y = 0
	local doorX = math.floor(contract.width / 2)
	for floor = 0, contract.floors - 1 do
		-- Paredes: solo el borde del edificio
		for k = 0, B.WallBlocksPerFloor - 1 do
			for x = 0, contract.width - 1 do
				for z = 0, contract.depth - 1 do
					local isEdge = x == 0 or z == 0 or x == contract.width - 1 or z == contract.depth - 1
					local isCorner = (x == 0 or x == contract.width - 1) and (z == 0 or z == contract.depth - 1)
					-- La puerta mira hacia el punto de aparición
					local isDoor = floor == 0 and k == 0 and z == contract.depth - 1 and x == doorX
					if isEdge and not isDoor then
						local isWindow = k == B.WallBlocksPerFloor - 1
							and not isCorner
							and math.random() < B.WindowChance
						if isWindow then
							add(x, y, z, Vector3.new(cell, B.WallHeight, cell), worldY, "window", B.WindowHealth)
						else
							add(x, y, z, Vector3.new(cell, B.WallHeight, cell), worldY, "wall", B.WallHealth)
						end
					end
				end
			end
			y += 1
			worldY += B.WallHeight
		end
		-- Techo / suelo de la siguiente planta
		for x = 0, contract.width - 1 do
			for z = 0, contract.depth - 1 do
				add(x, y, z, Vector3.new(cell, B.SlabHeight, cell), worldY, "slab", B.SlabHealth)
			end
		end
		y += 1
		worldY += B.SlabHeight
	end

	-- Soldaduras entre vecinos (derecha, arriba, delante) y con los cimientos
	for gridKey, part in pairs(grid) do
		local gx, gy, gz = string.match(gridKey, "(-?%d+),(-?%d+),(-?%d+)")
		gx, gy, gz = tonumber(gx), tonumber(gy), tonumber(gz)
		for _, offset in ipairs({ { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }) do
			local neighbor = grid[key(gx + offset[1], gy + offset[2], gz + offset[3])]
			if neighbor then
				local w = weld(part, neighbor)
				table.insert(parts[part].welds, w)
				table.insert(parts[neighbor].welds, w)
			end
		end
		if gy == 0 then
			table.insert(parts[part].welds, weld(part, foundation))
		end
	end

	for part in pairs(parts) do
		part.Touched:Connect(function(other)
			onImpact(part, other)
		end)
	end

	model.PrimaryPart = foundation
	model.Parent = plotFolder

	return {
		model = model,
		contract = contract,
		parts = parts,
		total = count,
		contributors = {},
		completed = false,
		lastPercent = -1,
	}
end

local function broadcastProgress(percent: number)
	Remotes.BuildingProgress:FireAllClients(current.contract.name, percent, current.contract.reward)
end

local function spawnNext()
	contractIndex = contractIndex % #Config.Contracts + 1
	current = build(Config.Contracts[contractIndex])
	broadcastProgress(0)
end

local function complete()
	current.completed = true
	local contract = current.contract
	for player in pairs(current.contributors) do
		if player.Parent == Players then
			DataService.AddMoney(player, contract.reward)
			DataService.AddContract(player)
			Remotes.Notify:FireClient(
				player,
				"¡Contrato completado: " .. contract.name .. "! +" .. contract.reward .. " $"
			)
		end
	end

	-- Limpia lo que queda y trae el siguiente edificio
	local finished = current
	task.delay(2, function()
		for part in pairs(finished.parts) do
			removePart(part)
		end
		task.wait(1)
		finished.model:Destroy()
		task.wait(D.NextBuildingDelay)
		spawnNext()
	end)
end

-- Revisa qué bloques siguen en pie, limpia escombros y calcula el progreso
local function update()
	if not current or current.completed then
		return
	end
	local now = os.clock()
	local standing = 0
	local loose = {}
	for part, info in pairs(current.parts) do
		if part.Parent == nil then
			current.parts[part] = nil
		elseif part:IsGrounded() then
			standing += 1
		else
			if not info.looseSince then
				info.looseSince = now
				pcall(function()
					part:SetNetworkOwner(nil)
				end)
			end
			table.insert(loose, part)
		end
	end

	-- Escombros: se borran tras un tiempo, y si hay demasiados, los más viejos primero
	table.sort(loose, function(a, b)
		return current.parts[a].looseSince < current.parts[b].looseSince
	end)
	local extra = #loose - D.MaxLooseDebris
	for i, part in ipairs(loose) do
		if i <= extra or now - current.parts[part].looseSince > D.DebrisLifetime then
			removePart(part)
		end
	end

	local percent = 1 - standing / current.total
	if math.abs(percent - current.lastPercent) >= 0.01 then
		current.lastPercent = percent
		broadcastProgress(percent)
	end
	if percent >= D.CompletePercent then
		complete()
	end
end

-- Golpe de una herramienta en un punto del edificio
function BuildingService.Damage(player: Player, position: Vector3, tool, direction: Vector3)
	if not current or current.completed then
		return
	end
	current.contributors[player] = true

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { current.model }
	local hits = workspace:GetPartBoundsInRadius(position, tool.radius, params)
	for _, part in ipairs(hits) do
		-- Empuja hacia donde mira el jugador y un poco hacia arriba
		local push = (direction + Vector3.new(0, 0.3, 0)).Unit * tool.force
		damagePart(part, tool.damage, push)
	end
end

function BuildingService.GetFolder(): Folder
	return plotFolder
end

-- Para que un jugador que acaba de entrar vea la barra de progreso
function BuildingService.SendProgressTo(player: Player)
	if current then
		Remotes.BuildingProgress:FireClient(
			player,
			current.contract.name,
			math.max(0, current.lastPercent),
			current.contract.reward
		)
	end
end

function BuildingService.Start()
	plotFolder = Instance.new("Folder")
	plotFolder.Name = "Obra"
	plotFolder.Parent = workspace

	spawnNext()

	task.spawn(function()
		while true do
			task.wait(D.CheckInterval)
			local ok, err = pcall(update)
			if not ok then
				warn("[Demoledores] Error al actualizar el edificio:", err)
			end
		end
	end)
end

return BuildingService
