--[[
	QuestService: misiones diarias.
	Cada día (hora UTC) cada jugador tiene 3 misiones sacadas de la lista POOL.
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
		text = "Gana %d XP de Fuerza (pesa o rompiendo)",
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
		text = "Esprinta %d segundos",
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

-- Misiones nuevas para hoy (siempre las mismas para el mismo jugador y día)
local function newQuests(player: Player, level: number)
	local day = today()
	local random = Random.new(day * 7919 + player.UserId % 100000)
	local ids = {}
	for _, quest in ipairs(POOL) do
		table.insert(ids, quest.id)
	end
	local list = {}
	for _ = 1, QUESTS_PER_DAY do
		local id = table.remove(ids, random:NextInteger(1, #ids))
		local quest = byId[id]
		table.insert(list, { id = id, goal = quest.goal(level), progress = 0, done = false, reward = quest.reward(level) })
	end
	return { day = day, list = list }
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
	return profile.quests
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
			progress = math.floor(math.min(q.progress, q.goal)),
			goal = q.goal,
			done = q.done,
			reward = q.reward,
		})
	end
	player:SetAttribute("Quests", HttpService:JSONEncode(shown))
	player:SetAttribute("QuestsReset", (quests.day + 1) * 86400)
end

local function onEvent(player: Player, kind: string, amount: number)
	if player.Parent ~= Players then
		return
	end
	local quests = getQuests(player)
	if not quests then
		return
	end
	local changed = false
	for _, q in ipairs(quests.list) do
		local quest = byId[q.id]
		if not q.done and quest.event == kind then
			q.progress += amount
			changed = true
			if q.progress >= q.goal then
				q.done = true
				-- Premio: dinero (con el multiplicador de rebirths) y explosivos
				local paid = DataService.AddMoney(player, q.reward)
				local text = "📜 ¡Misión cumplida! +" .. Config.FormatMoney(paid) .. " $"
				if quest.items then
					for id, count in pairs(quest.items) do
						DataService.AddItems(player, id, count)
						text ..= " · +" .. count .. " " .. id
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
	if changed then
		sync(player)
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
			task.wait(60)
			for _, player in ipairs(Players:GetPlayers()) do
				sync(player)
			end
		end
	end)
end

return QuestService
