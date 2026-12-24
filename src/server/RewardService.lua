--[[
	RewardService: el regalo diario, los regalos por jugar y los códigos.
	- Regalo diario: se puede recoger una vez al día (hora UTC). Si entras días
	  seguidos, el regalo es mayor (Config.Daily, ciclo de 7 días que mejora cada semana).
	  Si fallas un día, vuelves al 1. Al entrar te avisa si lo tienes sin recoger.
	- Regalos por jugar: Config.PlayGifts. Cuentan los minutos jugados hoy, aunque salgas
	  y vuelvas a entrar (atributos RegalosInicio y RegalosCobrados).
	- Códigos: Config.Codes. Cada jugador puede canjear cada código una vez.
	El cliente ve si el regalo está listo con los atributos DailyReady y DailyStreak.
]]

local MarketplaceService = game:GetService("MarketplaceService")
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
				table.insert(parts, (cfg.emoji or "") .. " " .. cfg.name .. " x" .. count)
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

-- Qué trae el regalo de mañana (si mantienes la racha), con iconos y cantidades
local function tomorrowText(player: Player, profile): string
	local prize, bonus = Config.DailyPrize(profile.dailyStreak + 1)
	local contract = Config.Contracts[math.clamp(profile.level, 1, #Config.Contracts)]
	local parts = { "💰 " .. Config.FormatMoney(math.floor(prize.share * contract.reward * bonus * DataService.GetMoneyMultiplier(player) + 0.5)) .. " $" }
	for id, count in pairs(prize.items or {}) do
		local cfg = Config.GetTool(id)
		if cfg then
			table.insert(parts, (cfg.emoji or "") .. " " .. cfg.name .. " x" .. math.floor(count * bonus + 0.5))
		end
	end
	if prize.eggs then
		table.insert(parts, "🥚 Huevos x" .. math.floor(prize.eggs * bonus + 0.5))
	end
	if prize.luck then
		table.insert(parts, "🍀 " .. math.floor(prize.luck * bonus) .. " min de suerte")
	end
	return table.concat(parts, " · ")
end

local tomorrowAnnounced = setmetatable({}, { __mode = "k" })
local announced = setmetatable({}, { __mode = "k" })

-- Pone los atributos que ve la interfaz
local announceHammer: (Player) -> ()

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
	-- Racha de gimnasio (GymService la sube): repeticiones de hoy, días seguidos y si hoy ya está
	if profile.gymRepsDay ~= day then
		profile.gymRepsDay, profile.gymReps = day, 0
	end
	player:SetAttribute("GymReps", profile.gymReps)
	player:SetAttribute("GymStreak", profile.gymDay >= day - 1 and profile.gymStreak or 0)
	player:SetAttribute("GymDone", profile.gymDay == day)
	-- Al entrar, si tiene el regalo diario sin recoger, se lo recordamos
	if profile.dailyDay < day and not announced[player] then
		announced[player] = true
		task.delay(8, function()
			while player.Parent and not Config.ButtonOpen(player, "regalo") do
				task.wait(5) -- quien empieza aún no tiene el botón REGALOS: se le dice cuando sale
			end
			if player.Parent and player:GetAttribute("DailyReady") then
				Remotes.Notify:FireClient(player, "🎁 ¡Tu regalo diario te espera! Día " .. streak + 1 .. " de tu racha → REGALOS")
			end
		end)
	end
	local claimed = {}
	for index in pairs(profile.gifts) do
		table.insert(claimed, index)
	end
	player:SetAttribute("RegalosCobrados", table.concat(claimed, ","))
	player:SetAttribute("PackInicio", profile.codes["#Inicio"] == true) -- ya ha comprado el pack de inicio
	player:SetAttribute("OfertaVista", profile.codes["#OfertaVista"] == true)
	-- A los 10 minutos de jugar, si ya ha cogido el de hoy, un aviso (una vez) de lo que trae mañana
	if not tomorrowAnnounced[player] then
		tomorrowAnnounced[player] = true
		task.spawn(announceHammer, player)
		task.delay(600, function()
			local now = DataService.Get(player)
			if player.Parent and now and now.dailyDay >= today() then
				Remotes.Notify:FireClient(player, "📅 Mañana te espera: " .. tomorrowText(player, now) .. " · ¡no pierdas la racha!")
			end
		end)
	end
end

-- El huevo de regalo: "power" veces mejor que el que te tocaría por tu contrato
local function giftEgg(profile, power: number?)
	local contract = Config.Contracts[math.clamp(profile.level, 1, #Config.Contracts)]
	return Pets.GiftEgg(contract.reward * (power or 1))
end
RewardService.GiftEgg = giftEgg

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
	local prize, bonus = Config.DailyPrize(profile.dailyStreak)
	-- El dinero va según lo que paga tu contrato, para que siga mereciendo la pena
	local contract = Config.Contracts[math.clamp(profile.level, 1, #Config.Contracts)]
	local items = {}
	for id, count in pairs(prize.items or {}) do
		items[id] = math.floor(count * bonus + 0.5)
	end
	local text = give(player, { money = prize.share * contract.reward * bonus, items = items }, 1)
	if prize.eggs then
		local egg = giftEgg(profile, prize.eggPower)
		local count = math.floor(prize.eggs * bonus + 0.5)
		PetService.GiveEggs(player, egg.id, count)
		text ..= " · +" .. count .. " " .. egg.name
	end
	if prize.luck then
		PetService.GiveLuck(player, prize.luck * 60 * bonus)
		text ..= " · 🍀 " .. math.floor(prize.luck * bonus) .. " min de suerte"
	end
	DataService.MarkChanged(player)
	RewardService.Sync(player)
	Remotes.Effects:FireClient(player, "buy")
	local message = "🎁 Regalo del día " .. profile.dailyStreak .. ": " .. text
	Remotes.Notify:FireClient(player, message)
	Remotes.Notify:FireClient(player, "📅 Mañana te espera: " .. tomorrowText(player, profile))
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
	-- El mazo por jugar: solo la primera vez. Si es mejor que el que lleva, se lo pone
	local hammer = gift.hammer and not profile.tools[gift.hammer] and Config.GetTool(gift.hammer)
	local text = give(player, { money = not hammer and gift.share and gift.share * contract.reward, items = gift.items }, 1)
	if hammer then
		local carried = profile.hammer and profile.tools[profile.hammer] and Config.GetTool(profile.hammer)
		if carried and carried.damage < hammer.damage then
			profile.hammer = hammer.id -- (sin ninguno elegido ya se lleva solo el mejor)
		end
		DataService.GiveTool(player, hammer.id)
		if refreshTools then
			refreshTools(player)
		end
		text = "🔨 " .. hammer.name
	end
	if gift.eggs then
		local egg = Pets.GiftEgg(contract.reward)
		PetService.GiveEggs(player, egg.id, gift.eggs)
		text = (text ~= "" and text .. " · " or "") .. "🥚 " .. egg.name .. " x" .. gift.eggs
	end
	if gift.luck then
		PetService.GiveLuck(player, gift.luck * 60)
		text ..= " · 🍀 " .. gift.luck .. " min de suerte"
	end
	DataService.MarkChanged(player)
	RewardService.Sync(player)
	Remotes.Effects:FireClient(player, "buy")
	Remotes.Notify:FireClient(player, "🎁 ¡Regalo! " .. text)
	return true
end

-- Anima a quedarse hasta el mazo gratis: un aviso al principio, otro cuando falta poco y otro
-- cuando ya está. Quien ya lo tiene no ve ninguno.
function announceHammer(player: Player)
	local index, gift
	for i, item in ipairs(Config.PlayGifts) do
		if item.hammer then
			index, gift = i, item
		end
	end
	local hammer = gift and Config.GetTool(gift.hammer)
	local told = 0
	while hammer and player.Parent do
		task.wait(5)
		local profile = DataService.Get(player)
		if profile and profile.tools[hammer.id] then
			return
		elseif profile and Config.ButtonOpen(player, "regalo") then
			local left = gift.minutes * 60 - playedSeconds(player, profile)
			if left <= 0 and not profile.gifts[index] then
				Remotes.Notify:FireClient(player, "🎁 ¡Tu " .. hammer.name .. " GRATIS ya está! Cógelo en REGALOS")
				return
			elseif left <= 120 and left > 0 and told < 2 then
				told = 2
				Remotes.Notify:FireClient(player, "⏰ ¡Solo 2 minutos más y el " .. hammer.name .. " es tuyo!")
			elseif left > 120 and told < 1 then
				told = 1
				Remotes.Notify:FireClient(player, "⏰ Juega " .. gift.minutes .. " minutos y llévate GRATIS el " .. hammer.name)
			end
		end
	end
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

--[[
	Compras con Robux de productos (Config.DevProducts). Roblox llama a ProcessReceipt hasta que
	devolvemos PurchaseGranted, así que:
	- cada compra se apunta (profile.codes["#compra:<id>"]) para no darla dos veces;
	- solo se da por buena cuando se ha guardado; si no, Roblox lo volverá a intentar.
]]
-- Premios al azar de pago (huevos, suerte): donde la ley no los deja comprar
-- (PolicyService), ni se ofrecen ni se dan. Si falla la consulta, mejor no ofrecerlos.
local PolicyService = game:GetService("PolicyService")
local noRandom: { [Player]: boolean } = {}
local function checkPolicy(player: Player)
	local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	local restricted = not ok or info.ArePaidRandomItemsRestricted == true
	noRandom[player] = restricted or nil
	player:SetAttribute("SinAzar", restricted or nil)
end

local function processReceipt(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local profile = player and DataService.Get(player)
	if not profile then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- se da cuando vuelva a entrar
	end
	local mark = "#compra:" .. tostring(receipt.PurchaseId)
	if profile.codes[mark] then
		-- Ya se dio: solo falta que quede guardado
		return DataService.Save(player) and Enum.ProductPurchaseDecision.PurchaseGranted or Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local product = nil
	for _, entry in ipairs(Config.DevProducts) do
		if entry.id ~= 0 and entry.id == receipt.ProductId then
			product = entry
		end
	end
	if not product then
		warn("[Demoledores] Producto desconocido", receipt.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local contract = Config.Contracts[math.clamp(profile.level, 1, #Config.Contracts)]
	local text = ""
	if product.money then
		-- Cantidad fija, igual para todos: sin multiplicadores (exact = true)
		text = "+" .. Config.FormatMoney(DataService.AddMoney(player, product.money, true)) .. " $"
	end
	if product.random and noRandom[player] then
		-- No debería pasar (no se le ofrece): en vez del premio al azar, dinero
		text = product.money and text or give(player, { money = 15 * contract.reward }, 1)
	elseif product.eggs then
		local egg = giftEgg(profile, product.eggPower)
		PetService.GiveEggs(player, egg.id, product.eggs)
		text ..= (text ~= "" and " · " or "") .. "+" .. product.eggs .. " " .. egg.name
	end
	if product.luck and not (product.random and noRandom[player]) then
		PetService.GiveLuck(player, product.luck * 60)
		text ..= (text ~= "" and " · " or "") .. "🍀 " .. product.luck .. " min de suerte"
	end
	profile.codes[mark] = true
	if product.once then
		profile.codes["#" .. product.key] = true
	end
	DataService.MarkChanged(player)
	if not DataService.Save(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	RewardService.Sync(player)
	Remotes.Effects:FireClient(player, "buy")
	Remotes.Notify:FireClient(player, product.icon .. " ¡Gracias! " .. product.name .. ": " .. text)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function RewardService.Start(refresh: (Player) -> ())
	for _, product in ipairs(Config.DevProducts) do
		if product.id ~= 0 then
			MarketplaceService.ProcessReceipt = processReceipt
			break
		end
	end
	refreshTools = refresh
	Players.PlayerAdded:Connect(checkPolicy)
	Players.PlayerRemoving:Connect(function(player)
		noRandom[player] = nil
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(checkPolicy, player)
	end
	Remotes.ClaimDaily.OnServerInvoke = claimDaily
	Remotes.RedeemCode.OnServerInvoke = redeemCode
	local claim = Instance.new("RemoteFunction")
	claim.Name = "ClaimGift"
	claim.OnServerInvoke = claimGift
	claim.Parent = Remotes
	-- La oferta de bienvenida se enseña una sola vez por cuenta
	local offerSeen = Instance.new("RemoteEvent")
	offerSeen.Name = "OfertaVista"
	offerSeen.OnServerEvent:Connect(function(player: Player)
		local profile = DataService.Get(player)
		if profile and not profile.codes["#OfertaVista"] then
			profile.codes["#OfertaVista"] = true
			player:SetAttribute("OfertaVista", true)
			DataService.MarkChanged(player)
		end
	end)
	offerSeen.Parent = Remotes
	Players.PlayerRemoving:Connect(function(player)
		lastCode[player] = nil
		announced[player] = nil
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
