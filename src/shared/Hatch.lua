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
	gui.Enabled = true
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
	shade.BackgroundColor3 = best.color:Lerp(Color3.new(1, 1, 1), 0.4)
	shade.BackgroundTransparency = 0
	TweenService:Create(shade, TweenInfo.new(0.55), { BackgroundTransparency = 0.35, BackgroundColor3 = Color3.new(0, 0, 0) }):Play()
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
		Ui.text(s.slot, cfg.name, { Size = UDim2.fromScale(1.15, 0.12), Position = UDim2.fromScale(-0.075, 1), Font = Ui.TITLE, TextColor3 = rarity.color, ZIndex = 3 })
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
	for _, s in ipairs(slots) do
		s.slot:Destroy()
	end
	busy = false
	local continue_ = auto == true and not stopped
	gui.Enabled = continue_ -- en automático sigue abierta hasta el siguiente huevo
	return continue_
end

-- Cierra la pantalla (cuando se acaban los huevos en automático)
function Hatch.hide()
	if not busy then
		gui.Enabled = false
	end
end

return Hatch