--[[
	RewardService: el regalo diario y los códigos.
	- Regalo diario: se puede recoger una vez al día (hora UTC). Si entras días
	  seguidos, el regalo es mayor (Config.Daily). Si fallas un día, vuelves al 1.
	- Códigos: Config.Codes. Cada jugador puede canjear cada código una vez.
	El cliente ve si el regalo está listo con los atributos DailyReady y DailyStreak.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local RewardService = {}

local refreshTools: ((Player) -> ())? = nil

local function today(): number
	return math.floor(os.time() / 86400)
end

-- Da dinero y objetos de un premio. Devuelve el texto de lo que ha ganado.
local function give(player: Player, prize, moneyScale: number): string
	local parts = {}
	if prize.money then
		local added = DataService.AddMoney(player, math.floor(prize.money * moneyScale))
		table.insert(parts, "+" .. Config.FormatMoney(added) .. " $")
	end
	if prize.items then
		for id, count in pairs(prize.items) do
			local cfg = Config.GetTool(id)
			if cfg then
				DataService.AddItems(player, id, count)
				table.insert(parts, "+" .. count .. " " .. cfg.name)
			end
		end
		if refreshTools then
			refreshTools(player)
		end
	end
	return table.concat(parts, " · ")
end

-- Pone los atributos que ve la interfaz
function RewardService.Sync(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local day = today()
	local streak = profile.dailyStreak
	if profile.dailyDay < day - 1 then
		streak = 0 -- ha fallado algún día: la racha se reinicia al recogerlo
	end
	player:SetAttribute("DailyReady", profile.dailyDay < day)
	player:SetAttribute("DailyStreak", streak)
	-- Segundos hasta el próximo regalo (para la cuenta atrás)
	player:SetAttribute("DailyNext", (day + 1) * 86400)
end

local function claimDaily(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return false, "Cargando tus datos..."
	end
	local day = today()
	if profile.dailyDay >= day then
		return false, "Ya has recogido el regalo de hoy. ¡Vuelve mañana!"
	end
	if profile.dailyDay == day - 1 then
		profile.dailyStreak += 1
	else
		profile.dailyStreak = 1
	end
	profile.dailyDay = day
	local prize = Config.Daily[math.min(profile.dailyStreak, #Config.Daily)]
	-- El dinero crece con tu nivel para que siga mereciendo la pena
	local text = give(player, prize, profile.level)
	DataService.MarkChanged(player)
	RewardService.Sync(player)
	Remotes.Effects:FireClient(player, "buy")
	local message = "🎁 Regalo del día " .. profile.dailyStreak .. ": " .. text
	Remotes.Notify:FireClient(player, message)
	task.spawn(DataService.Save, player)
	return true, message
end

local lastCode = {}
local function redeemCode(player: Player, code)
	if type(code) ~= "string" or #code > 30 then
		return false, "Código no válido"
	end
	local now = os.clock()
	if lastCode[player] and now - lastCode[player] < 1 then
		return false, "Espera un momento"
	end
	lastCode[player] = now
	local profile = DataService.Get(player)
	if not profile then
		return false, "Cargando tus datos..."
	end
	code = string.upper((code:gsub("%s", "")))
	local prize = Config.Codes[code]
	if not prize then
		return false, "❌ Ese código no existe"
	end
	if profile.codes[code] then
		return false, "Ya has usado ese código"
	end
	profile.codes[code] = true
	local text = give(player, prize, 1)
	DataService.MarkChanged(player)
	Remotes.Effects:FireClient(player, "buy")
	local message = "🎟️ ¡Código canjeado! " .. text
	Remotes.Notify:FireClient(player, message)
	return true, message
end

function RewardService.Start(refresh: (Player) -> ())
	refreshTools = refresh
	Remotes.ClaimDaily.OnServerInvoke = claimDaily
	Remotes.RedeemCode.OnServerInvoke = redeemCode
	Players.PlayerRemoving:Connect(function(player)
		lastCode[player] = nil
	end)
	-- A medianoche (UTC) el regalo vuelve a estar listo
	task.spawn(function()
		while true do
			task.wait(60)
			for _, player in ipairs(Players:GetPlayers()) do
				RewardService.Sync(player)
			end
		end
	end)
end

return RewardService
