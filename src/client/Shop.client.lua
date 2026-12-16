--[[
	Shop (cliente): el catálogo con todos los mazos.
	Se abre en la tienda, en el mostrador de Paco o en cualquier mazo del escaparate
	(los botones que tienen el atributo OpenCatalog).
	Cada tarjeta enseña el mazo en 3D, su daño, su radio y el precio.
	Al comprar, el servidor lo comprueba todo (ToolService.Buy).
	Los pases de juego (Config.GamePasses) salen en su propia pestaña, si tienen id.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local YELLOW = Color3.fromRGB(255, 200, 40)
local GREEN = Color3.fromRGB(90, 200, 100)
local RED = Color3.fromRGB(220, 70, 70)
local GREY = Color3.fromRGB(90, 90, 100)
local DARK = Color3.fromRGB(24, 24, 32)
local TITLE_FONT = Enum.Font.LuckiestGuy
local BODY_FONT = Enum.Font.GothamBold

local function decorate(frame: GuiObject, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(10, 10, 14)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
end

local function gradient(frame: GuiObject, top: Color3, bottom: Color3)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(top, bottom)
	g.Rotation = 90
	g.Parent = frame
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

-- Números cortos: 15000 → 15K, 2400000 → 2.4M
local function short(n: number): string
	if n >= 1e6 then
		return (string.format("%.1f", n / 1e6):gsub("%.0$", "")) .. "M"
	elseif n >= 1e4 then
		return math.floor(n / 1e3) .. "K"
	end
	return tostring(n)
end

local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresCatalogo"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

local uiScale = Instance.new("UIScale")
uiScale.Parent = gui
local function fitScreen()
	local camera = workspace.CurrentCamera
	if camera then
		local size = camera.ViewportSize
		uiScale.Scale = math.clamp(math.min((size.Y - 58) / 520, size.X / 800), 0.5, 1.1)
	end
end
fitScreen()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScreen)
end

local window = Instance.new("Frame")
window.Size = UDim2.fromOffset(760, 500)
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.BackgroundColor3 = Color3.new(1, 1, 1)
gradient(window, Color3.fromRGB(52, 52, 70), DARK)
decorate(window, 18)
window.Parent = gui
local windowScale = Instance.new("UIScale")
windowScale.Parent = window

local titleLabel = label(window, "🔨 CATÁLOGO DE MAZOS", {
	Size = UDim2.new(1, -140, 0, 40),
	Position = UDim2.fromOffset(20, 12),
	Font = TITLE_FONT,
	TextColor3 = YELLOW,
	TextXAlignment = Enum.TextXAlignment.Left,
})
local moneyLabel = label(window, "", {
	Size = UDim2.new(0, 300, 0, 24),
	Position = UDim2.new(1, -370, 0, 20),
	TextColor3 = Color3.fromRGB(140, 255, 140),
	TextXAlignment = Enum.TextXAlignment.Right,
})

local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(44, 44)
close.Position = UDim2.new(1, -56, 0, 10)
close.BackgroundColor3 = Color3.new(1, 1, 1)
close.Text = ""
gradient(close, RED, RED:Lerp(Color3.new(0, 0, 0), 0.3))
decorate(close, 10)
close.Parent = window
label(close, "X", { Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.16), Font = TITLE_FONT })

local list = Instance.new("ScrollingFrame")
list.Size = UDim2.new(1, -28, 1, -76)
list.Position = UDim2.fromOffset(14, 64)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 10
list.ScrollBarImageColor3 = YELLOW
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = window
local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.fromOffset(170, 228)
grid.CellPadding = UDim2.fromOffset(10, 10)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
grid.Parent = list
local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 4)
padding.PaddingBottom = UDim.new(0, 8)
padding.Parent = list

------------------------------------------------------------------
-- Tarjetas
------------------------------------------------------------------

local cards = {} -- [hammerId] = { button, buttonText, frame, cfg }
local previews = ReplicatedStorage:WaitForChild("MazosVista", 60)

-- Foto 3D del mazo dentro de la tarjeta
local function preview(parent, cfg)
	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.new(1, -16, 0, 104)
	viewport.Position = UDim2.fromOffset(8, 8)
	viewport.BackgroundColor3 = cfg.rebirths > 0 and Color3.fromRGB(66, 92, 150) or Color3.fromRGB(86, 98, 124)
	viewport.Ambient = Color3.fromRGB(170, 170, 180)
	viewport.LightColor = Color3.fromRGB(255, 245, 230)
	viewport.LightDirection = Vector3.new(-1, -1, -0.6)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = viewport
	viewport.Parent = parent
	local source = previews and previews:FindFirstChild(cfg.id)
	if not source then
		return
	end
	local model = source:Clone()
	-- Tumbado en diagonal, como en las tiendas de los simuladores
	model:PivotTo(CFrame.Angles(0, 0, math.rad(-38)) * CFrame.Angles(0, math.rad(58), 0))
	model.Parent = viewport
	local center, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	local distance = math.max(size.X, size.Y, size.Z) * 1.42
	local middle = center.Position + Vector3.new(0, 0.25, 0)
	camera.CFrame = CFrame.lookAt(middle + Vector3.new(0, 0.3, distance), middle)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

local function ownedSet()
	local owned = {}
	for id in string.gmatch(player:GetAttribute("OwnedTools") or "", "[^,]+") do
		owned[id] = true
	end
	return owned
end

local function bestOwned(owned)
	local best = nil
	for _, hammer in ipairs(Config.Hammers) do
		if owned[hammer.id] and (not best or hammer.damage > best.damage) then
			best = hammer
		end
	end
	return best
end

local function refresh()
	local owned = ownedSet()
	local best = bestOwned(owned)
	local money = player:GetAttribute("Money") or 0
	local rebirths = player:GetAttribute("Rebirths") or 0
	moneyLabel.Text = "💰 " .. short(money) .. " $   🔁 " .. rebirths
	for id, card in pairs(cards) do
		local cfg = card.cfg
		local text, color
		if best and best.id == id then
			text, color = "⭐ EQUIPADO", Color3.fromRGB(255, 170, 40)
		elseif owned[id] then
			text, color = "✔ TUYO", GREEN
		elseif cfg.rebirths > rebirths then
			text, color = "🔒 " .. cfg.rebirths .. " REBIRTH" .. (cfg.rebirths == 1 and "" or "S"), GREY
		elseif money >= cfg.price then
			text, color = "COMPRAR " .. short(cfg.price) .. " $", YELLOW
		else
			text, color = short(cfg.price) .. " $", RED
		end
		card.buttonText.Text = text
		card.gradient.Color = ColorSequence.new(color, color:Lerp(Color3.new(0, 0, 0), 0.35))
	end
end

local buying = false
local function buy(cfg)
	if buying then
		return
	end
	buying = true
	local ok = pcall(function()
		Remotes.BuyTool:InvokeServer(cfg.id)
	end)
	buying = false
	if ok then
		refresh()
	end
end

for order, cfg in ipairs(Config.HammersByPower) do
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.BackgroundColor3 = Color3.new(1, 1, 1)
	if cfg.rebirths > 0 then
		gradient(card, Color3.fromRGB(60, 70, 110), Color3.fromRGB(28, 30, 50))
	else
		gradient(card, Color3.fromRGB(62, 62, 80), Color3.fromRGB(34, 34, 44))
	end
	decorate(card, 12)
	card.Parent = list
	if cfg.rebirths > 0 then
		local stroke = card:FindFirstChildOfClass("UIStroke")
		stroke.Color = Color3.fromRGB(120, 200, 255)
	end
	preview(card, cfg)
	label(card, cfg.name, {
		Size = UDim2.new(1, -12, 0, 22),
		Position = UDim2.fromOffset(6, 116),
		Font = TITLE_FONT,
		TextColor3 = cfg.rebirths > 0 and Color3.fromRGB(140, 220, 255) or Color3.new(1, 1, 1),
	})
	label(card, "💥 " .. cfg.damage .. "   ⭕ " .. cfg.radius .. "   ⏱ " .. string.format("%.2f", cfg.cooldown) .. "s", {
		Size = UDim2.new(1, -12, 0, 18),
		Position = UDim2.fromOffset(6, 140),
		Font = Enum.Font.Gotham,
		TextColor3 = Color3.fromRGB(215, 215, 225),
	})
	label(card, cfg.rebirths > 0 and "🔁 Mazo de rebirth: no se pierde" or ("Mazo nº " .. cfg.tier), {
		Size = UDim2.new(1, -12, 0, 14),
		Position = UDim2.fromOffset(6, 160),
		Font = Enum.Font.Gotham,
		TextColor3 = Color3.fromRGB(160, 160, 175),
	})
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, -16, 0, 40)
	button.Position = UDim2.new(0, 8, 1, -48)
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	button.Text = ""
	button.AutoButtonColor = true
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Parent = button
	decorate(button, 10)
	button.Parent = card
	local buttonText = label(button, "", { Size = UDim2.new(1, -10, 1, -12), Position = UDim2.fromOffset(5, 6), Font = TITLE_FONT })
	button.Activated:Connect(function()
		buy(cfg)
	end)
	cards[cfg.id] = { cfg = cfg, buttonText = buttonText, gradient = g }
end

------------------------------------------------------------------
-- Pases de juego: solo si alguno tiene id en Config.GamePasses
------------------------------------------------------------------

local function setPassTab(_on: boolean) end -- cambia entre mazos y pases

local activePasses = {}
for _, pass in ipairs(Config.GamePasses) do
	if pass.id ~= 0 then
		table.insert(activePasses, pass)
	end
end

if #activePasses > 0 then
	local passList = Instance.new("Frame")
	passList.Size = list.Size
	passList.Position = list.Position
	passList.BackgroundTransparency = 1
	passList.Visible = false
	passList.Parent = window
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.HorizontalAlignment = Enum.HorizontalAlignment.Center
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.Padding = UDim.new(0, 14)
	row.Parent = passList

	for _, pass in ipairs(activePasses) do
		local card = Instance.new("Frame")
		card.Size = UDim2.fromOffset(225, 330)
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		gradient(card, Color3.fromRGB(112, 84, 30), Color3.fromRGB(44, 34, 20))
		decorate(card, 14)
		card:FindFirstChildOfClass("UIStroke").Color = YELLOW
		card.Parent = passList
		label(card, pass.icon, { Size = UDim2.new(1, 0, 0, 100), Position = UDim2.fromOffset(0, 16) })
		label(card, pass.name, {
			Size = UDim2.new(1, -20, 0, 32),
			Position = UDim2.fromOffset(10, 128),
			Font = TITLE_FONT,
			TextColor3 = YELLOW,
		})
		local description = label(card, pass.text, {
			Size = UDim2.new(1, -28, 0, 84),
			Position = UDim2.fromOffset(14, 168),
			Font = Enum.Font.GothamMedium,
			TextScaled = false,
			TextSize = 18,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		description:FindFirstChildOfClass("UIStroke").Enabled = false
		local button = Instance.new("TextButton")
		button.Size = UDim2.new(1, -20, 0, 50)
		button.Position = UDim2.new(0, 10, 1, -60)
		button.BackgroundColor3 = Color3.new(1, 1, 1)
		button.Text = ""
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Parent = button
		decorate(button, 10)
		button.Parent = card
		local buttonText = label(button, "", { Size = UDim2.new(1, -10, 1, -16), Position = UDim2.fromOffset(5, 8), Font = TITLE_FONT })

		local price = "COMPRAR"
		local function show()
			local has = Config.HasPass(player, pass.key)
			local color = has and GREEN or YELLOW
			buttonText.Text = has and "✔ TUYO" or price
			g.Color = ColorSequence.new(color, color:Lerp(Color3.new(0, 0, 0), 0.35))
		end
		show()
		player:GetAttributeChangedSignal("Pases"):Connect(show)
		task.spawn(function()
			local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, pass.id, Enum.InfoType.GamePass)
			if ok and info.PriceInRobux then
				price = "\u{E002} " .. info.PriceInRobux -- símbolo de Robux
				show()
			end
		end)
		button.Activated:Connect(function()
			if not Config.HasPass(player, pass.key) then
				MarketplaceService:PromptGamePassPurchase(player, pass.id)
			end
		end)
	end

	titleLabel.Size = UDim2.fromOffset(190, 40)
	local tab = Instance.new("TextButton")
	tab.Size = UDim2.fromOffset(150, 40)
	tab.Position = UDim2.fromOffset(222, 12)
	tab.BackgroundColor3 = Color3.new(1, 1, 1)
	tab.Text = ""
	gradient(tab, Color3.fromRGB(255, 170, 40), Color3.fromRGB(190, 100, 20))
	decorate(tab, 10)
	tab.Parent = window
	local tabText = label(tab, "", { Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 7), Font = TITLE_FONT })
	function setPassTab(on: boolean)
		list.Visible = not on
		passList.Visible = on
		titleLabel.Text = on and "⭐ PASES" or "🔨 MAZOS"
		tabText.Text = on and "🔨 MAZOS" or "⭐ PASES"
	end
	tab.Activated:Connect(function()
		setPassTab(list.Visible)
	end)
end

------------------------------------------------------------------
-- Abrir y cerrar
------------------------------------------------------------------

local function open()
	if gui.Enabled then
		return
	end
	refresh()
	setPassTab(false)
	player:SetAttribute("Ventana", "catalogo")
	gui.Enabled = true
	windowScale.Scale = 0.7
	TweenService:Create(windowScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	-- Baja hasta el siguiente mazo que puedes comprar
	local owned = ownedSet()
	for order, cfg in ipairs(Config.HammersByPower) do
		if not owned[cfg.id] and cfg.rebirths == 0 then
			local row = math.floor((order - 1) / 4)
			list.CanvasPosition = Vector2.new(0, math.max(0, row - 1) * 238)
			break
		end
	end
end

local function hide()
	gui.Enabled = false
end

close.Activated:Connect(hide)
player:GetAttributeChangedSignal("Ventana"):Connect(function()
	if player:GetAttribute("Ventana") ~= "catalogo" then
		hide()
	end
end)
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt:GetAttribute("OpenCatalog") then
		open()
	end
end)
player.AttributeChanged:Connect(function(name)
	if gui.Enabled and (name == "Money" or name == "OwnedTools" or name == "Rebirths") then
		refresh()
	end
end)

-- Si te alejas de la tienda, se cierra solo
RunService.Heartbeat:Connect(function()
	if not gui.Enabled then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or (root.Position - Config.Shop.Position).Magnitude > 40 then
		hide()
	end
end)
