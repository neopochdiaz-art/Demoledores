--[[
	BuildingService: las obras. Reparte las parcelas, manda construir los edificios,
	los rompe, calcula cuánto se ha demolido, paga el contrato y limpia los escombros.

	Se apoya en tres módulos:
	- Construccion: levanta los bloques, muebles y adornos, y prepara la parcela
	- Estilos: colores y materiales de cada contrato (lo usa Construccion)
	- Derrumbe: qué bloques se quedan sin apoyo y cómo se desvanecen

	Cómo funciona la física:
	- Cada bloque es una Part NO anclada, unida a sus vecinos con WeldConstraint.
	- La fila de abajo está unida a unos cimientos anclados.
	- Al golpear, los bloques pierden vida. Con vida 0 se sueltan, se parten en
	  trozos y salen volando.
	- Apoyo estructural: un bloque necesita un camino hasta los cimientos con
	  pocos pasos en horizontal (voladizo máximo). Si no, se suelta. Así los
	  edificios se derrumban en cascada en vez de colgar de un solo bloque.
	- Un trozo que cae rápido rompe lo que golpea (y se rompe él).
	- Dentro hay escaleras, tabiques (habitaciones) y muebles soldados al suelo:
	  caen con su planta y salen volando al golpearlos.
	- Los adornos (ventanas, balcones, tejados...) van pegados a un bloque: no chocan,
	  no cuentan para el porcentaje y desaparecen cuando se rompe su bloque.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Adornos = require(script.Parent.Adornos)
local Construccion = require(script.Parent.Construccion)
local DataService = require(script.Parent.DataService)
local Derrumbe = require(script.Parent.Derrumbe)
local Estilos = require(script.Parent.Estilos)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local BuildingService = {}

local B = Config.Building
local D = Config.Demolition
local P = Config.Physics

-- Carpeta de las obras en Workspace
local plotFolder: Folder

--[[
	Parcelas: hasta 8 jugadores, cada uno con su propia obra.
	plots[i] = { index, center, flip (1 o -1: hacia dónde mira la entrada), owner, building, signs }
]]
local plots = {}
-- Qué edificio es dueño de cada pieza (para saber a quién afecta un golpe)
local partBuilding = setmetatable({}, { __mode = "k" })
-- El último edificio golpeado (para saber cuánto paga cada bloque)
local lastDamaged = nil

--[[
	Un edificio (lo crea Construccion.Building y aquí se va apuntando lo que le pasa):
	building = {
		model = Model,
		contract = {...},
		parts = { [Part] = { hp, maxHp, welds, links = { [vecino] = ¿está encima o debajo? }, foundationWeld, looseSince, lastImpact, listening } },
		extras = { [Part] = { furniture = bool, welds, looseSince } },  -- muebles y trozos
		total = number,
		contributors = { [Player] = true },
		broken = { [Player] = bloques que ha roto },
		lastHitter = Player,
		completed = boolean,
		lastPercent = number,
		supportDirty = boolean, -- hay que volver a mirar los apoyos
		awakeUntil = number, -- hasta cuándo hay que revisarlo (ver wake)
		listenQueued = boolean, -- ya hay una revisión de "qué se está cayendo" en camino
		fragments = number,
		plot = parcela,
		index = número de contrato,
		goldBonus = premio del bloque dorado,
	}
]]

-- Elige qué contrato construir (lo pone Main según el nivel de los jugadores)
local contractPicker: ((Player) -> number)? = nil

-- Función que paga los bloques rotos (la pone ToolService). Se usa para la TNT en cadena.
local rewardHandler: ((Player, number, number) -> ())? = nil
-- Da el premio del cofre de obra (la pone ToolService)
local chestHandler: ((Player, any) -> string)? = nil
local explodeTnt -- se define más abajo

local function serverOwns(part: BasePart)
	pcall(part.SetNetworkOwner, part, nil)
end

-- Un edificio que nadie toca no cambia: update solo lo revisa mientras esté "despierto"
-- (unos segundos después de cada golpe, y siempre que queden escombros)
local AWAKE_SECONDS = 2
local function wake(building)
	building.awakeUntil = os.clock() + AWAKE_SECONDS
end

--[[
	Choques. Solo rompe lo que cae rápido (onImpact), así que solo se escuchan los bloques
	sueltos o a punto de caer. Antes se escuchaban todos: cada bloque llevaba su conexión y
	los móviles avisaban al servidor de cada roce del personaje con cualquier pared.
]]
local onImpact -- se define más abajo
local function listen(building, part: BasePart)
	local info = building.parts[part]
	if building.completed or not info or info.listening then
		return
	end
	info.listening = true
	part.Touched:Connect(function(other)
		onImpact(part, other)
	end)
end

-- Al soltarse un bloque, lo que sujetaba empieza a caer antes de la siguiente revisión:
-- hay que escucharlo ya. Un trozo tarda 0,15 s en ir lo bastante rápido para romper algo,
-- así que mirar cada 0,1 s llega a tiempo.
local LISTEN_DELAY = 0.1
local function listenFalling(building)
	if building.listenQueued or building.completed then
		return
	end
	building.listenQueued = true
	task.delay(LISTEN_DELAY, function()
		building.listenQueued = false
		if not building.completed then
			for _, part in ipairs(Derrumbe.Unsupported(building.parts)) do
				listen(building, part)
			end
		end
	end)
end

-- Suelta un bloque: borra sus soldaduras, lo encoge un poco (para que no se
-- quede atascado entre sus vecinos) y le da un empujón con giro
local function detach(building, part: BasePart, push: Vector3?)
	local info = building.parts[part]
	if not info then
		return
	end
	if #info.welds == 0 then
		return
	end
	for _, w in ipairs(info.welds) do
		w:Destroy()
	end
	table.clear(info.welds)
	-- Ya no sujeta a sus vecinos ni ellos a él
	for neighbor in pairs(info.links) do
		local other = building.parts[neighbor]
		if other then
			other.links[part] = nil
		end
	end
	table.clear(info.links)
	info.foundationWeld = nil
	building.supportDirty = true
	wake(building)
	listen(building, part)
	listenFalling(building)
	part.Size *= P.DetachShrink
	serverOwns(part)
	if push then
		local mass = part.AssemblyMass
		part:ApplyImpulse(push * mass)
		local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * P.Spin
		part:ApplyAngularImpulse(spin * mass)
	end
end

-- Parte un bloque suelto en 4 trozos (en sus dos lados más largos)
local function fragment(building, part: BasePart, push: Vector3?)
	if building.fragments >= P.MaxFragments then
		return
	end
	local size = part.Size
	if math.max(size.X, size.Y, size.Z) < 3 then
		return
	end
	-- Elige los dos ejes más largos
	local axes = { { "X", size.X }, { "Y", size.Y }, { "Z", size.Z } }
	table.sort(axes, function(a, b)
		return a[2] > b[2]
	end)
	local a1, a2 = axes[1][1], axes[2][1]
	local half = Vector3.new(
		(a1 == "X" or a2 == "X") and size.X / 2 or size.X,
		(a1 == "Y" or a2 == "Y") and size.Y / 2 or size.Y,
		(a1 == "Z" or a2 == "Z") and size.Z / 2 or size.Z
	)
	local velocity = part.AssemblyLinearVelocity
	local now = os.clock()
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			local offset = Vector3.zero
			if a1 == "X" then
				offset += Vector3.new(sx * half.X / 2, 0, 0)
			elseif a1 == "Y" then
				offset += Vector3.new(0, sx * half.Y / 2, 0)
			else
				offset += Vector3.new(0, 0, sx * half.Z / 2)
			end
			if a2 == "X" then
				offset += Vector3.new(sy * half.X / 2, 0, 0)
			elseif a2 == "Y" then
				offset += Vector3.new(0, sy * half.Y / 2, 0)
			else
				offset += Vector3.new(0, 0, sy * half.Z / 2)
			end
			local piece = Instance.new("Part")
			piece.Name = "trozo"
			piece.Size = half * 0.94
			piece.CFrame = part.CFrame * CFrame.new(offset)
			piece.Color = part.Color
			piece.Material = part.Material
			piece.Transparency = part.Transparency
			piece.Reflectance = part.Reflectance
			piece.CustomPhysicalProperties = part.CustomPhysicalProperties
			piece.TopSurface = Enum.SurfaceType.Smooth
			piece.BottomSurface = Enum.SurfaceType.Smooth
			piece.Parent = building.model
			serverOwns(piece)
			piece.AssemblyLinearVelocity = velocity
			local scatter = (part.CFrame:VectorToWorldSpace(offset)).Unit * P.FragmentScatter
			piece:ApplyImpulse(((push or Vector3.zero) * 0.6 + scatter) * piece.AssemblyMass)
			piece:ApplyAngularImpulse(
				Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * P.Spin * piece.AssemblyMass
			)
			building.extras[piece] = { furniture = false, looseSince = now }
			partBuilding[piece] = building
			building.fragments += 1
		end
	end
	building.parts[part] = nil
	part:Destroy()
end

-- Rompe un mueble: suelta sus piezas y las lanza
local function breakFurniture(building, part: BasePart, push: Vector3)
	local info = building.extras[part]
	if not info or not info.furniture then
		return
	end
	for _, w in ipairs(info.welds) do
		w:Destroy()
	end
	wake(building)
	serverOwns(part)
	part:ApplyImpulse(push * 0.6 * part.AssemblyMass)
end

-- Quita vida a un bloque. Devuelve true si el bloque se ha soltado.
local function damagePart(building, part: BasePart, amount: number, push: Vector3?): boolean
	local info = building.parts[part]
	if not info or info.hp <= 0 then
		return false
	end
	info.hp -= amount
	if info.hp <= 0 then
		local name, position = part.Name, part.Position
		detach(building, part, push)
		if name == "tnt" then
			explodeTnt(building, position)
		end
		-- La TNT y el oro se quedan enteros; el resto se parte en trozos
		if name ~= "gold" then
			fragment(building, part, push)
		end
		return true
	end
	-- Oscurece el bloque para que se vea que está dañado
	part.Color = part.Color:Lerp(Color3.new(0.15, 0.15, 0.15), 0.35)
	return false
end

-- Polvo cuando caen escombros (limitado para no saturar la red)
local lastDustTime = 0
local function dustAt(position: Vector3, size: number)
	local now = os.clock()
	if now - lastDustTime < 0.12 then
		return
	end
	lastDustTime = now
	Remotes.Effects:FireAllClients("dust", position, size)
end

function onImpact(part: BasePart, other: BasePart)
	local building = partBuilding[part]
	if not building or building.completed then
		return
	end
	if partBuilding[other] ~= building then
		other = nil -- no rompemos piezas de otra parcela
	end
	local info = building.parts[part]
	if not info then
		return
	end
	local now = os.clock()
	if now - info.lastImpact < 0.3 then
		return
	end
	local velocity = part.AssemblyLinearVelocity
	local speed = velocity.Magnitude
	if speed < D.ImpactSpeed or part:IsGrounded() then
		return
	end
	info.lastImpact = now
	-- Cuanto más rápido cae, más daño hace
	local damage = math.clamp(math.floor(speed / D.ImpactSpeed), 1, 3)
	if other then
		damagePart(building, other, damage, velocity * 0.2)
	end
	if building.parts[part] then
		damagePart(building, part, damage, nil)
	end
	dustAt(part.Position, math.clamp(speed / 30, 1, 3))
end

-- Abre el cofre de obra y le da el premio al jugador
local function openChest(building, player: Player)
	local chest = building.chest
	if not chest then
		return
	end
	building.chest = nil
	local position = chest.model:GetPivot().Position
	for _, part in ipairs(chest.parts) do
		building.extras[part] = nil
	end
	chest.model:Destroy()
	if chestHandler and player.Parent == Players then
		Remotes.Effects:FireClient(player, "chest", position, chestHandler(player, building.contract))
	end
end

-- Quita una pieza del edificio: la desvanece y la borra
local function removePart(building, part: BasePart)
	building.parts[part] = nil
	building.extras[part] = nil
	if not part.Parent then
		return
	end
	part.CanCollide = false
	part.Anchored = true
	Derrumbe.Fade(part)
end

-- Equipos (FriendService): helping[ayudante] = dueño de la obra en la que ayuda
local helping: { [Player]: Player } = {}

function BuildingService.SetHelping(player: Player, owner: Player?)
	helping[player] = owner
end

function BuildingService.HelpingWho(player: Player): Player?
	return helping[player]
end

-- ¿Va en equipo? (ayuda a alguien, o alguien le ayuda): cobra el extra Config.Crew.Bonus
function BuildingService.InCrew(player: Player): boolean
	if helping[player] then
		return true
	end
	for _, owner in pairs(helping) do
		if owner == player then
			return true
		end
	end
	return false
end

-- Jugadores que ven la barra de este edificio: el dueño y quien le ayuda
local function audience(building): { Player }
	local list = {}
	local owner = building.plot.owner
	if owner and owner.Parent == Players then
		table.insert(list, owner)
	end
	for player in pairs(building.contributors) do
		if player ~= owner and player.Parent == Players then
			table.insert(list, player)
		end
	end
	return list
end

local function broadcastProgress(building, percent: number)
	for _, player in ipairs(audience(building)) do
		-- La paga que se enseña es la de verdad: con sus rebirths y sus amigos
		local reward = building.contract.reward * DataService.GetMoneyMultiplier(player)
		Remotes.BuildingProgress:FireClient(player, building.contract.name, percent, reward, building.rebirths)
	end
end

-- Construye el siguiente edificio en una parcela (según el nivel del dueño)
local function spawnNext(plot)
	local owner = plot.owner
	if not owner or owner.Parent ~= Players then
		return
	end
	local index = contractPicker and contractPicker(owner) or 1
	index = math.clamp(index, 1, #Config.Contracts)
	local profile = DataService.Get(owner)
	local rebirths = profile and profile.rebirths or 0
	local style = Config.RebirthTheme(rebirths)
	local withChest = math.random() < Config.Chest.Chance
	-- Con cada rebirth, el mismo contrato es más duro (Config.RebirthHardness)
	local contract = Config.ContractFor(index, rebirths)
	-- A veces, por sorpresa, sale un edificio raro (nunca el primero de todos)
	local R = Config.RareBuildings
	-- El modo pruebas pide uno concreto solo para su jugador (atributo PruebaRaro)
	local forced = owner:GetAttribute("PruebaRaro")
	owner:SetAttribute("PruebaRaro", nil)
	local rare = forced and R.List[forced] or profile and profile.earned > 0 and math.random() < R.Chance and R.List[math.random(1, #R.List)] or nil
	if rare then
		contract.reward = math.floor(contract.reward * rare.reward)
		contract.blockMoney = (contract.blockMoney or 1) * rare.reward
		contract.floors += rare.floors or 0
	end
	local building = Construccion.Building(contract, plot, style and Estilos.Theme(style.id), withChest, plotFolder)
	for part in pairs(building.parts) do
		partBuilding[part] = building
	end
	for part in pairs(building.extras) do
		partBuilding[part] = building
	end
	wake(building) -- la primera revisión siempre se hace
	if rare then
		Estilos.MakeRare(building, rare)
		contract.name ..= " · " .. rare.name -- después de construir: el aspecto va por el nombre
		Remotes.Notify:FireClient(owner, rare.icon .. " ¡EDIFICIO RARO! " .. contract.name .. ": paga x" .. rare.reward)
	end
	plot.building = building
	building.rebirths = rebirths
	building.index = index
	building.goldBonus = math.floor(building.contract.reward * Config.GoldBonusShare)
	-- Cinemática de presentación del nuevo edificio (solo para el dueño)
	local height = contract.floors * (B.WallHeight * B.WallBlocksPerFloor + B.SlabHeight)
	Remotes.Effects:FireClient(owner, "newcontract", plot.center, contract.name, contract.reward * DataService.GetMoneyMultiplier(owner), height, rebirths)
	if building.chest then
		Remotes.Notify:FireClient(owner, "🎁 ¡Hay un COFRE escondido en la planta baja!")
	end
	broadcastProgress(building, 0)
end

-- Suelta las piezas de un edificio que ya no existe. Hace falta: partBuilding apunta al
-- edificio y el edificio a sus piezas, y ese círculo no lo limpia solo (cada jugador que
-- se iba o hacía rebirth dejaba en memoria su edificio entero)
local function forget(building)
	for _, list in ipairs({ building.parts, building.extras }) do
		for part in pairs(list) do
			partBuilding[part] = nil
		end
		table.clear(list)
	end
end

-- Borra el edificio de una parcela de golpe (cuando el dueño se va)
local function clearPlot(plot)
	local building = plot.building
	plot.building = nil
	if building then
		building.completed = true
		building.model:Destroy()
		forget(building)
	end
end

-- El edificio está demolido: paga a cada uno, lo derrumba entero y prepara el siguiente
local function complete(finished)
	finished.completed = true
	local contract = finished.contract
	local paidTo = {} -- [jugador] = lo que ha cobrado
	-- En equipo: el dueño cobra el contrato entero y cada ayudante su parte según los
	-- bloques que ha roto (con menos de Config.Crew.MinShare no cobra). Todos, con el extra.
	local owner = finished.plot.owner
	local total, helped = 0, false
	for player, count in pairs(finished.broken) do
		total += count
		helped = helped or player ~= owner
	end
	for player in pairs(finished.contributors) do
		if player.Parent == Players then
			local share = player == owner and 1 or (finished.broken[player] or 0) / math.max(total, 1)
			if share < Config.Crew.MinShare then
				continue
			end
			local amount = contract.reward * share * (helped and 1 + Config.Crew.Bonus or 1)
			-- Lo que cobra de verdad (ya multiplicado por sus rebirths)
			local paid = DataService.AddMoney(player, amount)
			paidTo[player] = paid
			local index = finished.index
			-- (sin aviso: ya salen el cartel "¡DEMOLIDO!" con el dinero y el contrato nuevo)
			DataService.CompleteContract(player, index)
		end
	end

	-- ¡Derrumbe final! Todo lo que queda en pie se viene abajo
	local center = finished.model.PrimaryPart.Position
	for _, player in ipairs(audience(finished)) do
		Remotes.Effects:FireClient(player, "complete", center, contract.name, paidTo[player] or contract.reward)
	end
	for part in pairs(finished.parts) do
		local outward = part.Position - center
		outward = Vector3.new(outward.X, 0, outward.Z)
		local push = (outward.Magnitude > 0.1 and outward.Unit or Vector3.zero) * math.random(10, 25)
		detach(finished, part, push + Vector3.new(0, math.random(5, 15), 0))
	end
	-- El cofre que nadie ha abierto se abre con el derrumbe
	if finished.chest and finished.plot.owner then
		openChest(finished, finished.plot.owner)
	end
	for part, info in pairs(finished.extras) do
		if info.furniture then
			breakFurniture(finished, part, Vector3.new(0, math.random(10, 20), 0))
		end
	end

	-- Limpia lo que queda y trae el siguiente edificio
	local plot = finished.plot
	task.delay(4, function()
		for part in pairs(finished.parts) do
			removePart(finished, part)
		end
		for part in pairs(finished.extras) do
			removePart(finished, part)
		end
		task.wait(1)
		finished.model:Destroy()
		forget(finished)
		task.wait(D.NextBuildingDelay)
		-- Solo si la parcela sigue siendo del mismo dueño y no ha cambiado de edificio
		if plot.building == finished then
			spawnNext(plot)
		end
	end)
end

-- Suelta lo que se ha quedado sin apoyo (Derrumbe.Unsupported). Se suelta por tandas,
-- así se ve el derrumbe en cascada.
local function checkSupport(building)
	building.supportDirty = false
	for i, part in ipairs(Derrumbe.Unsupported(building.parts)) do
		if i > P.CollapseBatch then
			building.supportDirty = true -- el resto en la siguiente vuelta
			break
		end
		detach(building, part, Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 6)
	end
end

-- Revisa qué bloques siguen en pie, limpia escombros y calcula el progreso
local function update(building)
	if not building or building.completed then
		return
	end
	local now = os.clock()
	if not building.supportDirty and now > building.awakeUntil then
		return -- nadie lo ha tocado y no hay escombros: está igual que la última vez
	end
	if building.supportDirty then
		checkSupport(building)
	end
	local standing = 0
	local loose = {}
	for part, info in pairs(building.parts) do
		if part.Parent == nil then
			building.parts[part] = nil
		elseif part:IsGrounded() then
			standing += 1
		else
			if not info.looseSince then
				info.looseSince = now
				serverOwns(part)
			end
			table.insert(loose, part)
		end
	end

	if #loose > 0 then
		wake(building)
	end

	-- Escombros: se borran tras un tiempo, y si hay demasiados, los más viejos primero
	table.sort(loose, function(a, b)
		return building.parts[a].looseSince < building.parts[b].looseSince
	end)
	local extra = #loose - D.MaxLooseDebris
	for i, part in ipairs(loose) do
		if i <= extra or now - building.parts[part].looseSince > D.DebrisLifetime then
			removePart(building, part)
		end
	end

	-- Muebles caídos y trozos: también desaparecen con el tiempo
	for part, info in pairs(building.extras) do
		if part.Parent == nil then
			building.extras[part] = nil
			if not info.furniture then
				building.fragments -= 1
			end
		elseif not info.furniture or not part:IsGrounded() then
			wake(building)
			info.looseSince = info.looseSince or now
			local lifetime = info.furniture and D.DebrisLifetime or P.FragmentLifetime
			if now - info.looseSince > lifetime then
				if not info.furniture then
					building.fragments -= 1
				end
				removePart(building, part)
			end
		end
	end

	local percent = 1 - standing / building.total
	if math.abs(percent - building.lastPercent) >= 0.01 then
		building.lastPercent = percent
		broadcastProgress(building, percent)
	end
	if percent >= D.CompletePercent then
		complete(building)
	end
end

-- ¿Se puede romper aún? (bloque entero, mueble o cofre; no escombros, trozos ni cimientos)
function BuildingService.IsAlive(part: BasePart): boolean
	local building = partBuilding[part]
	if not building or building.completed then
		return false
	end
	local info = building.parts[part]
	return (info ~= nil and info.hp > 0) or building.extras[part] ~= nil
end

-- Golpe de una herramienta en un punto del edificio.
-- El daño es tool.damage o, en los explosivos, tool.power × la resistencia del edificio.
-- Devuelve: bloques soltados, bloques dorados soltados.
function BuildingService.Damage(player: Player, position: Vector3, tool, direction: Vector3): (number, number)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { plotFolder }
	local hits = workspace:GetPartBoundsInRadius(position, tool.radius, params)
	local broken = 0
	local gold = 0
	local glass = false
	local touchedOwn = false
	local chestOwner = nil -- edificio cuyo cofre se ha golpeado
	local damage = tool.damage
	-- El primer golpe de un jugador nuevo siempre rompe algo: que la primera vez sea redonda
	local profile = DataService.Get(player)
	local boost = profile and not tool.explosive and profile.earned == 0 and profile.rebirths == 0 and 20 or 1
	for _, part in ipairs(hits) do
		local building = partBuilding[part]
		if not building or building.completed then
			continue
		end
		-- Solo el dueño (y su equipo) puede demoler su obra
		if building.plot.owner ~= player and helping[player] ~= building.plot.owner then
			continue
		end
		lastDamaged = building
		touchedOwn = true
		if tool.power then
			-- Se redondea hacia arriba igual que la vida (hpOf en Construccion): si no, con una
			-- resistencia con decimales al bloque le quedaría una pizca de vida y no se rompería
			damage = math.ceil(tool.power * (building.contract.toughness or 1))
		end
		local push
		if tool.explosive then
			-- La explosión empuja hacia fuera desde el centro
			local away = part.Position - position
			push = ((away.Magnitude > 0.1 and away.Unit or Vector3.yAxis) + Vector3.new(0, 0.6, 0)).Unit * tool.force
		else
			-- Empuja hacia donde mira el jugador y un poco hacia arriba
			push = (direction + Vector3.new(0, 0.3, 0)).Unit * tool.force
		end
		if building.parts[part] then
			-- Solo cuenta como ayudante quien de verdad toca el edificio
			building.contributors[player] = true
			building.lastHitter = player
			local name, partPosition = part.Name, part.Position
			if damagePart(building, part, damage * boost, push) then
				broken += 1
				building.broken[player] = (building.broken[player] or 0) + 1
				if name == "window" then
					glass = true
				elseif name == "gold" then
					gold += 1
					Remotes.Effects:FireAllClients("gold", partPosition, player.DisplayName, building.goldBonus * DataService.GetMoneyMultiplier(player))
				end
			end
		elseif building.extras[part] and building.extras[part].chest then
			chestOwner = building
		elseif building.extras[part] then
			breakFurniture(building, part, push)
		end
	end
	if chestOwner and chestOwner.chest then
		local chest = chestOwner.chest
		chest.hits -= tool.explosive and chest.hits or 1
		if chest.hits <= 0 then
			openChest(chestOwner, player)
		else
			Remotes.Effects:FireClient(player, "chesthit", chest.model:GetPivot().Position)
		end
	end
	if touchedOwn and not tool.explosive then
		Remotes.Effects:FireAllClients("hit", position, broken, glass, player.UserId, damage, tool.crit, tool.look and tool.look.hit and tool.id)
	end
	return broken, gold
end

-- ¿Puede un obrero de este jugador golpear esta pieza?
function BuildingService.IsWorkerTarget(player: Player, part: BasePart): boolean
	local building = partBuilding[part]
	if not building or building.completed or building.plot.owner ~= player then
		return false
	end
	local info = building.parts[part]
	-- La TNT y el bloque dorado se los dejan al jugador
	return info ~= nil and info.hp > 0 and #info.welds > 0 and part.Name ~= "tnt" and part.Name ~= "gold"
end

-- Bloque de la fachada más cercano para un obrero, y dónde se pone para picarlo.
-- taken = bloques que ya están picando sus compañeros; stands = dónde están ellos
-- Devuelve { part, stand, length = lo que anda, center, ring } o nil
function BuildingService.FindWorkerTarget(player: Player, from: Vector3, taken, stands)
	local building = nil
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			building = plot.building
		end
	end
	if not building or building.completed then
		return nil -- (entre un edificio y el siguiente no hay nada que picar)
	end
	local center = building.plot.center
	local halfX = building.contract.width * B.CellSize / 2
	local halfZ = building.contract.depth * B.CellSize / 2
	local ring = Vector3.new(halfX + 2.8, 0, halfZ + 2.8) -- por donde andan, alrededor
	local best, bestCost = nil, math.huge
	for part, info in pairs(building.parts) do
		if taken[part] or info.hp <= 0 or #info.welds == 0 then
			continue
		end
		local offset = part.Position - center
		local gapX, gapZ = halfX - math.abs(offset.X), halfZ - math.abs(offset.Z)
		-- Lo de dentro (suelos, tabiques, escaleras), solo cuando ya no queda fachada: si no,
		-- se quedarían parados con el edificio a medias
		local depth = math.min(gapX, gapZ)
		local inside = depth > B.CellSize / 2 + 0.1 and 5000 + depth * 12 or 0
		-- Se pone fuera, delante de la cara que da a la calle
		local stand, side
		if gapX < gapZ then
			side = Vector3.new(0, 0, offset.Z > 0 and -3 or 3)
			stand = center + Vector3.new(math.sign(offset.X) * ring.X, 0, offset.Z)
		else
			side = Vector3.new(offset.X > 0 and -3 or 3, 0, 0)
			stand = center + Vector3.new(offset.X, 0, math.sign(offset.Z) * ring.Z)
		end
		-- Lo alto cuesta mucho más: primero lo que tienen a mano
		local extra = math.max(0, offset.Y - 4) * 12 + inside
		if (stand - from).Magnitude + extra >= bestCost or not BuildingService.IsWorkerTarget(player, part) then
			continue
		end
		-- Y cada uno en su sitio, sin meterse dentro de un compañero
		for _, other in ipairs(stands) do
			if (stand - other).Magnitude < 2.5 then
				stand += side -- se pone a su lado
				extra += 15
			end
		end
		local _, length = Config.WorkerRoute(center, ring, from, stand)
		if length + extra < bestCost then
			best = { part = part, stand = stand, length = length, center = center, ring = ring }
			bestCost = length + extra
		end
	end
	return best
end

-- Golpe de un obrero a un solo bloque. Devuelve el dinero que vale si lo rompe.
function BuildingService.WorkerHit(player: Player, part: BasePart, damage: number): number
	if not BuildingService.IsWorkerTarget(player, part) then
		return 0
	end
	local building = partBuilding[part]
	building.contributors[player] = true
	building.lastHitter = building.lastHitter or player
	local inward = (building.plot.center - part.Position) * Vector3.new(1, 0, 1)
	local push = ((inward.Magnitude > 0.1 and inward.Unit or Vector3.zAxis) + Vector3.new(0, 0.3, 0)) * 30
	if damagePart(building, part, damage, push) then
		building.broken[player] = (building.broken[player] or 0) + 1
		return building.contract.blockMoney or 1
	end
	return 0
end

-- Explosión de dinamita: efecto visual + daño en radio
function BuildingService.Explode(player: Player, position: Vector3, tool): (number, number)
	local explosion = Instance.new("Explosion")
	explosion.Position = position
	explosion.BlastRadius = tool.radius
	explosion.BlastPressure = 0 -- el empuje lo hacemos nosotros
	explosion.DestroyJointRadiusPercent = 0 -- no mata a los jugadores
	explosion.Parent = workspace
	Remotes.Effects:FireAllClients("explosion", position, tool.radius)
	return BuildingService.Damage(player, position, tool, Vector3.yAxis)
end

-- Escribe el cartel de la parcela: foto y nombre del dueño, o "libre"
local function setSign(plot, player: Player?)
	for _, sign in ipairs(plot.signs) do
		local profile = player and DataService.Get(player)
		local stars = profile and profile.rebirths > 0 and string.rep("★", math.min(profile.rebirths, 5)) .. " " or ""
		sign.header.Text = player and stars .. "OBRA DE" or "PARCELA " .. plot.index
		sign.name.Text = player and player.DisplayName or "LIBRE"
		sign.photo.Visible = player ~= nil
		sign.photo.Image = player and "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150" or ""
		sign.name.Position = player and UDim2.fromScale(0.28, 0.38) or UDim2.fromScale(0.05, 0.38)
		sign.name.Size = player and UDim2.fromScale(0.68, 0.54) or UDim2.fromScale(0.9, 0.54)
	end
end

-- power 2 rompe cualquier pared, también otra TNT: por eso se encadenan
local TNT_BLAST = { power = 2, radius = 7, force = 90, explosive = true }

-- Explosión de un bloque de TNT (con un pequeño retraso para que se vea la cadena)
explodeTnt = function(building, position: Vector3)
	local player = building.lastHitter
	task.delay(0.25, function()
		-- Si el edificio ya cambió, o el jugador se fue, no hacemos nada
		if building.completed or building.plot.building ~= building then
			return
		end
		if not player or player.Parent ~= Players then
			return
		end
		local broken, gold = BuildingService.Explode(player, position, TNT_BLAST)
		if rewardHandler then
			rewardHandler(player, broken, gold)
		end
	end)
end

function BuildingService.SetContractPicker(picker)
	contractPicker = picker
end

-- Dinero por bloque y premio del bloque dorado del edificio actual
function BuildingService.GetEconomy(): (number, number)
	if not lastDamaged then
		return 1, 0
	end
	return lastDamaged.contract.blockMoney or 1, lastDamaged.goldBonus or 0
end

function BuildingService.SetRewardHandler(handler)
	rewardHandler = handler
end

function BuildingService.SetChestHandler(handler)
	chestHandler = handler
end

-- ¿Es una pieza del edificio actual? (para la bola de demolición)
function BuildingService.IsBuildingPart(part: BasePart): boolean
	local building = partBuilding[part]
	return building ~= nil and not building.completed and building.parts[part] ~= nil
end

function BuildingService.GetFolder(): Folder
	return plotFolder
end

-- El edificio que hay ahora en la obra de un jugador
function BuildingService.GetModel(player: Player): Model?
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			return plot.building and plot.building.model
		end
	end
	return nil
end

-- Da una parcela libre a un jugador y construye su primer edificio
function BuildingService.AssignPlot(player: Player)
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			return plot
		end
	end
	for _, plot in ipairs(plots) do
		if not plot.owner then
			plot.owner = player
			setSign(plot, player)
			player:SetAttribute("Plot", plot.index)
			player:SetAttribute("PlotCenter", plot.center)
			spawnNext(plot)
			return plot
		end
	end
	return nil -- servidor lleno (no debería pasar: máximo 8 jugadores)
end

function BuildingService.ReleasePlot(player: Player)
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			plot.owner = nil
			setSign(plot, nil)
			clearPlot(plot)
		end
	end
end

-- Posición delante de la entrada de la parcela de un jugador (para teletransportarle)
function BuildingService.GetPlotEntrance(player: Player): CFrame?
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			local position = plot.center + Vector3.new(0, 4, plot.flip * (B.PlotHalfSize + 6))
			return CFrame.lookAt(position, plot.center + Vector3.new(0, 4, 0))
		end
	end
	return nil
end

-- Para que un jugador que acaba de entrar vea la barra de su obra
function BuildingService.SendProgressTo(player: Player)
	for _, plot in ipairs(plots) do
		local building = plot.building
		if plot.owner == player and building then
			Remotes.BuildingProgress:FireClient(
				player,
				building.contract.name,
				math.max(0, building.lastPercent),
				building.contract.reward * DataService.GetMoneyMultiplier(player),
				building.rebirths
			)
		end
	end
end

function BuildingService.Start()
	Adornos.Load()
	plotFolder = Instance.new("Folder")
	plotFolder.Name = "Obras"
	plotFolder.Parent = workspace

	-- Dos filas de parcelas, una a cada lado de la plaza. La entrada mira a la plaza.
	for i, position in ipairs(B.PlotPositions) do
		local plot = {
			index = i,
			center = position,
			flip = position.Z < 0 and 1 or -1,
			owner = nil,
			building = nil,
		}
		plots[i] = plot
		Construccion.Site(plot)
		setSign(plot, nil)
	end

	task.spawn(function()
		while true do
			task.wait(D.CheckInterval)
			for _, plot in ipairs(plots) do
				local ok, err = pcall(update, plot.building)
				if not ok then
					warn("[Demoledores] Error al actualizar la parcela", plot.index, err)
				end
			end
		end
	end)
end

return BuildingService
