--[[
	StatService: correr con stamina y el rebirth.

	- El jugador pide correr (Shift o el botón del móvil) con Remotes.Sprint.
	  El servidor decide la velocidad y gasta la stamina, así nadie hace trampas.
	- Correr entrena la Resistencia: más stamina y se recarga antes.
	- La stamina se le enseña al jugador con los atributos Stamina y MaxStamina.
	- Remotes.Rebirth: hace el rebirth si cumple los requisitos.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local StatService = {}

-- state[player] = { stamina, wants, exhausted, lastSprint, sprintTime }
local state = {}

local function maxStamina(player: Player): number
	local level = DataService.GetStatLevel(player, "Resistencia")
	return Config.Sprint.BaseStamina + (level - 1) * Config.Stats.StaminaPerLevel
end

-- Recarga de la stamina por segundo (la Resistencia la acelera)
local function regen(player: Player): number
	return Config.Sprint.Regen * (1 + (DataService.GetStatLevel(player, "Resistencia") - 1) * Config.Stats.RegenPerLevel)
end

local function getState(player: Player)
	local s = state[player]
	if not s then
		s = { stamina = maxStamina(player), wants = false, exhausted = false, lastSprint = 0, sprintTime = 0 }
		state[player] = s
	end
	return s
end

local function trainSprint(player: Player)
	local level = DataService.AddXp(player, "Resistencia", Config.Stats.XpPerSprintSecond)
	if level then
		Remotes.Effects:FireClient(player, "statup", "Resistencia", level)
	end
end

local function step(dt: number)
	local S = Config.Sprint
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 and DataService.Get(player) then
			local s = getState(player)
			local top = maxStamina(player)
			local moving = humanoid.MoveDirection.Magnitude > 0.1
			if s.exhausted and s.stamina >= S.MinToRestart then
				s.exhausted = false
			end
			local training = player:GetAttribute("Puesto") ~= nil -- en un puesto del gimnasio, quieto
			local sprinting = s.wants and moving and not s.exhausted and s.stamina > 0 and not training
			if sprinting then
				s.stamina = math.max(0, s.stamina - S.Drain * dt)
				s.lastSprint = now
				s.sprintTime += dt
				if s.sprintTime >= 1 then
					s.sprintTime -= 1
					trainSprint(player)
				end
				if s.stamina <= 0 then
					s.exhausted = true
				end
			elseif now - s.lastSprint >= S.RegenDelay then
				s.stamina = math.min(top, s.stamina + regen(player) * dt)
			end
			local speed = if training then 0 elseif sprinting then S.SprintSpeed else S.WalkSpeed
			if humanoid.WalkSpeed ~= speed then
				humanoid.WalkSpeed = speed
			end
			local shown = math.floor(s.stamina)
			if player:GetAttribute("Stamina") ~= shown then
				player:SetAttribute("Stamina", shown)
			end
			if player:GetAttribute("MaxStamina") ~= top then
				player:SetAttribute("MaxStamina", top)
			end
			if player:GetAttribute("Sprinting") ~= sprinting then
				player:SetAttribute("Sprinting", sprinting)
			end
		end
	end
end

local lastRebirth = {}
local function onRebirth(player: Player)
	local now = os.clock()
	if lastRebirth[player] and now - lastRebirth[player] < 2 then
		return false, "Espera un momento"
	end
	lastRebirth[player] = now
	local can, reason = DataService.CanRebirth(player)
	if not can then
		return false, reason
	end
	if not DataService.Rebirth(player) then
		return false, "No se ha podido hacer el rebirth"
	end
	local profile = DataService.Get(player)
	local text = "🔁 ¡Rebirth " .. profile.rebirths .. "! Ahora ganas x" .. Config.MoneyMultiplier(profile.rebirths) .. " de dinero"
	Remotes.Notify:FireClient(player, text)
	Remotes.Effects:FireClient(player, "rebirth", profile.rebirths)
	return true, text
end

-- Al cambiar el nivel (rebirth), el servidor tiene que construirle otra obra:
-- eso lo hace quien llame a OnRebirth
local rebirthCallbacks = {}
function StatService.OnRebirth(callback)
	table.insert(rebirthCallbacks, callback)
end

function StatService.Start()
	Remotes.Sprint.OnServerEvent:Connect(function(player, wants)
		if type(wants) == "boolean" then
			getState(player).wants = wants
		end
	end)
	Remotes.Rebirth.OnServerInvoke = function(player)
		local ok, message = onRebirth(player)
		if ok then
			for _, callback in ipairs(rebirthCallbacks) do
				task.spawn(callback, player)
			end
		end
		return ok, message
	end
	Players.PlayerRemoving:Connect(function(player)
		state[player] = nil
		lastRebirth[player] = nil
	end)
	-- 10 veces por segundo es suficiente y gasta poco
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.1 then
			step(acc)
			acc = 0
		end
	end)
end

return StatService
