--[[
	Progress (cliente): stamina para correr, estadísticas, rebirth, regalo diario,
	códigos y ajustes.
	- Barra de stamina encima de la mochila.
	- Correr: mantén Shift (o pulsa el botón 🏃 en el móvil).
	- Iconos REBIRTH, STATS, REGALO, CÓDIGOS y AJUSTES de la cuadrícula (Ui.menuTile).
	El servidor decide todo (src/server/StatService.lua); aquí solo se enseña.
]]

local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))
local Pets = require(Shared:WaitForChild("Pets"))
local PetModels = require(Shared:WaitForChild("PetModels"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local LEFT = Enum.TextXAlignment.Left
local GREEN_TEXT = Color3.fromRGB(150, 255, 130)
local ROW = Color3.fromRGB(88, 98, 184)

local gui = Ui.new("ScreenGui", nil, { Name = "DemoledoresProgreso", DisplayOrder = 1, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
Ui.fit(gui)
gui.Parent = player:WaitForChild("PlayerGui")

------------------------------------------------------------------
-- Stamina: encima de la mochila de Roblox, en el centro
------------------------------------------------------------------

local stamina = Ui.bar(gui, Ui.Colors.green, { Size = UDim2.fromOffset(250, 22), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 12, 1, -112) }) -- encima de la barra de herramientas (Hotbar)
Ui.icon(stamina.frame, "rayo", { Size = UDim2.fromOffset(42, 42), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, -2, 0.5, 0), ZIndex = 4 }, true)

local function refreshStamina()
	local now = player:GetAttribute("Stamina") or 100
	local max = player:GetAttribute("MaxStamina") or 100
	local ratio = math.clamp(now / math.max(1, max), 0, 1)
	stamina.set(ratio, math.floor(now) .. " / " .. max, ratio < 0.2 and Ui.Colors.red or Ui.Colors.green)
	-- Llena y sin correr: no hace falta verla
	stamina.frame.Visible = ratio < 1 or player:GetAttribute("Sprinting") == true
end
player:GetAttributeChangedSignal("Stamina"):Connect(refreshStamina)
player:GetAttributeChangedSignal("MaxStamina"):Connect(refreshStamina)
player:GetAttributeChangedSignal("Sprinting"):Connect(refreshStamina)
refreshStamina()
------------------------------------------------------------------
-- Correr: Shift en el teclado, botón en el móvil
------------------------------------------------------------------

local wantsSprint = false
local function setSprint(on: boolean)
	if on ~= wantsSprint then
		wantsSprint = on
		Remotes.Sprint:FireServer(on)
	end
end

UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		setSprint(true)
	elseif input.KeyCode == Enum.KeyCode.ButtonL3 then
		setSprint(not wantsSprint)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		setSprint(false)
	end
end)

-- En móvil: un botón al lado del de saltar que se queda encendido
ContextActionService:BindAction("Correr", function(_, state)
	if state == Enum.UserInputState.Begin then
		setSprint(not wantsSprint)
	end
	return Enum.ContextActionResult.Sink
end, true)
ContextActionService:SetTitle("Correr", "🏃")
-- Roblox coloca el botón a su manera al crearlo, encima del de saltar: se corrige luego
task.spawn(function()
	for _ = 1, 10 do
		ContextActionService:SetPosition("Correr", UDim2.new(1, -165, 1, -95))
		task.wait(1)
	end
end)
-- Con el mando, L3 lo enciende y apaga; al parar de moverte se apaga solo
task.spawn(function()
	while true do
		task.wait(0.5)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if wantsSprint and humanoid and humanoid.MoveDirection.Magnitude < 0.1 and not UserInputService.KeyboardEnabled then
			setSprint(false)
		end
	end
end)
player.CharacterAdded:Connect(function()
	setSprint(false)
end)

------------------------------------------------------------------
-- Estadísticas
------------------------------------------------------------------

local STAT_ICONS = { Fuerza = { "pesa", Ui.Colors.red }, Resistencia = { "corazon", Ui.Colors.pink } }

local statsWindow = Ui.window({
	id = "stats",
	gui = "DemoledoresStats",
	size = Vector2.new(640, 160 + #Config.Stats.Order * 118),
	title = "ESTADÍSTICAS",
	icon = "pesa",
	color = Ui.Colors.red,
})
local statRows = {}
for i, name in ipairs(Config.Stats.Order) do
	local row = Ui.panel(statsWindow.body, ROW, 14, { Size = UDim2.new(1, -24, 0, 106), Position = UDim2.fromOffset(12, 10 + (i - 1) * 116) })
	Ui.outline(row, 3)
	Ui.icon(row, STAT_ICONS[name][1], { Size = UDim2.fromOffset(84, 84), Position = UDim2.fromOffset(12, 11) }, true)
	statRows[name] = {
		-- (el título acaba antes de la mitad: así no pisa el texto del efecto)
		title = Ui.text(row, "", { Size = UDim2.new(0.5, -118, 0, 28), Position = UDim2.fromOffset(112, 8), Font = Ui.TITLE, TextXAlignment = LEFT }),
		effect = Ui.text(row, "", { Size = UDim2.new(0.5, -20, 0, 24), Position = UDim2.new(0.5, 0, 0, 10), TextColor3 = GREEN_TEXT, TextXAlignment = Enum.TextXAlignment.Right }),
		bar = Ui.bar(row, STAT_ICONS[name][2], { Size = UDim2.new(1, -134, 0, 26), Position = UDim2.fromOffset(114, 42) }),
	}
	Ui.text(row, "Cómo entrenar: " .. Config.Stats.Info[name].how, { Size = UDim2.new(1, -134, 0, 18), Position = UDim2.fromOffset(114, 78), TextXAlignment = LEFT, TextColor3 = Color3.fromRGB(214, 220, 255) })
end

local function refreshStats()
	local S = Config.Stats
	for name, row in pairs(statRows) do
		local level = player:GetAttribute("Stat_" .. name) or 1
		local xp = player:GetAttribute("StatXp_" .. name) or 0
		local need = Config.XpToNext(level)
		local maxed = level >= S.MaxLevel
		row.title.Text = string.upper(name) .. " · NIVEL " .. level
		row.bar.set(maxed and 1 or xp / need, maxed and "MÁX" or math.floor(xp) .. " / " .. need .. " XP")
		if name == "Fuerza" then
			row.effect.Text = "Daño x" .. (math.floor(Config.StrengthMultiplier(level) * 10 + 0.5) / 10)
		else
			row.effect.Text = "Estamina " .. (Config.Sprint.BaseStamina + (level - 1) * S.StaminaPerLevel) .. " · recarga +" .. math.floor((level - 1) * S.RegenPerLevel * 100 + 0.5) .. " %"
		end
	end
end
-- Abajo: recordatorio y el viaje al gimnasio
Ui.text(statsWindow.body, "💪 La Fuerza solo sube en el GIMNASIO", { Size = UDim2.new(0.5, -30, 0, 26), Position = UDim2.new(0, 20, 1, -58), TextXAlignment = LEFT, TextColor3 = Ui.Colors.yellow })
Ui.button(statsWindow.body, "IR AL GIMNASIO", Ui.Colors.red, { Size = UDim2.new(0.5, -30, 0, 56), Position = UDim2.new(0.5, 10, 1, -70) }, function()
	statsWindow.close()
	Remotes.Teleport:FireServer("gym")
end)
statsWindow.onOpen = refreshStats
player.AttributeChanged:Connect(function(name)
	if statsWindow.gui.Enabled and string.sub(name, 1, 4) == "Stat" then
		refreshStats()
	end
end)
Ui.menuTile(3, "pesa", "STATS", Ui.Colors.red, statsWindow.toggle)

------------------------------------------------------------------
-- Rebirth
------------------------------------------------------------------

local rebirthWindow = Ui.window({
	id = "rebirth",
	gui = "DemoledoresRebirth",
	size = Vector2.new(660, 540),
	title = "REBIRTH",
	icon = "rebirth",
	color = Ui.Colors.blue,
})
local body = rebirthWindow.body
-- Arriba, en grande: lo que ganas ahora → lo que ganarás
local nowText = Ui.text(body, "", { Size = UDim2.new(0.5, -60, 0, 66), Position = UDim2.fromOffset(10, 10), Font = Ui.TITLE })
local arrow = Ui.text(body, "→", { Size = UDim2.fromOffset(70, 60), Position = UDim2.new(0.5, -35, 0, 12), Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow })
local afterText = Ui.text(body, "", { Size = UDim2.new(0.5, -60, 0, 76), Position = UDim2.new(0.5, 50, 0, 4), Font = Ui.TITLE, TextColor3 = GREEN_TEXT })
for _, big in ipairs({ nowText, arrow, afterText }) do
	big:FindFirstChildOfClass("UIStroke").Thickness = 4
end
Ui.text(body, "de dinero para siempre", { Size = UDim2.new(1, -40, 0, 22), Position = UDim2.fromOffset(20, 80), TextColor3 = Ui.Colors.yellow })

local benefits = {}
for i, icon in ipairs({ "rayo", "mazo", "casco", "mascota" }) do
	local card = Ui.panel(body, ROW, 12, { Size = UDim2.new(0.5, -18, 0, 58), Position = UDim2.new((i - 1) % 2 * 0.5, 12 - (i - 1) % 2 * 6, 0, 112 + math.floor((i - 1) / 2) * 66) })
	Ui.outline(card, 3)
	Ui.icon(card, icon, { Size = UDim2.fromOffset(48, 48), Position = UDim2.fromOffset(6, 5) })
	benefits[i] = Ui.text(card, "", { Size = UDim2.new(1, -70, 0, 42), Position = UDim2.fromOffset(60, 8), TextWrapped = true, TextXAlignment = LEFT })
end
local warning = Ui.text(body, "", { Size = UDim2.new(1, -40, 0, 20), Position = UDim2.fromOffset(20, 248), TextColor3 = Color3.fromRGB(255, 170, 160) })
local contractBar = Ui.bar(body, Ui.Colors.orange, { Size = UDim2.new(1, -40, 0, 32), Position = UDim2.fromOffset(20, 280) })
local costBar = Ui.bar(body, Ui.Colors.yellow, { Size = UDim2.new(1, -40, 0, 32), Position = UDim2.fromOffset(20, 322) })

local rebirthButton
local function refreshRebirth()
	local rebirths = player:GetAttribute("Rebirths") or 0
	local cost = player:GetAttribute("RebirthCost") or Config.RebirthCost(rebirths)
	local level = player:GetAttribute("Level") or 1
	local money = player:GetAttribute("Money") or 0
	nowText.Text = "x" .. Config.MoneyMultiplier(rebirths)
	afterText.Text = "x" .. Config.MoneyMultiplier(rebirths + 1)
	benefits[1].Text = "Entrenas un " .. math.floor(Config.Rebirth.XpBonus * (rebirths + 1) * 100 + 0.5) .. " % más rápido"
	local news = 0
	for _, hammer in ipairs(Config.Hammers) do
		if hammer.rebirths == rebirths + 1 then
			news += 1
		end
	end
	benefits[2].Text = (news > 0 and "¡" .. news .. " mazo" .. (news == 1 and "" or "s") .. " nuevo" .. (news == 1 and "" or "s") .. "! " or "") .. "Edificios de " .. Config.RebirthTheme(rebirths + 1).name
	warning.Text = "Vuelves al Cobertizo sin dinero ni mazos normales · edificios x" .. Config.RebirthHardness(rebirths + 1) .. " más duros"
	benefits[3].Text = table.find(Config.WorkerRules.ExtraAtRebirths, rebirths + 1) and "¡Sitio para un obrero más!" or "Te quedas todos tus obreros"
	benefits[4].Text = "Premio: " .. math.min(10, 3 + rebirths) .. " huevos y 10 min de suerte"
	local total = #Config.Contracts
	local done = math.min(level - 1, total)
	contractBar.set(done / total, done >= total and "¡" .. Config.Contracts[total].name .. " demolido!" or "Contratos: " .. done .. " / " .. total, done >= total and Ui.Colors.green or Ui.Colors.orange)
	costBar.set(money / cost, Ui.short(math.min(money, cost)) .. " / " .. Ui.short(cost) .. " $", money >= cost and Ui.Colors.green or Ui.Colors.yellow)
	local ready = done >= total and money >= cost
	rebirthButton.set(ready and "¡HACER REBIRTH!" or "🔒 REBIRTH " .. (rebirths + 1), ready and Ui.Colors.blue or Ui.Colors.grey)
end

-- Hay que pulsar dos veces: la primera pide confirmación
local confirmUntil = 0
local busy = false
rebirthButton = Ui.button(body, "", Ui.Colors.blue, { Size = UDim2.new(1, -160, 0, 70), Position = UDim2.new(0, 80, 1, -82) }, function()
	if busy then
		return
	end
	local now = os.clock()
	if now > confirmUntil then
		confirmUntil = now + 3
		rebirthButton.set("¿SEGURO? PULSA OTRA VEZ")
		return
	end
	confirmUntil = 0
	busy = true
	local ok, success = pcall(function()
		return Remotes.Rebirth:InvokeServer()
	end)
	busy = false
	if ok and success then
		rebirthWindow.close()
	else
		refreshRebirth()
	end
end)
rebirthWindow.onOpen = refreshRebirth
player.AttributeChanged:Connect(function(name)
	if rebirthWindow.gui.Enabled and (name == "Money" or name == "Level" or name == "Rebirths") and os.clock() > confirmUntil then
		refreshRebirth()
	end
end)
local rebirthTile = Ui.menuTile(2, "rebirth", "REBIRTH", Ui.Colors.purple, rebirthWindow.toggle)

-- Un icono que late y brilla cuando hay algo esperando
local function pulse(tile, ready: boolean)
	local stroke = tile.button:FindFirstChildOfClass("UIStroke")
	stroke.Color = ready and Ui.Colors.yellow or Ui.OUTLINE
	stroke.Thickness = ready and 5 + math.sin(os.clock() * 6) * 2 or 3
	if ready then
		tile.icon.Rotation = math.sin(os.clock() * 7) * 9
	else
		tile.icon.Rotation = 0
	end
end

------------------------------------------------------------------
-- Regalos: el de cada día y los que se desbloquean jugando
------------------------------------------------------------------

local giftWindow = Ui.window({
	id = "regalos",
	gui = "DemoledoresRegalos",
	size = Vector2.new(820, 540),
	title = "REGALOS",
	icon = "regalo",
	color = Ui.Colors.pink,
})
local CLAIMED = Color3.fromRGB(70, 150, 90)

local function claimDaily()
	if player:GetAttribute("DailyReady") then
		pcall(function()
			Remotes.ClaimDaily:InvokeServer()
		end)
	end
end
-- En el móvil el botón COGER queda pequeño para el dedo: vale tocar la tarjeta entera
local function tapCard(card: Instance, onTap: () -> ())
	local area = Ui.new("TextButton", card, { Name = "Tocar", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 0, Selectable = false })
	area.Activated:Connect(onTap)
end
Ui.text(giftWindow.body, "ENTRA CADA DÍA", { Size = UDim2.new(0.4, 0, 0, 26), Position = UDim2.fromOffset(20, 8), Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, TextXAlignment = LEFT })
-- A la derecha: semana de la racha (premios mejores) y la racha de gimnasio
local weekText = Ui.text(giftWindow.body, "", { Size = UDim2.new(0.6, -40, 0, 18), Position = UDim2.new(0.4, 20, 0, 2), TextColor3 = Color3.fromRGB(255, 225, 150), TextXAlignment = Enum.TextXAlignment.Right })
local gymText = Ui.text(giftWindow.body, "", { Size = UDim2.new(0.6, -40, 0, 16), Position = UDim2.new(0.4, 20, 0, 20), TextColor3 = Color3.fromRGB(255, 190, 150), TextXAlignment = Enum.TextXAlignment.Right })
-- El hueco para la foto del premio de verdad (PetModels.PrizePhoto)
local function prizeView(card: Instance, place): ViewportFrame
	local view = Ui.new("ViewportFrame", card, { BackgroundTransparency = 1 })
	for name, value in pairs(place) do
		view[name] = value
	end
	return view
end
-- Lo que hay además del dinero, con las cantidades de esta semana (igual que en RewardService)
local function extrasOf(prize, bonus: number): string
	local extra = {}
	if prize.eggs then
		table.insert(extra, "🥚" .. math.floor(prize.eggs * bonus + 0.5))
	end
	for _, item in ipairs(Config.Consumables) do
		local count = prize.items and prize.items[item.id]
		if count then
			table.insert(extra, item.emoji .. math.floor(count * bonus + 0.5))
		end
	end
	if prize.luck then
		table.insert(extra, "🍀" .. math.floor(prize.luck * bonus) .. "m")
	end
	return table.concat(extra, " ")
end
local days = {}
for i, prize in ipairs(Config.Daily) do
	local big = i == #Config.Daily
	local card = Ui.panel(giftWindow.body, big and Color3.fromRGB(255, 170, 40) or ROW, 12, { Size = UDim2.new(1 / #Config.Daily, -10, 0, 140), Position = UDim2.new((i - 1) / #Config.Daily, 5, 0, 38) })
	local edge = Ui.outline(card, 3)
	tapCard(card, claimDaily)
	Ui.text(card, big and "Día 7 🎉" or "Día " .. i, { Size = UDim2.new(1, -8, 0, 18), Position = UDim2.fromOffset(4, 4) })
	local place = { Size = UDim2.fromOffset(big and 52 or 46, big and 52 or 46), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 22) }
	local photo = nil
	if prize.eggs then
		photo = prizeView(card, place)
	else
		Ui.icon(card, prize.items and (prize.items.Dinamita and "dinamita" or "bola") or "moneda", place)
	end
	days[i] = {
		prize = prize,
		photo = photo,
		edge = edge,
		amount = Ui.text(card, "", { Size = UDim2.new(1, -8, 0, 18), Position = UDim2.fromOffset(4, 72), TextColor3 = GREEN_TEXT }),
		extra = Ui.text(card, "", { Size = UDim2.new(1, -8, 0, 16), Position = UDim2.fromOffset(4, 90), TextColor3 = Color3.fromRGB(255, 235, 170) }),
		button = Ui.button(card, "", Ui.Colors.green, { Size = UDim2.new(1, -10, 0, 28), Position = UDim2.new(0, 5, 1, -33) }, claimDaily),
	}
end

Ui.text(giftWindow.body, "JUEGA Y GANA", { Size = UDim2.new(1, -40, 0, 26), Position = UDim2.fromOffset(20, 188), Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, TextXAlignment = LEFT })
local playGifts = {}
for i, gift in ipairs(Config.PlayGifts) do
	local card, gradient = Ui.panel(giftWindow.body, Color3.fromRGB(255, 130, 190), 12, { Size = UDim2.new(0.25, -12, 0, 118), Position = UDim2.new((i - 1) % 4 * 0.25, 6, 0, 220 + math.floor((i - 1) / 4) * 126) })
	Ui.outline(card, 3)
	local place = { Size = UDim2.fromOffset(64, 64), Position = UDim2.fromOffset(6, 6) }
	local icon = gift.eggs and prizeView(card, place) or Ui.icon(card, gift.items and (gift.items.Dinamita and "dinamita" or "bola") or "moneda", place)
	local text = ""
	for id, count in pairs(gift.items or {}) do
		text = "x" .. count .. " " .. Config.GetTool(id).name
	end
	local function claim()
		pcall(function()
			Remotes:WaitForChild("ClaimGift"):InvokeServer(i)
		end)
	end
	tapCard(card, claim)
	playGifts[i] = {
		gift = gift,
		icon = icon,
		hammerIcon = gift.hammer and prizeView(card, place),
		gradient = gradient,
		text = Ui.text(card, text, { Size = UDim2.new(1, -80, 0, 52), Position = UDim2.fromOffset(72, 12), TextWrapped = true }),
		button = Ui.button(card, "", Ui.Colors.green, { Size = UDim2.new(1, -16, 0, 38), Position = UDim2.new(0, 8, 1, -45) }, claim),
	}
end

-- Cuántos regalos se pueden coger ya y cuánto falta para el siguiente
local function giftState(): (number, number?, { [number]: boolean }, number)
	local claimed = {}
	for index in string.gmatch(player:GetAttribute("RegalosCobrados") or "", "%d+") do
		claimed[tonumber(index)] = true
	end
	local played = workspace:GetServerTimeNow() - (player:GetAttribute("RegalosInicio") or workspace:GetServerTimeNow())
	local ready, left = player:GetAttribute("DailyReady") and 1 or 0, nil
	for i, gift in ipairs(Config.PlayGifts) do
		if not claimed[i] then
			if played >= gift.minutes * 60 then
				ready += 1
			else
				left = left or gift.minutes * 60 - played
			end
		end
	end
	return ready, left, claimed, played
end

local function clock(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return seconds >= 3600 and string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60) or string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function refreshGifts()
	local _, _, claimed, played = giftState()
	local level = player:GetAttribute("Level") or 1
	local multiplier = player:GetAttribute("MoneyMultiplier") or 1
	local streak, ready = player:GetAttribute("DailyStreak") or 0, player:GetAttribute("DailyReady") == true
	-- Ciclo de 7 días; cada semana seguida, mejor (Config.DailyPrize)
	local current = ready and streak + 1 or math.max(streak, 1)
	local _, bonus = Config.DailyPrize(current)
	local today = (current - 1) % #Config.Daily + 1
	local contractNow = Config.Contracts[math.clamp(level, 1, #Config.Contracts)]
	weekText.Text = "Racha: " .. streak .. (streak == 1 and " día" or " días") .. (bonus > 1 and "  ·  ¡Semana " .. math.floor((current - 1) / #Config.Daily) + 1 .. ": premios x" .. bonus .. "!" or "  ·  ¡El día 7 es el gordo!")
	local S = Config.GymStreak
	local gymStreak = player:GetAttribute("GymStreak") or 0
	gymText.Text = "🏋️ Racha de gimnasio: " .. gymStreak .. (gymStreak == 1 and " día" or " días") .. " · hoy " .. (player:GetAttribute("GymDone") and "¡hecho!" or math.min(player:GetAttribute("GymReps") or 0, S.Reps) .. "/" .. S.Reps .. " repeticiones")
	for i, day in ipairs(days) do
		day.extra.Text = extrasOf(day.prize, bonus)
		if day.photo then
			PetModels.PrizePhoto(day.photo, Pets.GiftEgg(contractNow.reward * (day.prize.eggPower or 1)))
		end
		day.amount.Text = "+" .. Ui.short(day.prize.share * contractNow.reward * multiplier * bonus) .. " $"
		local isToday = i == today
		local isTomorrow = not ready and i == today % #Config.Daily + 1
		day.edge.Color = isToday and ready and Ui.Colors.yellow or isTomorrow and Color3.fromRGB(90, 220, 255) or Ui.OUTLINE
		day.edge.Thickness = (isToday and ready or isTomorrow) and 5 or 3
		if isToday and ready then
			day.button.set("COGER", Ui.Colors.green)
		elseif isTomorrow then
			day.button.set(clock((player:GetAttribute("DailyNext") or 0) - os.time()), Ui.Colors.dark)
		elseif i <= today and streak > 0 then
			day.button.set("COGIDO", CLAIMED)
		else
			day.button.set("PRONTO", Ui.Colors.dark)
		end
	end
	local contract = Config.Contracts[math.clamp(level, 1, #Config.Contracts)]
	for i, item in ipairs(playGifts) do
		-- El mazo gratis, solo la primera vez; quien ya lo tiene ve el dinero
		local owned = "," .. (player:GetAttribute("OwnedTools") or "") .. ","
		local hammer = item.gift.hammer and not string.find(owned, "," .. item.gift.hammer .. ",", 1, true)
		if item.hammerIcon then
			item.hammerIcon.Visible, item.icon.Visible = hammer, not hammer
		end
		if item.gift.eggs then
			local egg = Pets.GiftEgg(contract.reward)
			PetModels.PrizePhoto(item.icon, egg)
			item.text.Text = "x" .. item.gift.eggs .. " " .. egg.name .. (item.gift.luck and " + 🍀 " .. item.gift.luck .. " min" or "")
		end
		if hammer then
			PetModels.PrizePhoto(item.hammerIcon, Config.GetTool(item.gift.hammer))
			item.text.Text = Config.GetTool(item.gift.hammer).name
		elseif item.gift.hammer and claimed[i] then
			item.text.Text = "" -- ya cogido: hoy pudo ser el mazo o el dinero
		elseif item.gift.share then
			item.text.Text = "+" .. Ui.short(item.gift.share * contract.reward * multiplier) .. " $"
		end
		local left = item.gift.minutes * 60 - played
		if claimed[i] then
			item.button.set("COGIDO", CLAIMED)
		elseif left <= 0 then
			item.button.set("COGER", Ui.Colors.green)
		else
			item.button.set(clock(left), Ui.Colors.dark)
		end
	end
end
giftWindow.onOpen = refreshGifts
player.AttributeChanged:Connect(function(name)
	if giftWindow.gui.Enabled and (string.sub(name, 1, 5) == "Daily" or string.sub(name, 1, 3) == "Gym" or string.sub(name, 1, 7) == "Regalos") then
		refreshGifts()
	end
end)

-- El regalo del día se abre solo NADA MÁS ENTRAR, también la primera vez. La bienvenida, el
-- dinero de los obreros y la presentación del contrato esperan al atributo RegaloVisto.
-- Si el día cambia mientras juegas, espera a que no haya ninguna cinemática, cartel ni ventana,
-- y tampoco sale justo cuando se derrumba tu edificio o sale el nuevo contrato (sin cinemática
-- desde el segundo edificio): se vería la ventana encima del derrumbe
local lastCollapse = 0
local almostDown = false -- la barra ya está casi llena: el derrumbe está a punto de llegar
local almostAt = 0 -- (si deja de golpear, a los 12 s ya no espera más)
Remotes:WaitForChild("Effects").OnClientEvent:Connect(function(kind)
	if kind == "complete" or kind == "newcontract" then
		lastCollapse = os.clock()
	end
end)
Remotes:WaitForChild("BuildingProgress").OnClientEvent:Connect(function(_, percent)
	almostDown = type(percent) == "number" and percent / Config.Demolition.CompletePercent >= 0.85
	if almostDown then
		almostAt = os.clock()
	end
end)
-- Abre REGALOS y espera a que lo coja o la cierre
local function presentGift()
	giftWindow.open()
	while giftWindow.gui.Enabled and player:GetAttribute("DailyReady") do
		task.wait(0.1)
	end
	-- Cogido: un momento para verlo y se cierra (si no hay más regalos por coger)
	if giftWindow.gui.Enabled and giftState() == 0 then
		task.wait(1.6)
		giftWindow.close()
	end
	while giftWindow.gui.Enabled do
		task.wait(0.1)
	end
end
task.spawn(function()
	local calm = 0
	while player:GetAttribute("DailyReady") == nil do
		task.wait(0.1) -- aún no han llegado sus datos
	end
	if player:GetAttribute("DailyReady") then
		presentGift()
	end
	player:SetAttribute("RegaloVisto", true)
	-- Si lo cierra sin cogerlo no insiste: queda la bolita roja en REGALOS
	while player:GetAttribute("DailyReady") do
		task.wait(5)
	end
	while true do
		task.wait(0.5)
		local hatching = player.PlayerGui:FindFirstChild("DemoledoresHuevo") -- abriendo un huevo
		local free = player:GetAttribute("DailyReady") == true
			and os.clock() - lastCollapse > 5
			and not (almostDown and os.clock() - almostAt < 12)
			and Config.ButtonOpen(player, "regalo")
			and not Ui.windowOpen()
			and not player:GetAttribute("Cine")
			and not player:GetAttribute("AvisoFijo")
			and not player:GetAttribute("Cartel")
			and not (hatching and hatching.Enabled)
			and (player:GetAttribute("OfflineDinero") or 0) <= 0 -- primero, lo que han ganado los obreros
		calm = free and calm + 1 or 0
		if calm >= 3 then
			calm = 0
			presentGift()
			while player:GetAttribute("DailyReady") do
				task.wait(5)
			end
		end
	end
end)

local giftTile = Ui.menuTile(6, "regalo", "REGALOS", Ui.Colors.pink, giftWindow.toggle)
local giftBadge = Ui.badge(giftTile.button)
task.spawn(function()
	local second = 0
	while true do
		local rebirths = player:GetAttribute("Rebirths") or 0
		local canRebirth = (player:GetAttribute("Level") or 1) > #Config.Contracts
			and (player:GetAttribute("Money") or 0) >= (player:GetAttribute("RebirthCost") or Config.RebirthCost(rebirths))
		local ready, left = giftState()
		pulse(rebirthTile, canRebirth)
		pulse(giftTile, ready > 0)
		if os.clock() - second >= 1 then
			second = os.clock()
			giftBadge.set(ready > 0 and tostring(ready) or nil)
			giftTile.set(ready == 0 and left and clock(left) or "REGALOS")
			if giftWindow.gui.Enabled then
				refreshGifts()
			end
		end
		task.wait((canRebirth or ready > 0) and 0.05 or 0.5)
	end
end)
------------------------------------------------------------------
-- Códigos
------------------------------------------------------------------

local codesWindow = Ui.window({
	id = "codigos",
	gui = "DemoledoresCodigos",
	size = Vector2.new(480, 270),
	title = "CÓDIGOS",
	icon = "ticket",
	color = Ui.Colors.purple,
})
local box = Ui.new("TextBox", codesWindow.body, {
	Size = UDim2.new(1, -40, 0, 62),
	Position = UDim2.fromOffset(20, 22),
	BackgroundColor3 = Color3.fromRGB(240, 242, 255),
	PlaceholderText = "Escribe un código...",
	Text = "",
	ClearTextOnFocus = false,
	Font = Ui.BODY,
	TextScaled = true,
	TextColor3 = Color3.fromRGB(40, 36, 80),
})
Ui.round(box, 14)
Ui.outline(box, 3)
Ui.new("UIPadding", box, { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12) })
local redeeming = false
Ui.button(codesWindow.body, "CANJEAR", Ui.Colors.green, { Size = UDim2.new(1, -120, 0, 62), Position = UDim2.new(0, 60, 1, -80) }, function()
	if redeeming or box.Text == "" then
		return
	end
	redeeming = true
	local ok, success = pcall(function()
		return Remotes.RedeemCode:InvokeServer(box.Text)
	end)
	redeeming = false
	if ok and success then
		box.Text = ""
		codesWindow.close()
	end
end)
Ui.menuTile(7, "ticket", "CÓDIGOS", Ui.Colors.purple, codesWindow.toggle)

------------------------------------------------------------------
-- Ajustes: volumen, música y modo ligero (solo mientras juegas)
------------------------------------------------------------------

local settingsWindow = Ui.window({
	id = "ajustes",
	gui = "DemoledoresAjustes",
	size = Vector2.new(540, 390),
	title = "AJUSTES",
	icon = "engranaje",
	color = Ui.Colors.grey,
})
local function settingRow(order: number, title: string, options: { string }, onPick: (number) -> ())
	local row = Ui.panel(settingsWindow.body, ROW, 14, { Size = UDim2.new(1, -24, 0, 76), Position = UDim2.fromOffset(12, 12 + (order - 1) * 86) })
	Ui.outline(row, 3)
	Ui.text(row, title, { Size = UDim2.new(0.4, -20, 0, 32), Position = UDim2.fromOffset(16, 21), TextXAlignment = LEFT })
	local buttons = {}
	local function select(index: number)
		for i, b in ipairs(buttons) do
			b.set(nil, i == index and Ui.Colors.green or Ui.Colors.dark)
		end
		onPick(index)
	end
	for i, option in ipairs(options) do
		buttons[i] = Ui.button(row, option, Ui.Colors.dark, { Size = UDim2.new(0.6 / #options, -10, 0, 52), Position = UDim2.new(0.4 + (i - 1) * 0.6 / #options, 0, 0, 12) }, function()
			select(i)
		end)
	end
	return select
end

settingRow(1, "🔊 Sonido", { "NO", "BAJO", "ALTO" }, function(i)
	player:SetAttribute("Volumen", ({ 0, 0.5, 1 })[i])
end)(3)
-- La música la pone Sound.client.lua
settingRow(2, "🎵 Música", { "NO", "SÍ" }, function(i)
	player:SetAttribute("Musica", i == 2)
end)(2)

-- Modo ligero: quita coches, gente y efectos caros. Ayuda en móviles y PCs lentos.
local savedEffects = {}
settingRow(3, "🍃 Ligero", { "NO", "SÍ" }, function(i)
	local light = i == 2
	player:SetAttribute("Ligero", light) -- lo miran Effects y Workers
	local alive = workspace:FindFirstChild("MundoVivo")
	if light then
		if alive then
			alive.Parent = nil
			savedEffects.alive = alive
		end
		for _, effect in ipairs(Lighting:GetChildren()) do
			if effect:IsA("PostEffect") and effect.Enabled then
				effect.Enabled = false
				table.insert(savedEffects, effect)
			end
		end
	else
		if savedEffects.alive then
			savedEffects.alive.Parent = workspace
			savedEffects.alive = nil
		end
		for _, effect in ipairs(savedEffects) do
			effect.Enabled = true
		end
		table.clear(savedEffects)
	end
end)(1)
Ui.text(settingsWindow.body, "Si el juego te va lento, pon Ligero en SÍ", { Size = UDim2.new(1, -40, 0, 22), Position = UDim2.new(0, 20, 1, -38), TextColor3 = Color3.fromRGB(214, 220, 255) })
Ui.menuTile(8, "engranaje", "AJUSTES", Ui.Colors.grey, settingsWindow.toggle)