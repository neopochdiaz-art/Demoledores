--[[
	WorkerService: los OBREROS que contratas (la lista está en Config.Workers).
	Se quedan en tu obra y la golpean solos, estés donde estés. Y si te desconectas,
	al volver cobras una parte de lo que habrían ganado (Config.Offline).
	Además, cada uno te da un sueldo fijo cada pocos segundos (income en Config.Workers).

	El servidor decide a qué bloque va cada obrero y hace el daño. Los avatares los
	mueve cada jugador en su pantalla (Workers.client.lua) con dos cosas:
	- Atributo "Workers" del jugador: niveles de sus obreros ("1,1,3"), lo pone Main
	- Remotes.Effects "worker": userId, puesto, dónde se pone, bloque, ¿golpea ya?,
	  centro del edificio y medidas del camino que lo rodea
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local BuildingService = require(script.Parent.BuildingService)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local W = Config.WorkerRules

local WorkerService = {}

-- crews[player][puesto] = { part, stand, readyAt, ... }: el bloque que está picando cada obrero
local crews = {}

-- Contrata un obrero en un hueco libre (si está lleno, hay que despedir a uno antes).
-- Se pueden repetir rangos; cada copia cuesta más (Config.WorkerPrice).
-- Devuelve: éxito, mensaje para el jugador.
function WorkerService.Hire(player: Player, id): (boolean, string)
	local profile = DataService.Get(player)
	local tier, cfg
	for i, worker in ipairs(Config.Workers) do
		if worker.id == id then
			tier, cfg = i, worker
		end
	end
	if not cfg or not profile then
		return false, "Obrero no encontrado"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or (root.Position - Config.Shop.Position).Magnitude > 45 then
		return false, "Ve a la tienda para contratar"
	end
	if profile.rebirths < (cfg.rebirths or 0) then
		return false, "🔒 Necesitas " .. cfg.rebirths .. " rebirth" .. (cfg.rebirths == 1 and "" or "s") .. " para contratarlo"
	end
	local max = Config.MaxWorkers(player)
	if #profile.workers >= max then
		return false, "Tu equipo está lleno: despide a uno para hacer sitio"
	end
	local price = Config.WorkerPrice(tier, profile.workers)
	if not DataService.SpendMoney(player, price) then
		return false, "Te faltan " .. Config.FormatMoney(price - profile.money) .. " $ para contratarlo"
	end
	table.insert(profile.workers, tier)
	crews[player] = nil
	DataService.MarkChanged(player)
	return true, "👷 ¡" .. cfg.name .. " se une a tu equipo!"
end

-- Despide al obrero de ese hueco. No se devuelve dinero.
function WorkerService.Fire(player: Player, slot): (boolean, string)
	local profile = DataService.Get(player)
	if not profile or type(slot) ~= "number" or not profile.workers[slot] then
		return false, "Ese obrero no está en tu equipo"
	end
	local cfg = Config.Workers[profile.workers[slot]]
	table.remove(profile.workers, slot)
	crews[player] = nil
	DataService.MarkChanged(player)
	return true, "👋 Has despedido a " .. cfg.name
end

-- Daño del mejor mazo que tiene el jugador
local function bestHammer(player: Player): number
	local profile = DataService.Get(player)
	local best = 0
	for _, hammer in ipairs(Config.Hammers) do
		if profile and profile.tools[hammer.id] then
			best = math.max(best, hammer.damage)
		end
	end
	return best
end

-- Un paso de un obrero: busca bloque, va hasta él y golpea cada cierto tiempo
local function step(player: Player, crew, slot: number, tier: number, from: Vector3, now: number)
	local cfg = Config.Workers[tier]
	local job = crew[slot]
	if not job or not BuildingService.IsWorkerTarget(player, job.part) then
		local taken, stands = {}, {}
		for other, otherJob in pairs(crew) do
			if other ~= slot then
				taken[otherJob.part] = true
				table.insert(stands, otherJob.stand)
			end
		end
		local start = job and job.stand or from
		local found = BuildingService.FindWorkerTarget(player, start, taken, stands)
		if not found then
			crew[slot] = nil
			return
		end
		-- Tarda en llegar andando hasta el bloque
		found.readyAt = now + found.length / W.Speed + 0.3
		crew[slot] = found
		Remotes.Effects:FireAllClients("worker", player.UserId, slot, found.stand, found.part.Position, false, found.center, found.ring)
		return
	end
	if now < job.readyAt then
		return
	end
	job.readyAt = now + cfg.cooldown
	Remotes.Effects:FireAllClients("worker", player.UserId, slot, job.stand, job.part.Position, true, job.center, job.ring)
	-- El daño llega cuando baja el mazo
	task.delay(W.SwingDelay, function()
		local strength = DataService.GetStatLevel(player, "Fuerza")
		local damage = (cfg.damage + cfg.share * bestHammer(player)) * Config.StrengthMultiplier(strength)
		local money = BuildingService.WorkerHit(player, job.part, damage)
		if money > 0 then
			-- Sin combo ni XP de Fuerza: eso se gana golpeando tú
			DataService.AddMoney(player, money)
		end
	end)
end

local function update(player: Player, now: number)
	local profile = DataService.Get(player)
	local entrance = BuildingService.GetPlotEntrance(player)
	if not profile or #profile.workers == 0 or not entrance then
		crews[player] = nil
		return
	end
	local crew = crews[player]
	if not crew then
		crew = {}
		crews[player] = crew
	end
	for slot = 1, math.min(#profile.workers, Config.MaxWorkers(player)) do
		step(player, crew, slot, profile.workers[slot], entrance.Position * Vector3.new(1, 0, 1), now)
	end
end

-- Sueldo fijo de todo el equipo, cada WorkerRules.PayEvery segundos
local function teamIncome(player: Player, profile): number
	local total = 0
	for slot = 1, math.min(#profile.workers, Config.MaxWorkers(player)) do
		total += Config.Workers[profile.workers[slot]].income
	end
	return total
end

-- Dinero por segundo que sacan los obreros de un jugador en su contrato de ahora
-- (sin los multiplicadores de dinero)
local function moneyPerSecond(player: Player, profile): number
	local contract = Config.ContractFor(profile.level, profile.rebirths)
	local health = Config.Offline.BlockHealth * (contract.toughness or 1)
	local strength = Config.StrengthMultiplier(DataService.GetStatLevel(player, "Fuerza"))
	local hammer = bestHammer(player)
	local total = 0
	for slot = 1, math.min(#profile.workers, Config.MaxWorkers(player)) do
		local cfg = Config.Workers[profile.workers[slot]]
		local hits = math.ceil(health / ((cfg.damage + cfg.share * hammer) * strength))
		total += (contract.blockMoney or 1) / (hits * cfg.cooldown + Config.Offline.WalkSeconds)
	end
	return total + teamIncome(player, profile) / W.PayEvery
end

-- Al entrar: apunta lo que han ganado los obreros mientras no estabas. Lo enseña y lo
-- cobra Offline.client.lua. Si no se cobra, se guarda para la próxima vez.
function WorkerService.Welcome(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local away = profile.lastSeen > 0 and os.time() - profile.lastSeen or 0
	if #profile.workers > 0 and away >= Config.Offline.MinSeconds then
		local seconds = math.min(away, Config.Offline.MaxSeconds)
		local money = seconds * moneyPerSecond(player, profile) * Config.Offline.Share * DataService.GetMoneyMultiplier(player)
		profile.offline += math.floor(money)
		profile.offlineSeconds += seconds
	end
	profile.lastSeen = os.time()
	player:SetAttribute("OfflineSegundos", profile.offlineSeconds)
	player:SetAttribute("OfflineDinero", profile.offline)
end

function WorkerService.Start()
	local claim = Instance.new("RemoteFunction")
	claim.Name = "ClaimOffline"
	claim.OnServerInvoke = function(player)
		local profile = DataService.Get(player)
		local amount = profile and profile.offline or 0
		if amount <= 0 then
			return 0
		end
		profile.offline, profile.offlineSeconds = 0, 0
		player:SetAttribute("OfflineDinero", 0)
		return DataService.AddMoney(player, amount, true)
	end
	claim.Parent = Remotes

	local remote = Instance.new("RemoteFunction")
	remote.Name = "HireWorker"
	remote.OnServerInvoke = function(player, id)
		local ok, message = WorkerService.Hire(player, id)
		Remotes.Notify:FireClient(player, message)
		Remotes.Effects:FireClient(player, ok and "buy" or "nobuy")
		return ok
	end
	remote.Parent = Remotes
	local fire = Instance.new("RemoteFunction")
	fire.Name = "FireWorker"
	fire.OnServerInvoke = function(player, slot)
		local ok, message = WorkerService.Fire(player, slot)
		Remotes.Notify:FireClient(player, message)
		return ok
	end
	fire.Parent = Remotes

	Players.PlayerRemoving:Connect(function(player)
		crews[player] = nil
	end)
	-- Día de paga
	task.spawn(function()
		while true do
			task.wait(W.PayEvery)
			for _, player in ipairs(Players:GetPlayers()) do
				local profile = DataService.Get(player)
				local income = profile and teamIncome(player, profile) or 0
				if income > 0 then
					DataService.AddMoney(player, income)
					Remotes.Effects:FireClient(player, "workerpay", income * DataService.GetMoneyMultiplier(player))
				end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.2)
			local now = os.clock()
			for _, player in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(update, player, now)
				if not ok then
					warn("[Demoledores] Error con los obreros de", player.Name, err)
				end
			end
		end
	end)
end

return WorkerService
