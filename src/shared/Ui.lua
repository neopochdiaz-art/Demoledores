--[[
	Ui (cliente): las piezas de la interfaz, todas con el mismo estilo: colores vivos,
	contorno oscuro y gordo, degradado, sombra abajo y letras redondas.
	Las ventanas se cierran unas a otras con el atributo "Ventana" del jugador.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(script.Parent.Config)
local Icons = require(script.Parent.Icons)

local Ui = {}
local player = Players.LocalPlayer

local C = Color3.fromRGB
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
Ui.TITLE = Enum.Font.LuckiestGuy
Ui.BODY = Enum.Font.FredokaOne
Ui.OUTLINE = C(22, 18, 40)
Ui.Colors = {
	green = C(88, 214, 78),
	yellow = C(255, 200, 40),
	orange = C(255, 146, 38),
	red = C(250, 72, 84),
	pink = C(255, 100, 170),
	purple = C(164, 96, 255),
	blue = C(58, 160, 255),
	grey = C(128, 134, 160),
	dark = C(50, 52, 96),
}
Ui.isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

function Ui.new(class: string, parent: Instance?, props)
	local item = Instance.new(class)
	for k, v in pairs(props or {}) do
		item[k] = v
	end
	item.Parent = parent
	return item
end

function Ui.round(frame: GuiObject, radius: number)
	return Ui.new("UICorner", frame, { CornerRadius = UDim.new(0, radius) })
end

function Ui.outline(frame: GuiObject, thickness: number?, color: Color3?)
	return Ui.new("UIStroke", frame, { Thickness = thickness or 3, Color = color or Ui.OUTLINE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

-- Panel con degradado: claro arriba y oscuro abajo
function Ui.panel(parent: Instance?, color: Color3, radius: number, props): (Frame, UIGradient)
	local frame = Ui.new("Frame", nil, { BackgroundColor3 = WHITE, BorderSizePixel = 0 })
	for k, v in pairs(props or {}) do
		frame[k] = v
	end
	Ui.round(frame, radius)
	local gradient = Ui.new("UIGradient", frame, { Rotation = 90, Color = ColorSequence.new(color:Lerp(WHITE, 0.12), color:Lerp(BLACK, 0.18)) })
	frame.Parent = parent
	return frame, gradient
end

function Ui.text(parent: Instance?, text: string, props): TextLabel
	local label = Ui.new("TextLabel", nil, {
		BackgroundTransparency = 1,
		Font = Ui.BODY,
		TextColor3 = WHITE,
		TextScaled = true,
		Text = text,
	})
	for k, v in pairs(props or {}) do
		label[k] = v
	end
	Ui.new("UIStroke", label, { Thickness = 2, Color = Ui.OUTLINE })
	label.Parent = parent
	return label
end

-- Botón gordo con sombra: al pulsarlo, baja. Devuelve { button, label, set(texto, color) }
function Ui.button(parent: Instance?, text: string, color: Color3, props, onClick: (() -> ())?)
	local button = Ui.new("TextButton", nil, { Text = "", AutoButtonColor = false, BorderSizePixel = 0 })
	for k, v in pairs(props or {}) do
		button[k] = v
	end
	Ui.round(button, 12)
	Ui.outline(button, 3)
	local face, gradient = Ui.panel(button, color, 12, { Size = UDim2.new(1, 0, 1, -5) })
	-- Brillo en la mitad de arriba
	local shine = Ui.new("Frame", face, { Size = UDim2.new(1, -8, 0.42, 0), Position = UDim2.fromOffset(4, 3), BackgroundColor3 = WHITE, BackgroundTransparency = 0.8, BorderSizePixel = 0 })
	Ui.round(shine, 9)
	local label = Ui.text(face, text, { Size = UDim2.new(1, -14, 0.64, 0), Position = UDim2.new(0, 7, 0.2, 0), Font = Ui.TITLE })
	local item = { button = button, label = label, face = face }
	function item.set(newText: string?, newColor: Color3?)
		if newText then
			label.Text = newText
		end
		if newColor then
			button.BackgroundColor3 = newColor:Lerp(BLACK, 0.45)
			gradient.Color = ColorSequence.new(newColor:Lerp(WHITE, 0.12), newColor:Lerp(BLACK, 0.18))
		end
	end
	item.set(nil, color)
	local function press(down: boolean)
		TweenService:Create(face, TweenInfo.new(0.07), { Position = UDim2.fromOffset(0, down and 4 or 0) }):Play()
	end
	button.MouseButton1Down:Connect(function()
		press(true)
	end)
	button.MouseButton1Up:Connect(function()
		press(false)
	end)
	button.MouseLeave:Connect(function()
		press(false)
	end)
	if onClick then
		button.Activated:Connect(function()
			Ui.sound(Config.Sounds.Hit, 0.25, 1.9)
			onClick()
		end)
	end
	button.Parent = parent
	return item
end

-- Icono 3D (Icons.lua). Con outline = true, con borde oscuro
Ui.icon = Icons.new

-- Cuadrado de color con icono grande y el nombre debajo (botones de la pantalla)
function Ui.tile(parent: Instance?, icon: string, caption: string, color: Color3, props, onClick: () -> ())
	local tile = Ui.button(parent, "", color, props, onClick)
	tile.icon = Ui.icon(tile.face, icon, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.44), Size = UDim2.fromScale(0.82, 0.82), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 2 }, true)
	tile.label.AnchorPoint = Vector2.new(0.5, 1)
	tile.label.Position = UDim2.new(0.5, 0, 1, 7)
	tile.label.Size = UDim2.new(1, 8, 0.32, 0)
	tile.label.ZIndex = 4
	tile.label.Text = caption
	tile.label:FindFirstChildOfClass("UIStroke").Thickness = 2.5
	-- Crece un poco al pasar el ratón
	local scale = Ui.new("UIScale", tile.button)
	tile.scale = scale
	tile.button.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1.08 }):Play()
	end)
	tile.button.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end)
	return tile
end

-- Bolita roja de aviso en la esquina de un botón. set(nil) la esconde
function Ui.badge(button: GuiObject)
	local dot = Ui.panel(button, Ui.Colors.red, 12, { Size = UDim2.fromOffset(24, 24), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), ZIndex = 6, Visible = false })
	Ui.outline(dot, 2)
	local label = Ui.text(dot, "", { Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), ZIndex = 7 })
	return {
		set = function(text: string?)
			dot.Visible = text ~= nil
			label.Text = text or ""
		end,
	}
end

-- Barra de progreso con texto encima: { frame, label, set(0..1, texto, color) }
function Ui.bar(parent: Instance?, color: Color3, props)
	local back = Ui.new("Frame", nil, { BackgroundColor3 = C(26, 24, 56), BorderSizePixel = 0 })
	for k, v in pairs(props or {}) do
		back[k] = v
	end
	Ui.round(back, 100)
	Ui.outline(back, 2.5)
	local fill, gradient = Ui.panel(back, color, 100, { Size = UDim2.fromScale(0, 1) })
	local shine = Ui.new("Frame", fill, { Size = UDim2.new(1, -10, 0.3, 0), Position = UDim2.new(0, 5, 0.14, 0), BackgroundColor3 = WHITE, BackgroundTransparency = 0.65, BorderSizePixel = 0 })
	Ui.round(shine, 100)
	local label = Ui.text(back, "", { Size = UDim2.new(1, -8, 0.84, 0), Position = UDim2.new(0, 4, 0.08, 0), ZIndex = 3 })
	local item = { frame = back, label = label }
	function item.set(ratio: number, text: string?, newColor: Color3?)
		fill.Visible = ratio > 0.005
		TweenService:Create(fill, TweenInfo.new(0.3), { Size = UDim2.fromScale(math.clamp(ratio, 0.05, 1), 1) }):Play()
		if text then
			label.Text = text
		end
		if newColor then
			gradient.Color = ColorSequence.new(newColor:Lerp(WHITE, 0.12), newColor:Lerp(BLACK, 0.18))
		end
	end
	back.Parent = parent
	return item
end

-- Pastilla oscura con un icono a la izquierda. Devuelve la letra y el marco
function Ui.pill(parent: Instance?, icon: string, props): (TextLabel, Frame)
	local pill = Ui.new("Frame", nil, { BackgroundColor3 = C(30, 28, 66), BorderSizePixel = 0 })
	for k, v in pairs(props or {}) do
		pill[k] = v
	end
	Ui.round(pill, 100)
	Ui.outline(pill, 3)
	Ui.icon(pill, icon, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -6, 0.5, 0), Size = UDim2.fromScale(1.25, 1.25), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 3 }, true)
	pill.Parent = parent
	return Ui.text(pill, "", { Position = UDim2.new(0, pill.Size.Y.Offset + 4, 0.12, 0), Size = UDim2.new(1, -pill.Size.Y.Offset - 16, 0.78, 0), Font = Ui.TITLE, TextXAlignment = Enum.TextXAlignment.Left }), pill
end

-- Encoge o agranda la interfaz de la pantalla (no las ventanas) según su tamaño
function Ui.fit(gui: ScreenGui): UIScale
	local scale = Ui.new("UIScale", gui)
	local function fit()
		local camera = workspace.CurrentCamera
		if camera then
			-- En pantallas táctiles, botones algo más grandes para los dedos
			scale.Scale = math.clamp(camera.ViewportSize.Y / 720, Ui.isTouch and 0.72 or 0.6, 1.15)
		end
	end
	fit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
	return scale
end

-- Cuadrícula de iconos de la izquierda: todos los scripts ponen ahí el suyo (slot = 1, 2, 3...).
-- En el ordenador, 3 por fila; en el móvil, 5 por fila y más pequeños (debajo va el joystick)
local menu = nil
local menuTiles = {} -- botones de la cuadrícula, por orden: { slot, tile }
function Ui.menuTile(slot: number, icon: string, caption: string, color: Color3, onClick: () -> ())
	if not menu then
		menu = Ui.new("ScreenGui", nil, { Name = "DemoledoresMenu", ResetOnSpawn = false, DisplayOrder = 1, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
		Ui.fit(menu)
		menu.Parent = player:WaitForChild("PlayerGui")
	end
	local columns, size, gap = Ui.isTouch and 5 or 3, Ui.isTouch and 58 or 74, Ui.isTouch and 10 or 12
	local tile = Ui.tile(menu, icon, caption, color, { Size = UDim2.fromOffset(size, size) }, onClick)
	table.insert(menuTiles, { slot = slot, tile = tile })
	table.sort(menuTiles, function(a, b)
		return a.slot < b.slot
	end)
	-- Los que aún no han salido no dejan hueco: los demás se juntan
	local function place()
		local index = 0
		for _, item in ipairs(menuTiles) do
			if item.tile.button.Visible then
				local column, row = index % columns, math.floor(index / columns)
				item.tile.button.Position = UDim2.new(0, 16 + column * (size + gap), 0.5, (Ui.isTouch and -62 or -18) + row * (size + gap))
				index += 1
			end
		end
	end
	Ui.reveal(icon, tile, function(open)
		tile.button.Visible = open
		place()
	end)
	return tile
end

-- Botón que sale cuando toca (Config.ButtonLevel). show(open) lo enseña o lo esconde; si sale
-- jugando (no al entrar), da un salto y lleva un rato la etiqueta "¡NUEVO!"
function Ui.reveal(key: string, tile, show: (boolean) -> ())
	local open = Config.ButtonOpen(player, key)
	local loaded = player:GetAttribute("Level") ~= nil
	show(open)
	local function check()
		local now = Config.ButtonOpen(player, key)
		if now ~= open then
			open = now
			show(open)
			if open and loaded and tile and tile.scale then
				tile.scale.Scale = 0
				TweenService:Create(tile.scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
				local tag = Ui.panel(tile.button, Ui.Colors.red, 8, { Size = UDim2.new(1, 0, 0, 20), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0), ZIndex = 8 })
				Ui.text(tag, "¡NUEVO!", { Size = UDim2.new(1, -6, 1, -2), Position = UDim2.fromOffset(3, 1), ZIndex = 9 })
				local gone = false
				local function remove()
					if not gone then
						gone = true
						tag:Destroy()
					end
				end
				tile.button.Activated:Once(remove)
				task.delay(40, remove)
			end
		end
		loaded = player:GetAttribute("Level") ~= nil
	end
	for _, name in ipairs({ "Level", "Rebirths", "ModoPruebas" }) do
		player:GetAttributeChangedSignal(name):Connect(check)
	end
end

-- Lista con barra de desplazamiento y casillas del mismo tamaño
function Ui.grid(parent: Instance?, cell: Vector2, gap: number, props): ScrollingFrame
	local list = Ui.new("ScrollingFrame", nil, {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 10,
		ScrollBarImageColor3 = Ui.Colors.yellow,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
	})
	for k, v in pairs(props or {}) do
		list[k] = v
	end
	Ui.new("UIGridLayout", list, {
		CellSize = UDim2.fromOffset(cell.X, cell.Y),
		CellPadding = UDim2.fromOffset(gap, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	})
	Ui.new("UIPadding", list, { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 12) })
	list.Parent = parent
	return list
end

function Ui.sound(id: string?, volume: number, pitch: number?)
	if not id then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume * Config.SoundVolume * (player:GetAttribute("Volumen") or 1)
	s.PlaybackSpeed = pitch or 1
	SoundService:PlayLocalSound(s)
	task.delay(4, s.Destroy, s)
end

-- Números cortos: 15000 → 15K, 2400000 → 2.4M
function Ui.short(n: number): string
	for _, unit in ipairs({ { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e4, "K", 1e3 } }) do
		if n >= unit[1] then
			local value = n / (unit[3] or unit[1])
			return (string.format(value < 100 and "%.1f" or "%.0f", value):gsub("%.0$", "")) .. unit[2]
		end
	end
	return tostring(math.floor(n))
end

-- Probabilidad: 55 → "55 %", 0.4 → "0.4 %"
function Ui.percent(n: number): string
	return (string.format("%.2f", n):gsub("0+$", ""):gsub("%.$", "")) .. " %"
end

-- Con una ventana abierta se esconden el chat y la lista de jugadores de Roblox: taparían el título y la X
local openWindows = 0
function Ui.windowOpen(): boolean
	return openWindows > 0
end
local function countWindow(isOpen: boolean)
	openWindows += isOpen and 1 or -1
	for _, kind in ipairs({ Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Chat }) do
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, openWindows == 0)
	end
end

-- Ventana con cabecera de color. options: { id, gui, size (Vector2), title, icon, color, near = {posición, distancia} }
-- Devuelve { gui, frame, body, title, open(), close(), onOpen }
function Ui.window(options)
	local size: Vector2 = options.size
	local gui = Ui.new("ScreenGui", nil, {
		Name = options.gui,
		ResetOnSpawn = false,
		Enabled = false,
		DisplayOrder = options.order or 5,
		IgnoreGuiInset = Ui.isTouch,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local scale = Ui.new("UIScale", gui)
	local function fit()
		local camera = workspace.CurrentCamera
		if camera then
			local view = camera.ViewportSize
			-- En el móvil ocupa todo el alto, también la franja de arriba
			scale.Scale = math.clamp(math.min((view.Y - (Ui.isTouch and 12 or 64)) / (size.Y + 34), view.X / (size.X + 40)), 0.45, 1.2)
		end
	end
	fit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	local frame = Ui.new("Frame", gui, {
		Size = UDim2.fromOffset(size.X, size.Y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 8),
		BackgroundColor3 = options.color:Lerp(BLACK, 0.5),
		BorderSizePixel = 0,
	})
	Ui.round(frame, 22)
	Ui.outline(frame, 5)
	local pop = Ui.new("UIScale", frame)
	-- Cabecera de color y cuerpo azul oscuro
	local inside = Ui.panel(frame, options.color, 20, { Size = UDim2.new(1, 0, 1, -7) })
	local body = Ui.panel(inside, C(62, 70, 138), 16, { Size = UDim2.new(1, -16, 1, -66), Position = UDim2.fromOffset(8, 58) })
	Ui.outline(body, 3)
	local title = Ui.text(inside, options.title, {
		Size = UDim2.new(1, options.icon and -152 or -96, 0, 38),
		Position = UDim2.fromOffset(options.icon and 76 or 20, 10),
		Font = Ui.TITLE,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	title:FindFirstChildOfClass("UIStroke").Thickness = 3
	if options.icon then -- el icono sobresale por la esquina
		Ui.icon(frame, options.icon, { Size = UDim2.fromOffset(84, 84), Position = UDim2.fromOffset(-14, -26), Rotation = -8, ZIndex = 4 }, true)
	end

	local window = { gui = gui, frame = frame, body = body, title = title, header = inside, onOpen = nil }
	function window.close()
		gui.Enabled = false
	end
	function window.open()
		if gui.Enabled then
			return
		end
		player:SetAttribute("Ventana", options.id)
		if window.onOpen then
			window.onOpen()
		end
		gui.Enabled = true
		pop.Scale = 0.6
		TweenService:Create(pop, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	function window.toggle()
		if gui.Enabled then
			window.close()
		else
			window.open()
		end
	end
	local x = Ui.button(frame, "X", Ui.Colors.red, { Size = UDim2.fromOffset(50, 50), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -18, 0, 16) }, window.close)
	x.button.ZIndex = 5
	player:GetAttributeChangedSignal("Ventana"):Connect(function()
		if player:GetAttribute("Ventana") ~= options.id then
			window.close()
		end
	end)
	-- Las ventanas de una tienda se cierran si te alejas
	if options.near then
		RunService.Heartbeat:Connect(function()
			if gui.Enabled then
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if not root or (root.Position - options.near[1]).Magnitude > options.near[2] then
					window.close()
				end
			end
		end)
	end
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		countWindow(gui.Enabled)
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
	return window
end

return Ui
