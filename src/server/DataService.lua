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

local DataService = {}

-- profiles[player] = { money = number, tools = { [toolId] = true }, contracts = number }
local profiles = {}
-- Jugadores cuyos datos no se pudieron cargar: no guardamos para no borrar sus datos reales
local loadFailed = {}

local changedCallbacks = {}

local store = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[Demoledores] DataStore no disponible, no se guardará el progreso:", result)
	end
end

local function keyFor(player: Player): string
	return "jugador_" .. player.UserId
end

local function defaultProfile()
	local tools = {}
	for _, tool in ipairs(Config.Tools) do
		if tool.price == 0 then
			tools[tool.id] = true
		end
	end
	return { money = Config.StartingMoney, tools = tools, contracts = 0, bestCombo = 0 }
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
	if type(saved.bestCombo) == "number" then
		profile.bestCombo = saved.bestCombo
	end
	if type(saved.tools) == "table" then
		for _, id in ipairs(saved.tools) do
			if Config.GetTool(id) then
				profile.tools[id] = true
			end
		end
	end
	return profile
end

local function toSaved(profile)
	local toolList = {}
	for id in pairs(profile.tools) do
		table.insert(toolList, id)
	end
	return { money = profile.money, tools = toolList, contracts = profile.contracts, bestCombo = profile.bestCombo }
end

local function notifyChanged(player)
	for _, callback in ipairs(changedCallbacks) do
		task.spawn(callback, player, profiles[player])
	end
end

function DataService.Load(player: Player)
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
	return profiles[player]
end

function DataService.Save(player: Player)
	local profile = profiles[player]
	if not store or not profile or loadFailed[player] then
		return
	end
	local data = toSaved(profile)
	local ok, err = withRetries(function()
		store:UpdateAsync(keyFor(player), function()
			return data
		end)
	end)
	if not ok then
		warn("[Demoledores] No se pudieron guardar los datos de", player.Name, err)
	end
end

function DataService.Get(player: Player)
	return profiles[player]
end

function DataService.AddMoney(player: Player, amount: number)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.money = math.max(0, profile.money + amount)
	notifyChanged(player)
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

function DataService.AddContract(player: Player)
	local profile = profiles[player]
	if profile then
		profile.contracts += 1
		notifyChanged(player)
	end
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

-- Llama a callback(player, profile) cada vez que cambian los datos de un jugador
function DataService.OnChanged(callback)
	table.insert(changedCallbacks, callback)
end

function DataService.Release(player: Player)
	DataService.Save(player)
	profiles[player] = nil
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
