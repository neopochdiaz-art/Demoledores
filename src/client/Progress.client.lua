--[[
	Progress (cliente): estadísticas, stamina para correr y rebirth.
	- Barra de stamina encima de la mochila.
	- Correr: mantén Shift (o pulsa el botón 🏃 en el móvil).
	- Botón STATS: tus estadísticas y cómo entrenarlas.
	- Botón REBIRTH: qué ganas y qué necesitas para hacerlo.
	- Botones 🎁 REGALO (regalo diario) y 🎟️ CÓDIGOS, debajo del objetivo.
	- Botón ⚙️ AJUSTES: sonido y modo ligero (para móviles y PCs lentos).
	El servidor decide todo (src/server/StatService.lua); aquí solo se enseña.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local ORANGE = Color3.fromRGB(255, 130, 30)
local CYAN = Color3.fromRGB(90, 210, 255)
local YELLOW_GLOW = Color3.fromRGB(255, 220, 80)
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
	return g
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
	back.BackgroundColor3 = Color3.fromRGB(16, 16, 22) -- más oscuro que la ventana, si no la barra vacía no se ve
	for k, v in pairs(props) do
		back[k] = v
	end
	back.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = back
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.Parent = back
	gradient(fill, fillColor, fillColor:Lerp(Color3.new(0, 0, 0), 0.35))
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(1, 0)
	c2.Parent = fill
	return back, fill
end

local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresProgreso"
gui.DisplayOrder = 1
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- las ventanas (ZIndex 5) tapan los botones
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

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
-- Stamina
------------------------------------------------------------------

-- Encima de la mochila de Roblox, en el centro
local staminaBack, staminaFill = bar(gui, {
	Size = UDim2.fromOffset(240, 14),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -86),
}, Color3.fromRGB(90, 230, 120))
local staminaStroke = Instance.new("UIStroke")
staminaStroke.Thickness = 2
staminaStroke.Color = Color3.fromRGB(10, 10, 14)
staminaStroke.Parent = staminaBack
local staminaText = label(staminaBack, "", {
	Size = UDim2.new(1, 0, 0, 16),
	Position = UDim2.fromOffset(0, -18),
	Font = TITLE_FONT,
	TextColor3 = Color3.fromRGB(200, 255, 210),
})

local function refreshStamina()
	local stamina = player:GetAttribute("Stamina") or 100
	local maxStamina = player:GetAttribute("MaxStamina") or 100
	local ratio = math.clamp(stamina / math.max(1, maxStamina), 0, 1)
	TweenService:Create(staminaFill, TweenInfo.new(0.12), { Size = UDim2.fromScale(ratio, 1) }):Play()
	staminaText.Text = "🏃 " .. math.floor(stamina) .. " / " .. maxStamina
	-- Llena y sin correr: casi invisible para no molestar
	local resting = ratio >= 1 and not player:GetAttribute("Sprinting")
	staminaBack.BackgroundTransparency = resting and 0.6 or 0
	staminaFill.BackgroundTransparency = resting and 0.5 or 0
	staminaText.TextTransparency = resting and 0.6 or 0
	staminaFill.BackgroundColor3 = ratio < 0.2 and Color3.fromRGB(255, 120, 120) or Color3.new(1, 1, 1)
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
-- Ventanas: estadísticas y rebirth
------------------------------------------------------------------

local function window(title: string, color: Color3, height: number)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(440, height)
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.Visible = false
	frame.ZIndex = 5
	-- Abierta, también por encima de los botones de otros scripts
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		gui.DisplayOrder = frame.Visible and 4 or 1
	end)
	gradient(frame, Color3.fromRGB(52, 52, 70), DARK)
	decorate(frame, 18)
	frame.Parent = gui
	label(frame, title, {
		Size = UDim2.new(1, -90, 0, 38),
		Position = UDim2.fromOffset(20, 12),
		Font = TITLE_FONT,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(40, 40)
	close.Position = UDim2.new(1, -52, 0, 10)
	close.BackgroundColor3 = Color3.new(1, 1, 1)
	close.Text = ""
	gradient(close, Color3.fromRGB(220, 70, 70), Color3.fromRGB(150, 45, 45))
	decorate(close, 10)
	close.Parent = frame
	label(close, "X", { Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.16), Font = TITLE_FONT })
	close.Activated:Connect(function()
		frame.Visible = false
	end)
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	return frame, scale
end

local windows = {}
local function toggle(frame: Frame, scale: UIScale, refresh: () -> ())
	local show = not frame.Visible
	for _, other in ipairs(windows) do
		other.Visible = false
	end
	if show then
		player:SetAttribute("Ventana", "progreso") -- cierra las ventanas de otros scripts
		refresh()
		frame.Visible = true
		scale.Scale = 0.7
		TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

player:GetAttributeChangedSignal("Ventana"):Connect(function()
	if player:GetAttribute("Ventana") ~= "progreso" then
		for _, frame in ipairs(windows) do
			frame.Visible = false
		end
	end
end)

-- Estadísticas
local statsFrame, statsScale = window("📊 ESTADÍSTICAS", ORANGE, 70 + #Config.Stats.Order * 106)
table.insert(windows, statsFrame)
local statRows = {}
for i, name in ipairs(Config.Stats.Order) do
	local info = Config.Stats.Info[name]
	local y = 58 + (i - 1) * 106
	local title = label(statsFrame, "", {
		Size = UDim2.new(1, -40, 0, 26),
		Position = UDim2.fromOffset(20, y),
		Font = TITLE_FONT,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local _, fill = bar(statsFrame, { Size = UDim2.new(1, -40, 0, 16), Position = UDim2.fromOffset(20, y + 30) }, ORANGE)
	local effect = label(statsFrame, "", {
		Size = UDim2.new(1, -40, 0, 19),
		Position = UDim2.fromOffset(20, y + 50),
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(140, 255, 140),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	label(statsFrame, "Cómo entrenar: " .. info.how, {
		Size = UDim2.new(1, -40, 0, 17),
		Position = UDim2.fromOffset(20, y + 72),
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(205, 205, 218),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	statRows[name] = { title = title, fill = fill, effect = effect, icon = info.icon }
end

local function refreshStats()
	local S = Config.Stats
	for name, row in pairs(statRows) do
		local level = player:GetAttribute("Stat_" .. name) or 1
		local xp = player:GetAttribute("StatXp_" .. name) or 0
		local need = Config.XpToNext(level)
		local maxed = level >= S.MaxLevel
		row.title.Text = row.icon .. " " .. string.upper(name) .. "  ·  NIVEL " .. level .. (maxed and " (MÁX)" or "")
		row.fill.Size = UDim2.fromScale(maxed and 1 or math.clamp(xp / need, 0, 1), 1)
		if name == "Fuerza" then
			row.effect.Text = "+" .. math.floor((level - 1) * S.DamagePerStrength * 100 + 0.5) .. " % de daño   ·   " .. (maxed and "" or (xp .. " / " .. need .. " XP"))
		elseif name == "Resistencia" then
			row.effect.Text = "Aguante al correr: " .. (Config.Sprint.BaseStamina + (level - 1) * S.StaminaPerLevel) .. "   ·   " .. (maxed and "" or (xp .. " / " .. need .. " XP"))
		else
			local speed = math.min(Config.Sprint.MaxSprintSpeed, Config.Sprint.SprintSpeed + (level - 1) * S.SpeedPerLevel)
			row.effect.Text = "Velocidad al correr: " .. (math.floor(speed * 10) / 10) .. "   ·   " .. (maxed and "" or (xp .. " / " .. need .. " XP"))
		end
	end
end
player.AttributeChanged:Connect(function(name)
	if statsFrame.Visible and string.sub(name, 1, 4) == "Stat" then
		refreshStats()
	end
end)

-- Rebirth
local rebirthFrame, rebirthScale = window("🔁 REBIRTH", CYAN, 420)
table.insert(windows, rebirthFrame)
local rebirthInfo = label(rebirthFrame, "", {
	Size = UDim2.new(1, -40, 0, 212),
	Position = UDim2.fromOffset(20, 60),
	Font = Enum.Font.GothamMedium,
	TextScaled = false,
	TextSize = 18,
	LineHeight = 1.35,
	TextWrapped = true,
	RichText = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
})
local rebirthStatus = label(rebirthFrame, "", {
	Size = UDim2.new(1, -40, 0, 24),
	Position = UDim2.fromOffset(20, 290),
	TextColor3 = Color3.fromRGB(255, 140, 140),
})
local rebirthButton = Instance.new("TextButton")
rebirthButton.Size = UDim2.new(1, -40, 0, 58)
rebirthButton.Position = UDim2.new(0, 20, 1, -78)
rebirthButton.BackgroundColor3 = Color3.new(1, 1, 1)
rebirthButton.Text = ""
local rebirthGradient = gradient(rebirthButton, CYAN, CYAN:Lerp(Color3.new(0, 0, 0), 0.35))
decorate(rebirthButton, 12)
rebirthButton.Parent = rebirthFrame
local rebirthButtonText = label(rebirthButton, "", { Size = UDim2.new(1, -16, 1, -14), Position = UDim2.fromOffset(8, 7), Font = TITLE_FONT })

local function refreshRebirth()
	local rebirths = player:GetAttribute("Rebirths") or 0
	local cost = player:GetAttribute("RebirthCost") or Config.RebirthCost(rebirths)
	local level = player:GetAttribute("Level") or 1
	local money = player:GetAttribute("Money") or 0
	local now = Config.MoneyMultiplier(rebirths)
	local after = Config.MoneyMultiplier(rebirths + 1)
	local lastContract = Config.Contracts[#Config.Contracts].name
	rebirthInfo.Text = "Tienes <b>" .. rebirths .. "</b> rebirths y ganas <b>x" .. now .. "</b> de dinero\n"
		.. "✅ <font color=\"#8CFF8C\">Ganarás <b>x" .. after .. " de dinero para siempre</b></font>\n"
		.. "✅ Entrenarás un <b>" .. math.floor(Config.Rebirth.XpBonus * (rebirths + 1) * 100 + 0.5) .. " %</b> más rápido\n"
		.. "✅ Mazos de rebirth y edificios de <b>" .. Config.RebirthTheme(rebirths + 1).name .. "</b>\n"
		.. "❌ Vuelves a la Caseta, sin dinero ni mazos normales\n"
		.. "🎒 Te quedas los obreros, los explosivos y tus stats\n"
		.. "🔑 Necesitas tirar el <b>" .. lastContract .. "</b> y <b>" .. Config.FormatMoney(cost) .. " $</b>"
	local ready = level > #Config.Contracts and money >= cost
	if level <= #Config.Contracts then
		rebirthStatus.Text = "Aún te falta demoler el " .. lastContract
	elseif money < cost then
		rebirthStatus.Text = "Te faltan " .. Config.FormatMoney(cost - money) .. " $"
	else
		rebirthStatus.Text = ""
	end
	rebirthButtonText.Text = ready and ("HACER REBIRTH " .. (rebirths + 1)) or ("🔒 REBIRTH " .. (rebirths + 1))
	local color = ready and CYAN or Color3.fromRGB(90, 90, 100)
	rebirthGradient.Color = ColorSequence.new(color, color:Lerp(Color3.new(0, 0, 0), 0.35))
end
player.AttributeChanged:Connect(function()
	if rebirthFrame.Visible then
		refreshRebirth()
	end
end)

-- Hay que pulsar dos veces: la primera pide confirmación
local confirmUntil = 0
local busy = false
rebirthButton.Activated:Connect(function()
	if busy then
		return
	end
	local now = os.clock()
	if now > confirmUntil then
		confirmUntil = now + 3
		rebirthButtonText.Text = "¿SEGURO? PULSA OTRA VEZ"
		return
	end
	confirmUntil = 0
	busy = true
	local ok, success = pcall(function()
		return Remotes.Rebirth:InvokeServer()
	end)
	busy = false
	if ok and success then
		rebirthFrame.Visible = false
	else
		refreshRebirth()
	end
end)

------------------------------------------------------------------
-- Botones STATS y REBIRTH (debajo de MI OBRA y TIENDA)
------------------------------------------------------------------

local function sideButton(text: string, order: number, color: Color3, onClick: () -> ())
	local button = Instance.new("TextButton")
	button.Size = UDim2.fromOffset(180, 50)
	button.AnchorPoint = Vector2.new(1, 0.5)
	-- En el móvil, un poco más arriba: abajo a la derecha está el botón de saltar
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	button.Position = UDim2.new(1, -12, 0.5, (order - 2.5) * 60 - (touch and 45 or 0))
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
	button.Activated:Connect(onClick)
	return button
end

sideButton("📊 STATS", 3, Color3.fromRGB(230, 120, 40), function()
	toggle(statsFrame, statsScale, refreshStats)
end)
local rebirthSide = sideButton("🔁 REBIRTH", 4, Color3.fromRGB(60, 150, 220), function()
	toggle(rebirthFrame, rebirthScale, refreshRebirth)
end)

-- El botón de rebirth brilla cuando ya puedes hacerlo
local glow = rebirthSide:FindFirstChildOfClass("UIStroke") :: UIStroke
task.spawn(function()
	while true do
		local rebirths = player:GetAttribute("Rebirths") or 0
		local ready = (player:GetAttribute("Level") or 1) > #Config.Contracts
			and (player:GetAttribute("Money") or 0) >= (player:GetAttribute("RebirthCost") or Config.RebirthCost(rebirths))
		glow.Color = ready and CYAN or Color3.fromRGB(10, 10, 14)
		glow.Thickness = ready and (4 + math.sin(os.clock() * 6) * 2) or 3
		task.wait(ready and 0.05 or 1)
	end
end)

------------------------------------------------------------------
-- Regalo diario y códigos (a la izquierda, debajo del objetivo)
------------------------------------------------------------------

-- Cuatro iconos en fila: REGALO, CÓDIGOS, MISIONES (Quests.client.lua) y AJUSTES.
-- En el móvil no se ve el objetivo y los iconos suben, para dejar sitio al joystick.
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local function smallButton(icon: string, text: string, slot: number, color: Color3)
	local button = Instance.new("TextButton")
	button.Size = UDim2.fromOffset(58, 60)
	button.Position = UDim2.new(0, 12 + (slot - 1) * 64, 0.5, isTouch and 8 or 100)
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	button.Text = ""
	button.AutoButtonColor = true
	gradient(button, color, color:Lerp(Color3.new(0, 0, 0), 0.3))
	decorate(button, 12)
	button.Parent = gui
	label(button, icon, { Size = UDim2.new(1, -16, 0, 34), Position = UDim2.fromOffset(8, 4) })
	local caption = label(button, text, { Size = UDim2.new(1, -2, 0, 17), Position = UDim2.new(0, 1, 1, -20), Font = TITLE_FONT })
	return button, caption
end

local giftButton, giftText = smallButton("🎁", "REGALO", 1, Color3.fromRGB(220, 60, 120))
local giftStroke = giftButton:FindFirstChildOfClass("UIStroke") :: UIStroke
giftButton.Activated:Connect(function()
	if player:GetAttribute("DailyReady") then
		pcall(function()
			Remotes.ClaimDaily:InvokeServer()
		end)
	end
end)
task.spawn(function()
	while true do
		local ready = player:GetAttribute("DailyReady")
		if ready then
			giftText.Text = "REGALO"
			giftStroke.Color = YELLOW_GLOW
			giftStroke.Thickness = 4 + math.sin(os.clock() * 6) * 2
			task.wait(0.05)
		else
			local left = math.max(0, (player:GetAttribute("DailyNext") or 0) - os.time())
			giftText.Text = string.format("%02d:%02d", math.floor(left / 3600), math.floor(left / 60) % 60)
			giftStroke.Color = Color3.fromRGB(10, 10, 14)
			giftStroke.Thickness = 3
			task.wait(1)
		end
	end
end)

-- Ventana de códigos
local codesFrame, codesScale = window("🎟️ CÓDIGOS", Color3.fromRGB(180, 140, 255), 220)
table.insert(windows, codesFrame)
local box = Instance.new("TextBox")
box.Size = UDim2.new(1, -40, 0, 50)
box.Position = UDim2.fromOffset(20, 64)
box.BackgroundColor3 = Color3.fromRGB(240, 240, 245)
box.PlaceholderText = "Escribe un código..."
box.Text = ""
box.ClearTextOnFocus = false
box.Font = BODY_FONT
box.TextScaled = true
box.TextColor3 = Color3.fromRGB(30, 30, 40)
decorate(box, 10)
local boxPadding = Instance.new("UIPadding")
boxPadding.PaddingLeft = UDim.new(0, 14)
boxPadding.PaddingRight = UDim.new(0, 14)
boxPadding.PaddingTop = UDim.new(0, 9)
boxPadding.PaddingBottom = UDim.new(0, 9)
boxPadding.Parent = box
box.Parent = codesFrame
local codeButton = Instance.new("TextButton")
codeButton.Size = UDim2.new(1, -40, 0, 54)
codeButton.Position = UDim2.new(0, 20, 1, -74)
codeButton.BackgroundColor3 = Color3.new(1, 1, 1)
codeButton.Text = ""
gradient(codeButton, Color3.fromRGB(150, 110, 240), Color3.fromRGB(95, 65, 170))
decorate(codeButton, 12)
codeButton.Parent = codesFrame
label(codeButton, "CANJEAR", { Size = UDim2.new(1, -16, 1, -14), Position = UDim2.fromOffset(8, 7), Font = TITLE_FONT })
local redeeming = false
codeButton.Activated:Connect(function()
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
		codesFrame.Visible = false
	end
end)
local codesButton = smallButton("🎟️", "CÓDIGOS", 2, Color3.fromRGB(130, 90, 220))
codesButton.Activated:Connect(function()
	toggle(codesFrame, codesScale, function() end)
end)

------------------------------------------------------------------
-- Ajustes: volumen y modo ligero (se guardan solo mientras juegas)
------------------------------------------------------------------

local Lighting = game:GetService("Lighting")

local settingsFrame, settingsScale = window("⚙️ AJUSTES", Color3.fromRGB(200, 200, 215), 315)
table.insert(windows, settingsFrame)

local function settingRow(y: number, title: string, options: { string }, onPick: (number) -> ())
	label(settingsFrame, title, {
		Size = UDim2.new(0.42, -20, 0, 30),
		Position = UDim2.fromOffset(20, y + 8),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local buttons = {}
	local function select(index: number)
		for i, b in ipairs(buttons) do
			local color = i == index and Color3.fromRGB(90, 200, 100) or Color3.fromRGB(80, 80, 95)
			b.gradient.Color = ColorSequence.new(color, color:Lerp(Color3.new(0, 0, 0), 0.3))
		end
		onPick(index)
	end
	local width = (440 * 0.58 - 20 - (#options - 1) * 8) / #options
	for i, option in ipairs(options) do
		local button = Instance.new("TextButton")
		button.Size = UDim2.fromOffset(width, 46)
		button.Position = UDim2.new(0.42, (i - 1) * (width + 8), 0, y)
		button.BackgroundColor3 = Color3.new(1, 1, 1)
		button.Text = ""
		local g = gradient(button, Color3.new(1, 1, 1), Color3.new(1, 1, 1))
		decorate(button, 10)
		button.Parent = settingsFrame
		label(button, option, { Size = UDim2.new(1, -10, 1, -14), Position = UDim2.fromOffset(5, 7), Font = TITLE_FONT })
		button.Activated:Connect(function()
			select(i)
		end)
		buttons[i] = { gradient = g }
	end
	return select
end

local selectVolume = settingRow(66, "🔊 Sonido", { "NO", "BAJO", "ALTO" }, function(i)
	player:SetAttribute("Volumen", ({ 0, 0.5, 1 })[i])
end)
selectVolume(3)

-- La música la pone Sound.client.lua
local selectMusic = settingRow(136, "🎵 Música", { "NO", "SÍ" }, function(i)
	player:SetAttribute("Musica", i == 2)
end)
selectMusic(2)

label(settingsFrame, "Si el juego te va lento, pon Ligero en SÍ", {
	Size = UDim2.new(1, -40, 0, 18),
	Position = UDim2.fromOffset(20, 272),
	Font = Enum.Font.GothamMedium,
	TextColor3 = Color3.fromRGB(205, 205, 218),
	TextXAlignment = Enum.TextXAlignment.Left,
})

-- Modo ligero: quita coches, gente y efectos caros. Ayuda en móviles y PCs lentos.
local savedEffects = {}
local selectLight = settingRow(206, "🍃 Ligero", { "NO", "SÍ" }, function(i)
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
end)
selectLight(1)

local settingsButton = smallButton("⚙️", "AJUSTES", 4, Color3.fromRGB(90, 95, 115))
settingsButton.Activated:Connect(function()
	toggle(settingsFrame, settingsScale, function() end)
end)
