--[[
	Pets (cliente): todo lo que se ve de las mascotas.
	1) Los huevos del mundo flotan y giran; al pulsar "Abrir", animación del huevo.
	2) Las mascotas equipadas de cada jugador flotan detrás de él (solo dibujo).
	3) Botón 🐾 MASCOTAS y su ventana: equipar, quitar y borrar.
	Los datos llegan en el atributo "Mascotas" (JSON) que pone PetService.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Pets = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Pets"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
-- Sin el servidor de mascotas (PetService) no hay nada que enseñar
if not Remotes:WaitForChild("HatchEgg", 15) then
	return
end
local TITLE_FONT = Enum.Font.LuckiestGuy

local function sound(id: string?, volume: number, pitch: number?)
	if not id then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume * Config.SoundVolume * (player:GetAttribute("Volumen") or 1)
	s.PlaybackSpeed = pitch or 1
	SoundService:PlayLocalSound(s)
	task.delay(4, function()
		s:Destroy()
	end)
end

------------------------------------------------------------------
-- Modelo de una mascota (piezas simples, estilo Roblox)
------------------------------------------------------------------

local function piece(model: Model, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?, material: Enum.Material?)
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Shape = shape or Enum.PartType.Block
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = model
	return p
end

-- Cada especie tiene orejas, alas, cuernos... encima de un cuerpo mono
local EARS = {
	perro = "caidas", gato = "punta", zorro = "punta", conejo = "largas",
	osito = "redondas", panda = "redondas", cerdito = "punta", murcielago = "punta",
}
local ROUND = { slime = true, pollito = true, buho = true, rana = true, pinguino = true }

local function buildPet(cfg): Model
	local m = Instance.new("Model")
	m.Name = cfg.id
	local o = CFrame.new()
	local mat = cfg.material
	local shape = cfg.shape
	local body
	if ROUND[shape] then
		body = piece(m, Vector3.new(1.8, 1.7, 1.7), o, cfg.body, Enum.PartType.Ball, mat)
		if shape == "slime" then
			body.Transparency = 0.25
		end
	else
		body = piece(m, Vector3.new(1.7, 1.4, 1.5), o, cfg.body, nil, mat)
	end
	local function add(size, cf, color, kind, material)
		return piece(m, size, o * cf, color or cfg.accent, kind, material or mat)
	end
	local top = body.Size.Y / 2
	-- Orejas
	local ears = EARS[shape]
	for _, x in ipairs({ -0.5, 0.5 }) do
		local side = x > 0 and 1 or -1
		if ears == "punta" then
			add(Vector3.new(0.4, 0.5, 0.2), CFrame.new(x, top + 0.2, 0) * CFrame.Angles(0, 0, math.rad(-20 * side)), shape == "cerdito" and cfg.body or cfg.accent)
		elseif ears == "caidas" then
			add(Vector3.new(0.3, 0.8, 0.5), CFrame.new(x * 2, 0.1, 0) * CFrame.Angles(0, 0, math.rad(15 * side)))
		elseif ears == "largas" then
			add(Vector3.new(0.3, 1.1, 0.2), CFrame.new(x * 0.7, top + 0.5, 0), cfg.body)
		elseif ears == "redondas" then
			add(Vector3.new(0.5, 0.5, 0.5), CFrame.new(x * 1.3, top, 0), shape == "panda" and Color3.fromRGB(25, 25, 30) or cfg.accent, Enum.PartType.Ball)
		end
	end
	-- Detalles de cada especie
	if shape == "pollito" or shape == "pinguino" or shape == "buho" or shape == "fenix" then
		add(Vector3.new(0.35, 0.25, 0.4), CFrame.new(0, -0.15, -0.95), Color3.fromRGB(255, 170, 40), nil, Enum.Material.SmoothPlastic)
	end
	if shape == "pinguino" then
		add(Vector3.new(1.2, 1.2, 0.2), CFrame.new(0, -0.2, -0.78), Color3.new(1, 1, 1), Enum.PartType.Ball, Enum.Material.SmoothPlastic)
	end
	if shape == "cerdito" then
		add(Vector3.new(0.6, 0.4, 0.2), CFrame.new(0, -0.25, -0.8), cfg.accent)
	end
	if shape == "buho" then
		for _, x in ipairs({ -0.55, 0.55 }) do
			add(Vector3.new(0.25, 0.5, 0.25), CFrame.new(x, top + 0.15, 0) * CFrame.Angles(0, 0, math.rad(x * -30)))
		end
	end
	if shape == "rana" then
		for _, x in ipairs({ -0.45, 0.45 }) do
			add(Vector3.new(0.5, 0.5, 0.5), CFrame.new(x, top, -0.3), cfg.body, Enum.PartType.Ball)
		end
	end
	if shape == "robot" then
		add(Vector3.new(0.15, 0.6, 0.15), CFrame.new(0, top + 0.3, 0))
		add(Vector3.new(0.35, 0.35, 0.35), CFrame.new(0, top + 0.65, 0), nil, Enum.PartType.Ball, Enum.Material.Neon)
	end
	if shape == "zorro" or shape == "gato" or shape == "perro" or shape == "dino" or shape == "dragon" then
		add(Vector3.new(0.35, 0.35, 1), CFrame.new(0, -0.1, 1.1) * CFrame.Angles(math.rad(25), 0, 0))
	end
	if shape == "dino" or shape == "dragon" then
		for i = 0, 2 do
			add(Vector3.new(0.15, 0.4, 0.35), CFrame.new(0, top + 0.1, -0.4 + i * 0.4))
		end
	end
	if shape == "dragon" or shape == "unicornio" then
		add(Vector3.new(0.2, 0.7, 0.2), CFrame.new(0, top + 0.35, -0.45) * CFrame.Angles(math.rad(-20), 0, 0), shape == "unicornio" and Color3.fromRGB(255, 220, 90) or cfg.accent, nil, Enum.Material.Neon)
	end
	if shape == "unicornio" then
		add(Vector3.new(0.3, 0.5, 1.2), CFrame.new(0, top + 0.1, 0.2))
	end
	if shape == "fenix" then
		add(Vector3.new(0.2, 0.6, 0.6), CFrame.new(0, top + 0.3, 0), nil, nil, Enum.Material.Neon)
	end
	-- Alas
	if shape == "murcielago" or shape == "dragon" or shape == "fenix" or shape == "pollito" or shape == "buho" then
		local big = (shape == "pollito" or shape == "buho") and 0.6 or 1.2
		for _, x in ipairs({ -1, 1 }) do
			add(Vector3.new(big, 0.15, 0.8), CFrame.new(x * (0.85 + big / 2), 0.2, 0.1) * CFrame.Angles(0, 0, math.rad(20 * x)), nil, nil, shape == "fenix" and Enum.Material.Neon or mat)
		end
	end
	if shape == "panda" then
		for _, x in ipairs({ -0.35, 0.35 }) do
			add(Vector3.new(0.55, 0.55, 0.08), CFrame.new(x, 0.15, -body.Size.Z / 2 + 0.01), Color3.fromRGB(25, 25, 30), nil, Enum.Material.SmoothPlastic)
		end
	end
	body.Name = "Cuerpo"
	-- Ojos grandes y sonrisa: así se ve mono, no realista
	local front = -body.Size.Z / 2 - 0.02
	if ROUND[shape] then
		front += 0.15
	end
	for _, x in ipairs({ -0.35, 0.35 }) do
		piece(m, Vector3.new(0.42, 0.42, 0.1), o * CFrame.new(x, 0.15, front - 0.03), Color3.new(1, 1, 1), Enum.PartType.Block)
		piece(m, Vector3.new(0.22, 0.22, 0.1), o * CFrame.new(x, 0.12, front - 0.07), Color3.fromRGB(20, 20, 25))
	end
	piece(m, Vector3.new(0.5, 0.1, 0.1), o * CFrame.new(0, -0.3, front - 0.03), Color3.fromRGB(20, 20, 25))
	m.PrimaryPart = body
	return m
end

------------------------------------------------------------------
-- Huevos del mundo: flotan y giran
------------------------------------------------------------------

local eggs = {}
local function addEgg(part: Instance)
	if part:IsA("BasePart") and part:GetAttribute("Huevo") then
		eggs[part] = part.CFrame
	end
end
local stand = workspace:WaitForChild("Huevos", 30)
if stand then
	for _, item in ipairs(stand:GetChildren()) do
		addEgg(item)
	end
	stand.ChildAdded:Connect(addEgg)
end

------------------------------------------------------------------
-- Mascotas que te siguen
------------------------------------------------------------------

local followers = {} -- followers[player] = { key, models = { model } }
local followFolder = Instance.new("Folder")
followFolder.Name = "MascotasVisibles"
followFolder.Parent = workspace

local function readPets(owner: Player)
	local ok, data = pcall(HttpService.JSONDecode, HttpService, owner:GetAttribute("Mascotas") or "")
	if not ok or type(data) ~= "table" then
		return { list = {}, equipped = {} }
	end
	data.list = data.list or {}
	data.equipped = data.equipped or {}
	return data
end

local function clearFollowers(owner: Player)
	local entry = followers[owner]
	followers[owner] = nil
	for _, m in ipairs(entry and entry.models or {}) do
		m:Destroy()
	end
end

local function refreshFollowers(owner: Player)
	local key = owner:GetAttribute("Mascotas") or ""
	if followers[owner] and followers[owner].key == key then
		return
	end
	clearFollowers(owner)
	local data = readPets(owner)
	local models = {}
	for _, uid in ipairs(data.equipped) do
		for _, pet in ipairs(data.list) do
			local cfg = pet.uid == uid and Pets.Get(pet.id)
			if cfg then
				local m = buildPet(cfg)
				m.Parent = followFolder
				table.insert(models, m)
			end
		end
	end
	followers[owner] = { key = key, models = models }
end

local SLOTS = { Vector3.new(-3.5, 0, 3.5), Vector3.new(3.5, 0, 3.5), Vector3.new(0, 0, 5.5) }
RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for part, base in pairs(eggs) do
		if part.Parent then
			part.CFrame = base * CFrame.new(0, math.sin(t * 2 + base.X) * 0.35, 0) * CFrame.Angles(0, t * 0.8, 0)
		else
			eggs[part] = nil
		end
	end
	local camera = workspace.CurrentCamera
	for _, owner in ipairs(Players:GetPlayers()) do
		local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
		local far = not root or not camera or (root.Position - camera.CFrame.Position).Magnitude > 150
		local hidden = owner ~= player and player:GetAttribute("Ligero")
		if far or hidden then
			if followers[owner] then
				clearFollowers(owner)
			end
			continue
		end
		refreshFollowers(owner)
		for i, m in ipairs(followers[owner].models) do
			local slot = SLOTS[i] or SLOTS[1]
			local goal = root.CFrame * CFrame.new(slot + Vector3.new(0, math.sin(t * 3 + i) * 0.4 + 0.5, 0))
			local current = m:GetPivot()
			local look = CFrame.lookAlong(goal.Position, root.CFrame.LookVector)
			m:PivotTo(current:Lerp(look, 0.15))
		end
	end
end)
Players.PlayerRemoving:Connect(clearFollowers)

------------------------------------------------------------------
-- Pantalla y ventana
------------------------------------------------------------------

local function decorate(frame: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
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
	l.Font = Enum.Font.GothamBold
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

-- Foto de una mascota en un ViewportFrame
local function photo(viewport: ViewportFrame, cfg)
	viewport:ClearAllChildren()
	local m = buildPet(cfg)
	m:PivotTo(CFrame.Angles(0, math.rad(200), 0))
	m.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = 35
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 1, -5.5), Vector3.new(0, 0, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresMascotas"
gui.ResetOnSpawn = false
gui.DisplayOrder = 2
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")
local uiScale = Instance.new("UIScale")
uiScale.Parent = gui
local function fitScreen()
	local camera = workspace.CurrentCamera
	if camera then
		local smallest = UserInputService.TouchEnabled and 0.72 or 0.6
		uiScale.Scale = math.clamp(camera.ViewportSize.Y / 720, smallest, 1.15)
	end
end
fitScreen()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScreen)
end

-- Botón: sexto icono de la fila de la izquierda
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local button = Instance.new("TextButton")
button.Name = "BotonMascotas"
button.Size = UDim2.fromOffset(58, 60)
button.Position = UDim2.new(0, 12 + 5 * 64, 0.5, isTouch and 8 or 100)
button.BackgroundColor3 = Color3.new(1, 1, 1)
button.Text = ""
gradient(button, Color3.fromRGB(240, 120, 180), Color3.fromRGB(170, 60, 120))
decorate(button, 10)
button.Parent = gui
label(button, "🐾", { Size = UDim2.new(1, -16, 0, 34), Position = UDim2.fromOffset(8, 4) })
label(button, "MASCOTAS", { Size = UDim2.new(1, -2, 0, 17), Position = UDim2.new(0, 1, 1, -20), Font = TITLE_FONT })

local window = Instance.new("Frame")
window.Size = UDim2.fromOffset(560, 400)
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.BackgroundColor3 = Color3.new(1, 1, 1)
window.Visible = false
window.ZIndex = 5
gradient(window, Color3.fromRGB(60, 44, 70), Color3.fromRGB(26, 22, 34))
decorate(window, 18)
window.Parent = gui
window:GetPropertyChangedSignal("Visible"):Connect(function()
	gui.DisplayOrder = window.Visible and 4 or 2
end)
local windowScale = Instance.new("UIScale")
windowScale.Parent = window
local title = label(window, "🐾 MASCOTAS", {
	Size = UDim2.new(1, -264, 0, 34),
	Position = UDim2.fromOffset(20, 12),
	Font = TITLE_FONT,
	TextColor3 = Color3.fromRGB(255, 170, 220),
	TextXAlignment = Enum.TextXAlignment.Left,
})
local hint = label(window, "Pulsa una mascota para ponértela o quitártela. Los huevos están detrás de la tienda.", {
	Size = UDim2.new(1, -40, 0, 16),
	Position = UDim2.fromOffset(20, 50),
	Font = Enum.Font.GothamMedium,
	TextColor3 = Color3.fromRGB(210, 200, 220),
	TextXAlignment = Enum.TextXAlignment.Left,
})
hint.TextScaled = true
local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(40, 40)
close.Position = UDim2.new(1, -52, 0, 10)
close.BackgroundColor3 = Color3.new(1, 1, 1)
close.Text = ""
gradient(close, Color3.fromRGB(220, 70, 70), Color3.fromRGB(150, 45, 45))
decorate(close, 10)
close.Parent = window
label(close, "X", { Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.16), Font = TITLE_FONT })
close.Activated:Connect(function()
	window.Visible = false
end)

-- Viaje rápido al parque de huevos (Main lo mueve en el servidor)
local travel = Instance.new("TextButton")
travel.Size = UDim2.fromOffset(170, 40)
travel.Position = UDim2.new(1, -232, 0, 10)
travel.BackgroundColor3 = Color3.new(1, 1, 1)
travel.Text = ""
gradient(travel, Color3.fromRGB(255, 190, 60), Color3.fromRGB(210, 120, 30))
decorate(travel, 10)
travel.Parent = window
label(travel, "🥚 IR A LOS HUEVOS", { Size = UDim2.new(1, -14, 1, -14), Position = UDim2.fromOffset(7, 7), Font = TITLE_FONT })
travel.Activated:Connect(function()
	window.Visible = false
	Remotes:WaitForChild("Teleport"):FireServer("pets")
end)

local list = Instance.new("ScrollingFrame")
list.Size = UDim2.new(1, -32, 1, -86)
list.Position = UDim2.fromOffset(16, 74)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 8
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = window
local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.fromOffset(120, 150)
grid.CellPadding = UDim2.fromOffset(10, 10)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = list

local armedDelete = nil -- uid de la mascota con "¿BORRAR?" pulsado una vez

local function refreshWindow()
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local data = readPets(player)
	local bonus = math.floor((player:GetAttribute("BonusMascotas") or 0) * 100 + 0.5)
	title.Text = "🐾 MASCOTAS " .. #data.equipped .. "/" .. Pets.MaxEquipped .. "  ·  +" .. bonus .. " % 💰"
	-- Las equipadas primero, luego por rareza
	table.sort(data.list, function(a, b)
		local ea, eb = table.find(data.equipped, a.uid) ~= nil, table.find(data.equipped, b.uid) ~= nil
		if ea ~= eb then
			return ea
		end
		local ra, rb = Pets.Get(a.id), Pets.Get(b.id)
		return (ra and Pets.Rarities[ra.rarity].order or 0) > (rb and Pets.Rarities[rb.rarity].order or 0)
	end)
	for i, pet in ipairs(data.list) do
		local cfg = Pets.Get(pet.id)
		if not cfg then
			continue
		end
		local rarity = Pets.Rarities[cfg.rarity]
		local equipped = table.find(data.equipped, pet.uid) ~= nil
		local card = Instance.new("TextButton")
		card.LayoutOrder = i
		card.Text = ""
		card.BackgroundColor3 = equipped and Color3.fromRGB(60, 110, 70) or Color3.fromRGB(40, 36, 52)
		decorate(card, 12)
		card:FindFirstChildOfClass("UIStroke").Color = rarity.color
		card.Parent = list
		local viewport = Instance.new("ViewportFrame")
		viewport.Size = UDim2.new(1, -12, 0, 78)
		viewport.Position = UDim2.fromOffset(6, 6)
		viewport.BackgroundTransparency = 1
		viewport.Parent = card
		photo(viewport, cfg)
		label(card, cfg.name, { Size = UDim2.new(1, -8, 0, 18), Position = UDim2.fromOffset(4, 86), TextColor3 = rarity.color })
		label(card, rarity.name .. " · +" .. math.floor(cfg.bonus * 100 + 0.5) .. " %", { Size = UDim2.new(1, -8, 0, 14), Position = UDim2.fromOffset(4, 106), Font = Enum.Font.GothamMedium })
		label(card, equipped and "✔ PUESTA" or "", { Size = UDim2.new(0.6, 0, 0, 16), Position = UDim2.new(0, 4, 1, -22), TextColor3 = Color3.fromRGB(140, 255, 140), TextXAlignment = Enum.TextXAlignment.Left })
		local delete = Instance.new("TextButton")
		delete.Size = UDim2.fromOffset(armedDelete == pet.uid and 70 or 26, 22)
		delete.AnchorPoint = Vector2.new(1, 1)
		delete.Position = UDim2.new(1, -4, 1, -4)
		delete.BackgroundColor3 = Color3.fromRGB(190, 50, 50)
		delete.Font = TITLE_FONT
		delete.TextScaled = true
		delete.TextColor3 = Color3.new(1, 1, 1)
		delete.Text = armedDelete == pet.uid and "¿BORRAR?" or "🗑"
		delete.Parent = card
		local dc = Instance.new("UICorner")
		dc.CornerRadius = UDim.new(0, 6)
		dc.Parent = delete
		delete.Activated:Connect(function()
			if armedDelete == pet.uid then
				armedDelete = nil
				Remotes:WaitForChild("DeletePet"):InvokeServer(pet.uid)
			else
				armedDelete = pet.uid
				refreshWindow()
			end
		end)
		card.Activated:Connect(function()
			armedDelete = nil
			Remotes:WaitForChild("TogglePet"):InvokeServer(pet.uid)
		end)
	end
	if #data.list == 0 then
		label(list, "Aún no tienes mascotas. ¡Abre un huevo!", { Size = UDim2.fromOffset(400, 30), TextColor3 = Color3.fromRGB(210, 200, 220) })
	end
end

button.Activated:Connect(function()
	window.Visible = not window.Visible
	if window.Visible then
		armedDelete = nil
		player:SetAttribute("Ventana", "mascotas")
		refreshWindow()
		windowScale.Scale = 0.7
		TweenService:Create(windowScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end)
player.AttributeChanged:Connect(function(name)
	if name == "Ventana" and player:GetAttribute("Ventana") ~= "mascotas" then
		window.Visible = false
	elseif window.Visible and (name == "Mascotas" or name == "BonusMascotas") then
		refreshWindow()
	end
end)

------------------------------------------------------------------
-- Abrir un huevo: el huevo tiembla, se rompe y sale la mascota
------------------------------------------------------------------

local hatchGui = Instance.new("ScreenGui")
hatchGui.Name = "DemoledoresHuevo"
hatchGui.DisplayOrder = 15
hatchGui.IgnoreGuiInset = true
hatchGui.ResetOnSpawn = false
hatchGui.Enabled = false
hatchGui.Parent = player.PlayerGui
local shade = Instance.new("Frame")
shade.Size = UDim2.fromScale(1, 1)
shade.BackgroundColor3 = Color3.new(0, 0, 0)
shade.BackgroundTransparency = 0.45
shade.Parent = hatchGui
local stage = Instance.new("ViewportFrame")
stage.AnchorPoint = Vector2.new(0.5, 0.5)
stage.Position = UDim2.fromScale(0.5, 0.45)
stage.Size = UDim2.fromScale(0.5, 0.5)
stage.SizeConstraint = Enum.SizeConstraint.RelativeYY
stage.BackgroundTransparency = 1
stage.Parent = hatchGui
local nameLabel = label(hatchGui, "", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.72), Size = UDim2.fromScale(0.6, 0.08), Font = TITLE_FONT })
local infoLabel = label(hatchGui, "", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.81), Size = UDim2.fromScale(0.5, 0.05) })

local hatching = false
local function hatch(eggId: string)
	if hatching then
		return
	end
	local egg = Pets.GetEgg(eggId)
	if not egg then
		return
	end
	hatching = true
	local ok, result = Remotes:WaitForChild("HatchEgg"):InvokeServer(eggId)
	if not ok then
		hatching = false
		return
	end
	local cfg = Pets.Get(result)
	local rarity = Pets.Rarities[cfg.rarity]
	-- 1) El huevo en grande, temblando cada vez más
	hatchGui.Enabled = true
	nameLabel.Text = ""
	infoLabel.Text = ""
	stage:ClearAllChildren()
	local shell = Instance.new("Part")
	shell.Shape = Enum.PartType.Ball
	shell.Size = Vector3.new(3, 3, 3)
	shell.Color = egg.color
	shell.Material = Enum.Material.SmoothPlastic
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1, 1.3, 1)
	mesh.Parent = shell
	shell.Parent = stage
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.5, -8), Vector3.new(0, 0, 0))
	camera.Parent = stage
	stage.CurrentCamera = camera
	for i = 1, 3 do
		sound(Config.Sounds.Hit, 0.5, 0.8 + i * 0.15)
		for _ = 1, 6 do
			shell.CFrame = CFrame.Angles(0, 0, math.rad(math.random(-12, 12) * i))
			task.wait(0.04)
		end
		shell.CFrame = CFrame.new()
		task.wait(0.35 - i * 0.07)
	end
	-- 2) Destello y sale la mascota
	shell:Destroy()
	shade.BackgroundColor3 = rarity.color
	shade.BackgroundTransparency = 0
	TweenService:Create(shade, TweenInfo.new(0.5), { BackgroundTransparency = 0.45, BackgroundColor3 = Color3.new(0, 0, 0) }):Play()
	local m = buildPet(cfg)
	m:PivotTo(CFrame.Angles(0, math.rad(180), 0))
	m.Parent = stage
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.6, -5), Vector3.new(0, 0, 0))
	sound(Config.Sounds.Sparkle, 1, 1)
	if rarity.order >= 4 then
		sound(Config.Sounds.Win, 0.9, 1)
	end
	nameLabel.Text = cfg.name
	nameLabel.TextColor3 = rarity.color
	infoLabel.Text = rarity.name .. "  ·  +" .. math.floor(cfg.bonus * 100 + 0.5) .. " % de dinero"
	local pop = Instance.new("UIScale")
	pop.Scale = 0.3
	pop.Parent = nameLabel
	TweenService:Create(pop, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	local spinStart = os.clock()
	local spin = RunService.RenderStepped:Connect(function()
		m:PivotTo(CFrame.Angles(0, math.rad(180) + (os.clock() - spinStart) * 2, 0))
	end)
	task.wait(2.2)
	spin:Disconnect()
	pop:Destroy()
	hatchGui.Enabled = false
	stage:ClearAllChildren()
	hatching = false
end

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local eggId = prompt:GetAttribute("OpenEgg")
	if eggId then
		hatch(eggId)
	end
end)
