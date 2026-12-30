--[[
	FriendService: el BONUS DE AMIGOS. Cada amigo de Roblox que esté en tu mismo
	servidor te da más dinero (Config.Friends). Los dos salís ganando.

	El cliente (Hud.client.lua) lee el atributo "Amigos" del jugador: cuántos hay.

	ROMPER CON AMIGOS (equipos): mantén pulsado sobre otro jugador para invitarle a tu
	obra. Si acepta (Crew.client.lua), va a tu edificio y los dos lo golpeáis. Cada uno
	cobra lo que rompe, y al acabar el contrato el ayudante cobra su parte según los
	bloques que ha roto (BuildingService). Sin golpear no se cobra nada.
	Atributos: "AyudandoA" (nombre del dueño) en el ayudante; "Equipo" (ayudantes) en el dueño.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local BuildingService = require(script.Parent.BuildingService)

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

-- EQUIPOS --------------------------------------------------------------------
local crewRemote = Remotes:FindFirstChild("Crew") or Instance.new("RemoteEvent")
crewRemote.Name = "Crew"
crewRemote.Parent = Remotes
local invites = {} -- invites[invitado][dueño] = os.clock() de la invitación
local lastInvite = {} -- lastInvite[dueño] = os.clock(), para no hacer spam

local function refreshCrew(owner: Player)
	local count = 0
	for _, helper in ipairs(Players:GetPlayers()) do
		if BuildingService.HelpingWho(helper) == owner then
			count += 1
		end
	end
	owner:SetAttribute("Equipo", count > 0 and count or nil)
end

function FriendService.LeaveCrew(player: Player, leaving: boolean?)
	local owner = BuildingService.HelpingWho(player)
	if not owner then
		return
	end
	BuildingService.SetHelping(player, nil)
	player:SetAttribute("AyudandoA", nil)
	BuildingService.SendProgressTo(player) -- vuelve a ver la barra de su edificio
	refreshCrew(owner)
	if owner.Parent == Players then
		Remotes.Notify:FireClient(owner, "👋 " .. player.DisplayName .. (leaving and " se ha ido del juego" or " ha vuelto a su obra"))
	end
end

local function invite(owner: Player, guest: Player)
	local now = os.clock()
	if guest == owner or (lastInvite[owner] and now - lastInvite[owner] < 4) then
		return
	end
	if BuildingService.HelpingWho(owner) then
		Remotes.Notify:FireClient(owner, "Primero vuelve a tu obra para invitar a alguien")
		return
	end
	if BuildingService.HelpingWho(guest) == owner then
		return
	end
	-- En el modo pruebas no hay equipos: lo de probar no puede dar dinero de verdad a nadie
	if owner:GetAttribute("ModoPruebas") or guest:GetAttribute("ModoPruebas") then
		Remotes.Notify:FireClient(owner, "🧪 En el modo pruebas no se puede jugar en equipo")
		return
	end
	if (owner:GetAttribute("Equipo") or 0) >= Config.Crew.MaxHelpers then
		Remotes.Notify:FireClient(owner, "Tu equipo ya está lleno")
		return
	end
	lastInvite[owner] = now
	invites[guest] = invites[guest] or {}
	invites[guest][owner] = now
	crewRemote:FireClient(guest, "invite", owner)
	Remotes.Notify:FireClient(owner, "📨 Invitación enviada a " .. guest.DisplayName)
end

local function accept(guest: Player, owner)
	local sent = invites[guest] and typeof(owner) == "Instance" and invites[guest][owner]
	if not sent or os.clock() - sent > Config.Crew.InviteSeconds or owner.Parent ~= Players then
		return
	end
	invites[guest][owner] = nil
	if (owner:GetAttribute("Equipo") or 0) >= Config.Crew.MaxHelpers or BuildingService.HelpingWho(owner) then
		return
	end
	if owner:GetAttribute("ModoPruebas") or guest:GetAttribute("ModoPruebas") then
		return
	end
	local entrance = BuildingService.GetPlotEntrance(owner)
	if not entrance then
		return
	end
	FriendService.LeaveCrew(guest)
	BuildingService.SetHelping(guest, owner)
	guest:SetAttribute("AyudandoA", owner.DisplayName)
	refreshCrew(owner)
	if guest.Character then
		guest.Character:PivotTo(entrance * CFrame.new(3, 0, 0))
	end
	local bonus = math.floor(Config.Crew.Bonus * 100 + 0.5)
	Remotes.Notify:FireClient(guest, "🤝 ¡Ayudas a " .. owner.DisplayName .. "! Cobras lo que rompes +" .. bonus .. " %")
	Remotes.Notify:FireClient(owner, "🤝 ¡" .. guest.DisplayName .. " te ayuda! Los dos ganáis +" .. bonus .. " %")
end

-- Cada personaje lleva un aviso para invitarle (el suyo propio lo esconde Crew.client.lua)
local function addPrompt(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Invitar"
	prompt.ActionText = "Invitar a mi obra"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.Parent = root
	prompt.Triggered:Connect(function(by: Player)
		invite(by, player)
	end)
end

-- changed(player) se llama cuando cambia el bonus de un jugador
function FriendService.Start(changed: (Player) -> ())
	onChanged = changed
	local function joined(player: Player)
		FriendService.Add(player)
		player.CharacterAdded:Connect(function(character)
			addPrompt(player, character)
		end)
		if player.Character then
			task.spawn(addPrompt, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(joined)
	Players.PlayerRemoving:Connect(function(player)
		FriendService.Remove(player)
		FriendService.LeaveCrew(player, true)
		invites[player] = nil
		lastInvite[player] = nil
		for _, sent in pairs(invites) do
			sent[player] = nil -- las que él mandó ya no valen
		end
		for _, helper in ipairs(Players:GetPlayers()) do
			if BuildingService.HelpingWho(helper) == player then
				FriendService.LeaveCrew(helper)
				Remotes.Notify:FireClient(helper, "Tu amigo se ha ido: vuelve a tu obra")
			end
		end
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		joined(player)
	end
	-- Quien entra en el modo pruebas deja su equipo y manda a casa a sus ayudantes
	function FriendService.SplitCrew(player: Player)
		FriendService.LeaveCrew(player)
		for _, helper in ipairs(Players:GetPlayers()) do
			if BuildingService.HelpingWho(helper) == player then
				FriendService.LeaveCrew(helper)
				Remotes.Notify:FireClient(helper, "🧪 " .. player.DisplayName .. " está probando cosas: vuelve a tu obra")
			end
		end
	end
	crewRemote.OnServerEvent:Connect(function(player: Player, action, owner)
		if action == "accept" then
			accept(player, owner)
		elseif action == "leave" then
			FriendService.LeaveCrew(player)
		end
	end)
end

return FriendService
