--[[
	AchievementService: los LOGROS (la lista está en Config.Achievements).
	Cada logro se cobra una sola vez y queda guardado en el perfil.
	El cliente (Achievements.client.lua) lee los atributos del jugador:
	- Logro_<stat>: cuánto lleva de cada cosa
	- Logros: ids conseguidos, separados por comas
	Si el logro tiene número en Config.Badges, también da esa insignia de Roblox.
]]

local BadgeService = game:GetService("BadgeService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local AchievementService = {}

local ready = {} -- ready[player] = true cuando ya ha cargado del todo

local badges = {} -- badges[player][logro] = true: insignia ya pedida desde que entró

-- Da la insignia si aún no la tiene. A veces Roblox falla: lo intenta 3 veces.
local function giveBadge(player: Player, badge: number)
	local message
	for try = 1, 3 do
		local ok, result = pcall(function()
			return BadgeService:UserHasBadgeAsync(player.UserId, badge) or BadgeService:AwardBadgeAsync(player.UserId, badge)
		end)
		if ok then
			return
		end
		message = result
		task.wait(try * 2)
		if player.Parent ~= Players then
			return -- la recibirá la próxima vez que entre
		end
	end
	warn("[Demoledores] No se pudo dar la insignia", badge, message)
end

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
			local badge = Config.Badges[achievement.id] or 0
			if badge ~= 0 and not badges[player][achievement.id] then
				badges[player][achievement.id] = true
				task.spawn(giveBadge, player, badge)
			end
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
	badges[player] = badges[player] or {}
	sync(player)
end

function AchievementService.Start()
	DataService.OnChanged(sync)
	Players.PlayerRemoving:Connect(function(player)
		ready[player] = nil
		badges[player] = nil
	end)
end

return AchievementService