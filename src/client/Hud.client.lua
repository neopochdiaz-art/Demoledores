--[[
	Hud: la interfaz del jugador.
	- Tarjeta del jugador: dinero, rango y barra de nivel (arriba a la izquierda)
	- Contrato actual con barra de demolición (arriba en el centro)
	- Objetivo: qué tienes que hacer para subir de rango (abajo a la izquierda)
	- Avisos (debajo de la barra)
	- Pista para ir a la tienda
	Además actualiza los carteles de la tienda ("✔ Tuyo") y hace girar el escaparate.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local YELLOW = Color3.fromRGB(255, 200, 40)
local ORANGE = Color3.fromRGB(255, 130, 30)
local DARK = Color3.fromRGB(24, 24, 32)
local TITLE_FONT = Enum.Font.LuckiestGuy
local BODY_FONT = Enum.Font.GothamBold

------------------------------------------------------------------
-- Piezas de interfaz reutilizables
------------------------------------------------------------------

local function decorate(frame: GuiObject, radius: number?, strokeColor: Color3?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = strokeColor or Color3.fromRGB(10, 10, 14)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
end

local function gradient(frame: GuiObject, top: Color3, bottom: Color3)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(top, bottom)
	g.Rotation = 90
	g.Parent = frame
end

local function panel(parent, props)
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	for k, v in pairs(props) do
		f[k] = v
	end
	gradient(f, Color3.fromRGB(48, 48, 64), DARK)
	decorate(f)
	f.Parent = parent
	return f
end

local function label(parent, text: string, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = BODY_FONT
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextScaled = true
	l.Text = text
	for k, v in pairs(props or {}) do
		l[k] = v
	end
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Transparency = 0.3
	stroke.Parent = l
	l.Parent = parent
	return l
end

local function bar(parent, props, fillColor: Color3)
	local back = Instance.new("Frame")
	back.BackgroundColor3 = Color3.fromRGB(60, 60, 72)
	for k, v in pairs(props) do
		back[k] = v
	end
	back.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = back
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.Parent = back
	gradient(fill, fillColor, fillColor:Lerp(Color3.new(0, 0, 0), 0.35))
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(1, 0)
	c2.Parent = fill
	return back, fill
end

local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

-- Escala toda la interfaz en pantallas pequeñas (móvil)
local uiScale = Instance.new("UIScale")
uiScale.Parent = gui
local function fitScreen()
	local camera = workspace.CurrentCamera
	if camera then
		-- En pantallas táctiles, botones algo más grandes para los dedos
		local smallest = game:GetService("UserInputService").TouchEnabled and 0.72 or 0.6
		uiScale.Scale = math.clamp(camera.ViewportSize.Y / 720, smallest, 1.15)
	end
end
fitScreen()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScreen)
end

------------------------------------------------------------------
-- Tarjeta del jugador: dinero, rango y nivel
------------------------------------------------------------------

-- A la izquierda, a media altura: arriba a la izquierda está el chat de Roblox.
-- En el móvil el chat ocupa el 40 % izquierdo: dinero y contrato van a su derecha
local isTouch = game:GetService("UserInputService").TouchEnabled and not game:GetService("UserInputService").KeyboardEnabled
local function topCenter(width: number, y: number): UDim2
	return isTouch and UDim2.new(0.4, 20 + (320 - width) / 2, 0, y) or UDim2.new(0.5, -width / 2, 0, y)
end
local card = panel(gui, isTouch and { Size = UDim2.fromOffset(320, 62), Position = topCenter(320, -60) } or { Size = UDim2.fromOffset(250, 104), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 0.5, -6) })
local moneyLabel = label(card, "💰 0 $", {
	Name = "Dinero", -- Effects manda aquí las monedas
	Size = isTouch and UDim2.new(0.5, -16, 0, 36) or UDim2.new(1, -24, 0, 40),
	Position = UDim2.fromOffset(12, 8),
	Font = TITLE_FONT,
	TextColor3 = YELLOW,
	TextXAlignment = Enum.TextXAlignment.Left,
})
local rankLabel = label(card, "Aprendiz", {
	Size = isTouch and UDim2.new(0.5, -12, 0, 24) or UDim2.new(1, -24, 0, 22),
	Position = isTouch and UDim2.new(0.5, 0, 0, 14) or UDim2.fromOffset(12, 50),
	TextXAlignment = Enum.TextXAlignment.Left,
})
local _, levelFill = bar(card, { Size = UDim2.new(1, -24, 0, 14), Position = isTouch and UDim2.fromOffset(12, 46) or UDim2.fromOffset(12, 78) }, ORANGE)

local formatMoney = Config.FormatMoney

-- Salta un poco cada vez que sumas dinero
local moneyPop = Instance.new("UIScale")
moneyPop.Parent = moneyLabel

local shownMoney = 0
local moneyTween = nil
local counter = Instance.new("NumberValue")
counter.Changed:Connect(function(v)
	shownMoney = v
	moneyLabel.Text = "💰 " .. formatMoney(v) .. " $"
end)
local function refreshMoney()
	local target = player:GetAttribute("Money") or 0
	-- El número sube contando, como en una tragaperras
	if moneyTween then
		moneyTween:Cancel()
	end
	counter.Value = shownMoney
	if target > shownMoney then
		-- Espera a que lleguen las monedas
		task.delay(0.35, function()
			moneyPop.Scale = 1.18
			TweenService:Create(moneyPop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end)
	end
	moneyTween = TweenService:Create(counter, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { Value = target })
	moneyTween:Play()
end
player:GetAttributeChangedSignal("Money"):Connect(refreshMoney)
refreshMoney()

------------------------------------------------------------------
-- Objetivo
------------------------------------------------------------------

local goal = panel(gui, { Visible = not isTouch, Size = UDim2.fromOffset(250, 84), Position = UDim2.new(0, 12, 0.5, 6) })
label(goal, "🎯 OBJETIVO", {
	Size = UDim2.new(1, -24, 0, 22),
	Position = UDim2.fromOffset(12, 6),
	Font = TITLE_FONT,
	TextColor3 = ORANGE,
	TextXAlignment = Enum.TextXAlignment.Left,
})
local goalLabel = label(goal, "", {
	Size = UDim2.new(1, -24, 0, 44),
	TextWrapped = true,
	Position = UDim2.fromOffset(12, 32),
	Font = Enum.Font.Gotham,
	TextXAlignment = Enum.TextXAlignment.Left,
})

local function refreshLevel()
	local level = player:GetAttribute("Level") or 1
	rankLabel.Text = "⭐ Nivel " .. level .. " · " .. (player:GetAttribute("Rank") or Config.GetRank(level))
	local maxLevel = #Config.Contracts + 1
	TweenService:Create(levelFill, TweenInfo.new(0.5), {
		Size = UDim2.fromScale(math.clamp((level - 1) / (maxLevel - 1), 0.03, 1), 1),
	}):Play()
	local contract = Config.Contracts[level]
	local hammer = Config.NextHammer(player:GetAttribute("OwnedTools"))
	local missing = (player:GetAttribute("RebirthCost") or math.huge) - (player:GetAttribute("Money") or 0)
	if not contract and missing <= 0 then
		goalLabel.Text = "¡Ya puedes hacer REBIRTH! Pulsa el botón azul 🔁"
	elseif hammer and (player:GetAttribute("Money") or 0) >= hammer.price then
		goalLabel.Text = "¡Ya puedes comprar el " .. hammer.name .. "! Ve a la TIENDA"
	elseif contract then
		goalLabel.Text = "Demuele: " .. contract.name .. " → serás " .. Config.GetRank(level + 1)
	else
		goalLabel.Text = "Te faltan " .. formatMoney(missing) .. " $ para hacer REBIRTH"
	end
end
player:GetAttributeChangedSignal("Level"):Connect(refreshLevel)
player:GetAttributeChangedSignal("Rank"):Connect(refreshLevel)
player:GetAttributeChangedSignal("Money"):Connect(refreshLevel)
player:GetAttributeChangedSignal("OwnedTools"):Connect(refreshLevel)
refreshLevel()

------------------------------------------------------------------
-- Contrato actual
------------------------------------------------------------------

local contractWidth = isTouch and 320 or 360
local contractFrame = panel(gui, { Size = UDim2.fromOffset(contractWidth, 74), Position = topCenter(contractWidth, 12) })
local contractLabel = label(contractFrame, "Cargando obra...", {
	Size = UDim2.new(1, -20, 0, 26),
	Position = UDim2.fromOffset(10, 6),
	Font = TITLE_FONT,
})
local barBack, barFill = bar(contractFrame, { Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 38) }, YELLOW)
local barText = label(barBack, "0%", { Size = UDim2.fromScale(1, 1), ZIndex = 2 })

Remotes.BuildingProgress.OnClientEvent:Connect(function(name: string, percent: number, reward: number, rebirths: number?)
	-- Con rebirths: sus estrellas y el color de su estilo de edificio
	local theme = Config.RebirthTheme(rebirths or 0)
	contractLabel.TextColor3 = theme and theme.color or Color3.new(1, 1, 1)
	contractLabel.Text = (theme and Config.RebirthStars(rebirths) or "🏗️") .. " " .. name .. " · " .. formatMoney(reward) .. " $"
	local value = math.clamp(percent / Config.Demolition.CompletePercent, 0, 1)
	TweenService:Create(barFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(value, 1) }):Play()
	barText.Text = math.floor(value * 100) .. "%"
end)

------------------------------------------------------------------
-- Hora dorada: cuenta atrás debajo del contrato (EventService)
------------------------------------------------------------------

-- Anclado por el centro: así no se tuerce al encoger y crecer
local golden = panel(gui, { Size = UDim2.fromOffset(230, 30), AnchorPoint = Vector2.new(0.5, 0.5), Position = topCenter(230, 91) + UDim2.fromOffset(115, 15) })
local goldenLabel = label(golden, "", { Size = UDim2.new(1, -16, 1, -8), Position = UDim2.fromOffset(8, 4) })
local goldenScale = Instance.new("UIScale")
goldenScale.Parent = golden
task.spawn(function()
	while true do
		local now = workspace:GetServerTimeNow()
		local finish = workspace:GetAttribute("DoradaFin") or 0
		local active = finish > now
		local left = math.max(0, math.ceil((active and finish or workspace:GetAttribute("DoradaProxima") or now) - now))
		local clock = string.format("%d:%02d", math.floor(left / 60), left % 60)
		goldenLabel.Text = active and "🌟 ¡DINERO x" .. Config.GoldenHour.Multiplier .. "!  " .. clock or "🌟 Hora dorada en " .. clock
		goldenLabel.TextColor3 = active and YELLOW or Color3.fromRGB(190, 190, 205)
		goldenScale.Scale = active and 1 + (left % 2) * 0.08 or 0.85 -- late mientras dura
		task.wait(0.5)
	end
end)

------------------------------------------------------------------
-- Avisos
------------------------------------------------------------------

-- Van en su propia capa: si no, una ventana abierta los taparía
local toastGui = Instance.new("ScreenGui")
toastGui.Name = "DemoledoresAvisos"
toastGui.DisplayOrder = 10
toastGui.ResetOnSpawn = false
toastGui.Parent = gui.Parent
local toastFit = Instance.new("UIScale")
toastFit.Scale = uiScale.Scale
toastFit.Parent = toastGui
uiScale:GetPropertyChangedSignal("Scale"):Connect(function()
	toastFit.Scale = uiScale.Scale
end)
local toast = panel(toastGui, {
	Size = UDim2.fromOffset(560, 48),
	Position = UDim2.new(0.5, -280, 0, 96), -- tapa la cuenta atrás un momento
	Visible = false,
})
local toastLabel = label(toast, "", { Size = UDim2.new(1, -20, 1, -10), Position = UDim2.fromOffset(10, 5), TextColor3 = YELLOW })
local toastScale = Instance.new("UIScale")
toastScale.Parent = toast
local toastId = 0
local function showToast(text: string)
	toastId += 1
	local myId = toastId
	toastLabel.Text = text
	toast.Visible = true
	toastScale.Scale = 0.6
	TweenService:Create(toastScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(3, function()
		if toastId == myId then
			toast.Visible = false
		end
	end)
end
Remotes.Notify.OnClientEvent:Connect(showToast)

------------------------------------------------------------------
-- Botones de viaje: a tu parcela y a la tienda
------------------------------------------------------------------

local function travelButton(text: string, order: number, color: Color3, where: string)
	local button = Instance.new("TextButton")
	button.Size = UDim2.fromOffset(180, 50)
	-- A la derecha, a media altura: arriba a la derecha está la lista de jugadores
	button.AnchorPoint = Vector2.new(1, 0.5)
	-- Hay 4 botones en columna: estos 2 y STATS / REBIRTH (Progress.client.lua)
	button.Position = UDim2.new(1, -12, 0.5, (order - 2.5) * 60 - (isTouch and 45 or 0))
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	button.Text = ""
	button.AutoButtonColor = true
	gradient(button, color, color:Lerp(Color3.new(0, 0, 0), 0.3))
	decorate(button)
	button.Parent = gui
	label(button, text, { Size = UDim2.new(1, -16, 1, -14), Position = UDim2.fromOffset(8, 7), Font = TITLE_FONT })
	local scale = Instance.new("UIScale")
	scale.Parent = button
	button.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.15), { Scale = 1.07 }):Play()
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.15), { Scale = 1 }):Play()
	end)
	button.Activated:Connect(function()
		Remotes.Teleport:FireServer(where)
	end)
	return button
end
local plotButton = travelButton("🏗️ MI OBRA", 1, ORANGE, "plot")
local shopButton = travelButton("🛒 TIENDA", 2, Color3.fromRGB(70, 170, 90), "shop")

------------------------------------------------------------------
-- Auto-golpe y bonus de amigos
------------------------------------------------------------------

-- En el ordenador, debajo de los iconos de la izquierda. En el móvil ahí va el
-- joystick: el auto-golpe va encima de los iconos y los amigos, debajo de la hora dorada
local GRAY = Color3.fromRGB(90, 95, 115)
local GREEN = Color3.fromRGB(70, 170, 90)
local autoButton = Instance.new("TextButton")
autoButton.Size = UDim2.fromOffset(154, 38)
autoButton.Position = UDim2.new(0, 12, 0.5, isTouch and -38 or 170)
autoButton.BackgroundColor3 = Color3.new(1, 1, 1)
autoButton.Text = ""
gradient(autoButton, GRAY, GRAY)
decorate(autoButton, 10)
autoButton.Parent = gui
local autoLabel = label(autoButton, "", { Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 6), Font = TITLE_FONT })
local hasAuto = Config.HasAutoSwing(player)
local function refreshAuto()
	local on = hasAuto and player:GetAttribute("Auto")
	local color = on and GREEN or GRAY
	autoButton:FindFirstChildOfClass("UIGradient").Color = ColorSequence.new(color, color:Lerp(Color3.new(0, 0, 0), 0.35))
	autoLabel.Text = not hasAuto and "🔒 AUTO · Nivel " .. Config.AutoSwing.Level
		or (on and "🔨 AUTO: SÍ" or "🔨 AUTO: NO") .. (isTouch and "" or " (Q)")
end
local function toggleAuto()
	if hasAuto then
		player:SetAttribute("Auto", not player:GetAttribute("Auto")) -- lo mira ToolController
		refreshAuto()
	else
		showToast("🔒 Auto-golpe: llega al nivel " .. Config.AutoSwing.Level .. " o haz un rebirth")
	end
end
autoButton.Activated:Connect(toggleAuto)
game:GetService("UserInputService").InputBegan:Connect(function(input, typing)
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

-- Amigos en el servidor (FriendService)
local friendsPanel = panel(gui, {
	Size = UDim2.fromOffset(190, 38),
	Position = isTouch and topCenter(190, 124) or UDim2.new(0, 174, 0.5, 170),
})
local friendsLabel = label(friendsPanel, "", { Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 6) })
local function refreshFriends()
	local count = player:GetAttribute("Amigos") or 0
	friendsPanel.Visible = (count > 0 or not isTouch) and not player:GetAttribute("Cine") -- en el móvil hay poco sitio
	local bonus = math.floor(Config.FriendBonus(math.max(count, 1)) * 100 + 0.5)
	friendsLabel.Text = count > 0 and "👥 Amigos: +" .. bonus .. " % 💰" or "👥 Con amigos +" .. bonus .. " %"
	friendsLabel.TextColor3 = count > 0 and Color3.fromRGB(130, 255, 140) or Color3.fromRGB(190, 190, 205)
end
player:GetAttributeChangedSignal("Amigos"):Connect(refreshFriends)
refreshFriends()

-- Durante las cinemáticas solo quedan el dinero y el contrato
player:GetAttributeChangedSignal("Cine"):Connect(function()
	local show = not player:GetAttribute("Cine")
	plotButton.Visible = show
	shopButton.Visible = show
	autoButton.Visible = show
	goal.Visible = show and not isTouch
	-- En la de la tienda, nada: taparía los mazos y a Paco
	local tour = player:GetAttribute("Cine") == "tienda"
	card.Visible = not tour
	contractFrame.Visible = not tour
	golden.Visible = not tour
	refreshFriends()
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
beacon.Color = YELLOW
beacon.Transparency = 0.75
beacon.Shape = Enum.PartType.Cylinder
beacon.Size = Vector3.new(160, 3, 3)
local beaconGui = Instance.new("BillboardGui")
beaconGui.Size = UDim2.fromOffset(220, 50)
beaconGui.StudsOffsetWorldSpace = Vector3.new(0, -40, 0)
beaconGui.AlwaysOnTop = true
beaconGui.Parent = beacon
label(beaconGui, "⬇ TU OBRA ⬇", { Size = UDim2.fromScale(1, 1), Font = TITLE_FONT, TextColor3 = YELLOW })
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
-- La columna se esconde cuando ya estás en tu obra
RunService.Heartbeat:Connect(function()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local center = player:GetAttribute("PlotCenter")
	if root and typeof(center) == "Vector3" then
		local near = (Vector3.new(root.Position.X, 0, root.Position.Z) - center).Magnitude < 35
		beacon.Transparency = near and 1 or 0.75
		beaconGui.Enabled = not near
	end
end)

------------------------------------------------------------------
-- Tienda: carteles "✔ Tuyo" y escaparate girando
------------------------------------------------------------------

local function ownedSet()
	local owned = {}
	for id in string.gmatch(player:GetAttribute("OwnedTools") or "", "[^,]+") do
		owned[id] = true
	end
	return owned
end

local shopSigns = {} -- carteles y botones de comprar: con 40 mazos, buscarlos cada vez costaba

local function refreshShopSigns()
	local owned = ownedSet()
	local money = player:GetAttribute("Money") or 0
	local function itemPrice(item)
		return Config.ItemPrice(item, player:GetAttribute("Level") or 1, player:GetAttribute("Rebirths") or 0)
	end
	for _, billboard in ipairs(shopSigns) do
		-- Botones de comprar explosivos
		if billboard:IsA("ProximityPrompt") and billboard:GetAttribute("Count") then
			local count = billboard:GetAttribute("Count")
			local total = itemPrice(Config.GetTool(billboard:GetAttribute("ToolId"))) * count
			billboard.ActionText = "Comprar " .. count .. " (" .. formatMoney(total) .. " $)"
		end
		if billboard:IsA("SurfaceGui") and billboard:GetAttribute("ToolId") then
			local id = billboard:GetAttribute("ToolId")
			local cfg = Config.GetTool(id)
			local price = billboard:FindFirstChild("Precio")
			if price and cfg then
				if owned[id] then
					price.Text = "✔ TUYO"
					price.TextColor3 = Color3.fromRGB(120, 255, 120)
				elseif cfg.kind == "consumable" then
					local have = player:GetAttribute("Item_" .. id) or 0
					price.Text = formatMoney(itemPrice(cfg)) .. " $ · tienes " .. have
				elseif (cfg.rebirths or 0) > (player:GetAttribute("Rebirths") or 0) then
					price.Text = "🔒 " .. cfg.rebirths .. " rebirth" .. (cfg.rebirths == 1 and "" or "s")
					price.TextColor3 = Color3.fromRGB(150, 200, 255)
				else
					price.Text = formatMoney(cfg.price) .. " $"
					price.TextColor3 = money >= cfg.price and Color3.fromRGB(255, 210, 60) or Color3.fromRGB(255, 110, 110)
				end
			end
		end
	end
end
player.AttributeChanged:Connect(function(name)
	if name == "Money" or name == "OwnedTools" or name == "Rebirths" or name == "Level" or string.find(name, "^Item_") then
		refreshShopSigns()
	end
end)
task.spawn(function()
	local shop = workspace:WaitForChild("Tienda", 30)
	local function add(item)
		if item:GetAttribute("ToolId") then
			table.insert(shopSigns, item)
		end
	end
	if shop then
		for _, item in ipairs(shop:GetDescendants()) do
			add(item)
		end
		shop.DescendantAdded:Connect(function(item)
			task.defer(function()
				add(item)
				refreshShopSigns()
			end)
		end)
	end
	refreshShopSigns()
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
RunService.RenderStepped:Connect(function()
	local t = os.clock()
	local bob = math.sin(t * 2) * 0.15
	for model, pivot in pairs(spinning) do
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
