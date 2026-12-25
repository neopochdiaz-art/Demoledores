--[[
	Shop (cliente): el catálogo con todos los mazos.
	Se abre en la tienda, en el mostrador de Paco o en cualquier mazo del escaparate
	(los botones que tienen el atributo OpenCatalog).
	Cada tarjeta enseña el mazo en 3D, su daño, su alcance y el precio.
	Al comprar, el servidor lo comprueba todo (ToolService.Buy).
	Además: la ventana de lo que se compra con Robux (pases y packs). Se abre en su puesto de la
	tienda y en el de la montaña de huevos (atributo OpenRobux de sus botones).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))
local Pets = require(Shared:WaitForChild("Pets"))
local PetModels = require(Shared:WaitForChild("PetModels"))
local EggPanel = require(Shared:WaitForChild("EggPanel"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local window = Ui.window({
	id = "catalogo",
	gui = "DemoledoresCatalogo",
	size = Vector2.new(880, 560),
	title = "MAZOS",
	icon = "mazo",
	color = Ui.Colors.blue,
	near = { Config.Shop.Position, 52 },
})
local moneyLabel = Ui.pill(window.header, "moneda", { Size = UDim2.fromOffset(190, 34), Position = UDim2.new(1, -250, 0, 13) })
local list = Ui.grid(window.body, Vector2.new(194, 232), 10, { Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 6) })

------------------------------------------------------------------
-- Tarjetas
------------------------------------------------------------------

local cards = {} -- [hammerId] = { cfg, button, edge }
local previews = ReplicatedStorage:WaitForChild("MazosVista", 60)

-- Foto 3D del mazo dentro de la tarjeta
local function preview(parent, cfg)
	local viewport = Ui.new("ViewportFrame", parent, {
		Size = UDim2.new(1, -12, 0, 112),
		Position = UDim2.fromOffset(6, 6),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 180),
		LightColor = Color3.fromRGB(255, 245, 230),
		LightDirection = Vector3.new(-1, -1, -0.6),
	})
	local source = previews and previews:FindFirstChild(cfg.id)
	if not source then
		return
	end
	local model = source:Clone()
	-- Tumbado en diagonal, como en las tiendas de los simuladores
	model:PivotTo(CFrame.Angles(0, 0, math.rad(-38)) * CFrame.Angles(0, math.rad(58), 0))
	model.Parent = viewport
	local center, size = model:GetBoundingBox()
	local distance = math.max(size.X, size.Y, size.Z) * 1.42
	local middle = center.Position + Vector3.new(0, 0.25, 0)
	viewport.CurrentCamera = Ui.new("Camera", viewport, { FieldOfView = 40, CFrame = CFrame.lookAt(middle + Vector3.new(0, 0.3, distance), middle) })
end

local function ownedSet()
	local owned = {}
	for id in string.gmatch(player:GetAttribute("OwnedTools") or "", "[^,]+") do
		owned[id] = true
	end
	return owned
end

local function refresh()
	local owned = ownedSet()
	local carried = player:GetAttribute("MazoPuesto")
	local money = player:GetAttribute("Money") or 0
	local rebirths = player:GetAttribute("Rebirths") or 0
	moneyLabel.Text = Ui.short(money) .. " $"
	for id, card in pairs(cards) do
		local cfg = card.cfg
		if carried == id then
			card.button.set("LO LLEVAS", Ui.Colors.dark)
		elseif owned[id] then
			card.button.set("LLEVAR", Ui.Colors.blue)
		elseif cfg.vip then
			card.button.set("⭐ PASE VIP", Ui.Colors.orange)
		elseif cfg.gift then
			card.button.set("🎁 10 MIN", Ui.Colors.pink)
		elseif cfg.rebirths > rebirths then
			card.button.set("🔒 " .. cfg.rebirths .. " REBIRTH" .. (cfg.rebirths == 1 and "" or "S"), Ui.Colors.grey)
		else
			local price = Config.ToolPrice(cfg, rebirths)
			card.button.set(Ui.short(price) .. " $", money >= price and Ui.Colors.green or Ui.Colors.red)
		end
		card.edge.Color = carried == id and Ui.Colors.green or Ui.OUTLINE
		card.edge.Thickness = carried == id and 5 or 3
	end
end

local buying = false
local function buy(cfg)
	if buying then
		return
	end
	buying = true
	pcall(function()
		if ownedSet()[cfg.id] then
			Remotes:WaitForChild("EquipTool"):InvokeServer(cfg.id)
		elseif cfg.vip then
			for _, pass in ipairs(Config.GamePasses) do
				if pass.key == "VIP" then
					MarketplaceService:PromptGamePassPurchase(player, pass.id)
				end
			end
		else
			Remotes.BuyTool:InvokeServer(cfg.id)
		end
	end)
	buying = false
	refresh()
end

local vipOn = false -- el Mazo VIP solo sale si el pase VIP está activo
for _, pass in ipairs(Config.GamePasses) do
	vipOn = vipOn or (pass.key == "VIP" and pass.id ~= 0)
end
for order, cfg in ipairs(Config.HammersByPower) do
	if cfg.vip and not vipOn then
		continue
	end
	local card = Ui.panel(list, cfg.vip and Color3.fromRGB(230, 170, 40) or cfg.rebirths > 0 and Color3.fromRGB(140, 84, 220) or Color3.fromRGB(96, 150, 235), 14, { LayoutOrder = order })
	local edge = Ui.outline(card, 3)
	preview(card, cfg)
	Ui.text(card, cfg.name, { Size = UDim2.new(1, -12, 0, 24), Position = UDim2.fromOffset(6, 118), Font = Ui.TITLE })
	Ui.text(card, "💥 " .. cfg.damage .. "   ⭕ " .. cfg.radius, { Size = UDim2.new(1, -12, 0, 24), Position = UDim2.fromOffset(6, 146), TextColor3 = Color3.fromRGB(255, 240, 150) })
	cards[cfg.id] = {
		cfg = cfg,
		edge = edge,
		button = Ui.button(card, "", Ui.Colors.green, { Size = UDim2.new(1, -16, 0, 46), Position = UDim2.new(0, 8, 1, -54) }, function()
			buy(cfg)
		end),
	}
end

------------------------------------------------------------------
-- ROBUX: lo que se compra con Robux. Cada puesto enseña lo suyo (stand, en Config): el del
-- fondo de la tienda y el de al lado de Lola, en los huevos. "Para siempre" = pases (Config.GamePasses); "Packs" = productos
-- (Config.DevProducts). En el juego publicado solo salen los que tienen id; en Studio
-- salen todos como vista previa, sin comprar de verdad.
------------------------------------------------------------------

local PREVIEW = RunService:IsStudio()
local activePasses, activeProducts = {}, {}
for _, pass in ipairs(Config.GamePasses) do
	if pass.id ~= 0 or PREVIEW then
		table.insert(activePasses, pass)
	end
end
for _, product in ipairs(Config.DevProducts) do
	if product.id ~= 0 or PREVIEW then
		table.insert(activeProducts, product)
	end
end

local robuxWindow = nil
local STANDS = { tienda = "⭐ VIP Y PACKS", huevos = "🍀 SUERTE Y MASCOTAS" }
local stand = "tienda" -- el puesto que tienes abierto

-- Qué puede salir de los huevos de un pack y con qué probabilidad, ANTES de comprarlo (lo
-- piden las normas de Roblox). Es el huevo que le tocaría ahora mismo (como en RewardService)
local prizeWindow = Ui.window({ id = "premios", gui = "DemoledoresPremios", size = Vector2.new(400, 560), title = "PREMIOS", icon = "huevo", color = Ui.Colors.pink, order = 6 })
local prizePanel = EggPanel.new(prizeWindow.body, { Size = UDim2.new(1, -16, 1, -16), Position = UDim2.fromOffset(8, 8) })
local backToRobux = false
local function packEgg(product)
	local contract = Config.Contracts[math.clamp(player:GetAttribute("Level") or 1, 1, #Config.Contracts)]
	return Pets.GiftEgg(contract.reward * (product.eggPower or 1))
end
local function showPrizes(product)
	backToRobux = robuxWindow ~= nil and robuxWindow.gui.Enabled
	prizePanel.show(packEgg(product), "x" .. product.eggs .. " huevos como este")
	prizeWindow.open()
end
prizeWindow.gui:GetPropertyChangedSignal("Enabled"):Connect(function()
	if not prizeWindow.gui.Enabled and backToRobux and player:GetAttribute("Ventana") == "premios" then
		backToRobux = false
		robuxWindow.open() -- se cierra con la X: de vuelta a la tienda
	end
end)
if #activePasses + #activeProducts > 0 then
	robuxWindow = Ui.window({
		id = "robux",
		gui = "DemoledoresRobuxVentana",
		size = Vector2.new(880, 560),
		title = STANDS.tienda,
		color = Ui.Colors.green,
	})
	local scroll = Ui.new("ScrollingFrame", robuxWindow.body, {
		Size = UDim2.new(1, -12, 1, -12),
		Position = UDim2.fromOffset(6, 6),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	})
	Ui.new("UIListLayout", scroll, { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center })
	if PREVIEW then
		local note = Ui.panel(scroll, Ui.Colors.yellow, 12, { Size = UDim2.new(1, -16, 0, 40), LayoutOrder = 0 })
		Ui.text(note, "👀 Vista previa de Studio: aquí las compras no son de verdad", { Size = UDim2.new(1, -20, 1, -8), Position = UDim2.fromOffset(10, 4), TextColor3 = Ui.OUTLINE })
		note:FindFirstChildWhichIsA("TextLabel"):FindFirstChildOfClass("UIStroke").Enabled = false
	end
	-- Un título y debajo sus tarjetas, 3 por fila
	local shows = {} -- lo que hay que repasar al cambiar de puesto
	local function sells(entry): boolean
		return string.find(" " .. (entry.stand or "tienda") .. " ", " " .. stand .. " ", 1, true) ~= nil
	end
	local function section(order: number, title: string)
		local header = Ui.text(scroll, title, { Size = UDim2.new(1, -16, 0, 34), LayoutOrder = order, Font = Ui.TITLE, TextXAlignment = Enum.TextXAlignment.Left })
		local grid = Ui.new("Frame", scroll, { Size = UDim2.new(1, -16, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = order + 1 })
		Ui.new("UIGridLayout", grid, { CellSize = UDim2.fromOffset(266, 240), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center })
		-- Sin nada que vender aquí, ni el título
		local function check()
			local any = false
			for _, card in ipairs(grid:GetChildren()) do
				any = any or card:IsA("GuiObject") and card.Visible
			end
			header.Visible, grid.Visible = any, any
		end
		return grid, check
	end
	-- Tarjeta de un pase o de un producto. bought() = si ya lo tiene
	local function robuxCard(parent, entry, order: number, color: Color3, infoType: Enum.InfoType, bought: () -> boolean, onBuy: () -> ())
		local card = Ui.panel(parent, color, 16, { LayoutOrder = order })
		Ui.outline(card, 4, Ui.Colors.yellow)
		local icon = Ui.text(card, entry.icon, { Size = UDim2.new(1, 0, 0, 58), Position = UDim2.fromOffset(0, 6) })
		Ui.text(card, entry.name, { Size = UDim2.new(1, -20, 0, 28), Position = UDim2.fromOffset(10, 66), Font = Ui.TITLE })
		Ui.text(card, entry.text, { Size = UDim2.new(1, -24, 0, 50), Position = UDim2.fromOffset(12, 96), TextWrapped = true })
		local price = "\u{E002} " .. (entry.price or "") -- símbolo de Robux
		local button
		button = Ui.button(card, price, Ui.Colors.green, { Size = UDim2.new(1, -20, 0, 48), Position = UDim2.new(0, 10, 1, -56) }, function()
			if entry.id == 0 then
				button.set("VISTA PREVIA", Ui.Colors.grey) -- en Studio, sin id: no se compra
				task.delay(1.2, function()
					button.set(price, Ui.Colors.green)
				end)
			elseif not bought() then
				onBuy()
			end
		end)
		local function show()
			local has = bought()
			button.set(has and "TUYO" or price, has and Ui.Colors.dark or Ui.Colors.green)
		end
		show()
		if entry.id ~= 0 then
			task.spawn(function()
				local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, entry.id, infoType)
				if ok and (info.IconImageAssetId or 0) ~= 0 then
					-- El mismo icono que se ve en la página de Roblox
					local image = Ui.new("ImageLabel", card, { Size = UDim2.fromOffset(60, 60), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 5), BackgroundTransparency = 1, Image = "rbxassetid://" .. info.IconImageAssetId })
					Ui.round(image, 30)
					icon.Visible = false
				end
				if ok and info.PriceInRobux then
					price = "\u{E002} " .. info.PriceInRobux -- el precio de verdad, por si lo han cambiado
					show()
				end
			end)
		end
		return card, show
	end
	if #activePasses > 0 then
		local grid, check = section(10, "⭐ PARA SIEMPRE  ·  se paga una vez y es tuyo siempre")
		for order, pass in ipairs(activePasses) do
			local card, show = robuxCard(grid, pass, order, Ui.Colors.orange, Enum.InfoType.GamePass, function()
				return Config.HasPass(player, pass.key)
			end, function()
				MarketplaceService:PromptGamePassPurchase(player, pass.id)
			end)
			player:GetAttributeChangedSignal("Pases"):Connect(show)
			table.insert(shows, function()
				card.Visible = sells(pass)
			end)
		end
		table.insert(shows, check)
	end
	if #activeProducts > 0 then
		local grid, check = section(20, "📦 PACKS  ·  se gastan al usarlos y se pueden volver a comprar")
		for order, product in ipairs(activeProducts) do
			local card = robuxCard(grid, product, order, product.once and Ui.Colors.pink or Ui.Colors.blue, Enum.InfoType.Product, function()
				return false
			end, function()
				if not (product.random and player:GetAttribute("SinAzar")) then
					MarketplaceService:PromptProductPurchase(player, product.id)
				end
			end)
			-- El pack de inicio desaparece cuando ya lo has comprado. Y lo que da premios al
			-- azar no sale donde no se puede comprar (atributo SinAzar, lo pone RewardService)
			local function hide()
				card.Visible = sells(product) and not (product.once and player:GetAttribute("Pack" .. product.key)) and not (product.random and player:GetAttribute("SinAzar"))
			end
			table.insert(shows, hide)
			if product.eggs then
				Ui.button(card, "PREMIOS", Ui.Colors.purple, { Size = UDim2.fromOffset(92, 34), Position = UDim2.new(1, -100, 0, 8) }, function()
					showPrizes(product)
				end)
			end
			-- El dinero que da, en grande: cantidad fija, igual para todos
			if product.money then
				Ui.text(card, "+" .. Config.FormatMoney(product.money) .. " $", { Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 148), Font = Ui.TITLE, TextColor3 = Color3.fromRGB(130, 240, 140) })
			end
			player:GetAttributeChangedSignal("Pack" .. product.key):Connect(hide)
		end
		table.insert(shows, check)
	end

	local function refreshStand()
		robuxWindow.title.Text = STANDS[stand]
		for _, item in ipairs(shows) do
			item()
		end
	end
	robuxWindow.onOpen = refreshStand
	player:GetAttributeChangedSignal("SinAzar"):Connect(refreshStand)
	refreshStand()
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local place = prompt:GetAttribute("OpenRobux")
		if place then
			stand = STANDS[place] and place or "tienda"
			scroll.CanvasPosition = Vector2.zero
			robuxWindow.open()
		end
	end)
end

------------------------------------------------------------------
-- Abrir
------------------------------------------------------------------

function window.onOpen()
	refresh()
	-- Baja hasta el siguiente mazo que puedes comprar
	local owned = ownedSet()
	for order, cfg in ipairs(Config.HammersByPower) do
		if not owned[cfg.id] and cfg.rebirths == 0 and not cfg.vip and not cfg.gift then
			list.CanvasPosition = Vector2.new(0, math.max(0, math.floor((order - 1) / 4) - 1) * 242)
			break
		end
	end
end
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt:GetAttribute("OpenCatalog") then
		window.open()
	end
end)
player.AttributeChanged:Connect(function(name)
	if window.gui.Enabled and (name == "Money" or name == "OwnedTools" or name == "MazoPuesto" or name == "Rebirths") then
		refresh()
	end
end)
-- OFERTA DE BIENVENIDA (pack de inicio), para principiantes: sale sola a los
-- Config.StarterOfferMinutes de entrar, una vez al día, hasta comprarla o hacer un rebirth.
-- Nunca en una cinemática ni con una ventana abierta. Se cierra con la X y sigue en los
-- puestos. Sin cuentas atrás ni precios inventados.
local function starterProduct()
	for _, product in ipairs(Config.DevProducts) do
		if product.key == "Inicio" then
			return product
		end
	end
	return nil
end
local function showStarterOffer(product)
	local gui = Ui.new("ScreenGui", nil, { Name = "DemoledoresOferta", ResetOnSpawn = false, DisplayOrder = 4 })
	Ui.fit(gui)
	local card = Ui.panel(gui, Ui.Colors.pink, 20, { Size = UDim2.fromOffset(420, 250), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52) })
	Ui.outline(card, 4)
	local scale = Ui.new("UIScale", card, { Scale = 0 })
	game:GetService("TweenService"):Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	Ui.text(card, "🎁 PACK DE BIENVENIDA", { Size = UDim2.new(1, -194, 0, 34), Position = UDim2.fromOffset(16, 10), Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, TextXAlignment = Enum.TextXAlignment.Left })
	Ui.text(card, "Una ayuda para empezar fuerte. Solo se puede comprar una vez.", { Size = UDim2.new(1, -32, 0, 20), Position = UDim2.fromOffset(16, 46), TextXAlignment = Enum.TextXAlignment.Left })
	local items = {
		{ "moneda", "+" .. Config.FormatMoney(product.money) .. " $" },
		{ "huevo", "x" .. product.eggs .. " huevos buenos" },
		{ "suerte", product.luck .. " min de SUERTE x2" },
	}
	for i, item in ipairs(items) do
		local box = Ui.panel(card, Color3.fromRGB(40, 34, 80), 12, { Size = UDim2.fromOffset(122, 96), Position = UDim2.fromOffset(16 + (i - 1) * 132, 74) })
		local place = { Size = UDim2.fromOffset(54, 54), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4) }
		if item[1] == "huevo" then
			place.BackgroundTransparency = 1
			PetModels.PrizePhoto(Ui.new("ViewportFrame", box, place), packEgg(product)) -- el huevo que te dan
		else
			Ui.icon(box, item[1], place)
		end
		Ui.text(box, item[2], { Size = UDim2.new(1, -8, 0, 32), Position = UDim2.fromOffset(4, 60), TextWrapped = true })
	end
	local function close()
		gui:Destroy()
	end
	Ui.button(card, "X", Ui.Colors.red, { Size = UDim2.fromOffset(42, 42), Position = UDim2.new(1, -54, 0, 8) }, close)
	Ui.button(card, "PREMIOS", Ui.Colors.purple, { Size = UDim2.fromOffset(104, 34), Position = UDim2.new(1, -166, 0, 12) }, function()
		showPrizes(product)
	end)
	local buy = Ui.button(card, "\u{E002} " .. product.price, Ui.Colors.green, { Size = UDim2.new(1, -150, 0, 50), Position = UDim2.new(0, 16, 1, -62) }, function()
		if product.id ~= 0 then
			MarketplaceService:PromptProductPurchase(player, product.id)
		end
		close()
	end)
	if product.id == 0 then
		buy.set("PRONTO", Ui.Colors.grey) -- aún no existe en Roblox: no se puede comprar
	end
	Ui.button(card, "Luego", Ui.Colors.dark, { Size = UDim2.fromOffset(118, 50), Position = UDim2.new(1, -134, 1, -62) }, close)
	gui.Parent = player:WaitForChild("PlayerGui")
	player:GetAttributeChangedSignal("Cine"):Connect(function()
		if player:GetAttribute("Cine") and gui.Parent then
			close()
		end
	end)
end
-- ¿Se le puede ofrecer? (no si ya lo tiene, ya la ha visto hoy, ha hecho un rebirth o donde no se
-- pueden vender premios al azar)
local function canOffer(product): boolean
	return not (player:GetAttribute("PackInicio") or player:GetAttribute("OfertaVista") or player:GetAttribute("SinAzar") or player:GetAttribute("ModoPruebas"))
		and (player:GetAttribute("Rebirths") or 0) == 0
		and (player:GetAttribute("Level") or 1) >= Config.StarterOfferLevel
		and (product.id ~= 0 or RunService:IsStudio()) -- sin producto en Roblox, ni se enseña
end
local lastSwing = 0
Remotes:WaitForChild("Effects").OnClientEvent:Connect(function(kind, _, _, _, hitter)
	if kind == "hit" and hitter == player.UserId then
		lastSwing = os.clock()
	end
end)
task.spawn(function()
	local product = starterProduct()
	if not product then
		return
	end
	task.wait(RunService:IsStudio() and 60 or Config.StarterOfferMinutes * 60)
	local calm, waited = 0, 0
	while true do
		task.wait(0.5)
		local hatching = player.PlayerGui:FindFirstChild("DemoledoresHuevo")
		local free = canOffer(product)
			and player:GetAttribute("RegaloVisto")
			and not player:GetAttribute("Cine")
			and not player:GetAttribute("Cartel")
			and not player:GetAttribute("Aviso")
			and not Ui.windowOpen()
			and not (hatching and hatching.Enabled)
		waited = free and waited + 0.5 or waited
		-- Mejor cuando no está golpeando; si no para (AUTO), al medio minuto sale igual
		calm = free and (os.clock() - lastSwing > 2 or waited > 30) and calm + 1 or 0
		if calm >= 4 then
			Remotes:WaitForChild("OfertaVista"):FireServer() -- hoy ya no vuelve a salir
			showStarterOffer(product)
			return
		end
	end
end)

-- Barrera del piso de rebirth: sólida (solo en tu pantalla) hasta tu primer rebirth. Cierra la
-- escalera por delante, por los lados y hasta el techo, y también el borde del altillo.
-- Al conseguirlo se abre con un destello.
task.spawn(function()
	local barrier = workspace:WaitForChild("Tienda", 60) and workspace.Tienda:WaitForChild("BarreraRebirth", 60)
	if not barrier then
		return
	end
	local TweenService = game:GetService("TweenService")
	local open = (player:GetAttribute("Rebirths") or 0) >= 1
	local looks = {} -- [pieza] = cómo es cuando está cerrada
	local function apply(item: Instance, animate: boolean)
		if item:IsA("SurfaceGui") then
			item.Enabled = not open
		elseif item:IsA("BasePart") then
			local look = looks[item] or { material = item.Material, transparency = item.Transparency }
			looks[item] = look
			item.CanCollide = not open and item:GetAttribute("Cierra") == true
			item.Material = look.material
			if look.transparency >= 1 then
				return -- muro invisible: ni destello
			elseif animate and open then
				item.Material = Enum.Material.Neon
				TweenService:Create(item, TweenInfo.new(1.2), { Transparency = 1 }):Play()
			else
				item.Transparency = open and 1 or look.transparency
			end
		end
	end
	local function set(animate: boolean)
		apply(barrier, animate)
		for _, item in ipairs(barrier:GetDescendants()) do
			apply(item, animate)
		end
	end
	set(false)
	barrier.DescendantAdded:Connect(function(item)
		task.defer(apply, item, false)
	end)
	player:GetAttributeChangedSignal("Rebirths"):Connect(function()
		local now = (player:GetAttribute("Rebirths") or 0) >= 1
		if now ~= open then
			open = now
			set(open)
		end
	end)
end)
