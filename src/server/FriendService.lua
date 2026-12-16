--[[
	FriendService: el BONUS DE AMIGOS. Cada amigo de Roblox que esté en tu mismo
	servidor te da más dinero (Config.Friends). Los dos salís ganando.

	El cliente (Hud.client.lua) lee el atributo "Amigos" del jugador: cuántos hay.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local FriendService = {}

local friends = {} -- friends[player] = { [otro jugador] = true }
local onChanged: (Player) -> () = function() end

-- Pregunta a Roblox si son amigos. A veces falla: lo intenta 3 veces.
local function areFriends(a: Player, b: Player): boolean
	for try = 1, 3 do
		local ok, result = pcall(a.IsFriendsWithAsync, a, b.UserId)
		if ok then
			return result
		end
		task.wait(try * 2)
	end
	return false
end

local function update(player: Player)
	local count = 0
	for _ in pairs(friends[player]) do
		count += 1
	end
	DataService.SetFriendBonus(player, Config.FriendBonus(count))
	player:SetAttribute("Amigos", count)
	onChanged(player)
end

function FriendService.Add(player: Player)
	local others = {}
	for other in pairs(friends) do
		table.insert(others, other)
	end
	friends[player] = {}
	update(player)
	for _, other in ipairs(others) do
		task.spawn(function()
			-- Mientras Roblox contesta, cualquiera de los dos se puede haber ido
			if areFriends(player, other) and friends[player] and friends[other] then
				friends[player][other] = true
				friends[other][player] = true
				for me, friend in pairs({ [player] = other, [other] = player }) do
					update(me)
					local bonus = math.floor(Config.FriendBonus(me:GetAttribute("Amigos")) * 100 + 0.5)
					Remotes.Notify:FireClient(me, "👥 ¡Juegas con " .. friend.DisplayName .. "! Ganas +" .. bonus .. " % de dinero")
				end
			end
		end)
	end
end

function FriendService.Remove(player: Player)
	local mine = friends[player]
	friends[player] = nil
	for friend in pairs(mine or {}) do
		if friends[friend] then
			friends[friend][player] = nil
			update(friend)
		end
	end
end

-- changed(player) se llama cuando cambia el bonus de un jugador
function FriendService.Start(changed: (Player) -> ())
	onChanged = changed
	Players.PlayerAdded:Connect(FriendService.Add)
	Players.PlayerRemoving:Connect(FriendService.Remove)
	for _, player in ipairs(Players:GetPlayers()) do
		FriendService.Add(player)
	end
end

return FriendService
