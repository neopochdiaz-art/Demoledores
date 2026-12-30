--[[
	DataService: guarda y carga el dinero y las herramientas de cada jugador
	con DataStoreService.

	Importante para probar en Studio: el juego tiene que estar publicado y
	tener activado "Enable Studio Access to API Services" (Game Settings > Security).
	Si no, el juego funciona igual pero NO guarda (verás un aviso en Output).
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pets = require(ReplicatedStorage.Shared.Pets)

local DataService = {}

-- profiles[player] = {
--   money, earned (dinero ganado en total), tools = { [mazoId] = true },
--   items = { [consumibleId] = unidades }, contracts, level, bestCombo, blocks,
--   rebirths, stats = { Fuerza = { level, xp }, ... }
-- }
local profiles = {}
-- Jugadores cuyos datos no se pudieron cargar: no guardamos para no borrar sus datos reales
local loadFailed = {}

local moneyBoost = 1 -- multiplicador para todos (hora dorada)
local petBonus = setmetatable({}, { __mode = "k" }) -- petBonus[player] = 0.35... (PetService)
local friendBonus = setmetatable({}, { __mode = "k" }) -- friendBonus[player] = 0.1, 0.2... (FriendService)

local changedCallbacks = {}
local eventCallbacks = {}

-- Avisa de cosas que hace el jugador (para las misiones): kind, cantidad
local function emit(player: Player, kind: string, amount: number)
	for _, callback in ipairs(eventCallbacks) do
		task.spawn(callback, player, kind, amount)
	end
end

local store = nil
local leaving = {} -- [userId] = guardando al salir (si vuelve enseguida, espera a que acabe)
local ranking = nil -- clasificación mundial de rebirths (OrderedDataStore)
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[Demoledores] DataStore no disponible, no se guardará el progreso:", result)
	end
	local okRanking, resultRanking = pcall(function()
		return DataStoreService:GetOrderedDataStore(Config.LeaderboardName)
	end)
	if okRanking then
		ranking = resultRanking
	end
end

local function keyFor(player: Player): string
	return "jugador_" .. player.UserId
end

local function freeTools()
	local tools = {}
	for _, hammer in ipairs(Config.Hammers) do
		if hammer.price == 0 then
			tools[hammer.id] = true
		end
	end
	return tools
end

local function defaultStats()
	local stats = {}
	for _, name in ipairs(Config.Stats.Order) do
		stats[name] = { level = 1, xp = 0 }
	end
	return stats
end

local function defaultProfile()
	local tools = freeTools()
	return {
		money = Config.StartingMoney,
		earned = 0,
		tools = tools,
		items = {},
		contracts = 0,
		level = 1,
		bestCombo = 0,
		blocks = 0,
		rebirths = 0,
		stats = defaultStats(),
		dailyDay = 0, -- último día (desde 1970) en que recogió el regalo diario
		dailyStreak = 0, -- días seguidos recogiéndolo
		gymDay = 0, -- racha de gimnasio: último día completado, días seguidos,
		gymStreak = 0,
		gymRepsDay = 0, -- y repeticiones hechas (y de qué día son)
		gymReps = 0,
		giftDay = 0, -- regalos por jugar: de qué día son, segundos jugados y cuáles ha cobrado
		giftSeconds = 0,
		gifts = {}, -- [número] = true
		codes = {}, -- [CÓDIGO] = true si ya lo ha canjeado
		achievements = {}, -- [id] = true si ya ha cobrado ese logro
		workers = {}, -- niveles de sus obreros (Config.Workers), máximo Config.MaxWorkers
		shopSeen = false, -- ya ha visto la cinemática de la tienda
		starterGift = false, -- ya ha recibido la dinamita de regalo del primer día
		funnel = {}, -- [paso] = true: pasos de los primeros minutos ya medidos (AnalyticsService)
		pets = {}, -- mascotas: { uid, id, v = variante (1 dorada, 2 arcoíris) } (PetService)
		petSlots = 0, -- huecos de mascota comprados
		autoDelete = {}, -- [rareza] = true: se borran solas al abrir huevos
		luckUntil = 0, -- hasta cuándo dura su poción de suerte
		petsEquipped = {}, -- uids de las equipadas
		petUid = 0, -- contador para dar un uid nuevo a cada mascota
		eggs = {}, -- huevos sin abrir: [id] = unidades
		petsFound = {}, -- [idMascota] = true si le ha salido alguna vez
		hammer = nil, -- mazo elegido en el inventario (nil = el mejor)
		lastSeen = 0, -- cuándo se guardó por última vez (os.time)
		offline = 0, -- dinero de los obreros sin cobrar, y los segundos que ha tardado
		offlineSeconds = 0,
		quests = nil, -- misiones del día (las gestiona QuestService)
	}
end

-- Reintenta una llamada al DataStore unas cuantas veces
local function withRetries(fn)
	local lastErr
	for attempt = 1, 3 do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		task.wait(attempt)
	end
	return false, lastErr
end

-- Convierte lo guardado (lista de ids) a nuestro formato (diccionario)
local function fromSaved(saved)
	local profile = defaultProfile()
	if type(saved) ~= "table" then
		return profile
	end
	if type(saved.money) == "number" then
		profile.money = math.max(0, math.floor(saved.money))
	end
	if type(saved.contracts) == "number" then
		profile.contracts = saved.contracts
	end
	for _, field in ipairs({ "bestCombo", "earned", "level", "blocks", "rebirths", "dailyDay", "dailyStreak", "gymDay", "gymStreak", "gymRepsDay", "gymReps" }) do
		if type(saved[field]) == "number" then
			profile[field] = saved[field]
		end
	end
	-- Antes había 10 contratos y ahora 20: el mismo edificio está en el doble de puesto
	if (saved.contractsVersion or 1) < 2 and type(saved.level) == "number" then
		profile.level = saved.level > 10 and #Config.Contracts + 1 or math.max(1, saved.level * 2)
	end
	if type(saved.items) == "table" then
		for id, count in pairs(saved.items) do
			local cfg = Config.GetTool(id)
			if cfg and cfg.kind == "consumable" and type(count) == "number" then
				profile.items[id] = math.max(0, math.floor(count))
			end
		end
	end
	profile.shopSeen = saved.shopSeen == true
	profile.starterGift = saved.starterGift == true
	for _, step in ipairs(type(saved.funnel) == "table" and saved.funnel or {}) do
		if type(step) == "string" then
			profile.funnel[step] = true
		end
	end
	if type(saved.pets) == "table" then
		local has = {}
		for _, pet in ipairs(saved.pets) do
			if type(pet) == "table" and type(pet.uid) == "number" and Pets.Get(pet.id) and #profile.pets < Pets.MaxInventory then
				table.insert(profile.pets, { uid = pet.uid, id = pet.id, v = Pets.Variants[pet.v] and pet.v > 0 and pet.v or nil })
				has[pet.uid] = true
			end
		end
		if type(saved.petsEquipped) == "table" then
			for _, uid in ipairs(saved.petsEquipped) do
				if has[uid] then -- PetService quita las que sobren
					table.insert(profile.petsEquipped, uid)
					has[uid] = nil
				end
			end
		end
	end
	profile.petUid = type(saved.petUid) == "number" and saved.petUid or 0
	for _, rarity in ipairs(type(saved.autoDelete) == "table" and saved.autoDelete or {}) do
		if table.find(Pets.AutoDelete, rarity) then
			profile.autoDelete[rarity] = true
		end
	end
	for _, field in ipairs({ "lastSeen", "offline", "offlineSeconds", "petSlots", "luckUntil", "giftDay", "giftSeconds" }) do
		if type(saved[field]) == "number" then
			profile[field] = math.max(0, saved[field])
		end
	end
	for _, index in ipairs(type(saved.gifts) == "table" and saved.gifts or {}) do
		if Config.PlayGifts[index] then
			profile.gifts[index] = true
		end
	end
	if type(saved.eggs) == "table" then
		for id, count in pairs(saved.eggs) do
			if Pets.GetEgg(id) and type(count) == "number" and count >= 1 then
				profile.eggs[id] = math.min(math.floor(count), Pets.MaxEggs)
			end
		end
	end
	for _, id in ipairs(type(saved.petsFound) == "table" and saved.petsFound or {}) do
		if Pets.Get(id) then
			profile.petsFound[id] = true
		end
	end
	for _, pet in ipairs(profile.pets) do
		profile.petsFound[pet.id] = true
	end
	-- (Las pesas ya no existen: saved.weights y saved.weight se ignoran y no se vuelven a guardar)
	if type(saved.quests) == "table" then
		profile.quests = saved.quests -- QuestService lo comprueba al usarlo
	end
	if type(saved.workers) == "table" then
		for _, tier in ipairs(saved.workers) do
			if Config.Workers[tier] and #profile.workers < Config.WorkerRules.Max + #Config.WorkerRules.ExtraAtRebirths + 1 then -- el último, por el pase
				table.insert(profile.workers, tier)
			end
		end
	end
	if type(saved.achievements) == "table" then
		for _, id in ipairs(saved.achievements) do
			if type(id) == "string" then
				profile.achievements[id] = true
			end
		end
	end
	if type(saved.codes) == "table" then
		for _, code in ipairs(saved.codes) do
			if type(code) == "string" then
				profile.codes[code] = true
			end
		end
	end
	if type(saved.stats) == "table" then
		for _, name in ipairs(Config.Stats.Order) do
			local stat = saved.stats[name]
			if type(stat) == "table" and type(stat.level) == "number" and type(stat.xp) == "number" then
				profile.stats[name] = {
					level = math.clamp(math.floor(stat.level), 1, Config.Stats.MaxLevel),
					xp = math.max(0, stat.xp),
				}
			end
		end
	end
	if type(saved.tools) == "table" then
		for _, id in ipairs(saved.tools) do
			local cfg = Config.GetTool(id)
			if cfg and cfg.kind == "hammer" then
				profile.tools[id] = true
			end
		end
	end
	if type(saved.hammer) == "string" and profile.tools[saved.hammer] then
		profile.hammer = saved.hammer
	end
	return profile
end

-- Diccionario { [id] = true } → lista de ids
local function keysOf(set)
	local list = {}
	for id in pairs(set) do
		table.insert(list, id)
	end
	return list
end

local function toSaved(profile)
	return {
		money = profile.money,
		earned = profile.earned,
		tools = keysOf(profile.tools),
		hammer = profile.hammer,
		eggs = profile.eggs,
		petsFound = keysOf(profile.petsFound),
		lastSeen = os.time(),
		offline = profile.offline,
		offlineSeconds = profile.offlineSeconds,
		items = profile.items,
		contracts = profile.contracts,
		level = profile.level,
		contractsVersion = 2,
		bestCombo = profile.bestCombo,
		blocks = profile.blocks,
		rebirths = profile.rebirths,
		stats = profile.stats,
		dailyDay = profile.dailyDay,
		dailyStreak = profile.dailyStreak,
		gymDay = profile.gymDay,
		gymStreak = profile.gymStreak,
		gymRepsDay = profile.gymRepsDay,
		gymReps = profile.gymReps,
		giftDay = profile.giftDay,
		giftSeconds = profile.giftSeconds,
		gifts = keysOf(profile.gifts),
		codes = keysOf(profile.codes),
		achievements = keysOf(profile.achievements),
		workers = profile.workers,
		quests = profile.quests,
		shopSeen = profile.shopSeen,
		starterGift = profile.starterGift,
		funnel = keysOf(profile.funnel),
		pets = profile.pets,
		petsEquipped = profile.petsEquipped,
		petUid = profile.petUid,
		petSlots = profile.petSlots,
		autoDelete = keysOf(profile.autoDelete),
		luckUntil = profile.luckUntil,
	}
end

-- MEDICIÓN de los primeros minutos: embudo de bienvenida de AnalyticsService (en el panel
-- de Roblox se ve en qué paso se va la gente). Cada paso se cuenta una sola vez por jugador.
local AnalyticsService = game:GetService("AnalyticsService")
local FUNNEL = { "Entra", "Primer golpe", "Primer edificio roto", "Primer mazo comprado", "Primer huevo", "Primer rebirth" }
DataService.Funnel = { Join = 1, FirstHit = 2, FirstBuilding = 3, FirstHammer = 4, FirstEgg = 5, FirstRebirth = 6 }
function DataService.LogFunnel(player: Player, step: number)
	local profile = profiles[player]
	local name = FUNNEL[step]
	if not profile or not name or profile.funnel[name] then
		return
	end
	profile.funnel[name] = true
	local ok, err = pcall(AnalyticsService.LogOnboardingFunnelStepEvent, AnalyticsService, player, step, name)
	if not ok then
		warn("[Demoledores] Analytics:", err)
	end
end

local function notifyChanged(player)
	for _, callback in ipairs(changedCallbacks) do
		task.spawn(callback, player, profiles[player])
	end
end

-- Quien entra por primera vez (sin datos guardados). Lo usa el premio por invitar.
local isNew = setmetatable({}, { __mode = "k" })
function DataService.IsNew(player: Player): boolean
	return isNew[player] == true
end

function DataService.Load(player: Player)
	while leaving[player.UserId] do
		task.wait(0.1)
	end
	local saved = nil
	if store then
		local ok, result = withRetries(function()
			return store:GetAsync(keyFor(player))
		end)
		if ok then
			saved = result
		else
			loadFailed[player] = true
			warn("[Demoledores] No se pudieron cargar los datos de", player.Name, result)
		end
	end
	if not player.Parent then
		return nil -- el jugador se fue mientras cargábamos
	end
	profiles[player] = fromSaved(saved)
	isNew[player] = saved == nil and not loadFailed[player] -- primera vez en el juego
	DataService.LogFunnel(player, DataService.Funnel.Join)
	return profiles[player]
end

-- MODO PRUEBAS (solo el creador): mientras dura se guarda la copia de antes, nunca lo
-- que se toque probando. Al salir se recupera la copia tal cual.
local testBackup = {}

function DataService.BeginTest(player: Player): boolean
	local profile = profiles[player]
	if not profile or testBackup[player] then
		return false
	end
	testBackup[player] = toSaved(profile)
	return true
end

function DataService.InTest(player: Player): boolean
	return testBackup[player] ~= nil
end

function DataService.EndTest(player: Player): boolean
	local backup = testBackup[player]
	if not backup or not profiles[player] then
		return false
	end
	testBackup[player] = nil
	profiles[player] = fromSaved(backup)
	notifyChanged(player)
	return true
end

-- Devuelve true si se ha guardado (o si no hay DataStore, como en Studio sin publicar)
function DataService.Save(player: Player): boolean
	local profile = profiles[player]
	if not profile or loadFailed[player] then
		return false
	elseif not store then
		return true
	end
	local ok, err = withRetries(function()
		store:UpdateAsync(keyFor(player), function()
			-- Se mira en el momento de guardar: un reintento viejo no pisa datos nuevos
			return testBackup[player] or toSaved(profile)
		end)
	end)
	if not ok then
		warn("[Demoledores] No se pudieron guardar los datos de", player.Name, err)
	end
	local saved = ok
	-- Clasificación mundial de rebirths (no en el modo pruebas)
	if ranking and profile.rebirths > 0 and not testBackup[player] then
		pcall(function()
			ranking:SetAsync(tostring(player.UserId), DataService.RankScore(profile))
		end)
	end
	return saved
end

-- Puntos de la clasificación: los rebirths mandan; a igualdad, el nivel
function DataService.RankScore(profile): number
	return profile.rebirths * 1000 + math.clamp(profile.level, 0, 999)
end

-- Los que tienen más rebirths de todo el mundo: { { userId, rebirths }, ... } (nil si no hay DataStore)
function DataService.GetTopPlayers(count: number)
	if not ranking then
		return nil
	end
	local ok, pages = pcall(function()
		return ranking:GetSortedAsync(false, count)
	end)
	if not ok then
		return nil
	end
	local top = {}
	for _, entry in ipairs(pages:GetCurrentPage()) do
		table.insert(top, { userId = tonumber(entry.key), rebirths = math.floor(entry.value / 1000) })
	end
	return top
end

function DataService.Get(player: Player)
	return profiles[player]
end

-- Multiplicador de dinero para todo el servidor (lo usa EventService)
function DataService.SetMoneyBoost(multiplier: number)
	moneyBoost = multiplier
end

-- Dinero extra de las mascotas equipadas: 0.35 = +35 % (lo usa PetService)
function DataService.SetPetBonus(player: Player, bonus: number)
	petBonus[player] = bonus
end

-- Dinero extra por jugar con amigos: 0.1 = +10 % (lo usa FriendService)
function DataService.SetFriendBonus(player: Player, bonus: number)
	friendBonus[player] = bonus
end

-- Suma dinero ganado jugando. Lo multiplican los rebirths, los amigos y la hora dorada.
-- Con exact = true no se multiplica (dinero ya calculado). Devuelve lo que se ha sumado.
function DataService.AddMoney(player: Player, amount: number, exact: boolean?, uncounted: boolean?): number
	local profile = profiles[player]
	if not profile then
		return 0
	end
	if amount > 0 then
		amount = math.floor(amount * (exact and 1 or DataService.GetMoneyMultiplier(player) * moneyBoost) + 0.5)
		if not uncounted then
			profile.earned += amount
		end
		emit(player, "money", amount)
	end
	profile.money = math.max(0, profile.money + amount)
	notifyChanged(player)
	return amount
end

-- Multiplicador de dinero del jugador (por sus rebirths, sus amigos y el pase Dinero)
function DataService.GetMoneyMultiplier(player: Player): number
	local profile = profiles[player]
	if not profile then
		return 1
	end
	local pass = (Config.HasPass(player, "Dinero") and Config.PassMoney or 1) * (Config.HasPass(player, "VIP") and Config.VipMoney or 1)
	return Config.MoneyMultiplier(profile.rebirths) * (1 + (friendBonus[player] or 0)) * (1 + (petBonus[player] or 0)) * pass
end

-- Suma experiencia a una estadística. Devuelve el nivel nuevo si ha subido.
function DataService.AddXp(player: Player, statName: string, amount: number): number?
	local profile = profiles[player]
	local stat = profile and profile.stats[statName]
	if not stat or stat.level >= Config.Stats.MaxLevel then
		return nil
	end
	stat.xp += amount * (1 + profile.rebirths * Config.Rebirth.XpBonus)
	emit(player, "xp_" .. statName, amount)
	local leveled = false
	while stat.level < Config.Stats.MaxLevel and stat.xp >= Config.XpToNext(stat.level) do
		stat.xp -= Config.XpToNext(stat.level)
		stat.level += 1
		leveled = true
	end
	if stat.level >= Config.Stats.MaxLevel then
		stat.xp = 0
	end
	notifyChanged(player)
	return if leveled then stat.level else nil
end

function DataService.GetStatLevel(player: Player, statName: string): number
	local profile = profiles[player]
	local stat = profile and profile.stats[statName]
	return stat and stat.level or 1
end

-- ¿Puede hacer rebirth? Devuelve sí/no y el motivo si no puede.
function DataService.CanRebirth(player: Player): (boolean, string?)
	local profile = profiles[player]
	if not profile then
		return false, "Cargando tus datos..."
	end
	if profile.level <= #Config.Contracts then
		return false, "Primero demuele el " .. Config.Contracts[#Config.Contracts].name
	end
	local cost = Config.RebirthCost(profile.rebirths)
	if profile.money < cost then
		return false, "Te faltan " .. Config.FormatMoney(cost - profile.money) .. " $ para el rebirth"
	end
	return true, nil
end

-- Hace el rebirth: empieza de cero pero con más multiplicador.
-- Se quedan los mazos de rebirth, el VIP y el del reloj, los obreros, las mascotas, los huevos, las pesas, las
-- estadísticas, los explosivos y los récords.
function DataService.Rebirth(player: Player): boolean
	local profile = profiles[player]
	if not profile or not DataService.CanRebirth(player) then
		return false
	end
	local tools = freeTools()
	for _, hammer in ipairs(Config.Hammers) do
		if (hammer.rebirths > 0 or hammer.vip or hammer.gift) and profile.tools[hammer.id] then
			tools[hammer.id] = true
		end
	end
	profile.tools = tools
	if not tools[profile.hammer or ""] then
		profile.hammer = nil -- el elegido se ha perdido: vuelve a llevar el mejor
	end
	profile.money = 0
	profile.level = 1
	profile.rebirths += 1
	DataService.LogFunnel(player, DataService.Funnel.FirstRebirth)
	notifyChanged(player)
	task.spawn(DataService.Save, player)
	return true
end

-- Intenta gastar dinero. Devuelve true si tenía suficiente.
function DataService.SpendMoney(player: Player, amount: number): boolean
	local profile = profiles[player]
	if not profile or profile.money < amount then
		return false
	end
	profile.money -= amount
	notifyChanged(player)
	return true
end

function DataService.GiveTool(player: Player, toolId: string)
	local profile = profiles[player]
	if profile then
		profile.tools[toolId] = true
		notifyChanged(player)
	end
end

-- Contrato completado. Devuelve true si desbloquea un nivel nuevo.
function DataService.CompleteContract(player: Player, contractIndex: number): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	profile.contracts += 1
	emit(player, "contract", 1)
	DataService.LogFunnel(player, DataService.Funnel.FirstBuilding)
	local unlocked = false
	-- Solo sube de nivel con SU siguiente contrato (ayudar a un amigo no salta niveles)
	if contractIndex == profile.level then
		profile.level = math.min(contractIndex + 1, #Config.Contracts + 1)
		unlocked = true
	end
	notifyChanged(player)
	return unlocked
end

function DataService.AddBlocks(player: Player, count: number)
	local profile = profiles[player]
	if profile then
		profile.blocks += count
		emit(player, "blocks", count)
	DataService.LogFunnel(player, DataService.Funnel.FirstHit)
	end
end

-- Consumibles
function DataService.AddItems(player: Player, id: string, count: number)
	local profile = profiles[player]
	if profile then
		profile.items[id] = (profile.items[id] or 0) + count
		notifyChanged(player)
	end
end

-- Gasta una unidad. Devuelve true si tenía.
function DataService.UseItem(player: Player, id: string): boolean
	local profile = profiles[player]
	if not profile or (profile.items[id] or 0) <= 0 then
		return false
	end
	profile.items[id] -= 1
	emit(player, "item", 1)
	notifyChanged(player)
	return true
end

-- Guarda el combo si es el mejor del jugador. Devuelve true si es un récord nuevo.
function DataService.SetBestCombo(player: Player, count: number): boolean
	local profile = profiles[player]
	if not profile or count <= profile.bestCombo then
		return false
	end
	profile.bestCombo = count
	notifyChanged(player)
	return true
end

-- Avisa de que algo del perfil ha cambiado (para servicios que lo tocan directamente)
function DataService.MarkChanged(player: Player)
	if profiles[player] then
		notifyChanged(player)
	end
end

-- Llama a callback(player, kind, amount) cuando el jugador hace algo:
-- "money", "blocks", "item", "contract", "xp_Fuerza", "xp_Resistencia"...
function DataService.OnEvent(callback)
	table.insert(eventCallbacks, callback)
end

-- Llama a callback(player, profile) cada vez que cambian los datos de un jugador
function DataService.OnChanged(callback)
	table.insert(changedCallbacks, callback)
end

function DataService.Release(player: Player)
	leaving[player.UserId] = true
	DataService.Save(player)
	leaving[player.UserId] = nil
	profiles[player] = nil
	testBackup[player] = nil
	loadFailed[player] = nil
end

function DataService.Start()
	Players.PlayerRemoving:Connect(function(player)
		DataService.Release(player)
	end)

	-- Guardado automático
	task.spawn(function()
		while true do
			task.wait(Config.AutoSaveInterval)
			for player in pairs(profiles) do
				task.spawn(DataService.Save, player)
			end
		end
	end)

	-- Al cerrar el servidor, guarda a todos
	game:BindToClose(function()
		local pending = 0
		for player in pairs(profiles) do
			pending += 1
			task.spawn(function()
				DataService.Save(player)
				pending -= 1
			end)
		end
		local start = os.clock()
		while pending > 0 and os.clock() - start < 25 do
			task.wait(0.1)
		end
	end)
end

return DataService
