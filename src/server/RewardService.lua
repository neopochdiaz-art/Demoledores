--[[
	RewardService: el regalo diario, los regalos por jugar y los códigos.
	- Regalo diario: se puede recoger una vez al día (hora UTC). Si entras días
	  seguidos, el regalo es mayor (Config.Daily). Si fallas un día, vuelves al 1.
	- Regalos por jugar: Config.PlayGifts. Cuentan los minutos jugados hoy, aunque salgas
	  y vuelvas a entrar (atributos RegalosInicio y RegalosCobrados).
	- Códigos: Config.Codes. Cada jugador puede canjear cada código una vez.
	El cliente ve si el regalo está listo con los atributos DailyReady y DailyStreak.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pets = require(ReplicatedStorage.Shared.Pets)
local DataService = require(script.Parent.DataService)
local PetService = require(script.Parent.PetService)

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

-- Minutos jugados hoy. start = momento en que habría empezado a jugar si no hubiera salido
local playStart = setmetatable({}, { __mode = "k" })
local function playedSeconds(player: Player, profile): number
	local now = workspace:GetServerTimeNow()
	if profile.giftDay ~= today() then
		profile.giftDay, profile.giftSeconds, profile.gifts = today(), 0, {}
		playStart[player] = now
	end
	playStart[player] = playStart[player] or now - profile.giftSeconds
	profile.giftSeconds = math.floor(now - playStart[player])
	return profile.giftSeconds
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
	playedSeconds(player, profile)
	player:SetAttribute("RegalosInicio", playStart[player])
	local claimed = {}
	for index in pairs(profile.gifts) do
		table.insert(claimed, index)
	end
	player:SetAttribute("RegalosCobrados", table.concat(claimed, ","))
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

local function claimGift(player: Player, index)
	local profile = DataService.Get(player)
	local gift = type(index) == "number" and Config.PlayGifts[index]
	if not profile or not gift then
		return false
	end
	if playedSeconds(player, profile) < gift.minutes * 60 or profile.gifts[index] then
		return false
	end
	profile.gifts[index] = true
	local contract = Config.Contracts[math.clamp(profile.level, 1, #Config.Contracts)]
	local text = give(player, { money = gift.share and gift.share * contract.reward, items = gift.items }, 1)
	if gift.eggs then
		local egg = Pets.GiftEgg(contract.reward)
		PetService.GiveEggs(player, egg.id, gift.eggs)
		text = "+" .. gift.eggs .. " " .. egg.name
	end
	if gift.luck then
		PetService.GiveLuck(player, gift.luck * 60)
	end
	DataService.MarkChanged(player)
	RewardService.Sync(player)
	Remotes.Effects:FireClient(player, "buy")
	Remotes.Notify:FireClient(player, "🎁 ¡Regalo! " .. text)
	return true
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
	local claim = Instance.new("RemoteFunction")
	claim.Name = "ClaimGift"
	claim.OnServerInvoke = claimGift
	claim.Parent = Remotes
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
