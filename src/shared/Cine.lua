--[[
	Cine (cliente): las cinemáticas. La cámara se mueve sola un momento, con franjas negras:
	el derrumbe, el contrato nuevo y la primera visita a la tienda. Mientras dura, el jugador
	lleva el atributo "Cine" y el resto de la interfaz se esconde sola.
	Cuándo sale cada una lo decide Effects.client.lua.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(script.Parent.Config)
local Particulas = require(script.Parent.Particulas)
local Rotulos = require(script.Parent.Rotulos)
local Ui = require(script.Parent.Ui)

local Cine = {}
local player = Players.LocalPlayer
local fit = Rotulos.fit

local cinemaGui = Instance.new("ScreenGui")
cinemaGui.Name = "DemoledoresCine"
cinemaGui.ScreenInsets = Enum.ScreenInsets.None -- de borde a borde, también en móviles con muesca
local HIDDEN_IN_CINEMA = { "DemoledoresProgreso", "DemoledoresMenu" }
cinemaGui.DisplayOrder = -1 -- por detrás de la interfaz, para no taparla
cinemaGui.ResetOnSpawn = false
cinemaGui.Parent = player:WaitForChild("PlayerGui")

local bars = {}
for i, anchor in ipairs({ 0, 1 }) do
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BorderSizePixel = 0
	f.AnchorPoint = Vector2.new(0, anchor)
	f.Position = UDim2.fromScale(0, anchor)
	f.Size = UDim2.fromScale(1, 0)
	f.Parent = cinemaGui
	bars[i] = f
end
local cinemaTitle = Rotulos.label(cinemaGui, {
	Size = UDim2.fromOffset(700, 80),
	Position = UDim2.fromScale(0.5, 0.82),
	Text = "",
	Visible = false,
})
local cinemaSub = Rotulos.label(cinemaGui, {
	Size = UDim2.fromOffset(600, 36),
	Position = UDim2.new(0.5, 0, 0.82, 55),
	Text = "",
	TextColor3 = Color3.new(1, 1, 1),
	Visible = false,
})

-- Botón para saltarse la cinemática de la tienda
local skipButton = Ui.button(cinemaGui, "SALTAR", Ui.Colors.red, { Size = UDim2.fromOffset(128, 48), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.97, 0.5), Visible = false }).button

local function caption(title: string, subtitle: string?)
	local size = fit()
	cinemaTitle.Size = UDim2.fromOffset(700 * size, 80 * size)
	cinemaSub.Size = UDim2.fromOffset(600 * size, 36 * size)
	cinemaSub.Position = UDim2.new(0.5, 0, 0.82, 55 * size)
	cinemaTitle.Text = title
	cinemaSub.Text = subtitle or ""
	for _, l in ipairs({ cinemaTitle, cinemaSub }) do
		l.Visible = true
		l.TextTransparency = 1
		TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	end
end

local cinemaToken = 0
local cinemaSkip = false

-- Mueve la cámara siguiendo path(t) (t de 0 a 1) durante duration segundos.
-- path recibe el tiempo suavizado y, detrás, el tiempo tal cual.
local function playCinematic(duration: number, path: (number, number) -> CFrame, title: string?, subtitle: string?)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	cinemaToken += 1
	local myToken = cinemaToken
	cinemaSkip = false
	camera.CameraType = Enum.CameraType.Scriptable
	player:SetAttribute("Cine", true) -- Hud esconde sus botones
	GuiService.TouchControlsEnabled = false -- en el móvil, sin joystick encima del título
	-- Sin la barra de stamina ni los botones, para que no pisen el título
	for _, name in ipairs(HIDDEN_IN_CINEMA) do
		local hidden = player.PlayerGui:FindFirstChild(name)
		if hidden then
			hidden.Enabled = false
		end
	end
	for _, b in ipairs(bars) do
		TweenService:Create(b, TweenInfo.new(0.4), { Size = UDim2.fromScale(1, 0.1) }):Play()
	end
	if title then
		caption(title, subtitle)
	else
		cinemaTitle.Visible = false
		cinemaSub.Visible = false
	end
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if cinemaToken ~= myToken then
			connection:Disconnect()
			return
		end
		local t = cinemaSkip and 1 or math.clamp((os.clock() - start) / duration, 0, 1)
		-- Suavizado: arranca y frena despacio
		local eased = t * t * (3 - 2 * t)
		camera.CFrame = path(eased, t)
		-- Con la calidad gráfica baja solo se dibuja lo que está cerca del Focus
		camera.Focus = camera.CFrame * CFrame.new(0, 0, -30)
		if t >= 1 then
			connection:Disconnect()
			camera.CameraType = Enum.CameraType.Custom
			-- Si ha reaparecido a mitad, la cámara seguía mirando al personaje viejo
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				camera.CameraSubject = humanoid
			end
			for _, name in ipairs(HIDDEN_IN_CINEMA) do
				local hidden = player.PlayerGui:FindFirstChild(name)
				if hidden then
					hidden.Enabled = true
				end
			end
			player:SetAttribute("Cine", nil)
			GuiService.TouchControlsEnabled = true
			cinemaTitle.Visible = false
			cinemaSub.Visible = false
			for _, b in ipairs(bars) do
				TweenService:Create(b, TweenInfo.new(0.4), { Size = UDim2.fromScale(1, 0) }):Play()
			end
		end
	end)
end

-- Al derrumbarse: la cámara gira alrededor del edificio que se cae
function Cine.collapse(center: Vector3)
	local startAngle = math.random() * math.pi * 2
	playCinematic(4, function(t)
		local angle = startAngle + t * math.rad(120)
		local radius = 58 - t * 12
		-- Desde arriba: más abajo, los árboles tapan el derrumbe
		local eye = center + Vector3.new(math.cos(angle) * radius, 44 - t * 8, math.sin(angle) * radius)
		return CFrame.lookAt(eye, center + Vector3.new(0, 8, 0))
	end) -- sin título: ya sale el cartel "¡DEMOLIDO!"
end

-- La primera vez que entras en la tienda: lo justo para comprar tu primer mazo, y a jugar.
-- (Explosivos, obreros y el piso de rebirth tienen su cartel, y del piso se avisa al abrirse.)
-- Cada plano: de dónde a dónde va la cámara, qué mira, título y explicación
-- (posiciones desde el centro de la tienda; la puerta está en -X)
local SHOP_STEP = 2.8
local SHOP_TOUR = {
	{ Vector3.new(-27, 20, 16), Vector3.new(-24, 16, -14), Vector3.new(14, 12, 0), "¡LA TIENDA!", "Aquí compras mazos más fuertes" },
	{ Vector3.new(-6, 10, -12), Vector3.new(0, 9, -15), Vector3.new(-6, 7, -32), "MAZOS", "Cuanto mejor es el mazo, más rápido demueles" },
	{ Vector3.new(-17, 7.4, -2), Vector3.new(-18, 6.6, -5), Vector3.new(-19, 4.4, -18), "EL CATÁLOGO DE PACO", "Habla con Paco para ver y comprar los " .. #Config.Hammers .. " mazos" },
}

function Cine.shopTour()
	-- Si hay otra cinemática o la bienvenida, espera a que acabe
	local limit = os.clock() + 20
	while player:GetAttribute("Cine") or workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable do
		if os.clock() > limit then
			return
		end
		task.wait(0.2)
	end
	player:SetAttribute("Ventana", "cine") -- cierra las ventanas abiertas
	local controls
	pcall(function()
		controls = require(player.PlayerScripts.PlayerModule):GetControls()
		controls:Disable()
	end)
	ProximityPromptService.Enabled = false
	skipButton.Visible = true
	local center = Config.Shop.Position
	local shown = 0
	playCinematic(SHOP_STEP * #SHOP_TOUR, function(_, t)
		local at = math.min(t * #SHOP_TOUR, #SHOP_TOUR - 0.001)
		local i = math.floor(at) + 1
		local shot = SHOP_TOUR[i]
		if i ~= shown then
			shown = i
			caption(shot[4], shot[5])
		end
		-- Tu personaje no sale: taparía la cámara
		for _, item in ipairs(player.Character and player.Character:GetDescendants() or {}) do
			if item:IsA("BasePart") then
				item.LocalTransparencyModifier = 1
			end
		end
		return CFrame.lookAt(center + shot[1]:Lerp(shot[2], at % 1), center + shot[3])
	end)
	player:SetAttribute("Cine", "tienda") -- Hud esconde también el dinero y el contrato
	local myToken = cinemaToken
	while player:GetAttribute("Cine") and cinemaToken == myToken do
		task.wait(0.1)
	end
	for _, item in ipairs(player.Character and player.Character:GetDescendants() or {}) do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 0
		end
	end
	skipButton.Visible = false
	ProximityPromptService.Enabled = true
	if controls then
		controls:Enable()
	end
end
skipButton.Activated:Connect(function()
	cinemaSkip = true
end)

-- Nuevo contrato: la cámara baja desde el cielo hasta el edificio nuevo
function Cine.newContract(center: Vector3, name: string, reward: number, height: number, rebirths: number?)
	Particulas.playSound(game:GetService("SoundService"), Config.Sounds.LevelUp, 0.45, 1.15)
	local theme = Config.RebirthTheme(rebirths or 0)
	local style = theme and Config.RebirthStars(rebirths) .. " ESTILO " .. theme.name .. "  ·  " or ""
	playCinematic(3.5, function(t)
		-- Empieza lejos y alto, y acaba de frente, cerca y a media altura
		local angle = math.rad(35) * t
		local radius = 100 - t * 45
		local eyeHeight = height + 60 - t * (height * 0.5 + 50)
		local eye = center + Vector3.new(math.sin(angle) * radius, eyeHeight, math.cos(angle) * radius)
		return CFrame.lookAt(eye, center + Vector3.new(0, height * 0.45, 0))
	end, "NUEVO CONTRATO: " .. string.upper(name), style .. "Recompensa: " .. Config.FormatMoney(reward) .. " $")
end

return Cine
