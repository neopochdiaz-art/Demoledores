--[[
	TestService: el MODO PRUEBAS, solo para el creador del juego (y en Studio).
	Sirve para probarlo todo sin jugar horas: dinero, rebirths, mazos, huevos...

	Al entrar se guarda una copia de su partida (DataService.BeginTest) y, mientras
	dura, solo se guarda esa copia. Al salir, o si se desconecta, vuelve su partida
	de antes tal cual: nada de lo que pruebe se queda.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Pets = require(ReplicatedStorage.Shared.Pets)
local DataService = require(script.Parent.DataService)
local BuildingService = require(script.Parent.BuildingService)
local ToolService = require(script.Parent.ToolService)
local PetService = require(script.Parent.PetService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local TestService = {}

local function allowed(player: Player): boolean
	return RunService:IsStudio() or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId)
end

-- Obra nueva (después de cambiar de contrato o de rebirths)
local function replot(player: Player)
	BuildingService.ReleasePlot(player)
	BuildingService.AssignPlot(player)
	BuildingService.SendProgressTo(player)
end

local rareTurn = 0

local actions = {}

function actions.money(player, profile, times)
	local contract = Config.ContractFor(profile.level, profile.rebirths)
	local amount = math.max(100, (contract.reward or 100)) * (tonumber(times) or 10)
	DataService.AddMoney(player, amount, true)
	return "💰 +" .. Config.FormatMoney(amount) .. " $"
end

function actions.fuerza(player)
	local start = DataService.GetStatLevel(player, "Fuerza")
	local xp = 50
	for _ = 1, 60 do
		DataService.AddXp(player, "Fuerza", xp)
		if DataService.GetStatLevel(player, "Fuerza") >= start + 5 then
			break
		end
		xp *= 1.5
	end
	return "💪 Fuerza " .. DataService.GetStatLevel(player, "Fuerza")
end

function actions.rebirth(player, profile)
	profile.rebirths += 1
	DataService.MarkChanged(player)
	replot(player)
	ToolService.RefreshTools(player)
	return "🔄 Rebirths: " .. profile.rebirths
end

function actions.contract(player, profile, step)
	profile.level = math.clamp(profile.level + (tonumber(step) or 1), 1, #Config.Contracts)
	DataService.MarkChanged(player)
	replot(player)
	return "🏗️ Contrato " .. profile.level .. ": " .. Config.ContractFor(profile.level, profile.rebirths).name
end

function actions.hammers(player, profile)
	for _, hammer in ipairs(Config.Hammers) do
		profile.tools[hammer.id] = true
	end
	DataService.MarkChanged(player)
	ToolService.RefreshTools(player)
	return "🔨 Tienes todos los mazos"
end

function actions.eggs(player)
	for _, egg in ipairs(Pets.Eggs) do
		PetService.GiveEggs(player, egg.id, 10)
	end
	return "🥚 +10 huevos de cada tipo"
end

function actions.pets(player, profile)
	profile.pets = profile.pets or {}
	local given = {}
	for _, pet in ipairs(Pets.List) do
		if not given[pet.rarity] then
			given[pet.rarity] = true
			profile.petUid += 1
			table.insert(profile.pets, { uid = profile.petUid, id = pet.id })
			profile.petsFound[pet.id] = true
		end
	end
	PetService.Sync(player)
	DataService.MarkChanged(player)
	return "🐾 Una mascota de cada rareza"
end

function actions.workers(player, profile)
	local list = {}
	for tier = #Config.Workers, 1, -1 do
		if #list < Config.MaxWorkers(player) then
			table.insert(list, tier)
		end
	end
	profile.workers = list
	DataService.MarkChanged(player)
	return "👷 Equipo lleno de los mejores obreros"
end

function actions.gym(player, profile)
	profile.gymStreak = Config.GymStreak.MaxDays
	profile.gymDay = math.floor(os.time() / 86400)
	DataService.MarkChanged(player)
	return "🏋️ Racha del gimnasio: " .. profile.gymStreak .. " días"
end

function actions.rare(player, profile)
	local R = Config.RareBuildings
	rareTurn = rareTurn % #R.List + 1
	-- Solo para este jugador: ya no se toca Config (eso cambiaba el servidor entero)
	player:SetAttribute("PruebaRaro", rareTurn)
	local ok, err = pcall(replot, player) -- el edificio nuevo se lo lleva (y lo borra)
	if not ok then
		warn("[Demoledores] Modo pruebas:", err)
	end
	return R.List[rareTurn].icon .. " Edificio raro: " .. R.List[rareTurn].name
end

-- La hora dorada y la de la suerte son de TODO el servidor: con más gente jugando
-- (por ejemplo, tu hermano) no se tocan, para no cambiarle su partida.
local function alone(): boolean
	return #Players:GetPlayers() <= 1
end

function actions.golden()
	if not alone() then
		return "⚠️ Con más jugadores en el servidor no se puede: es para todos"
	end
	workspace:SetAttribute("PruebaDorada", workspace:GetServerTimeNow() + 300)
	return "🌟 Hora dorada 5 minutos"
end

function actions.lucky()
	if not alone() then
		return "⚠️ Con más jugadores en el servidor no se puede: es para todos"
	end
	workspace:SetAttribute("PruebaSuerte", workspace:GetServerTimeNow() + 300)
	return "🍀 Hora de la suerte 5 minutos"
end

function actions.pass(player, _, key)
	local pass
	for _, p in ipairs(Config.GamePasses) do
		if p.key == key then
			pass = p
		end
	end
	if not pass then
		return nil
	end
	local owned = {}
	local had = false
	for k in string.gmatch(player:GetAttribute("Pases") or "", "[^,]+") do
		if k == key then
			had = true
		else
			table.insert(owned, k)
		end
	end
	if not had then
		table.insert(owned, key)
	end
	player:SetAttribute("Pases", table.concat(owned, ","))
	DataService.MarkChanged(player)
	BuildingService.SendProgressTo(player)
	ToolService.RefreshTools(player)
	return pass.icon .. " Pase " .. pass.name .. (had and ": NO" or ": SÍ")
end

local function exitTest(player: Player)
	if not DataService.EndTest(player) then
		return
	end
	player:SetAttribute("Pases", player:GetAttribute("PasesAntes") or "")
	player:SetAttribute("PasesAntes", nil)
	player:SetAttribute("ModoPruebas", nil)
	workspace:SetAttribute("PruebaDorada", nil)
	workspace:SetAttribute("PruebaSuerte", nil)
	replot(player)
	PetService.Sync(player)
	ToolService.RefreshTools(player)
	player:LoadCharacter()
end

function TestService.Start()
	Players.PlayerAdded:Connect(function(player)
		if allowed(player) then
			player:SetAttribute("PuedeProbar", true)
		end
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		if allowed(player) then
			player:SetAttribute("PuedeProbar", true)
		end
	end

	local remote = Instance.new("RemoteFunction")
	remote.Name = "Pruebas"
	remote.OnServerInvoke = function(player: Player, action, arg)
		if not allowed(player) or type(action) ~= "string" then
			return false
		end
		local profile = DataService.Get(player)
		if not profile then
			return false
		end
		if action == "start" then
			if DataService.BeginTest(player) then
				local FriendService = require(script.Parent.FriendService)
				if FriendService.SplitCrew then
					FriendService.SplitCrew(player)
				end
				player:SetAttribute("PasesAntes", player:GetAttribute("Pases") or "")
				player:SetAttribute("ModoPruebas", true)
			end
			return true
		elseif action == "exit" then
			exitTest(player)
			Remotes.Notify:FireClient(player, "✅ Has salido del modo pruebas: tu partida está como antes")
			return true
		end
		local run = actions[action]
		if not run or not DataService.InTest(player) then
			return false
		end
		local ok, message = pcall(run, player, profile, arg)
		if not ok then
			warn("[Demoledores] Modo pruebas:", message)
			message = "⚠️ No ha funcionado"
		end
		if message then
			Remotes.Notify:FireClient(player, message)
		end
		return ok
	end
	remote.Parent = Remotes
end

return TestService
