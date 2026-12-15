--[[
	Hud: la interfaz del jugador.
	- Dinero (arriba a la izquierda)
	- Barra de demolición del edificio actual (arriba en el centro)
	- Avisos (en el centro)
	- Tienda de herramientas (botón a la derecha)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local YELLOW = Color3.fromRGB(255, 200, 40)
local DARK = Color3.fromRGB(30, 30, 35)

local function corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = parent
end

local function label(parent: Instance, text: string, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextScaled = true
	l.Text = text
	for k, v in pairs(props or {}) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

-- Dinero
local moneyFrame = Instance.new("Frame")
moneyFrame.Size = UDim2.fromOffset(170, 44)
moneyFrame.Position = UDim2.fromOffset(12, 12)
moneyFrame.BackgroundColor3 = DARK
moneyFrame.BackgroundTransparency = 0.2
moneyFrame.Parent = gui
corner(moneyFrame)
local moneyLabel = label(moneyFrame, "0 $", {
	Size = UDim2.new(1, -16, 1, -12),
	Position = UDim2.fromOffset(8, 6),
	TextColor3 = YELLOW,
	TextXAlignment = Enum.TextXAlignment.Left,
})

local function refreshMoney()
	moneyLabel.Text = "💰 " .. tostring(player:GetAttribute("Money") or 0) .. " $"
end
player:GetAttributeChangedSignal("Money"):Connect(refreshMoney)
refreshMoney()

-- Barra de progreso del edificio
local progressFrame = Instance.new("Frame")
progressFrame.Size = UDim2.fromOffset(300, 58)
progressFrame.Position = UDim2.new(0.5, -150, 0, 12)
progressFrame.BackgroundColor3 = DARK
progressFrame.BackgroundTransparency = 0.2
progressFrame.Parent = gui
corner(progressFrame)
local contractLabel = label(progressFrame, "Cargando obra...", {
	Size = UDim2.new(1, -16, 0, 22),
	Position = UDim2.fromOffset(8, 4),
})
local barBack = Instance.new("Frame")
barBack.Size = UDim2.new(1, -16, 0, 20)
barBack.Position = UDim2.fromOffset(8, 30)
barBack.BackgroundColor3 = Color3.fromRGB(70, 70, 75)
barBack.Parent = progressFrame
corner(barBack, 6)
local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = YELLOW
barFill.Parent = barBack
corner(barFill, 6)
local barText = label(barBack, "0%", {
	Size = UDim2.fromScale(1, 1),
	ZIndex = 2,
	TextStrokeTransparency = 0.3, -- borde oscuro: se lee sobre la barra vacía y sobre la llena
})

Remotes.BuildingProgress.OnClientEvent:Connect(function(name: string, percent: number, reward: number)
	contractLabel.Text = name .. " · Recompensa " .. reward .. " $"
	local goal = math.clamp(percent / Config.Demolition.CompletePercent, 0, 1)
	TweenService:Create(barFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(goal, 1) }):Play()
	barText.Text = math.floor(goal * 100) .. "%"
end)

-- Avisos
local toast = label(gui, "", {
	Size = UDim2.fromOffset(560, 44),
	Position = UDim2.new(0.5, -280, 0, 78), -- justo debajo de la barra de progreso
	BackgroundTransparency = 0.2,
	BackgroundColor3 = DARK,
	TextColor3 = YELLOW,
	Visible = false,
})
corner(toast)
local toastId = 0
local function showToast(text: string)
	toastId += 1
	local myId = toastId
	toast.Text = text
	toast.Visible = true
	task.delay(3, function()
		if toastId == myId then
			toast.Visible = false
		end
	end)
end
Remotes.Notify.OnClientEvent:Connect(showToast)

-- Tienda
local shopButton = Instance.new("TextButton")
shopButton.Size = UDim2.fromOffset(110, 44)
shopButton.Position = UDim2.new(1, -122, 0.5, -22)
shopButton.BackgroundColor3 = YELLOW
shopButton.Font = Enum.Font.GothamBold
shopButton.TextScaled = true
shopButton.TextColor3 = DARK
shopButton.Text = "🛒 Tienda"
shopButton.Parent = gui
corner(shopButton)

local shop = Instance.new("Frame")
shop.Size = UDim2.fromOffset(340, 70 + #Config.Tools * 74)
shop.AnchorPoint = Vector2.new(0.5, 0.5)
shop.Position = UDim2.fromScale(0.5, 0.5)
shop.BackgroundColor3 = DARK
shop.Visible = false
shop.Parent = gui
corner(shop, 12)

-- Encoge la tienda si la pantalla es pequeña (móvil en horizontal)
local shopScale = Instance.new("UIScale")
shopScale.Parent = shop
local function fitShop()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local available = camera.ViewportSize.Y * 0.9
	shopScale.Scale = math.min(1, available / shop.Size.Y.Offset)
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fitShop)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitShop)
end
fitShop()
label(shop, "Herramientas", { Size = UDim2.new(1, -60, 0, 34), Position = UDim2.fromOffset(12, 10) })

local closeButton = Instance.new("TextButton")
closeButton.Size = UDim2.fromOffset(34, 34)
closeButton.Position = UDim2.new(1, -44, 0, 10)
closeButton.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
closeButton.Text = "X"
closeButton.Font = Enum.Font.GothamBold
closeButton.TextScaled = true
closeButton.TextColor3 = Color3.new(1, 1, 1)
closeButton.Parent = shop
corner(closeButton)

local rows = {}
for i, cfg in ipairs(Config.Tools) do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -24, 0, 64)
	row.Position = UDim2.fromOffset(12, 54 + (i - 1) * 74)
	row.BackgroundColor3 = Color3.fromRGB(55, 55, 62)
	row.Parent = shop
	corner(row)
	label(row, cfg.name, {
		Size = UDim2.new(0.55, 0, 0, 28),
		Position = UDim2.fromOffset(10, 6),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	label(row, "Daño " .. cfg.damage .. " · Radio " .. cfg.radius, {
		Size = UDim2.new(0.55, 0, 0, 20),
		Position = UDim2.fromOffset(10, 36),
		Font = Enum.Font.Gotham,
		TextColor3 = Color3.fromRGB(200, 200, 200),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local buy = Instance.new("TextButton")
	buy.Size = UDim2.new(0.4, -10, 0, 44)
	buy.Position = UDim2.new(0.6, 0, 0, 10)
	buy.Font = Enum.Font.GothamBold
	buy.TextScaled = true
	buy.Parent = row
	corner(buy)
	buy.Activated:Connect(function()
		local ok, message = Remotes.BuyTool:InvokeServer(cfg.id)
		showToast(message or (ok and "¡Comprado!" or "No se pudo comprar"))
	end)
	rows[cfg.id] = buy
end

local function refreshShop()
	local owned = {}
	for id in string.gmatch(player:GetAttribute("OwnedTools") or "", "[^,]+") do
		owned[id] = true
	end
	for _, cfg in ipairs(Config.Tools) do
		local buy = rows[cfg.id]
		if owned[cfg.id] then
			buy.Text = "Tuyo ✔"
			buy.BackgroundColor3 = Color3.fromRGB(80, 160, 90)
			buy.TextColor3 = Color3.new(1, 1, 1)
			buy.AutoButtonColor = false
		else
			buy.Text = cfg.price .. " $"
			buy.BackgroundColor3 = YELLOW
			buy.TextColor3 = DARK
			buy.AutoButtonColor = true
		end
	end
end
player:GetAttributeChangedSignal("OwnedTools"):Connect(refreshShop)
refreshShop()

shopButton.Activated:Connect(function()
	shop.Visible = not shop.Visible
end)
closeButton.Activated:Connect(function()
	shop.Visible = false
end)
