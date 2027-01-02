--[[
	Hud: la interfaz de la pantalla.
	- Izquierda: dinero, nivel y la cuadrícula de iconos (Ui.menuTile; cada script pone el suyo)
	- Arriba, en el centro: contrato actual con barra de demolición y qué toca hacer
	- Derecha: viajes (MI OBRA, TIENDA y HUEVOS) y los eventos (hora dorada y de la suerte)
	- Avisos que entran botando
	Además actualiza los carteles de la tienda ("✅ Tuyo") y hace girar el escaparate.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))
local Pets = require(Shared:WaitForChild("Pets"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local isTouch = Ui.isTouch
local formatMoney = Config.FormatMoney

local gui = Ui.new("ScreenGui", nil, { Name = "DemoledoresHud", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
Ui.fit(gui)
gui.Parent = player:WaitForChild("PlayerGui")

------------------------------------------------------------------
-- Dinero y nivel
------------------------------------------------------------------

-- En el ordenador, a la izquierda a media altura: arriba a la izquierda está el chat de
-- Roblox. En el móvil el chat ocupa el 40 % izquierdo: dinero y contrato van a su derecha
local function topCenter(width: number, y: number): UDim2
	return isTouch and UDim2.new(0.4, 20 + (340 - width) / 2, 0, y) or UDim2.new(0.5, -width / 2, 0, y)
end
local moneyLabel, moneyPill = Ui.pill(gui, "moneda", isTouch and { Size = UDim2.fromOffset(170, 40), Position = topCenter(340, -50) } or { Size = UDim2.fromOffset(242, 50), Position = UDim2.new(0, 22, 0.5, -128) })
moneyLabel.Name = "Dinero" -- Effects manda aquí las monedas
moneyLabel.TextColor3 = Ui.Role.goal
local levelBar = Ui.bar(gui, Ui.Role.info, isTouch and { Size = UDim2.fromOffset(156, 30), Position = topCenter(340, -45) + UDim2.fromOffset(184, 0) } or { Size = UDim2.fromOffset(248, 30), Position = UDim2.new(0, 16, 0.5, -62) })

-- Salta un poco cada vez que sumas dinero
local moneyPop = Ui.new("UIScale", moneyPill)

-- "+15 $" que sube desde el dinero. Lo que llega muy seguido se junta en uno
local gained, gainedAt = 0, 0
local function showGain(amount: number)
	gained += amount
	if os.clock() - gainedAt < 0.5 then
		return
	end
	gainedAt = os.clock()
	task.delay(0.35, function()
		local total = gained
		gained = 0
		if total <= 0 then
			return
		end
		if isTouch then
			return -- caería encima del contrato: basta con las monedas y el contador
		end
		local float = Ui.text(gui, "+" .. Ui.short(total) .. " $", {
			Size = UDim2.fromOffset(150, 28),
			Position = moneyPill.Position + UDim2.fromOffset(60, -18),
			Font = Ui.TITLE,
			TextColor3 = Color3.fromRGB(140, 255, 110),
			ZIndex = 5,
		})
		TweenService:Create(float, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = float.Position - UDim2.fromOffset(0, 34), TextTransparency = 1 }):Play()
		TweenService:Create(float:FindFirstChildOfClass("UIStroke"), TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
		task.delay(1, float.Destroy, float)
	end)
end

local shownMoney = 0
local moneyTween = nil
local lastMoney = nil
local counter = Instance.new("NumberValue")
counter.Changed:Connect(function(v)
	shownMoney = v
	moneyLabel.Text = formatMoney(v) .. " $"
end)
local function refreshMoney()
	local target = player:GetAttribute("Money") or 0
	if lastMoney and target > lastMoney then
		showGain(target - lastMoney)
	end
	lastMoney = player:GetAttribute("Money")
	-- El número sube contando, como en una tragaperras
	if moneyTween then
		moneyTween:Cancel()
	end
	counter.Value = shownMoney
	if target > shownMoney then
		-- Espera a que lleguen las monedas
		task.delay(0.35, function()
			moneyPop.Scale = 1.12
			TweenService:Create(moneyPop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end)
	end
	moneyTween = TweenService:Create(counter, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { Value = target })
	moneyTween:Play()
end
-- (el AUTO y los obreros dan dinero muchas veces por segundo: se juntan)
player:GetAttributeChangedSignal("Money"):Connect(Ui.throttle(0.1, refreshMoney))
refreshMoney()
moneyLabel.Text = formatMoney(shownMoney) .. " $"

------------------------------------------------------------------
-- Contrato actual y objetivo
------------------------------------------------------------------

local contractWidth = isTouch and 340 or 400
-- (azul tranquilo: es información; así destacan la barra verde, el premio y, debajo, la meta dorada)
local contractFrame = Ui.panel(gui, Ui.calm(Ui.Role.info), 18, { Size = UDim2.fromOffset(contractWidth, 74), Position = topCenter(contractWidth, isTouch and -4 or 8) })
Ui.outline(contractFrame, 4)
local contractLabel = Ui.text(contractFrame, "Cargando obra...", { Size = UDim2.new(1, -180, 0, 26), Position = UDim2.fromOffset(14, 8), Font = Ui.TITLE, TextXAlignment = Enum.TextXAlignment.Left })
local rewardLabel = Ui.text(contractFrame, "", { Size = UDim2.fromOffset(150, 26), Position = UDim2.new(1, -164, 0, 8), Font = Ui.TITLE, TextColor3 = Color3.fromRGB(255, 240, 120), TextXAlignment = Enum.TextXAlignment.Right })
local progressBar = Ui.bar(contractFrame, Ui.Colors.green, { Size = UDim2.new(1, -24, 0, 26), Position = UDim2.fromOffset(12, 40) })
-- "¿QUÉ TOCA AHORA?": el siguiente objetivo, con su icono y una barrita
local goalWidth = contractWidth + 40
local goalFrame = Ui.new("Frame", gui, { Size = UDim2.fromOffset(goalWidth, 28), Position = topCenter(goalWidth, isTouch and 72 or 86), BackgroundColor3 = Color3.fromRGB(30, 28, 66), BackgroundTransparency = 0.25 })
Ui.new("UICorner", goalFrame, { CornerRadius = UDim.new(0, 14) })
local goalIcon = Ui.new("Frame", goalFrame, { Size = UDim2.fromOffset(30, 30), Position = UDim2.fromOffset(2, -1), BackgroundTransparency = 1 })
local goalLabel = Ui.text(goalFrame, "", { Size = UDim2.new(1, -44, 0, 20), Position = UDim2.fromOffset(36, 1), TextColor3 = Ui.Role.goal, TextXAlignment = Enum.TextXAlignment.Left })
local goalTrack = Ui.new("Frame", goalFrame, { Size = UDim2.new(1, -48, 0, 4), Position = UDim2.new(0, 36, 1, -6), BackgroundColor3 = Color3.fromRGB(70, 66, 110), BorderSizePixel = 0 })
local goalFill = Ui.new("Frame", goalTrack, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Ui.Colors.green, BorderSizePixel = 0 })
local goalGlow = Ui.new("UIStroke", goalFrame, { Color = Ui.Role.goal, Thickness = 3, Transparency = 1 })
local goalPulse = TweenService:Create(goalGlow, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.1 })
local shownIcon, ready = nil, false
-- Móvil: el objetivo comparte sitio (pegado al contrato) con los avisos, los carteles pequeños
-- (Effects) y el combo, para que el centro quede libre: mientras sale uno, se esconde
local goalWanted = true
local function bandBusy(): boolean
	return isTouch and (player:GetAttribute("Aviso") or player:GetAttribute("Cartel") or player:GetAttribute("AvisoFijo")) == true
end
local function refreshGoal()
	goalFrame.Visible = goalWanted and not player:GetAttribute("Cine") and not bandBusy() and not (isTouch and player:GetAttribute("ComboVisible"))
end
for _, name in ipairs({ "Aviso", "Cartel", "AvisoFijo", "ComboVisible" }) do
	player:GetAttributeChangedSignal(name):Connect(refreshGoal)
end
-- place: el sitio al que te conviene ir YA. Solo entonces el aviso brilla en dorado, late su
-- botón de viaje y sale la columna de luz en el mapa (Vida.client.lua). El resto del tiempo es
-- discreto.
local shopTile = nil -- el botón TIENDA (más abajo)
local function refreshShopTile()
	if shopTile then
		Ui.focus("tienda", shopTile, player:GetAttribute("Meta") == "tienda")
	end
end
local function setGoal(icon: string, text: string, progress: number?, place: string?)
	goalLabel.Text = text
	player:SetAttribute("Meta", place)
	refreshShopTile()
	local isReady = progress ~= nil and progress >= 1
	-- Móvil: hay poco sitio, así que solo sale cuando hay algo que hacer ya
	goalWanted = not isTouch or progress == nil and icon == "huevo" or isReady
	refreshGoal()
	goalLabel.TextColor3 = isReady and Ui.Role.goal or Color3.new(1, 1, 1)
	if isReady ~= ready then
		ready = isReady
		if ready then
			goalPulse:Play()
		else
			goalPulse:Cancel()
			goalGlow.Transparency = 1
		end
	end
	goalTrack.Visible = progress ~= nil
	goalFill.Size = UDim2.fromScale(math.clamp(progress or 0, 0, 1), 1)
	if icon ~= shownIcon then
		shownIcon = icon
		goalIcon:ClearAllChildren()
		Ui.icon(goalIcon, icon, { Size = UDim2.fromScale(1, 1) })
	end
end

Remotes.BuildingProgress.OnClientEvent:Connect(function(name: string, percent: number, reward: number, rebirths: number?)
	-- Con rebirths: sus estrellas delante
	contractLabel.Text = (Config.RebirthTheme(rebirths or 0) and Config.RebirthStars(rebirths) .. " " or "") .. name
	rewardLabel.Text = "+" .. Ui.short(reward) .. " $"
	local value = math.clamp(percent / Config.Demolition.CompletePercent, 0, 1)
	progressBar.set(value, math.floor(value * 100) .. "%")
end)

-- Qué toca hacer ahora: siempre hay algo a la vista
local function refreshLevel()
	local level = player:GetAttribute("Level") or 1
	local maxLevel = #Config.Contracts + 1
	levelBar.set((level - 1) / (maxLevel - 1), "Nivel " .. level .. " · " .. (player:GetAttribute("Rank") or Config.GetRank(level)))
	local contract = Config.Contracts[level]
	local hammer = Config.NextHammer(player:GetAttribute("OwnedTools"))
	local missing = (player:GetAttribute("RebirthCost") or math.huge) - (player:GetAttribute("Money") or 0)
	local money = player:GetAttribute("Money") or 0
	local rebirths = player:GetAttribute("Rebirths") or 0
	if Config.IsNewcomer(player) then
		return setGoal("mazo", "¡GOLPEA TU OBRA!") -- aunque el regalo del día ya le dé para un mazo
	elseif not contract and missing <= 0 then
		return setGoal("rebirth", "¡Ya puedes hacer REBIRTH!", 1)
	elseif next(Ui.readJson("Huevos")) then
		return setGoal("huevo", "¡Tienes huevos sin abrir! Mira tu INVENTARIO")
	end
	local hammerPrice = hammer and Config.ToolPrice(hammer, rebirths)
	if hammer and money >= hammerPrice then
		return setGoal("mazo", "¡Ya puedes comprar el " .. hammer.name .. "! Ve a la TIENDA", 1, "tienda")
	end
	-- Lo más cercano entre: el siguiente mazo, el siguiente huevo, el gimnasio y el rebirth
	local best = nil
	local function offer(icon: string, progress: number, text: string)
		if not best or progress > best.progress then
			best = { icon = icon, progress = progress, text = text }
		end
	end
	if hammer and hammerPrice > 0 then
		offer("mazo", money / hammerPrice, "Te faltan " .. formatMoney(hammerPrice - money) .. " $ para el " .. hammer.name)
	end
	-- (de huevos y gimnasio no se habla hasta que salen sus botones: Config.ButtonLevel)
	for _, egg in ipairs(Config.ButtonOpen(player, "huevo") and Pets.Eggs or {}) do
		if egg.rebirths <= rebirths and egg.price > money then
			offer("huevo", money / egg.price * 0.95, "Te faltan " .. formatMoney(egg.price - money) .. " $ para el " .. egg.name)
			break
		end
	end
	local strength = player:GetAttribute("Stat_Fuerza") or 0
	for _, station in ipairs(Config.ButtonOpen(player, "pesa") and Config.Gym.Stations or {}) do
		if station.rebirths <= rebirths and station.strength > strength then
			offer("pesa", strength / station.strength * 0.9, "Fuerza " .. strength .. "/" .. station.strength .. " para: " .. station.name .. " (GIMNASIO)")
			break
		end
	end
	if not contract then
		offer("rebirth", money / (player:GetAttribute("RebirthCost") or math.huge), "Te faltan " .. formatMoney(missing) .. " $ para hacer REBIRTH")
	end
	if best and (best.progress >= 0.25 or not contract) then
		return setGoal(best.icon, best.text, best.progress)
	elseif contract then
		return setGoal("casa", "Demuele: " .. contract.name .. " → serás " .. Config.GetRank(level + 1))
	end
	if best then
		setGoal(best.icon, best.text, best.progress)
	end
end
-- Suelen cambiar varios a la vez, y el dinero sin parar: un solo repaso para todos
local refreshLevelSoon = Ui.throttle(0.2, refreshLevel)
for _, name in ipairs({ "Level", "Rank", "Money", "OwnedTools", "Huevos", "RebirthCost", "Rebirths", "Stat_Fuerza" }) do
	player:GetAttributeChangedSignal(name):Connect(refreshLevelSoon)
end
refreshLevel()

------------------------------------------------------------------
-- Viajes: a tu parcela, a la tienda y a los huevos
------------------------------------------------------------------

local rightSide = {} -- lo que se esconde en las cinemáticas
local rightKey = {} -- [botón] = su clave en Config.ButtonLevel: hasta que no toque, no sale
local function refreshRight()
	for _, item in ipairs(rightSide) do
		item.Visible = not player:GetAttribute("Cine") and Config.ButtonOpen(player, rightKey[item])
	end
end
local TRAVEL = {
	{ "casa", "MI OBRA", Ui.Colors.orange, "plot" },
	{ "tienda", "TIENDA", Ui.Colors.green, "shop" },
	{ "huevo", "HUEVOS", Ui.Colors.pink, "pets" },
	{ "pesa", "GIMNASIO", Ui.Colors.red, "gym" },
}
local travelSize = isTouch and 62 or 84
local travelGap = isTouch and 9 or 14
local travelTiles = {}
for _, travel in ipairs(TRAVEL) do
	local tile = Ui.tile(gui, travel[1], travel[2], travel[3], {
		Size = UDim2.fromOffset(travelSize, travelSize),
		AnchorPoint = Vector2.new(1, 0.5),
	}, function()
		player:SetAttribute("Ventana", "") -- cierra la ventana que haya abierta
		Remotes.Teleport:FireServer(travel[4])
	end)
	table.insert(rightSide, tile.button)
	table.insert(travelTiles, tile.button)
	rightKey[tile.button] = travel[1]
	Ui.reveal(travel[1], tile, refreshRight)
	if travel[1] == "tienda" then
		shopTile = tile
		refreshShopTile()
	end
end
-- A media altura: arriba a la derecha está la lista de jugadores. En el móvil, además, la columna
-- acaba siempre por encima del botón de saltar (Roblox lo hace de 70 px en pantallas pequeñas y de
-- 120 en las grandes)
local screenGui = gui :: ScreenGui
local hudScale = gui:FindFirstChildOfClass("UIScale") -- la de Ui.fit
local function placeTravel()
	-- La pantalla viene en píxeles de verdad, pero lo que se coloca pasa luego por la escala
	local scale = hudScale and hudScale.Scale or 1
	local screen = screenGui.AbsoluteSize
	if screen.Y <= 0 or scale <= 0 then
		return
	end
	local count = #travelTiles
	local size, gaps = travelSize, (count - 1) * travelGap
	local bottom = screen.Y / scale / 2 + (count * size + gaps) / 2 - (isTouch and 40 or 20)
	if isTouch then
		local jumpTop = screen.Y - (math.min(screen.X, screen.Y) <= 500 and 90 or 210)
		bottom = math.min(bottom, jumpTop / scale - 10) -- (10: el rótulo sobresale un poco por abajo)
		-- En pantallas muy bajitas encogen lo justo para no meterse en la barra de Roblox
		size = math.clamp(math.floor((bottom - gaps - 2) / count), 44, travelSize)
	end
	local top = bottom - count * size - gaps
	for i, button in ipairs(travelTiles) do
		button.Size = UDim2.fromOffset(size, size)
		button.Position = UDim2.new(1, -16, 0, top + (i - 0.5) * size + (i - 1) * travelGap)
	end
end
screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeTravel)
if hudScale then
	hudScale:GetPropertyChangedSignal("Scale"):Connect(placeTravel)
end
placeTravel()

------------------------------------------------------------------
-- Eventos: hora dorada y hora de la suerte, con su cuenta atrás (EventService)
------------------------------------------------------------------

local function eventPill(icon: string, order: number, refresh: (number) -> (boolean, number, string))
	-- En el PC, arriba del todo (en la barra de Roblox, que en el centro está vacía): así no
	-- tapan la vista. En el móvil no hay sitio arriba: salen debajo del contrato, pero solo
	-- mientras el evento está activo.
	local text, pill = Ui.pill(gui, icon, isTouch and { Size = UDim2.fromOffset(164, 26), Position = topCenter(344, 102) + UDim2.fromOffset((order - 1) * 180, 0) } or { Size = UDim2.fromOffset(200, 30), Position = topCenter(416, -44) + UDim2.fromOffset((order - 1) * 216, 0) })
	local scale = Ui.new("UIScale", pill)
	table.insert(rightSide, pill)
	rightKey[pill] = "eventos"
	Ui.reveal("eventos", nil, refreshRight)
	task.spawn(function()
		while true do
			local active, left, name = refresh(workspace:GetServerTimeNow())
			left = math.max(0, math.ceil(left))
			local clock = Ui.clock(left)
			text.Text = active and "¡" .. name .. "! " .. clock or name .. " en " .. clock
			-- (azul y letra blanca: late, pero el dorado en movimiento es solo para la meta)
			text.TextColor3 = active and Color3.new(1, 1, 1) or Ui.Ink.soft
			pill.BackgroundColor3 = active and Ui.calm(Ui.Role.info) or Color3.fromRGB(30, 28, 66)
			scale.Scale = active and 1 + (left % 2) * 0.08 or 1 -- late mientras dura
			if isTouch then
				pill.Visible = active and not bandBusy() and not player:GetAttribute("ComboVisible") and not player:GetAttribute("Cine") and Config.ButtonOpen(player, "eventos")
			end
			task.wait(0.5)
		end
	end)
end
eventPill("estrella", 1, function(now: number)
	local finish = workspace:GetAttribute("DoradaFin") or 0
	return finish > now, (finish > now and finish or workspace:GetAttribute("DoradaProxima") or now) - now, "DINERO x" .. Config.GoldenHour.Multiplier
end)
eventPill("suerte", 2, function(now: number)
	-- La que acabe más tarde: la poción o la hora de la suerte
	local finish = math.max(workspace:GetAttribute("SuerteFin") or 0, player:GetAttribute("SuerteHasta") or 0)
	local L = Config.LuckyHour
	return finish > now, finish > now and finish - now or L.Every - (now - L.Offset) % L.Every, "SUERTE x" .. L.Multiplier
end)
-- Móvil: al salir un aviso, un cartel o el combo, las píldoras se esconden YA (vuelven solas
-- en su vuelta de cada 0,5 s); si no, medio segundo se pisan con el aviso
if isTouch then
	for _, name in ipairs({ "Aviso", "Cartel", "AvisoFijo", "ComboVisible" }) do
		player:GetAttributeChangedSignal(name):Connect(function()
			if bandBusy() or player:GetAttribute("ComboVisible") then
				for _, item in ipairs(rightSide) do
					if rightKey[item] == "eventos" then
						item.Visible = false
					end
				end
			end
		end)
	end
end

------------------------------------------------------------------
-- Avisos: EN COLA, de uno en uno, sin taparse. Esperan mientras hay una cinemática
-- (atributo Cine) o el aviso de bienvenida (AvisoFijo)
------------------------------------------------------------------

-- Van en su propia capa: si no, una ventana abierta los taparía
local toastGui = Ui.new("ScreenGui", nil, { Name = "DemoledoresAvisos", DisplayOrder = 10, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
Ui.fit(toastGui)
toastGui.Parent = gui.Parent
local toasts = Ui.new("Frame", toastGui, { Size = UDim2.fromOffset(600, 170), Position = isTouch and topCenter(600, 72) or UDim2.new(0.5, -300, 0, 156), BackgroundTransparency = 1 })
Ui.new("UIListLayout", toasts, { Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder })
local toastOrder = 0
-- Móvil: los avisos van en el hueco entre los iconos de la izquierda y los de la derecha
-- (en un móvil pequeño no caben 400 de ancho). Welcome usa el mismo hueco (AvisosBanda)
local toastMax = isTouch and 400 or 640
if isTouch then
	local toastScale = toastGui:FindFirstChildOfClass("UIScale")
	local function fitBand()
		local camera = workspace.CurrentCamera
		local menu = gui.Parent:FindFirstChild("DemoledoresMenu")
		if not camera or not menu then
			return
		end
		local s = toastScale and toastScale.Scale or 1
		local left, right = 0, camera.ViewportSize.X
		for _, b in ipairs(menu:GetChildren()) do -- los botones cuelgan directamente (dentro, miles de piezas de los iconos)
			if b:IsA("GuiButton") and b.Visible and b.AbsoluteSize.X > 0 then
				left = math.max(left, b.AbsolutePosition.X + b.AbsoluteSize.X)
			end
		end
		-- (solo los botones de la derecha: las píldoras de eventos van en medio. Y aunque una
		-- cinemática los esconda en ese momento: si no, la tira llega hasta el borde)
		for _, item in ipairs(rightSide) do
			if item:IsA("GuiButton") and rightKey[item] ~= "eventos" and Config.ButtonOpen(player, rightKey[item]) and item.AbsoluteSize.X > 0 then
				right = math.min(right, item.AbsolutePosition.X)
			end
		end
		local width = math.min(560, (right - left - 16) / s)
		if width < 120 then
			return
		end
		local center = (left + right) / 2 / s
		toastMax = width
		toasts.Size = UDim2.fromOffset(width, 170)
		toasts.Position = UDim2.fromOffset(center - width / 2, 72)
		player:SetAttribute("AvisosBanda", Vector2.new(center, width))
		player:SetAttribute("AvisosPx", Vector3.new(center * s, width * s, 72 * s)) -- en píxeles, para Effects
	end
	task.spawn(function()
		for _ = 1, 8 do
			fitBand()
			task.wait(1.5)
		end
	end)
	-- Al salir botones nuevos (Ui.reveal) cambia el hueco: se mide otra vez
	for _, name in ipairs({ "Level", "Rebirths" }) do
		player:GetAttributeChangedSignal(name):Connect(function()
			task.wait(1)
			fitBand()
		end)
	end
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			task.wait(0.3)
			fitBand()
		end)
	end
end
local active = {} -- el aviso en pantalla (como mucho uno)
local queue = {} -- los que esperan su turno

local function hideToast(item)
	local index = table.find(active, item)
	if index then
		table.remove(active, index)
		TweenService:Create(item.scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
		task.delay(0.2, item.frame.Destroy, item.frame)
	end
end
local function displayToast(text: string, seconds: number)
	local bad = string.find(text, "^Te faltan") or string.find(text, "🔒") or string.find(text, "^Solo") or string.find(text, "^Ve a")
	toastOrder += 1
	local frame = Ui.panel(toasts, bad and Ui.Role.danger or Ui.Role.info, 14, { Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = toastOrder })
	Ui.outline(frame, 4)
	Ui.new("UIPadding", frame, { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18), PaddingTop = UDim.new(0, isTouch and 3 or 8), PaddingBottom = UDim.new(0, isTouch and 3 or 8) })
	-- Textos largos: en dos líneas en vez de pisar los botones de la derecha (móvil pequeño)
	local label = Ui.text(frame, text, { Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.XY, TextScaled = false, TextSize = isTouch and 17 or 22, TextWrapped = true })
	Ui.new("UISizeConstraint", label, { MaxSize = Vector2.new(toastMax - 36, 120) })
	local item = { frame = frame, text = text, scale = Ui.new("UIScale", frame, { Scale = 0.3 }), hideAt = os.clock() + seconds }
	table.insert(active, item)
	TweenService:Create(item.scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	return item
end
-- Móvil: lo que solo informa no sale (la pantalla es poca). Se quedan las respuestas a lo que
-- pulsas, los premios y los fallos
local NOT_ON_TOUCH = { "¡EDIFICIO RARO!", "¡Hay un COFRE", "¡Juegas con ", "^👋 " }
local farShown = -1000 -- cuándo salió el último "Acércate más"
local function showToast(text: string)
	if isTouch then
		for _, pattern in ipairs(NOT_ON_TOUCH) do
			if string.find(text, pattern) then
				return
			end
		end
		if string.find(text, "Acércate más", 1, true) then
			if os.clock() - farShown < 20 then
				return
			end
			farShown = os.clock()
		end
	end
	-- El mismo aviso otra vez: si se ve, solo bota; si ya espera, no se repite
	for _, item in ipairs(active) do
		if item.text == text then
			item.scale.Scale = 1.15
			TweenService:Create(item.scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			item.hideAt = os.clock() + (isTouch and 1.8 or 3)
			return
		end
	end
	if table.find(queue, text) then
		return
	end
	table.insert(queue, text)
	if #queue > (isTouch and 1 or 3) then
		table.remove(queue, 1) -- demasiados: los más viejos ya no importan
	end
end
task.spawn(function()
	while true do
		task.wait(0.15)
		if #queue > 0 and not player:GetAttribute("Cine") and not player:GetAttribute("AvisoFijo") and not player:GetAttribute("Cartel") then
			local text = table.remove(queue, 1)
			player:SetAttribute("Aviso", true) -- los carteles grandes (Effects) esperan
			-- Con cola, cada uno dura algo menos
			local item = displayToast(text, (#queue >= 1 or isTouch) and 1.8 or 2.5)
			while os.clock() < item.hideAt and not player:GetAttribute("Cine") do
				task.wait(0.15)
			end
			hideToast(item)
			player:SetAttribute("Aviso", nil)
			task.wait(0.25)
		end
	end
end)
Remotes.Notify.OnClientEvent:Connect(showToast)

------------------------------------------------------------------
-- Inventario, amigos y auto-golpe
------------------------------------------------------------------

local inventory = Ui.menuTile(1, "mochila", "INVENTARIO", Ui.Colors.orange, function()
	player:SetAttribute("AbrirInventario", "") -- lo mira Inventory
end)
-- Bolita roja con los huevos sin abrir
local badge = Ui.badge(inventory.button)
local function refreshBadge()
	local total = 0
	for _, count in pairs(Ui.readJson("Huevos")) do
		total += count
	end
	badge.set(total > 0 and (total > 99 and "99+" or tostring(total)) or nil)
end
player:GetAttributeChangedSignal("Huevos"):Connect(refreshBadge)
refreshBadge()
-- Con un huevo y ninguna mascota todavía, la mochila llama la atención
local function refreshFirstEgg()
	Ui.focus("mochila", inventory, (player:GetAttribute("Huevos") or "[]") ~= "[]" and (player:GetAttribute("MascotasVistas") or "") == "")
end
player:GetAttributeChangedSignal("Huevos"):Connect(refreshFirstEgg)
player:GetAttributeChangedSignal("MascotasVistas"):Connect(refreshFirstEgg)
refreshFirstEgg()

-- Amigos en el servidor (FriendService): invitar a alguien da dinero extra a los dos
local friends = Ui.menuTile(9, "amigos", "AMIGOS", Ui.Colors.blue, function()
	local ok, can = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
	if ok and can then
		showToast("👥 Si tu amigo entra por tu invitación, ¡los dos ganáis 🥚 x" .. Config.Referral.Eggs .. " huevos especiales!")
		pcall(SocialService.PromptGameInvite, SocialService, player)
	else
		showToast("Con amigos en tu servidor ganas hasta +" .. Config.Friends.Max * 100 .. " % de dinero · Si entran por tu invitación, 🥚 x" .. Config.Referral.Eggs .. " para los dos")
	end
end)
-- Premio por invitar (ReferralService): se ve en el propio botón
Ui.text(friends.button, "🥚 x" .. Config.Referral.Eggs, { Size = UDim2.fromOffset(46, 20), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 4, 0, -6), Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, ZIndex = 5 })
local function refreshFriends()
	local count = player:GetAttribute("Amigos") or 0
	friends.set("+" .. math.floor(Config.FriendBonus(math.max(count, 1)) * 100 + 0.5) .. " %", count > 0 and Ui.Role.action or Ui.Role.info)
end
player:GetAttributeChangedSignal("Amigos"):Connect(refreshFriends)
refreshFriends()

local hasAuto = Config.HasAutoSwing(player)
local toggleAuto -- más abajo
local autoButton
if isTouch then
	autoButton = Ui.menuTile(10, "auto", "AUTO", Ui.Colors.grey, function()
		toggleAuto()
	end)
else
	autoButton = Ui.button(gui, "", Ui.Colors.grey, { Size = UDim2.fromOffset(246, 44), Position = UDim2.new(0, 16, 0.5, 246) }, function()
		toggleAuto()
	end)
	Ui.reveal("auto", nil, function(open)
		autoButton.button.Visible = open and not player:GetAttribute("Cine")
	end)
	Ui.icon(autoButton.face, "auto", { Size = UDim2.fromOffset(34, 34), Position = UDim2.fromOffset(8, 2), ZIndex = 3 }, true)
	autoButton.label.Size = UDim2.new(1, -60, 0.64, 0)
	autoButton.label.Position = UDim2.new(0, 50, 0.2, 0)
end
local function refreshAuto()
	local on = hasAuto and player:GetAttribute("Auto")
	local text = not hasAuto and (isTouch and "Nivel " .. Config.AutoSwing.Level or "🔒 AUTO · Nivel " .. Config.AutoSwing.Level) or isTouch and (on and "AUTO: SÍ" or "AUTO: NO") or on and "AUTO: SÍ (Q)" or "AUTO: NO (Q)"
	autoButton.set(text, on and Ui.Role.action or hasAuto and Ui.Role.info or Ui.Role.off)
end
function toggleAuto()
	if hasAuto then
		player:SetAttribute("Auto", not player:GetAttribute("Auto")) -- lo mira ToolController
		refreshAuto()
	else
		showToast("🔒 Auto-golpe: llega al nivel " .. Config.AutoSwing.Level .. " o haz un rebirth")
	end
end
UserInputService.InputBegan:Connect(function(input, typing)
	if input.KeyCode == Enum.KeyCode.Q and not typing then
		toggleAuto()
	end
end)
local loaded = player:GetAttribute("Level") ~= nil
local function checkAuto()
	local has = Config.HasAutoSwing(player)
	-- Solo se celebra al ganarlo, no al entrar con él ya ganado
	if has and not hasAuto and loaded then
		showToast("🔨 ¡Auto-golpe desbloqueado! Pulsa AUTO y mira tu obra")
	end
	loaded = player:GetAttribute("Level") ~= nil
	hasAuto = has
	refreshAuto()
end
player:GetAttributeChangedSignal("Level"):Connect(checkAuto)
player:GetAttributeChangedSignal("Rebirths"):Connect(checkAuto)
refreshAuto()

-- Durante las cinemáticas solo quedan el dinero y el contrato (la cuadrícula la esconde Effects)
player:GetAttributeChangedSignal("Cine"):Connect(function()
	local show = not player:GetAttribute("Cine")
	refreshRight()
	if not isTouch then
		autoButton.button.Visible = show and Config.ButtonOpen(player, "auto")
	end
	refreshGoal()
	-- En la de la tienda, nada: taparía los mazos y a Paco
	local tour = player:GetAttribute("Cine") == "tienda"
	moneyPill.Visible = not tour
	levelBar.frame.Visible = not tour
	contractFrame.Visible = not tour
end)
-- Columna de luz sobre tu parcela (solo la ves tú)
local beacon = Instance.new("Part")
beacon.Name = "MiParcela"
beacon.Anchored = true
beacon.CanCollide = false
beacon.CanQuery = false
beacon.CanTouch = false
beacon.CastShadow = false
beacon.Material = Enum.Material.Neon
beacon.Color = Ui.Role.info -- informa; la columna dorada es solo la de la META (Vida)
beacon.Transparency = 0.75
beacon.Shape = Enum.PartType.Cylinder
beacon.Size = Vector3.new(160, 3, 3)
local beaconGui = Instance.new("BillboardGui")
beaconGui.Size = UDim2.fromOffset(220, 50)
beaconGui.StudsOffsetWorldSpace = Vector3.new(0, -40, 0)
beaconGui.AlwaysOnTop = true
beaconGui.Parent = beacon
Ui.text(beaconGui, "⬇ TU OBRA ⬇", { Size = UDim2.fromScale(1, 1), Font = Ui.TITLE })
local function placeBeacon()
	local center = player:GetAttribute("PlotCenter")
	if typeof(center) == "Vector3" then
		-- El cilindro va a lo largo de X: lo ponemos de pie
		beacon.CFrame = CFrame.new(center + Vector3.new(0, 80, 0)) * CFrame.Angles(0, 0, math.rad(90))
		beacon.Parent = workspace
	end
end
player:GetAttributeChangedSignal("PlotCenter"):Connect(placeBeacon)
placeBeacon()
-- La columna se esconde cuando ya estás en tu obra (con mirarlo unas veces por segundo basta)
task.spawn(function()
	while true do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local center = player:GetAttribute("PlotCenter")
		if root and typeof(center) == "Vector3" then
			local near = (Vector3.new(root.Position.X, 0, root.Position.Z) - center).Magnitude < 35
			beacon.Transparency = near and 1 or 0.75
			beaconGui.Enabled = not near
		end
		task.wait(0.2)
	end
end)

------------------------------------------------------------------
-- Tienda: carteles "✅ Tuyo" y escaparate girando
------------------------------------------------------------------

local shopSigns = {} -- [cartel o botón de comprar] = true: con 40 mazos, buscarlos cada vez costaba
local priced = {} -- los que dependen de si te llega el dinero: { letra, precio, ¿te llega? }

-- Verde, te llega; apagado, aún no. Es lo único que cambia al ganar dinero
local function paintPrices()
	local money = player:GetAttribute("Money") or 0
	for _, item in ipairs(priced) do
		local can = money >= item.price
		if can ~= item.can then
			item.can = can
			item.label.TextColor3 = can and Ui.Ink.good or Ui.Ink.off
		end
	end
end

local function refreshShopSigns()
	local owned = Ui.readSet("OwnedTools")
	local goal = Config.NextHammer(player:GetAttribute("OwnedTools"))
	local level, rebirths = player:GetAttribute("Level") or 1, player:GetAttribute("Rebirths") or 0
	table.clear(priced)
	for item in pairs(shopSigns) do
		local id = item:GetAttribute("ToolId")
		local cfg = Config.GetTool(id)
		if item:IsA("ProximityPrompt") and item:GetAttribute("Count") then
			-- Botones de comprar explosivos
			local count = item:GetAttribute("Count")
			item.ActionText = "Comprar " .. count .. " (" .. formatMoney(Config.ItemPrice(cfg, level, rebirths) * count) .. " $)"
		end
		local label = item:IsA("SurfaceGui") and item:FindFirstChild("Precio")
		if label and cfg then
			if owned[id] then
				label.Text = "✅ TUYO"
				label.TextColor3 = Ui.Ink.off
			elseif cfg.kind == "consumable" then
				local price = Config.ItemPrice(cfg, level, rebirths)
				label.Text = formatMoney(price) .. " $ · tienes " .. (player:GetAttribute("Item_" .. id) or 0)
				table.insert(priced, { label = label, price = price })
			elseif (cfg.rebirths or 0) > rebirths then
				label.Text = "🔒 " .. cfg.rebirths .. " rebirth" .. (cfg.rebirths == 1 and "" or "s")
				label.TextColor3 = Ui.Ink.off
			else
				local price = Config.ToolPrice(cfg, rebirths)
				label.Text = formatMoney(price) .. " $"
				if cfg == goal then
					label.TextColor3 = Ui.Role.goal -- el siguiente mazo que te conviene: el único dorado de la pared
				else
					table.insert(priced, { label = label, price = price })
				end
			end
		end
	end
	paintPrices()
end
local refreshSignsSoon = Ui.throttle(0.1, refreshShopSigns)
player:GetAttributeChangedSignal("Money"):Connect(Ui.throttle(0.2, paintPrices))
player.AttributeChanged:Connect(function(name)
	if name == "OwnedTools" or name == "Rebirths" or name == "Level" or string.find(name, "^Item_") then
		refreshSignsSoon()
	end
end)
task.spawn(function()
	local shop = workspace:WaitForChild("Tienda", 30)
	-- Solo se repasan los carteles si lo que ha llegado es un cartel (la tienda son miles de piezas)
	local function add(item)
		if item:GetAttribute("ToolId") then
			shopSigns[item] = true
			refreshSignsSoon()
		elseif item.Name == "Precio" then
			refreshSignsSoon() -- la letra puede llegar después que su cartel
		end
	end
	if shop then
		for _, item in ipairs(shop:GetDescendants()) do
			add(item)
		end
		shop.DescendantAdded:Connect(function(item)
			task.defer(add, item)
		end)
		shop.DescendantRemoving:Connect(function(item)
			shopSigns[item] = nil
		end)
	end
end)

-- El escaparate gira y flota (solo en tu pantalla: no gasta red)
local spinning = {} -- [model] = pivot original
local function addSpin(model)
	if model:IsA("Model") then
		spinning[model] = model:GetPivot()
	end
end
CollectionService:GetInstanceAddedSignal("ShopSpin"):Connect(addSpin)
CollectionService:GetInstanceRemovedSignal("ShopSpin"):Connect(function(model)
	spinning[model] = nil
end)
for _, model in ipairs(CollectionService:GetTagged("ShopSpin")) do
	addSpin(model)
end
-- Solo giran los que están cerca y delante de la cámara (son más de 40, con muchas piezas cada uno)
local SPIN_DISTANCE = isTouch and 60 or 80
local SPIN_STEP = isTouch and 1 / 30 or 0
local turning = {} -- los que giran ahora; se repasa 5 veces por segundo
local nextLook, sinceSpin = 0, 0
RunService.RenderStepped:Connect(function(dt: number)
	local t = os.clock()
	local camera = workspace.CurrentCamera
	if t >= nextLook and camera then
		nextLook = t + 0.2
		table.clear(turning)
		local eye, look = camera.CFrame.Position, camera.CFrame.LookVector
		for model, pivot in pairs(spinning) do
			local away = pivot.Position - eye
			-- (muy cerca, aunque quede de lado, puede verse)
			if away.Magnitude < SPIN_DISTANCE and (away.Magnitude < 14 or away:Dot(look) > 0) then
				turning[model] = pivot
			end
		end
	end
	sinceSpin += dt
	if sinceSpin < SPIN_STEP then
		return
	end
	sinceSpin = 0
	local bob = math.sin(t * 2) * 0.15
	for model, pivot in pairs(turning) do
		if model.Parent then
			model:PivotTo(CFrame.new(pivot.Position + Vector3.new(0, bob, 0)) * CFrame.Angles(0, t * 1.2, 0) * pivot.Rotation)
		end
	end
end)

------------------------------------------------------------------
-- Chat: quien tiene el pase VIP lleva una etiqueta dorada delante del nombre
------------------------------------------------------------------
TextChatService.OnIncomingMessage = function(message: TextChatMessage)
	local author = message.TextSource and Players:GetPlayerByUserId(message.TextSource.UserId)
	if not author or not Config.HasPass(author, "VIP") then
		return nil
	end
	local properties = Instance.new("TextChatMessageProperties")
	properties.PrefixText = "<font color='#FFCD3C'>[⭐ VIP]</font> " .. message.PrefixText
	return properties
end
