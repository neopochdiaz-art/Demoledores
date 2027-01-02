--[[
	QuestService: misiones diarias.
	Cada día (hora UTC) cada jugador tiene 3 misiones sacadas de la lista POOL.
	Al cumplir una, al rato sale otra en su lugar (hasta EXTRA_PER_DAY más al día).
	Se van cumpliendo solas al jugar (DataService.OnEvent) y al completarlas se
	cobra el premio automáticamente. El cliente las ve en el atributo "Quests"
	(texto JSON) y las enseña Quests.client.lua.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local QuestService = {}

local QUESTS_PER_DAY = 3
local EXTRA_PER_DAY = 12 -- misiones de repuesto al día
local REPLACE_AFTER = 90 -- segundos hasta que sale la nueva

-- Lista de misiones posibles.
--   event  = lo que cuenta (ver DataService.OnEvent)
--   goal   = cuánto hace falta (función del nivel del jugador)
--   text   = descripción (%d = la meta)
--   reward = dinero del premio (función del nivel; luego lo multiplican los rebirths)
--   items  = explosivos de regalo (opcional)
local POOL = {
	{
		id = "bloques",
		event = "blocks",
		text = "Rompe %d bloques",
		goal = function(level)
			return 120 + level * 30
		end,
		reward = function(level)
			return 150 * level
		end,
	},
	{
		id = "dinero",
		event = "money",
		text = "Gana %d $",
		goal = function(level)
			return math.floor(400 * level ^ 1.6 / 50) * 50
		end,
		reward = function(level)
			return 120 * level
		end,
	},
	{
		id = "explosivos",
		event = "item",
		text = "Usa %d explosivos",
		goal = function()
			return 3
		end,
		reward = function(level)
			return 100 * level
		end,
		items = { Dinamita = 3 },
	},
	{
		id = "edificios",
		event = "contract",
		text = "Demuele %d edificios",
		goal = function()
			return 2
		end,
		reward = function(level)
			return 250 * level
		end,
		items = { Bola = 1 },
	},
	{
		id = "fuerza",
		event = "xp_Fuerza",
		text = "Entrena la Fuerza: %d XP",
		goal = function(level)
			return 60 + level * 10
		end,
		reward = function(level)
			return 120 * level
		end,
	},
	{
		id = "correr",
		event = "xp_Resistencia",
		text = "Corre %d segundos",
		goal = function()
			return 60
		end,
		reward = function(level)
			return 100 * level
		end,
	},
}

local byId = {}
for _, quest in ipairs(POOL) do
	byId[quest.id] = quest
end

local refreshTools: ((Player) -> ())? = nil

local function today(): number
	return math.floor(os.time() / 86400)
end

-- Una misión con su meta y premio para ese nivel. round = cuántas lleva hoy (sube un poco)
local function makeQuest(id: string, level: number, round: number)
	local quest = byId[id]
	local harder = 1 + round * 0.15
	return { id = id, goal = math.floor(quest.goal(level) * harder), progress = 0, done = false, reward = math.floor(quest.reward(level) * harder) }
end

-- Misiones nuevas para hoy (siempre las mismas para el mismo jugador y día)
local function newQuests(player: Player, level: number)
	local day = today()
	local random = Random.new(day * 7919 + player.UserId % 100000)
	local ids = {}
	for _, quest in ipairs(POOL) do
		table.insert(ids, quest.id)
	end
	-- Quien empieza aún no conoce el gimnasio (su botón sale más tarde): nada de entrenar
	local profile = DataService.Get(player)
	if level < (Config.ButtonLevel.pesa or 1) and profile and profile.rebirths == 0 then
		table.remove(ids, table.find(ids, "fuerza"))
	end
	local list = {}
	for _ = 1, QUESTS_PER_DAY do
		local id = table.remove(ids, random:NextInteger(1, #ids))
		table.insert(list, makeQuest(id, level, 0))
	end
	return { day = day, list = list, extra = 0 }
end

-- Las misiones del jugador, renovadas si ha cambiado el día o están mal guardadas
local function getQuests(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return nil
	end
	local quests = profile.quests
	local valid = type(quests) == "table" and quests.day == today() and type(quests.list) == "table"
	if valid then
		for _, q in ipairs(quests.list) do
			if type(q) ~= "table" or not byId[q.id] or type(q.goal) ~= "number" or type(q.progress) ~= "number" then
				valid = false
			end
		end
	end
	if not valid then
		profile.quests = newQuests(player, profile.level)
	end
	quests = profile.quests
	quests.extra = type(quests.extra) == "number" and quests.extra or 0
	-- Las cumplidas hace rato se cambian por otras que no estén ya en la lista
	local now = os.time()
	for i, q in ipairs(quests.list) do
		if q.done and quests.extra < EXTRA_PER_DAY and now >= (q.doneAt or 0) + REPLACE_AFTER then
			local free = {}
			for _, quest in ipairs(POOL) do
				local used = false
				for _, other in ipairs(quests.list) do
					used = used or other.id == quest.id
				end
				if not used and (quest.id ~= "fuerza" or profile.rebirths > 0 or profile.level >= (Config.ButtonLevel.pesa or 1)) then
					table.insert(free, quest.id)
				end
			end
			if #free > 0 then
				quests.extra += 1
				quests.list[i] = makeQuest(free[math.random(1, #free)], profile.level, quests.extra)
			end
		end
	end
	return quests
end

local function sync(player: Player)
	local quests = getQuests(player)
	if not quests then
		return
	end
	local shown = {}
	for _, q in ipairs(quests.list) do
		local quest = byId[q.id]
		table.insert(shown, {
			text = string.format(quest.text, q.goal),
			next = q.done and quests.extra < EXTRA_PER_DAY and (q.doneAt or 0) + REPLACE_AFTER or nil,
			progress = math.floor(math.min(q.progress, q.goal)),
			goal = q.goal,
			done = q.done,
			reward = q.reward,
		})
	end
	player:SetAttribute("Quests", HttpService:JSONEncode(shown))
	player:SetAttribute("QuestsReset", (quests.day + 1) * 86400)
end

-- El progreso normal se enseña como mucho una vez por segundo: cada golpe suma en dos o
-- tres misiones, y volver a escribir toda la lista cada vez la mandaba por la red sin parar
local queued = {} -- queued[player] = true: ya hay un sync en camino
local function syncSoon(player: Player)
	if queued[player] then
		return
	end
	queued[player] = true
	task.delay(1, function()
		queued[player] = nil
		if player.Parent == Players then
			sync(player)
		end
	end)
end

local function onEvent(player: Player, kind: string, amount: number)
	if player.Parent ~= Players then
		return
	end
	local quests = getQuests(player)
	if not quests then
		return
	end
	local changed, finished = false, false
	for _, q in ipairs(quests.list) do
		local quest = byId[q.id]
		if not q.done and quest.event == kind then
			q.progress += amount
			changed = true
			if q.progress >= q.goal then
				q.done = true
				finished = true
				q.doneAt = os.time()
				-- Premio: dinero (con el multiplicador de rebirths) y explosivos
				local paid = DataService.AddMoney(player, q.reward)
				local text = "📜 ¡Misión cumplida! +" .. Config.FormatMoney(paid) .. " $"
				if quest.items then
					for id, count in pairs(quest.items) do
						DataService.AddItems(player, id, count)
						local cfg = Config.GetTool(id)
						text ..= " · " .. (cfg and (cfg.emoji or "") .. " " .. cfg.name or id) .. " x" .. count
					end
					if refreshTools then
						refreshTools(player)
					end
				end
				Remotes.Notify:FireClient(player, text)
				Remotes.Effects:FireClient(player, "buy")
			end
		end
	end
	if finished then
		sync(player) -- cumplida: que se vea ya
	elseif changed then
		syncSoon(player)
	end
end

function QuestService.Sync(player: Player)
	sync(player)
end

function QuestService.Start(refresh: (Player) -> ())
	refreshTools = refresh
	DataService.OnEvent(onEvent)
	-- Al cambiar el día salen misiones nuevas
	task.spawn(function()
		while true do
			task.wait(10)
			for _, player in ipairs(Players:GetPlayers()) do
				sync(player)
			end
		end
	end)
end

return QuestService
