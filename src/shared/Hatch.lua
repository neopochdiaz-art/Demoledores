--[[
	Hatch (cliente): la animación de abrir huevos (de 1 a 8 a la vez). Tiemblan, se
	llenan de luz, destello del color de la rareza y sale la mascota dando vueltas.
	En modo automático va más rápida y sale el botón PARAR.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(script.Parent.Config)
local Pets = require(script.Parent.Pets)
local PetModels = require(script.Parent.PetModels)
local Ui = require(script.Parent.Ui)

local Hatch = {}
local player = Players.LocalPlayer

local gui = Ui.new("ScreenGui", nil, { Name = "DemoledoresHuevo", DisplayOrder = 15, IgnoreGuiInset = true, ResetOnSpawn = false, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
-- Abriendo huevos cuenta como cinemática (atributo Cine): se esconden la barra de abajo,
-- los botones y los avisos esperan a que acabe
local function setOpen(on: boolean)
	gui.Enabled = on
	if on and not player:GetAttribute("Cine") then
		player:SetAttribute("Cine", "huevo")
	elseif not on and player:GetAttribute("Cine") == "huevo" then
		player:SetAttribute("Cine", nil)
	end
end
local shade = Ui.new("Frame", gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0 })
local stopped = false
local stopButton = Ui.button(gui, "PARAR", Ui.Colors.red, { Size = UDim2.fromOffset(220, 60), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Visible = false, ZIndex = 8 }, function()
	stopped = true
end)
gui.Parent = player:WaitForChild("PlayerGui")

local busy = false
function Hatch.isBusy(): boolean
	return busy
end

-- Rayos de luz que giran detrás de una mascota rara
local function rays(parent: Instance, color: Color3)
	local holder = Ui.new("Frame", parent, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.25, 1.25), BackgroundTransparency = 1, ZIndex = 0 })
	for i = 0, 5 do
		local ray = Ui.new("Frame", holder, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 0.09), Rotation = i * 30, BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 0 })
		Ui.new("UIGradient", ray, { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(1, 1) }) })
	end
	return holder
end

-- results = lo que ha salido: { id, deleted = se ha borrado sola, new = es la primera vez }
-- (el servidor ya las ha guardado). auto = apertura automática. Devuelve si hay que seguir.
function Hatch.play(egg, results, auto: boolean?): boolean
	if busy then
		return false
	end
	busy = true
	stopped = false
	player:SetAttribute("Ventana", "huevo") -- cierra las ventanas
	setOpen(true)
	stopButton.button.Visible = auto == true
	stopButton.set("PARAR")
	shade.BackgroundTransparency = 0.35
	local count = #results
	local columns = count <= 3 and count or math.ceil(count / 2)
	local size = count == 1 and 0.56 or count <= 3 and 0.42 or 0.29
	local slots = {}
	for i = 1, count do
		local column, row = (i - 1) % columns + 1, math.ceil(i / columns)
		local inRow = row * columns <= count and columns or count - (row - 1) * columns
		local slot = Ui.new("Frame", gui, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + (column - (inRow + 1) / 2) * (count <= 3 and 0.28 or 0.22), count <= 3 and 0.44 or 0.24 + (row - 1) * 0.41),
			Size = UDim2.fromScale(size, size),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			BackgroundTransparency = 1,
		})
		local view = Ui.new("ViewportFrame", slot, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 })
		local model = PetModels.Photo(view, PetModels.BuildEgg(egg))
		slots[i] = { slot = slot, view = view, model = model, scale = Ui.new("UIScale", slot, { Scale = 0.2 }) }
		TweenService:Create(slots[i].scale, TweenInfo.new(auto and 0.18 or 0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	task.wait(auto and 0.2 or 0.35)
	-- 1) Temblores, cada vez más fuertes (en automático, solo uno)
	for i = auto and 3 or 1, 3 do
		Ui.sound(Config.Sounds.Hit, 0.5, 0.8 + i * 0.2)
		for step = 1, 8 do
			for _, s in ipairs(slots) do
				s.model:PivotTo(CFrame.Angles(0, math.rad(-24), math.rad((step % 2 == 0 and 1 or -1) * (4 + i * 5) * (1 - step / 9))))
				s.scale.Scale = 1 + i * 0.05 + step * 0.006
			end
			task.wait(0.03)
		end
		task.wait(0.22 - i * 0.05)
	end
	-- 2) Destello (del color de la más rara) y sale cada mascota
	local best = Pets.Rarities.Comun
	for _, result in ipairs(results) do
		local rarity = Pets.Rarities[Pets.Get(result.id).rarity]
		best = rarity.order > best.order and rarity or best
	end
	-- El huevo se hincha justo antes de romperse
	for _, s in ipairs(slots) do
		TweenService:Create(s.scale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.3 }):Play()
	end
	task.wait(0.12)
	shade.BackgroundColor3 = best.color:Lerp(Color3.new(1, 1, 1), 0.4)
	shade.BackgroundTransparency = 0
	-- Las raras dejan la pantalla teñida de su color (y las muy raras, con un golpe de cámara)
	local tint = best.order >= 3 and best.color:Lerp(Color3.new(0, 0, 0), 0.55) or Color3.new(0, 0, 0)
	TweenService:Create(shade, TweenInfo.new(best.order >= 4 and 1.1 or 0.55), { BackgroundTransparency = 0.3, BackgroundColor3 = tint }):Play()
	local camera = workspace.CurrentCamera
	if best.order >= 4 and camera then
		local fov = camera.FieldOfView
		camera.FieldOfView = fov - 12
		TweenService:Create(camera, TweenInfo.new(0.8, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { FieldOfView = fov }):Play()
	end
	local banner
	if best.order >= 3 then
		-- Cartel gigante con la rareza
		banner = Ui.text(gui, "¡" .. string.upper(best.name) .. "!", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.1), Size = UDim2.fromScale(0.6, 0.13), Font = Ui.TITLE, TextColor3 = best.color, ZIndex = 6 })
		banner:FindFirstChildOfClass("UIStroke").Thickness = 5
		local pop = Ui.new("UIScale", banner, { Scale = 0.2 })
		TweenService:Create(pop, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	if best.order >= 4 then
		-- Lluvia de confeti
		for k = 1, 40 do
			local bit = Ui.new("Frame", gui, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(math.random(), -0.05),
				Size = UDim2.fromOffset(math.random(8, 14), math.random(14, 22)),
				Rotation = math.random(0, 360),
				BackgroundColor3 = k % 4 == 0 and Color3.new(1, 1, 1) or best.color:Lerp(Color3.fromHSV(math.random(), 0.7, 1), 0.5),
				BorderSizePixel = 0,
				ZIndex = 5,
			})
			TweenService:Create(bit, TweenInfo.new(math.random(18, 32) / 10, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.fromScale(bit.Position.X.Scale + (math.random() - 0.5) * 0.3, 1.1),
				Rotation = bit.Rotation + math.random(-540, 540),
			}):Play()
			task.delay(3.4, bit.Destroy, bit)
		end
	end
	Ui.sound(Config.Sounds.Sparkle, auto and best.order < 4 and 0.5 or 1, 1)
	if best.order >= 4 then
		Ui.sound(Config.Sounds.Win, 0.9, 1)
	end
	for i, s in ipairs(slots) do
		local result = results[i]
		local cfg = Pets.Get(result.id)
		local rarity = Pets.Rarities[cfg.rarity]
		s.model = PetModels.Photo(s.view, PetModels.BuildPet(cfg))
		if rarity.order >= 3 then
			s.rays = rays(s.slot, rarity.color)
		end
		s.scale.Scale = 0.3
		TweenService:Create(s.scale, TweenInfo.new(auto and 0.25 or 0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.05 }):Play()
		Ui.text(s.slot, cfg.name, { Size = UDim2.fromScale(0.98, 0.12), Position = UDim2.fromScale(0.01, 1), Font = Ui.TITLE, TextColor3 = rarity.color, ZIndex = 3 })
		local info = Ui.text(s.slot, rarity.name .. "  ·  +" .. math.floor(cfg.bonus * 100 + 0.5) .. " %", { Size = UDim2.fromScale(1, 0.085), Position = UDim2.fromScale(0, 1.13), ZIndex = 3 })
		if result.deleted then
			info.Text = "Borrada"
			info.TextColor3 = Color3.fromRGB(255, 130, 130)
			s.view.ImageTransparency = 0.45
		end
		if result.new then
			local new = Ui.text(s.slot, "¡NUEVA!", { Size = UDim2.fromScale(0.6, 0.14), Position = UDim2.fromScale(0.56, 0), Rotation = 12, Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, ZIndex = 4 })
			new:FindFirstChildOfClass("UIStroke").Thickness = 3
		end
	end
	local start = os.clock()
	local spin = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		for _, s in ipairs(slots) do
			s.model:PivotTo(CFrame.new(0, math.abs(math.sin(t * 5)) * 0.18, 0) * CFrame.Angles(0, math.rad(-24) + math.sin(t * 2.2) * 0.6, 0))
			if s.rays then
				s.rays.Rotation = t * 40
			end
		end
	end)
	task.wait(best.order >= 4 and 3 or auto and 1 or 2)
	spin:Disconnect()
	if banner then
		banner:Destroy()
	end
	for _, s in ipairs(slots) do
		s.slot:Destroy()
	end
	busy = false
	local continue_ = auto == true and not stopped
	setOpen(continue_) -- en automático sigue abierta hasta el siguiente huevo
	return continue_
end

-- Cierra la pantalla (cuando se acaban los huevos en automático)
function Hatch.hide()
	if not busy then
		setOpen(false)
	end
end

return Hatch