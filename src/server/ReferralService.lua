--[[
	ReferralService: PREMIO POR INVITAR. Si alguien entra en el juego por primera vez
	gracias a tu invitación (Player:GetJoinData().ReferredByPlayerId), cuando lleve unos
	minutos jugando de verdad, los dos ganáis huevos especiales (Config.Referral).

	- El invitado cobra una sola vez por cuenta (profile.codes["#Referido"]).
	- No vale invitarse a uno mismo, y quien invita tiene un tope de premios.
	- Quien invita puede no estar conectado o estar en otro servidor: su premio se apunta
	  en un almacén aparte (DataStore "Referidos") como pendiente, con UpdateAsync para no
	  perderlo ni darlo dos veces, y se le da cuando está en el juego.
	- Nada de esto se da en el modo pruebas.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pets = require(ReplicatedStorage.Shared.Pets)
local DataService = require(script.Parent.DataService)
local PetService = require(script.Parent.PetService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local R = Config.Referral

local ReferralService = {}

local okStore, store = pcall(DataStoreService.GetDataStore, DataStoreService, "Referidos")
if not okStore then
	store = nil
end

local function waitProfile(player: Player)
	for _ = 1, 60 do
		local profile = DataService.Get(player)
		if profile or not player.Parent then
			return profile
		end
		task.wait(1)
	end
	return nil
end

-- Huevos especiales: mejores que los de tu contrato (siempre el mismo premio, sin azar al comprar)
local function giveEggs(player: Player, profile, count: number): string
	local contract = Config.Contracts[math.clamp(profile.level, 1, #Config.Contracts)]
	local egg = Pets.GiftEgg(contract.reward * R.EggPower)
	PetService.GiveEggs(player, egg.id, count)
	DataService.MarkChanged(player)
	return "🥚 " .. egg.name .. " x" .. count
end

-- Da a quien invitó los premios que tenga apuntados
local function claimPending(player: Player)
	local profile = DataService.Get(player)
	if not store or not profile or DataService.InTest(player) then
		return
	end
	local claimed = 0
	local ok = pcall(function()
		store:UpdateAsync("u" .. player.UserId, function(old)
			claimed = 0
			if type(old) ~= "table" or (old.pending or 0) <= 0 then
				return nil -- nada que cambiar
			end
			claimed = old.pending
			old.pending = 0
			return old
		end)
	end)
	if ok and claimed > 0 and player.Parent then
		local text = giveEggs(player, profile, claimed * R.Eggs)
		Remotes.Notify:FireClient(player, "👥 ¡Tu invitación ha funcionado! Premio: " .. text)
		Remotes.Effects:FireClient(player, "buy")
	end
end

-- Apunta un premio para quien invitó (esté donde esté), con su tope
local function record(referrerId: number)
	if not store then
		return
	end
	pcall(function()
		store:UpdateAsync("u" .. referrerId, function(old)
			old = type(old) == "table" and old or { pending = 0, given = 0 }
			if (old.given or 0) >= R.MaxRewards then
				return nil
			end
			old.given = (old.given or 0) + 1
			old.pending = (old.pending or 0) + 1
			return old
		end)
	end)
	local here = Players:GetPlayerByUserId(referrerId)
	if here then
		claimPending(here)
	end
end

local function joined(player: Player)
	local profile = waitProfile(player)
	if not profile then
		return
	end
	claimPending(player)
	local ok, data = pcall(player.GetJoinData, player)
	local referrerId = ok and type(data) == "table" and tonumber(data.ReferredByPlayerId) or 0
	if referrerId <= 0 or referrerId == player.UserId or not DataService.IsNew(player) or profile.codes["#Referido"] then
		return
	end
	-- Tiene que jugar de verdad unos minutos (y haber ganado algo) antes de cobrar
	task.wait(R.Minutes * 60)
	profile = DataService.Get(player)
	if not player.Parent or not profile or profile.codes["#Referido"] or profile.earned <= 0 or DataService.InTest(player) then
		return
	end
	profile.codes["#Referido"] = true
	local text = giveEggs(player, profile, R.Eggs)
	local okName, name = pcall(Players.GetNameFromUserIdAsync, Players, referrerId)
	Remotes.Notify:FireClient(player, "👥 ¡Has venido invitado" .. (okName and " por " .. name or "") .. "! Premio: " .. text)
	Remotes.Effects:FireClient(player, "buy")
	task.spawn(DataService.Save, player)
	record(referrerId)
end

function ReferralService.Start()
	Players.PlayerAdded:Connect(function(player)
		task.spawn(joined, player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(joined, player)
	end
	-- Por si le invitan mientras juega en otro servidor
	task.spawn(function()
		while true do
			task.wait(300)
			for _, player in ipairs(Players:GetPlayers()) do
				task.spawn(claimPending, player)
			end
		end
	end)
end

return ReferralService
