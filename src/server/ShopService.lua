--[[
	ShopService: la tienda física. Es un edificio al que vas andando.
	Dentro están los 40 mazos en las paredes (los de rebirth en la morada), los
	mostradores de Paco y Rosa a los lados de la entrada y, a los lados del principio de la
	escalera, el puesto VIP (lo que se compra con Robux) y los explosivos. En el mostrador de Paco (o en cualquier mazo) se
	abre el catálogo (src/client/Shop.client.lua).
	Los explosivos se compran en su pedestal, por unidades.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Pets = require(ReplicatedStorage.Shared.Pets)
local DataService = require(script.Parent.DataService)
local ToolService = require(script.Parent.ToolService)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local GOLD = Color3.fromRGB(255, 196, 40)
local PURPLE = Color3.fromRGB(160, 90, 255)
local ShopService = {}

local shopModel: Model

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = props.Parent or shopModel
	return p
end

local function textLabel(parent, text, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextScaled = true
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.4
	l.Text = text
	for k, v in pairs(props or {}) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function onBuy(player: Player, toolId: string, count: number?)
	local ok, message = ToolService.Buy(player, toolId, count)
	Remotes.Notify:FireClient(player, message)
	Remotes.Effects:FireClient(player, ok and "buy" or "nobuy", toolId)
end

-- Cartelito con el nombre y el precio, debajo de lo que se vende (se lee desde donde mira "at").
-- El precio lo actualiza Hud.client.lua según lo que tenga cada jugador.
local function priceTag(cfg, at: CFrame, size: Vector2): Part
	local accent = cfg.kind ~= "hammer" and Color3.fromRGB(225, 70, 50) or cfg.rebirths > 0 and PURPLE or GOLD
	part({ Name = "MarcoPrecio", Size = Vector3.new(size.X + 0.2, size.Y + 0.2, 0.12), CFrame = at, Color = accent, CastShadow = false })
	local plate = part({ Name = "Precio", Size = Vector3.new(size.X, size.Y, 0.2), CFrame = at, Color = Color3.fromRGB(26, 32, 52), CastShadow = false })
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Cartel"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0
	gui.MaxDistance = 70
	gui:SetAttribute("ToolId", cfg.id)
	gui.Parent = plate
	textLabel(gui, cfg.name, { Name = "Nombre", Size = UDim2.fromScale(0.94, 0.4), Position = UDim2.fromScale(0.03, 0.06), Font = Enum.Font.FredokaOne })
	local priceText = cfg.price == 0 and "GRATIS" or cfg.price and Config.FormatMoney(cfg.price) .. " $" or ""
	textLabel(gui, priceText, {
		Name = "Precio",
		Size = UDim2.fromScale(0.94, 0.46),
		Position = UDim2.fromScale(0.03, 0.48),
		Font = Enum.Font.LuckiestGuy,
		TextColor3 = Color3.fromRGB(255, 210, 60),
	})
	return plate
end

-- Un explosivo expuesto, girando (el giro lo hace cada jugador en su pantalla).
-- Se ajusta a un tamaño fijo: así no tapa los carteles ni a lo de al lado.
local function exhibit(cfg, floor: Vector3, height: number, width: number)
	local display = ToolService.BuildDisplay(cfg)
	local _, size = display:GetBoundingBox()
	display:ScaleTo(math.min(height / size.Y, width / math.max(size.X, size.Z)))
	display:PivotTo(CFrame.new(floor))
	local center, fitted = display:GetBoundingBox()
	display:PivotTo(CFrame.new(floor + Vector3.new(0, floor.Y - (center.Position.Y - fitted.Y / 2) + 0.3, 0)))
	display.Parent = shopModel
	CollectionService:AddTag(display, "ShopSpin")
end

-- Un mazo colgado en la pared: quieto, sin luces ni chispas (son 40)
local function hang(cfg, at: CFrame, height: number, width: number)
	local display = ToolService.BuildDisplay(cfg)
	for _, item in ipairs(display:GetDescendants()) do
		if item:IsA("Light") or item:IsA("ParticleEmitter") or item:IsA("Trail") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.CastShadow = false
			item.CanTouch = false
		end
	end
	local _, size = display:GetBoundingBox()
	display:ScaleTo(math.min(height / size.Y, width / math.max(size.X, size.Z)))
	-- De lado, para que se vea bien la cabeza
	local turn = at * CFrame.Angles(0, math.rad(68), 0)
	display:PivotTo(turn)
	local center = display:GetBoundingBox()
	display:PivotTo(turn + (at.Position - center.Position))
	display.Parent = shopModel
end

-- Una pared de mazos en dos filas: abajo los primeros, arriba los siguientes.
-- wall = pie de la pared, mirando hacia dentro de la tienda
local function hammerWall(wall: CFrame, hammers, columns: number, title: string, accent: Color3, titleY: number?)
	local spacing = 4.2
	local wide = columns * spacing + 0.4
	local rows = {
		{ depth = 3.4, top = 3.7, tagY = 2.75 }, -- abajo, delante
		{ depth = 2, top = 10.4, tagY = 9.5 }, -- arriba, detrás
	}
	local dark = Color3.fromRGB(44, 52, 78)
	part({ Name = "Panel", Size = Vector3.new(wide, 15, 0.3), CFrame = wall * CFrame.new(0, 8.5, -0.2), Color = Color3.fromRGB(40, 46, 62), CastShadow = false })
	for r, row in ipairs(rows) do
		local base = r == 1 and 1 or row.top - 1.7
		part({ Name = "Grada", Size = Vector3.new(wide, row.top - base, row.depth), CFrame = wall * CFrame.new(0, (row.top + base) / 2, -row.depth / 2), Color = dark })
		part({ Name = "Tapa", Size = Vector3.new(wide, 0.15, row.depth), CFrame = wall * CFrame.new(0, row.top + 0.07, -row.depth / 2), Color = Color3.fromRGB(225, 228, 238) })
		part({ Name = "LuzGrada", Size = Vector3.new(wide, 0.15, 0.15), CFrame = wall * CFrame.new(0, row.top + 0.07, -row.depth - 0.05), Color = accent, Material = Enum.Material.Neon })
		for i = 1, columns do
			local cfg = hammers[(r - 1) * columns + i]
			if not cfg then
				break
			end
			-- De izquierda a derecha para quien mira la pared
			local x = ((columns + 1) / 2 - i) * spacing
			hang(cfg, wall * CFrame.new(x, row.top + 2, -row.depth + 1), 3.3, 3.4)
			local plate = priceTag(cfg, wall * CFrame.new(x, row.tagY, -row.depth - 0.1), Vector2.new(3.5, 1.5))
			if r == 1 then
				-- Abre el catálogo en la pantalla del jugador (lo hace Shop.client.lua)
				local prompt = Instance.new("ProximityPrompt")
				prompt.ActionText = "Ver catálogo"
				prompt.ObjectText = "Mazos"
				prompt.HoldDuration = 0
				prompt.MaxActivationDistance = 7
				prompt.RequiresLineOfSight = false
				prompt:SetAttribute("OpenCatalog", true)
				prompt.Parent = plate
			end
		end
	end
	-- Título de la pared
	local board = part({ Name = "Titulo", Size = Vector3.new(math.min(wide, 18), 2.2, 0.3), CFrame = wall * CFrame.new(0, titleY or 17.4, -0.6), Color = accent, CastShadow = false })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = board
	textLabel(gui, title, { Size = UDim2.fromScale(0.94, 0.8), Position = UDim2.fromScale(0.03, 0.1), Font = Enum.Font.LuckiestGuy })
end

-- Los 40 mazos: los normales abajo, en las paredes de la izquierda y de la derecha
-- (el centro queda libre: ahí está la escalera), y los de rebirth arriba, en el altillo
local function showcase(c: Vector3, W: number, D: number)
	local S = Config.Shop
	local side, back, rebirth = {}, {}, {}
	for _, cfg in ipairs(Config.HammersByPower) do
		if cfg.vip or cfg.gift then
			continue -- el Mazo VIP y el del reloj solo salen en el catálogo
		elseif cfg.rebirths > 0 then
			table.insert(rebirth, cfg)
		else
			table.insert(#side < 20 and side or back, cfg)
		end
	end
	-- Pared de la izquierda: los 20 primeros, que se ven nada más entrar
	hammerWall(CFrame.lookAlong(c + Vector3.new(1.5, 0, -D / 2 + 0.6), Vector3.zAxis), side, math.ceil(#side / 2), "🔨 MAZOS", GOLD)
	-- Pared de la derecha: el resto
	if #back > 0 then
		hammerWall(CFrame.lookAlong(c + Vector3.new(1.5, 0, D / 2 - 0.6), -Vector3.zAxis), back, math.ceil(#back / 2), "🔨 MÁS MAZOS", GOLD)
	end
	hammerWall(CFrame.lookAlong(c + Vector3.new(W / 2 - 0.6, S.UpstairsHeight - 1, 0), -Vector3.xAxis), rebirth, math.ceil(#rebirth / 2), "⭐ ¡MAZOS DE REBIRTH! ⭐", PURPLE, 14.4)
	-- Los mejores de rebirth, grandes y girando en el borde del altillo: se ven desde abajo
	for i = 0, 3 do
		local cfg = rebirth[#rebirth - i]
		if cfg then
			local at = c + Vector3.new(S.Upstairs + 2.4, S.UpstairsHeight, (i < 2 and -1 or 1) * (10 + (i % 2) * 9))
			-- Peana alta: el mazo queda por encima de la barandilla y se ve bien desde abajo
			part({ Name = "Peana", Size = Vector3.new(3, 3, 3), CFrame = CFrame.new(at + Vector3.new(0, 1.5, 0)), Color = Color3.fromRGB(44, 52, 78) })
			part({ Name = "LuzPeana", Size = Vector3.new(3.2, 0.2, 3.2), CFrame = CFrame.new(at + Vector3.new(0, 3.05, 0)), Color = PURPLE, Material = Enum.Material.Neon, CastShadow = false })
			exhibit(cfg, at + Vector3.new(0, 3.15, 0), 6, 4)
		end
	end
end

-- Un pedestal con un explosivo, su cartel y los botones de comprar
local function pedestal(cfg, position: Vector3)
	local accent = Color3.fromRGB(205, 60, 45)
	local base = part({
		Name = "Pedestal",
		Size = Vector3.new(3, 2.6, 3.6),
		CFrame = CFrame.new(position + Vector3.new(0, 1.3, 0)),
		Color = Color3.fromRGB(44, 52, 78),
	})
	part({ Name = "Borde", Size = Vector3.new(3.3, 0.25, 3.9), CFrame = CFrame.new(position + Vector3.new(0, 2.7, 0)), Color = accent })
	part({ Name = "Tapa", Size = Vector3.new(2.9, 0.1, 3.5), CFrame = CFrame.new(position + Vector3.new(0, 2.86, 0)), Color = Color3.fromRGB(235, 235, 240) })
	exhibit(cfg, position + Vector3.new(0, 2.9, 0), 2.4, 2.6)
	priceTag(cfg, CFrame.lookAlong(position + Vector3.new(-1.6, 1.4, 0), -Vector3.xAxis), Vector2.new(3.4, 1.7))

	for i, count in ipairs(Config.Shop.ConsumableBundles) do
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Comprar " .. count
		prompt:SetAttribute("ToolId", cfg.id)
		prompt:SetAttribute("Count", count)
		prompt.ObjectText = cfg.name
		prompt.KeyboardKeyCode = i == 1 and Enum.KeyCode.E or Enum.KeyCode.F
		prompt.GamepadKeyCode = i == 1 and Enum.KeyCode.ButtonX or Enum.KeyCode.ButtonY
		prompt.UIOffset = Vector2.new(0, (i - 1) * 75)
		prompt.HoldDuration = 0.2
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = base
		prompt.Triggered:Connect(function(player)
			onBuy(player, cfg.id, count)
		end)
	end
end

-- Letrero en la parte de delante de un mostrador
local function deskSign(desk: Part, title: string, subtitle: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Left
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0.2
	gui.Parent = desk
	textLabel(gui, title, { Size = UDim2.fromScale(0.9, 0.5), Position = UDim2.fromScale(0.05, 0.12), Font = Enum.Font.LuckiestGuy })
	textLabel(gui, subtitle, { Size = UDim2.fromScale(0.8, 0.24), Position = UDim2.fromScale(0.1, 0.66), Font = Enum.Font.FredokaOne })
end
-- Un tendero: avatar de verdad que saluda y va diciendo sus frases (también lo usa PetService)
function ShopService.Shopkeeper(name: string, avatar: string, position: Vector3, facing: Vector3, lines: { string })
	local people = ReplicatedStorage:FindFirstChild("Personas")
	local source = people and people:FindFirstChild(avatar)
	local head
	if source then
		local paco = source:Clone()
		paco.Name = name
		Config.FixHelmet(paco) -- el casco nuevo, como los obreros (los que no llevan, no cambian)
		paco:PivotTo(CFrame.lookAt(position, position + facing))
		-- Los pies, justo en el suelo
		local center, size = paco:GetBoundingBox()
		paco:PivotTo(paco:GetPivot() + Vector3.new(0, position.Y - (center.Position.Y - size.Y / 2), 0))
		local root = paco:FindFirstChild("HumanoidRootPart")
		root.Anchored = true
		local humanoid = paco:FindFirstChildOfClass("Humanoid")
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		paco.Parent = workspace
		head = paco:FindFirstChild("Head")

		local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
		animator.Parent = humanoid
		local function load(id: string, looped: boolean)
			local animation = Instance.new("Animation")
			animation.AnimationId = id
			local track = animator:LoadAnimation(animation)
			track.Looped = looped
			return track
		end
		load("rbxassetid://507766388", true):Play()
		local wave = load("rbxassetid://507770239", false)
		task.spawn(function()
			while paco.Parent do
				wave:Play()
				task.wait(9)
			end
		end)
	else
		head = part({ Name = name, Size = Vector3.new(2, 5, 1), CFrame = CFrame.lookAt(position, position + facing) + Vector3.new(0, 2.5, 0), Color = Color3.fromRGB(255, 170, 30) })
	end

	-- Bocadillo en píxeles: con tamaño en studs, de lejos la letra encogía hasta
	-- desaparecer y se veía un cartel en blanco
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Bocadillo"
	billboard.Size = UDim2.fromOffset(200, 62)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 0.6, 0)
	billboard.SizeOffset = Vector2.new(0, 0.5)
	billboard.StudsOffset = Vector3.new(0, 0, 2) -- hacia la cámara: si no, la pared de al lado lo corta
	billboard.MaxDistance = 24
	billboard.Parent = head
	local tail = Instance.new("Frame")
	tail.AnchorPoint = Vector2.new(0.5, 0.5)
	tail.Position = UDim2.new(0.5, 0, 1, -13)
	tail.Size = UDim2.fromOffset(14, 14)
	tail.Rotation = 45
	tail.BorderSizePixel = 0
	tail.BackgroundColor3 = Color3.new(1, 1, 1)
	tail.Parent = billboard
	local bubble = textLabel(billboard, lines[1], {
		Size = UDim2.new(1, 0, 1, -12),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.new(1, 1, 1),
		TextColor3 = Color3.fromRGB(30, 30, 35),
		TextStrokeTransparency = 1,
		TextScaled = false,
		TextSize = 17,
		TextWrapped = true,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = bubble
	task.spawn(function()
		local i = 0
		while true do
			i = i % #lines + 1
			bubble.Text = lines[i]
			task.wait(5)
		end
	end)
end

function ShopService.Start()
	shopModel = Instance.new("Model")
	shopModel.Name = "Tienda"
	local c = Config.Shop.Position
	local W, H, D = Config.Shop.Size.X, Config.Shop.Size.Y, Config.Shop.Size.Z -- ancho (X), alto, largo (Z)
	local door = 14 -- hueco de la entrada
	local doorTop = 11 -- y su altura
	local F = (D - door) / 2 -- fachada a cada lado

	-- Suelo, paredes y techo. La entrada mira a la montaña de huevos (-X).
	part({ Name = "Suelo", Size = Vector3.new(W, 1, D), CFrame = CFrame.new(c + Vector3.new(0, 0.5, 0)), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(122, 92, 68) })
	-- Fachada alegre de colores (antes era de ladrillo con dos ventanitas)
	local wallColor = Color3.fromRGB(120, 196, 226)
	local facade = Color3.fromRGB(255, 120, 150)
	local white = Color3.fromRGB(250, 248, 240)
	local glassTop = H - 9 -- hasta aquí llegan los escaparates; encima, la franja del letrero
	part({ Name = "Pared", Size = Vector3.new(1, H, D), CFrame = CFrame.new(c + Vector3.new(W / 2, H / 2, 0)), Color = wallColor, Material = Enum.Material.SmoothPlastic })
	for _, side in ipairs({ -1, 1 }) do
		part({ Name = "Pared", Size = Vector3.new(W, H, 1), CFrame = CFrame.new(c + Vector3.new(0, H / 2, side * D / 2)), Color = wallColor, Material = Enum.Material.SmoothPlastic })
		local z = side * (D / 2 - F / 2)
		-- Zócalo, escaparate enorme de cristal (se ve todo desde fuera) y franja de arriba
		part({ Name = "Fachada", Size = Vector3.new(1, 2, F), CFrame = CFrame.new(c + Vector3.new(-W / 2, 1, z)), Color = facade, Material = Enum.Material.SmoothPlastic })
		part({ Name = "Escaparate", Size = Vector3.new(0.4, glassTop - 2, F - 1.4), CFrame = CFrame.new(c + Vector3.new(-W / 2, 1 + glassTop / 2, z)), Color = Color3.fromRGB(170, 225, 255), Material = Enum.Material.Glass, Transparency = 0.6, CastShadow = false })
		part({ Name = "Fachada", Size = Vector3.new(1, H - glassTop, F), CFrame = CFrame.new(c + Vector3.new(-W / 2, (H + glassTop) / 2, z)), Color = facade, Material = Enum.Material.SmoothPlastic })
		-- Marco blanco del escaparate y un travesaño en medio
		part({ Name = "MarcoEscaparate", Size = Vector3.new(1.3, 0.6, F), CFrame = CFrame.new(c + Vector3.new(-W / 2, glassTop + 0.3, z)), Color = white })
		part({ Name = "MarcoEscaparate", Size = Vector3.new(1.3, 0.5, F), CFrame = CFrame.new(c + Vector3.new(-W / 2, 2.2, z)), Color = white })
		part({ Name = "MarcoEscaparate", Size = Vector3.new(1.3, glassTop, 0.5), CFrame = CFrame.new(c + Vector3.new(-W / 2, glassTop / 2, z)), Color = white })
		part({ Name = "Pilar", Size = Vector3.new(1.6, H, 1.2), CFrame = CFrame.new(c + Vector3.new(-W / 2, H / 2, side * (D / 2 - 0.2))), Color = white })
		part({ Name = "Jamba", Size = Vector3.new(1.6, doorTop, 0.8), CFrame = CFrame.new(c + Vector3.new(-W / 2, doorTop / 2, side * (D / 2 - F - 0.2))), Color = white })
		-- Bombillas alrededor de la puerta, como un teatro
		for k = 0, 5 do
			part({ Name = "Bombilla", Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.6, 0.6), CFrame = CFrame.new(c + Vector3.new(-W / 2 - 0.9, 1.2 + k * (doorTop - 1.5) / 5, side * (door / 2 + 0.2))), Color = Color3.fromRGB(255, 230, 140), Material = Enum.Material.Neon, CastShadow = false })
		end
	end
	part({ Name = "Dintel", Size = Vector3.new(1, H - doorTop, door), CFrame = CFrame.new(c + Vector3.new(-W / 2, (H + doorTop) / 2, 0)), Color = facade, Material = Enum.Material.SmoothPlastic })
	for k = 0, 8 do
		part({ Name = "Bombilla", Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.6, 0.6), CFrame = CFrame.new(c + Vector3.new(-W / 2 - 0.9, doorTop + 0.4, -door / 2 + k * door / 8)), Color = Color3.fromRGB(255, 230, 140), Material = Enum.Material.Neon, CastShadow = false })
	end
	part({ Name = "Techo", Size = Vector3.new(W + 2, 1, D + 2), CFrame = CFrame.new(c + Vector3.new(0, H + 0.5, 0)), Color = Color3.fromRGB(70, 60, 110), Material = Enum.Material.SmoothPlastic })
	for _, side in ipairs({ -1, 1 }) do
		part({ Name = "BordeTecho", Size = Vector3.new(W + 2.4, 0.6, 0.6), CFrame = CFrame.new(c + Vector3.new(0, H + 1.2, side * (D / 2 + 1.2))), Color = Color3.fromRGB(255, 200, 40), Material = Enum.Material.Neon, CastShadow = false })
		part({ Name = "BordeTecho", Size = Vector3.new(0.6, 0.6, D + 2.4), CFrame = CFrame.new(c + Vector3.new(side * (W / 2 + 1.2), H + 1.2, 0)), Color = Color3.fromRGB(255, 200, 40), Material = Enum.Material.Neon, CastShadow = false })
	end
	-- Alfombra roja de entrada
	part({ Name = "Alfombra", Size = Vector3.new(10, 0.15, door - 4), CFrame = CFrame.new(c + Vector3.new(-W / 2 - 5, 0.3, 0)), Color = Color3.fromRGB(200, 40, 60), Material = Enum.Material.Fabric, CanCollide = false })
	part({ Name = "BordeAlfombra", Size = Vector3.new(10.2, 0.1, door - 3.4), CFrame = CFrame.new(c + Vector3.new(-W / 2 - 5, 0.24, 0)), Color = GOLD, CanCollide = false })

	-- Toldo de rayas sobre la entrada, con su faldón
	local stripe = (door + 2) / 8
	for i = 0, 7 do
		local z = -(door + 2) / 2 + (i + 0.5) * stripe
		local color = i % 2 == 0 and Color3.fromRGB(255, 90, 130) or Color3.fromRGB(250, 248, 240)
		part({
			Name = "Toldo",
			Size = Vector3.new(4.2, 0.2, stripe),
			CFrame = CFrame.new(c + Vector3.new(-W / 2 - 2.2, doorTop + 1.6, z)) * CFrame.Angles(0, 0, math.rad(24)),
			Color = color,
		})
		part({ Name = "Faldon", Size = Vector3.new(0.15, 0.8, stripe), CFrame = CFrame.new(c + Vector3.new(-W / 2 - 4.1, doorTop + 0.4, z)), Color = color })
	end

	-- En el tejado: un mazo gigante, que se ve desde lejos
	local giant = Config.GetTool("MazoSolar") or Config.Hammers[#Config.Hammers]
	if giant then
		local display = ToolService.BuildDisplay(giant)
		for _, item in ipairs(display:GetDescendants()) do
			if item:IsA("Light") or item:IsA("ParticleEmitter") or item:IsA("Trail") then
				item:Destroy()
			end
		end
		local _, size = display:GetBoundingBox()
		display:ScaleTo(16 / size.Y)
		local at = CFrame.new(c + Vector3.new(-W / 2 + 8, H + 9, -D / 2 + 9)) * CFrame.Angles(0, math.rad(90), math.rad(-20))
		display:PivotTo(at)
		local center = display:GetBoundingBox()
		display:PivotTo(at + (at.Position - center.Position))
		display.Parent = shopModel
	end

	-- Carteles en los laterales, que estaban vacíos
	for _, side in ipairs({ -1, 1 }) do
		local at = c + Vector3.new(0, 12, side * (D / 2 + 0.55))
		part({ Name = "MarcoCartel", Size = Vector3.new(24.6, 11.6, 0.3), CFrame = CFrame.new(at), Color = Color3.fromRGB(255, 200, 40) })
		local poster = part({ Name = "Cartel", Size = Vector3.new(24, 11, 0.4), CFrame = CFrame.new(at), Color = Color3.fromRGB(34, 42, 66) })
		local gui = Instance.new("SurfaceGui")
		gui.Face = side == 1 and Enum.NormalId.Back or Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0.2
		gui.Parent = poster
		textLabel(gui, side == 1 and "👷 ¡OBREROS!" or "¡BOOM! DINAMITA", { Size = UDim2.fromScale(0.92, 0.46), Position = UDim2.fromScale(0.04, 0.1), Font = Enum.Font.LuckiestGuy, TextColor3 = Color3.fromRGB(255, 205, 70) })
		textLabel(gui, side == 1 and "Trabajan aunque no estés" or "Derriba media casa de un golpe", { Size = UDim2.fromScale(0.86, 0.24), Position = UDim2.fromScale(0.07, 0.62), Font = Enum.Font.FredokaOne, TextStrokeTransparency = 1 })
	end
	-- Interior: zócalo de madera
	local wood = Color3.fromRGB(96, 68, 48)
	for _, side in ipairs({ -1, 1 }) do
		part({ Name = "Zocalo", Size = Vector3.new(W - 1, 3, 0.3), CFrame = CFrame.new(c + Vector3.new(0, 2.5, side * (D / 2 - 0.65))), Color = wood, Material = Enum.Material.WoodPlanks })
	end

	-- Techo alto: vigas de madera y una fila de ventanas arriba, por donde entra la luz
	for i = -1, 1 do
		part({ Name = "Viga", Size = Vector3.new(1.2, 1.4, D - 1), CFrame = CFrame.new(c + Vector3.new(i * 12, H - 0.9, 0)), Color = wood, Material = Enum.Material.WoodPlanks })
	end
	for _, side in ipairs({ -1, 1 }) do
		for i = -1, 1 do
			local at = CFrame.new(c + Vector3.new(i * 13, H - 3.4, side * (D / 2 - 0.5)))
			part({ Name = "MarcoVentana", Size = Vector3.new(9.6, 3.2, 0.3), CFrame = at, Color = Color3.fromRGB(240, 236, 226), CastShadow = false })
			part({ Name = "Ventana", Size = Vector3.new(9, 2.6, 0.4), CFrame = at, Color = Color3.fromRGB(190, 225, 245), Material = Enum.Material.Neon, CastShadow = false })
		end
	end

	-- Letrero luminoso, en la fachada
	local signAt = c + Vector3.new(-W / 2 - 1.1, H - 4.4, 0)
	part({ Name = "MarcoLetrero", Size = Vector3.new(0.6, 8.4, 40), CFrame = CFrame.new(signAt + Vector3.new(0.2, 0, 0)), Color = Color3.fromRGB(255, 230, 90), Material = Enum.Material.Neon, CastShadow = false })
	local sign = part({ Name = "Letrero", Size = Vector3.new(0.6, 7.6, 39.2), CFrame = CFrame.new(signAt), Color = Color3.fromRGB(30, 30, 35) })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Left
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = sign
	-- Fondo propio: la madera de la pieza se aclara con el sol y el texto no se leía
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(110, 40, 170)
	back.BorderSizePixel = 0
	back.Parent = gui
	textLabel(back, "🔨 TIENDA", { Size = UDim2.fromScale(0.94, 0.62), Position = UDim2.fromScale(0.03, 0.05), Font = Enum.Font.LuckiestGuy })
	textLabel(back, "Mazos, obreros y piso de rebirth", { Size = UDim2.fromScale(0.9, 0.22), Position = UDim2.fromScale(0.05, 0.7), Font = Enum.Font.FredokaOne, TextColor3 = Color3.fromRGB(255, 220, 110), TextStrokeTransparency = 1 })
	-- Luces del techo: pocas y grandes, ninguna por mazo
	for _, z in ipairs({ -12, 12 }) do
		for _, x in ipairs({ -10, 8 }) do
			-- Cuelgan de un cable, para que la luz llegue abajo
			part({ Name = "Cable", Size = Vector3.new(0.15, H - 17.5, 0.15), CFrame = CFrame.new(c + Vector3.new(x, (H + 17.5) / 2, z)), Color = Color3.fromRGB(30, 30, 35), CastShadow = false })
			part({ Name = "Pantalla", Size = Vector3.new(3.8, 0.5, 3.8), CFrame = CFrame.new(c + Vector3.new(x, 17.5, z)), Color = Color3.fromRGB(40, 44, 56), CastShadow = false })
			local lamp = part({ Name = "Lampara", Size = Vector3.new(3.2, 0.3, 3.2), CFrame = CFrame.new(c + Vector3.new(x, 17.2, z)), Material = Enum.Material.Neon, Color = Color3.fromRGB(205, 190, 160) })
			local light = Instance.new("PointLight")
			light.Range = 32
			light.Brightness = 0.6
			light.Color = Color3.fromRGB(255, 235, 200)
			light.Parent = lamp
		end
	end

	-- Camino desde la montaña de huevos hasta la puerta
	local doorX = c.X - W / 2
	part({ Name = "Camino", Size = Vector3.new(doorX - Pets.PlazaRadius, 0.2, 6), CFrame = CFrame.new((doorX + Pets.PlazaRadius) / 2, 0.1, c.Z), Material = Enum.Material.Cobblestone, Color = Color3.fromRGB(180, 170, 150), CanCollide = false })

	-- PISO DE ARRIBA (rebirth): un altillo al fondo, abierto por delante para que se vea desde abajo
	local S = Config.Shop
	local MX, MY = S.Upstairs, S.UpstairsHeight
	local mezz = W / 2 - MX -- fondo del altillo
	local stairHalf = 5 -- escalera de 10 de ancho, en el pasillo del centro
	part({ Name = "Altillo", Size = Vector3.new(mezz, 1, D - 1), CFrame = CFrame.new(c + Vector3.new(MX + mezz / 2, MY - 0.5, 0)), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 110, 80) })
	part({ Name = "CantoAltillo", Size = Vector3.new(0.4, 0.5, D - 1), CFrame = CFrame.new(c + Vector3.new(MX - 0.1, MY - 0.7, 0)), Color = PURPLE, Material = Enum.Material.Neon, CastShadow = false })
	for _, z in ipairs({ -24, -12, 12, 24 }) do
		part({ Name = "Columna", Size = Vector3.new(1.2, MY - 2, 1.2), CFrame = CFrame.new(c + Vector3.new(MX + 0.8, MY / 2, z)), Color = Color3.fromRGB(240, 236, 226) })
	end
	-- Barandilla de cristal (con hueco donde llega la escalera)
	for _, side in ipairs({ -1, 1 }) do
		local from, to = stairHalf, D / 2 - 0.5
		local z = side * (from + to) / 2
		part({ Name = "Barandilla", Size = Vector3.new(0.3, 2.6, to - from), CFrame = CFrame.new(c + Vector3.new(MX + 0.3, MY + 1.3, z)), Color = Color3.fromRGB(170, 215, 240), Material = Enum.Material.Glass, Transparency = 0.8, CastShadow = false })
		part({ Name = "Pasamanos", Size = Vector3.new(0.5, 0.3, to - from), CFrame = CFrame.new(c + Vector3.new(MX + 0.3, MY + 2.75, z)), Color = GOLD })
	end
	-- Escalera ancha: escalones de 1 de alto (se suben andando, también en el móvil)
	local steps, tread = MY - 1, 1.4
	local startX = MX - steps * tread
	for k = 1, steps do
		part({ Name = "Escalon", Size = Vector3.new(tread, k, stairHalf * 2), CFrame = CFrame.new(c + Vector3.new(startX + (k - 0.5) * tread, 1 + k / 2, 0)), Color = k % 2 == 0 and Color3.fromRGB(236, 230, 220) or Color3.fromRGB(214, 206, 194) })
		part({ Name = "Borde", Size = Vector3.new(0.3, 0.12, stairHalf * 2), CFrame = CFrame.new(c + Vector3.new(startX + (k - 1) * tread + 0.15, 1 + k + 0.06, 0)), Color = GOLD, CastShadow = false })
	end
	for _, side in ipairs({ -1, 1 }) do
		local a = c + Vector3.new(startX, 4, side * (stairHalf + 0.3))
		local b = c + Vector3.new(MX, MY + 3, side * (stairHalf + 0.3))
		part({ Name = "PasamanosEscalera", Size = Vector3.new(0.45, 0.45, (b - a).Magnitude), CFrame = CFrame.lookAt((a + b) / 2, b), Color = GOLD })
		part({ Name = "Lateral", Size = Vector3.new((b - a).Magnitude, 1, 0.6), CFrame = CFrame.lookAt((a + b) / 2 - Vector3.new(0, 3, 0), b - Vector3.new(0, 3, 0)) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(44, 52, 78) })
	end
	-- Debajo del altillo, la escalera sigue maciza hasta la pared: no se pasa por detrás
	part({ Name = "TrasEscalera", Size = Vector3.new(mezz - 0.5, MY - 2, stairHalf * 2 + 1.2), CFrame = CFrame.new(c + Vector3.new(MX + mezz / 2 - 0.25, MY / 2, 0)), Color = Color3.fromRGB(44, 52, 78) })
	-- Barrera de luz: el piso de arriba se abre con el primer rebirth. Aquí no choca con nadie:
	-- cada jugador la hace sólida en su pantalla si aún no tiene rebirths (Shop.client.lua; las
	-- piezas con el atributo Cierra). Encierra la escalera por delante y por los dos lados, hasta
	-- el altillo; de ahí al techo, y en el borde del altillo, el muro es invisible.
	local frontX, wallZ, topY = startX - 0.6, stairHalf + 0.9, MY - 1
	local barrier = part({ Name = "BarreraRebirth", Size = Vector3.new(0.4, topY - 1, wallZ * 2), CFrame = CFrame.new(c + Vector3.new(frontX, (topY + 1) / 2, 0)), Color = PURPLE, Material = Enum.Material.ForceField, Transparency = 0.3, CanCollide = false, CastShadow = false })
	barrier:SetAttribute("Cierra", true)
	local function wall(size: Vector3, at: Vector3, transparency: number)
		part({ Name = "MuroBarrera", Size = size, CFrame = CFrame.new(c + at), Color = PURPLE, Material = Enum.Material.ForceField, Transparency = transparency, CanCollide = false, CanQuery = false, CastShadow = false, Parent = barrier }):SetAttribute("Cierra", true)
	end
	wall(Vector3.new(0.4, H - topY, wallZ * 2), Vector3.new(frontX, (H + topY) / 2, 0), 1)
	for _, side in ipairs({ -1, 1 }) do
		local long, midX = MX + 0.5 - frontX, (MX + 0.5 + frontX) / 2
		wall(Vector3.new(long, topY - 1, 0.4), Vector3.new(midX, (topY + 1) / 2, side * wallZ), 0.6)
		wall(Vector3.new(long, H - topY, 0.4), Vector3.new(midX, (H + topY) / 2, side * wallZ), 1)
		wall(Vector3.new(0.4, H - MY + 1, D / 2 - stairHalf), Vector3.new(MX + 0.3, (H + MY - 1) / 2, side * (D / 2 + stairHalf) / 2), 1)
		part({ Name = "PosteBarrera", Size = Vector3.new(0.8, topY - 1, 0.8), CFrame = CFrame.new(c + Vector3.new(frontX, (topY + 1) / 2, side * wallZ)), Color = PURPLE, Material = Enum.Material.Neon, CastShadow = false, Parent = barrier })
	end
	local lockSign = part({ Name = "CartelBarrera", Size = Vector3.new(0.3, 2.4, 7), CFrame = CFrame.new(c + Vector3.new(startX - 1, 4.2, 0)), Color = Color3.fromRGB(44, 30, 80), CanCollide = false })
	lockSign.Parent = barrier
	local lockGui = Instance.new("SurfaceGui")
	lockGui.Face = Enum.NormalId.Left
	lockGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	lockGui.PixelsPerStud = 50
	lockGui.LightInfluence = 0
	lockGui.Parent = lockSign
	textLabel(lockGui, "🔒 Necesitas 1 REBIRTH", { Size = UDim2.fromScale(0.94, 0.56), Position = UDim2.fromScale(0.03, 0.06), Font = Enum.Font.LuckiestGuy, TextColor3 = Color3.fromRGB(255, 215, 90) })
	textLabel(lockGui, "Haz tu primer rebirth para subir", { Size = UDim2.fromScale(0.9, 0.3), Position = UDim2.fromScale(0.05, 0.64), Font = Enum.Font.FredokaOne })
	-- Y si aun así alguien aparece dentro o arriba sin rebirth, vuelve abajo
	task.spawn(function()
		local down = c + Vector3.new(startX - 5, 3, 0)
		while true do
			task.wait(0.25)
			for _, player in ipairs(Players:GetPlayers()) do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if root and player:GetAttribute("Rebirths") ~= nil and player:GetAttribute("Rebirths") < 1 then
					local p = root.Position - c
					local inside = p.Y < H and math.abs(p.Z) < D / 2 and p.X < W / 2
					local onStairs = p.X > startX + 1 and math.abs(p.Z) < stairHalf
					if inside and (onStairs or p.X > MX and p.Y > MY) then
						root.CFrame = CFrame.new(down) * root.CFrame.Rotation
					end
				end
			end
		end
	end)

	-- Cartel encima de donde llega la escalera
	local upSign = part({ Name = "CartelRebirth", Size = Vector3.new(0.5, 3.6, 14), CFrame = CFrame.new(c + Vector3.new(MX + 0.5, MY + 6.4, 0)), Color = Color3.fromRGB(44, 30, 80) })
	part({ Name = "MarcoCartelRebirth", Size = Vector3.new(0.4, 4.2, 14.6), CFrame = CFrame.new(c + Vector3.new(MX + 0.6, MY + 6.4, 0)), Color = PURPLE, Material = Enum.Material.Neon })
	local upGui = Instance.new("SurfaceGui")
	upGui.Face = Enum.NormalId.Left
	upGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	upGui.PixelsPerStud = 40
	upGui.LightInfluence = 0
	upGui.Parent = upSign
	textLabel(upGui, "⭐ PISO DE REBIRTH ⭐", { Size = UDim2.fromScale(0.94, 0.6), Position = UDim2.fromScale(0.03, 0.06), Font = Enum.Font.LuckiestGuy, TextColor3 = Color3.fromRGB(255, 215, 90) })
	textLabel(upGui, "¡Sube! Mazos que no se pierden nunca", { Size = UDim2.fromScale(0.9, 0.26), Position = UDim2.fromScale(0.05, 0.68), Font = Enum.Font.FredokaOne })

	showcase(c, W, D)
	-- Paco (a la izquierda) y Rosa (a la derecha) miran al que entra. Cada uno con su mostrador
	-- delante. Devuelve el mostrador, y dónde está y hacia dónde mira el tendero
	local function counterFor(side: number, name: string, material: Enum.Material, color: Color3, topColor: Color3): (Part, Vector3, Vector3)
		local spot = c + Vector3.new(-19, 1, side * 19)
		local entrance = c + Vector3.new(-W / 2 + 6, 1, 0)
		local at = CFrame.lookAt(spot, entrance) * CFrame.new(0, 0, -3) * CFrame.Angles(0, math.rad(-90), 0) -- su -X, hacia la entrada
		local desk = part({ Name = name, Size = Vector3.new(3, 3.4, 6), CFrame = at * CFrame.new(0, 1.2, 0), Material = material, Color = color })
		part({ Name = "Encimera", Size = Vector3.new(3.4, 0.3, 6.4), CFrame = at * CFrame.new(0, 3.05, 0), Color = topColor })
		return desk, spot, entrance - spot
	end
	-- En el de Paco se abre el catálogo con todos los mazos
	local counter, pacoAt, pacoLook = counterFor(-1, "Mostrador", Enum.Material.WoodPlanks, Color3.fromRGB(120, 80, 50), Color3.fromRGB(235, 230, 220))
	deskSign(counter, "📖 CATÁLOGO", "¡Los " .. #Config.Hammers .. " mazos!")
	local register = counter.CFrame * CFrame.new(0, 2, -1.8) * CFrame.Angles(0, math.rad(90), 0)
	part({ Name = "Caja", Size = Vector3.new(1.5, 0.7, 1.3), CFrame = register * CFrame.new(0, 0.35, 0), Color = Color3.fromRGB(60, 64, 76) })
	part({ Name = "Pantalla", Size = Vector3.new(1.1, 0.7, 0.12), CFrame = register * CFrame.new(0, 1.05, 0.2) * CFrame.Angles(math.rad(-15), 0, 0), Color = Color3.fromRGB(90, 200, 150), Material = Enum.Material.Neon })
	local catalogPrompt = Instance.new("ProximityPrompt")
	catalogPrompt.ActionText = "Ver los " .. #Config.Hammers .. " mazos"
	catalogPrompt.ObjectText = "Catálogo de Paco"
	catalogPrompt.HoldDuration = 0
	catalogPrompt.MaxActivationDistance = 10
	catalogPrompt.RequiresLineOfSight = false
	catalogPrompt:SetAttribute("OpenCatalog", true)
	catalogPrompt.Parent = counter

	-- Modelos de cada mazo para las fotos del catálogo
	local previews = Instance.new("Folder")
	previews.Name = "MazosVista"
	for _, hammer in ipairs(Config.Hammers) do
		local display = ToolService.BuildDisplay(hammer)
		display.Name = hammer.id
		display.Parent = previews
	end
	previews.Parent = ReplicatedStorage
	-- A los dos lados del principio de la escalera, dos puestos que miran a la entrada, a la misma
	-- altura: VIP a la izquierda y explosivos a la derecha. Sin panel detrás, para que se vean los
	-- mazos de las paredes: solo una tarima y un cartel alto sobre dos postes
	local standX = startX + 1.5
	local function frontStand(z: number, width: number, title: string, subtitle: string, accent: Color3)
		local at = CFrame.lookAlong(c + Vector3.new(standX, 1, z), -Vector3.xAxis)
		part({ Name = "TarimaPuesto", Size = Vector3.new(width, 0.3, 4.6), CFrame = at * CFrame.new(0, 0.15, 0), Color = accent })
		for _, side in ipairs({ -1, 1 }) do
			part({ Name = "PostePuesto", Size = Vector3.new(0.4, 13, 0.4), CFrame = at * CFrame.new(side * (width / 2 - 0.2), 6.5, 2), Color = accent, Material = Enum.Material.Neon, CastShadow = false })
		end
		local board = part({ Name = "CartelPuesto", Size = Vector3.new(width, width / 4, 0.4), CFrame = at * CFrame.new(0, 13 - width / 8, 1.7), Color = Color3.fromRGB(44, 30, 80), CastShadow = false })
		local face = Instance.new("SurfaceGui")
		face.Face = Enum.NormalId.Front
		face.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		face.PixelsPerStud = 50
		face.LightInfluence = 0
		face.Parent = board
		textLabel(face, title, { Size = UDim2.fromScale(0.94, 0.6), Position = UDim2.fromScale(0.03, 0.06), Font = Enum.Font.LuckiestGuy, TextColor3 = Color3.fromRGB(255, 215, 90) })
		textLabel(face, subtitle, { Size = UDim2.fromScale(0.9, 0.24), Position = UDim2.fromScale(0.05, 0.7), Font = Enum.Font.FredokaOne })
	end
	-- Luz debajo del altillo, para que los mazos del fondo no queden a oscuras
	for _, z in ipairs({ -17.5, 17.5 }) do
		local light = Instance.new("PointLight")
		light.Range = 18
		light.Brightness = 0.8
		light.Color = Color3.fromRGB(255, 235, 200)
		light.Parent = part({ Name = "Foco", Size = Vector3.new(1, 0.3, 1), CFrame = CFrame.new(c + Vector3.new(W / 2 - 6.8, 16.6, z)), Color = Color3.fromRGB(255, 240, 205), Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	end
	-- Explosivos, a la derecha
	frontStand(11.4, 10, "💣 EXPLOSIVOS", "Se compran por unidades", Color3.fromRGB(225, 70, 50))
	for i, item in ipairs(Config.Consumables) do
		pedestal(item, c + Vector3.new(standX, 1.3, 11.4 + (i - 1.5) * 4.8))
	end
	-- Lo que se compra con Robux, a la izquierda (Config: stand = "tienda"). Cada peana abre la
	-- misma ventana (Shop.client.lua)
	frontStand(-12.6, 12.4, "⭐ VIP Y PACKS ⭐", "Pases para siempre y dinero al momento", GOLD)
	local coin = Color3.fromRGB(255, 205, 60)
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local vipHammer = nil
	for _, cfg in ipairs(Config.Hammers) do
		vipHammer = cfg.vip and cfg or vipHammer
	end
	for i, item in ipairs({
		{
			"⭐ VIP",
			function(at: Vector3)
				if vipHammer then
					exhibit(vipHammer, at, 3.4, 3)
				end
			end,
		},
		{
			"DINERO x" .. Config.PassMoney,
			function(at: Vector3)
				for k = 0, 9 do
					local column = k < 6 and -0.65 or 0.75
					local level = k < 6 and k or k - 6
					part({ Name = "Moneda", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.34, 1.3, 1.3), CFrame = CFrame.new(at + Vector3.new(0, 0.17 + level * 0.36, column)) * upright, Color = level % 2 == 0 and coin or Color3.fromRGB(240, 175, 40), CastShadow = false })
				end
			end,
		},
		{
			"PACKS DE DINERO",
			function(at: Vector3)
				part({ Name = "CajaFuerte", Size = Vector3.new(2.2, 2.6, 2.6), CFrame = CFrame.new(at + Vector3.new(0.2, 1.3, 0)), Color = Color3.fromRGB(96, 108, 140), Material = Enum.Material.Metal })
				part({ Name = "CajaFuerte", Size = Vector3.new(0.2, 2.1, 2.1), CFrame = CFrame.new(at + Vector3.new(-0.95, 1.3, 0)), Color = Color3.fromRGB(150, 164, 200) })
				part({ Name = "CajaFuerte", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 1.1, 1.1), CFrame = CFrame.new(at + Vector3.new(-1.1, 1.3, 0)), Color = coin })
			end,
		},
	}) do
		local at = c + Vector3.new(standX, 1.3, -12.6 + (i - 2) * 4.1)
		local base = part({ Name = "PeanaVip", Size = Vector3.new(3, 2.6, 3.6), CFrame = CFrame.new(at + Vector3.new(0, 1.3, 0)), Color = Color3.fromRGB(44, 52, 78) })
		part({ Name = "LuzPeana", Size = Vector3.new(3.2, 0.2, 3.8), CFrame = CFrame.new(at + Vector3.new(0, 2.7, 0)), Color = GOLD, Material = Enum.Material.Neon, CastShadow = false })
		item[2](at + Vector3.new(0, 2.8, 0))
		local plateGui = Instance.new("SurfaceGui")
		plateGui.Face = Enum.NormalId.Left
		plateGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		plateGui.PixelsPerStud = 50
		plateGui.LightInfluence = 0
		plateGui.Parent = base
		textLabel(plateGui, item[1], { Size = UDim2.fromScale(0.9, 0.5), Position = UDim2.fromScale(0.05, 0.25), Font = Enum.Font.LuckiestGuy, TextColor3 = Color3.fromRGB(255, 225, 110) })
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Ver VIP y packs"
		prompt.ObjectText = "Puesto VIP"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("OpenRobux", "tienda")
		prompt.Parent = base
	end

	ShopService.Shopkeeper("Paco", "Paco", pacoAt, pacoLook, {
		"¡Bienvenido, demoledor!",
		"¡Tengo 40 mazos! Mira el catálogo",
		"La dinamita se compra por unidades",
		"Los mazos de rebirth no se pierden nunca",
		"Cuanto mejor el mazo, más dinero",
	})

	-- Puesto de obreros
	local desk, rosaAt, rosaLook = counterFor(1, "PuestoObreros", Enum.Material.SmoothPlastic, Color3.fromRGB(235, 170, 40), Color3.fromRGB(40, 44, 56))
	deskSign(desk, "👷 OBREROS", "Trabajan para ti")
	local hirePrompt = Instance.new("ProximityPrompt")
	hirePrompt.ActionText = "Contratar obreros"
	hirePrompt.ObjectText = "Rosa, la capataz"
	hirePrompt.HoldDuration = 0
	hirePrompt.MaxActivationDistance = 10
	hirePrompt.RequiresLineOfSight = false
	hirePrompt:SetAttribute("OpenWorkers", true)
	hirePrompt.Parent = desk
	ShopService.Shopkeeper("Rosa", "Rosa", rosaAt, rosaLook, {
		"¿Te echamos una mano?",
		"Contrata hasta 3 obreros",
		"¡Siguen picando aunque te vayas!",
		"Ganan dinero hasta cuando no juegas",
		"Si haces rebirth, se quedan contigo",
	})

	shopModel.Parent = workspace

	-- La primera vez que entras: una cinemática te explica la tienda (Effects.client.lua)
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, player in ipairs(Players:GetPlayers()) do
				local profile = DataService.Get(player)
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if profile and not profile.shopSeen and root then
					local offset = root.Position - c
					if math.abs(offset.X) < W / 2 and math.abs(offset.Z) < D / 2 then
						profile.shopSeen = true
						DataService.MarkChanged(player)
						Remotes.Effects:FireClient(player, "shoptour")
					end
				end
			end
		end
	end)
end
return ShopService
