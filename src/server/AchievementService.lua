--[[
	AchievementService: los LOGROS (la lista está en Config.Achievements).
	Cada logro se cobra una sola vez y queda guardado en el perfil.
	El cliente (Achievements.client.lua) lee los atributos del jugador:
	- Logro_<stat>: cuánto lleva de cada cosa
	- Logros: ids conseguidos, separados por comas
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local AchievementService = {}

local ready = {} -- ready[player] = true cuando ya ha cargado del todo

-- Lo que lleva el jugador de cada cosa que cuenta para los logros
local function values(profile)
	local hammers = 0
	for _ in pairs(profile.tools) do
		hammers += 1
	end
	return {
		bloques = profile.blocks,
		edificios = profile.contracts,
		dinero = profile.earned,
		mazos = hammers,
		rebirths = profile.rebirths,
		obreros = #profile.workers,
		fuerza = profile.stats.Fuerza.level,
	}
end

local function sync(player: Player)
	local profile = DataService.Get(player)
	if not profile or not ready[player] or player.Parent ~= Players then
		return
	end
	local now = values(profile)
	local won = {}
	for _, achievement in ipairs(Config.Achievements) do
		if not profile.achievements[achievement.id] and now[achievement.stat] >= achievement.goal then
			-- Se apunta antes de pagar: cobrar cambia el perfil y vuelve a llamar aquí
			profile.achievements[achievement.id] = true
			table.insert(won, achievement)
		end
	end
	for stat, value in pairs(now) do
		player:SetAttribute("Logro_" .. stat, value)
	end
	local done = {}
	for _, achievement in ipairs(Config.Achievements) do
		if profile.achievements[achievement.id] then
			table.insert(done, achievement.id)
		end
	end
	player:SetAttribute("Logros", table.concat(done, ","))
	for _, achievement in ipairs(won) do
		local paid = DataService.AddMoney(player, achievement.reward)
		Remotes.Effects:FireClient(player, "achievement", achievement.name, paid)
	end
end

function AchievementService.Sync(player: Player)
	ready[player] = true
	sync(player)
end

function AchievementService.Start()
	DataService.OnChanged(sync)
	Players.PlayerRemoving:Connect(function(player)
		ready[player] = nil
	end)
end

return AchievementService