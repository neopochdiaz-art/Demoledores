--[[
	WorkerService: los OBREROS que contratas (la lista está en Config.Workers).
	Van contigo y, cuando estás en tu obra, la golpean solos.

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

-- Contrata un obrero. Con el equipo lleno, el nuevo ocupa el sitio del más flojo.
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
	local slot = #profile.workers + 1
	local max = Config.MaxWorkers(player)
	if slot > max then
		slot = 1
		for i = 2, max do
			if profile.workers[i] < profile.workers[slot] then
				slot = i
			end
		end
		if profile.workers[slot] >= tier then
			return false, "Tu equipo está lleno y nadie es más flojo que este"
		end
	end
	if not DataService.SpendMoney(player, cfg.price) then
		return false, "Te faltan " .. Config.FormatMoney(cfg.price - profile.money) .. " $ para contratarlo"
	end
	profile.workers[slot] = tier
	crews[player] = nil
	DataService.MarkChanged(player)
	return true, "👷 ¡" .. cfg.name .. " se une a tu equipo!"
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
		local damage = (cfg.damage + cfg.share * bestHammer(player)) * (1 + (strength - 1) * Config.Stats.DamagePerStrength)
		local money = BuildingService.WorkerHit(player, job.part, damage)
		if money > 0 then
			-- Sin combo ni XP de Fuerza: eso se gana golpeando tú
			DataService.AddMoney(player, money)
		end
	end)
end

local function update(player: Player, now: number)
	local profile = DataService.Get(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local center = player:GetAttribute("PlotCenter")
	if not profile or #profile.workers == 0 or not root or not center then
		crews[player] = nil
		return
	end
	local offset = (root.Position - center) * Vector3.new(1, 0, 1)
	if offset.Magnitude > W.WorkDistance then
		crews[player] = nil -- lejos de la obra: van detrás de ti
		return
	end
	local crew = crews[player]
	if not crew then
		crew = {}
		crews[player] = crew
	end
	for slot = 1, math.min(#profile.workers, Config.MaxWorkers(player)) do
		step(player, crew, slot, profile.workers[slot], root.Position * Vector3.new(1, 0, 1), now)
	end
end

function WorkerService.Start()
	local remote = Instance.new("RemoteFunction")
	remote.Name = "HireWorker"
	remote.OnServerInvoke = function(player, id)
		local ok, message = WorkerService.Hire(player, id)
		Remotes.Notify:FireClient(player, message)
		Remotes.Effects:FireClient(player, ok and "buy" or "nobuy")
		return ok
	end
	remote.Parent = Remotes

	Players.PlayerRemoving:Connect(function(player)
		crews[player] = nil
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
