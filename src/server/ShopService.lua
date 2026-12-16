--[[
	ShopService: la tienda física. Es un edificio al que vas andando.
	Dentro hay un escaparate con algunos mazos girando, los explosivos y el
	mostrador de Paco. En el mostrador (o en cualquier mazo) se abre el catálogo
	con los 40 mazos (src/client/Shop.client.lua).
	Los explosivos se compran en su pedestal, por unidades.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ToolService = require(script.Parent.ToolService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

-- Mazos del escaparate (el resto se ven en el catálogo)
local SHOWCASE = { "MazoMadera", "MazoAcero", "MazoRubi", "MazoLava", "MazoDiamante", "MazoCosmico", "MazoOmega" }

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
	Remotes.Effects:FireClient(player, ok and "buy" or "nobuy")
end

-- Un pedestal con la herramienta girando encima, su cartel y el botón de comprar
-- raise = cuánto se sube el cartel (para que no se pisen los de al lado)
local function pedestal(cfg, position: Vector3, raise: number?)
	local base = part({
		Name = "Pedestal",
		Size = Vector3.new(2.4, 3, 2.4),
		CFrame = CFrame.new(position + Vector3.new(0, 1.5, 0)),
		Material = Enum.Material.Marble,
		Color = Color3.fromRGB(235, 235, 240),
	})
	part({
		Name = "Borde",
		Size = Vector3.new(2.6, 0.3, 2.6),
		CFrame = CFrame.new(position + Vector3.new(0, 3.1, 0)),
		Material = Enum.Material.Neon,
		Color = cfg.kind == "hammer" and Color3.fromRGB(255, 200, 40) or Color3.fromRGB(255, 80, 60),
	})

	-- La herramienta, girando (el giro lo hace cada jugador en su pantalla)
	local display = ToolService.BuildDisplay(cfg)
	local height = cfg.kind == "hammer" and 6.2 or 4.6
	display:PivotTo(CFrame.new(position + Vector3.new(0, height, 0)) * CFrame.Angles(0, 0, math.rad(25)))
	display.Parent = shopModel
	CollectionService:AddTag(display, "ShopSpin")

	-- Cartel con nombre, datos y precio
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Cartel"
	billboard.Size = cfg.kind == "hammer" and UDim2.fromScale(5, 1.8) or UDim2.fromScale(6, 2.6)
	billboard.MaxDistance = 45
	billboard.AlwaysOnTop = false
	billboard:SetAttribute("ToolId", cfg.id)
	billboard.Parent = base
	billboard.Adornee = base
	billboard.StudsOffsetWorldSpace = Vector3.new(0, height + 1.1 + (raise or 0), 0)
	textLabel(billboard, cfg.name, { Name = "Nombre", Size = UDim2.fromScale(1, 0.4) })
	local stats = cfg.kind == "hammer" and ("Daño " .. cfg.damage .. " · Radio " .. cfg.radius .. (cfg.rebirths > 0 and (" · 🔁 " .. cfg.rebirths) or ""))
		or (cfg.explosive and "Explota en un área grande" or "Atraviesa paredes")
	textLabel(billboard, stats, {
		Name = "Datos",
		Size = UDim2.fromScale(1, 0.25),
		Position = UDim2.fromScale(0, 0.4),
		Font = Enum.Font.Gotham,
		TextColor3 = Color3.fromRGB(220, 220, 220),
	})
	local priceText = cfg.price == 0 and "GRATIS"
		or (cfg.price .. " $" .. (cfg.kind == "consumable" and " / unidad" or ""))
	textLabel(billboard, priceText, {
		Name = "Precio",
		Size = UDim2.fromScale(1, 0.35),
		Position = UDim2.fromScale(0, 0.65),
		TextColor3 = Color3.fromRGB(255, 210, 60),
	})

	-- Botones de compra
	if cfg.kind == "hammer" then
		-- Abre el catálogo en la pantalla del jugador (lo hace Shop.client.lua)
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Ver catálogo"
		prompt.ObjectText = cfg.name
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("OpenCatalog", true)
		prompt.Parent = base
	else
		for i, count in ipairs(Config.Shop.ConsumableBundles) do
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Comprar " .. count .. " (" .. cfg.price * count .. " $)"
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
end

-- Paco, el tendero: un muñeco sencillo que te saluda
local function shopkeeper(position: Vector3, facing: Vector3)
	local cf = CFrame.lookAt(position, position + facing)
	local skin = Color3.fromRGB(234, 184, 146)
	local function body(name, size, offset, color, material)
		return part({
			Name = name,
			Size = size,
			CFrame = cf * CFrame.new(offset),
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
			CanCollide = name == "Torso",
		})
	end
	body("PiernaI", Vector3.new(0.9, 2, 0.9), Vector3.new(-0.5, 1, 0), Color3.fromRGB(40, 60, 110))
	body("PiernaD", Vector3.new(0.9, 2, 0.9), Vector3.new(0.5, 1, 0), Color3.fromRGB(40, 60, 110))
	body("Torso", Vector3.new(2, 2, 1), Vector3.new(0, 3, 0), Color3.fromRGB(255, 170, 30))
	body("Delantal", Vector3.new(1.6, 1.6, 0.1), Vector3.new(0, 2.8, -0.55), Color3.fromRGB(90, 60, 40), Enum.Material.Fabric)
	body("BrazoI", Vector3.new(0.9, 2, 0.9), Vector3.new(-1.45, 3, 0), skin)
	body("BrazoD", Vector3.new(0.9, 2, 0.9), Vector3.new(1.45, 3, 0), skin)
	local head = body("Cabeza", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4.6, 0), skin)
	local face = Instance.new("Decal")
	face.Texture = "rbxasset://textures/face.png"
	face.Face = Enum.NormalId.Front
	face.Parent = head
	body("Casco", Vector3.new(1.4, 0.5, 1.4), Vector3.new(0, 5.35, 0), Color3.fromRGB(255, 210, 40))

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromScale(7, 1.6)
	billboard.StudsOffset = Vector3.new(0, 2.2, 0)
	billboard.MaxDistance = 40
	billboard.Parent = head
	local bubble = textLabel(billboard, "", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = Color3.new(1, 1, 1),
		TextColor3 = Color3.fromRGB(30, 30, 35),
		TextStrokeTransparency = 1,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = bubble

	local lines = {
		"¡Bienvenido, demoledor!",
		"¡Tengo 40 mazos! Mira el catálogo",
		"La dinamita se compra por unidades",
		"Los mazos de rebirth no se pierden nunca",
		"Cuanto mejor el mazo, más dinero",
	}
	task.spawn(function()
		local i = 0
		while shopModel.Parent do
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
	local W, D, H = 26, 22, 12 -- ancho (X), fondo (Z), alto

	-- Suelo, paredes y techo. La entrada mira hacia el punto de aparición (-X).
	part({ Name = "Suelo", Size = Vector3.new(W, 1, D), CFrame = CFrame.new(c + Vector3.new(0, 0.5, 0)), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(160, 115, 75) })
	local wallColor = Color3.fromRGB(175, 145, 110)
	part({ Name = "Pared", Size = Vector3.new(1, H, D), CFrame = CFrame.new(c + Vector3.new(W / 2, H / 2, 0)), Color = wallColor, Material = Enum.Material.Plaster })
	for _, side in ipairs({ -1, 1 }) do
		part({ Name = "Pared", Size = Vector3.new(W, H, 1), CFrame = CFrame.new(c + Vector3.new(0, H / 2, side * D / 2)), Color = wallColor, Material = Enum.Material.Plaster })
		part({ Name = "Fachada", Size = Vector3.new(1, H, 6), CFrame = CFrame.new(c + Vector3.new(-W / 2, H / 2, side * (D / 2 - 3))), Color = Color3.fromRGB(200, 60, 50), Material = Enum.Material.Brick })
	end
	part({ Name = "Dintel", Size = Vector3.new(1, 4, D - 12), CFrame = CFrame.new(c + Vector3.new(-W / 2, H - 2, 0)), Color = Color3.fromRGB(200, 60, 50), Material = Enum.Material.Brick })
	part({ Name = "Techo", Size = Vector3.new(W + 2, 1, D + 2), CFrame = CFrame.new(c + Vector3.new(0, H + 0.5, 0)), Color = Color3.fromRGB(60, 60, 70), Material = Enum.Material.Slate })

	-- Toldo de rayas sobre la entrada
	for i = 0, 5 do
		part({
			Name = "Toldo",
			Size = Vector3.new(4, 0.3, (D - 10) / 6),
			CFrame = CFrame.new(c + Vector3.new(-W / 2 - 2, H - 4.5, -(D - 10) / 2 + (i + 0.5) * (D - 10) / 6)) * CFrame.Angles(0, 0, math.rad(-15)),
			Color = i % 2 == 0 and Color3.fromRGB(230, 60, 50) or Color3.new(1, 1, 1),
			Material = Enum.Material.Fabric,
		})
	end

	-- Letrero luminoso
	local sign = part({ Name = "Letrero", Size = Vector3.new(0.6, 3.5, 16), CFrame = CFrame.new(c + Vector3.new(-W / 2 - 0.6, H + 2.5, 0)), Color = Color3.fromRGB(30, 30, 35) })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Left
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = sign
	textLabel(gui, "🛒 TIENDA DE HERRAMIENTAS", { Size = UDim2.fromScale(1, 1), Font = Enum.Font.LuckiestGuy, TextColor3 = Color3.fromRGB(255, 210, 60) })

	-- Luces del techo
	for _, z in ipairs({ -6, 6 }) do
		for _, x in ipairs({ -6, 6 }) do
			local lamp = part({ Name = "Lampara", Size = Vector3.new(2, 0.3, 2), CFrame = CFrame.new(c + Vector3.new(x, H - 0.2, z)), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 240, 210) })
			local light = Instance.new("PointLight")
			light.Range = 16
			light.Brightness = 0.35
			light.Color = Color3.fromRGB(255, 235, 200)
			light.Parent = lamp
		end
	end

	-- Camino desde el punto de aparición hasta la puerta
	local doorX = c.X - W / 2
	part({ Name = "Camino", Size = Vector3.new(doorX - 5, 0.2, 6), CFrame = CFrame.new((doorX + 5) / 2, 0.1, c.Z), Material = Enum.Material.Cobblestone, Color = Color3.fromRGB(180, 170, 150), CanCollide = false })

	-- Escaparate: algunos mazos en la pared del fondo, de flojo a fuerte
	local count = #SHOWCASE
	for i, id in ipairs(SHOWCASE) do
		local z = (i - (count + 1) / 2) * 2.9
		pedestal(Config.GetTool(id), c + Vector3.new(W / 2 - 3, 1, z), i % 2 == 0 and 1.9 or 0)
	end

	-- Mostrador de Paco: aquí se abre el catálogo con todos los mazos
	local counter = part({
		Name = "Mostrador",
		Size = Vector3.new(3, 3.4, 6),
		CFrame = CFrame.new(c + Vector3.new(-W / 2 + 5, 2.2, -D / 2 + 3.5)),
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(120, 80, 50),
	})
	part({
		Name = "Encimera",
		Size = Vector3.new(3.4, 0.3, 6.4),
		CFrame = CFrame.new(c + Vector3.new(-W / 2 + 5, 4.05, -D / 2 + 3.5)),
		Material = Enum.Material.Marble,
		Color = Color3.fromRGB(235, 230, 220),
	})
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
	-- Explosivos junto a la entrada
	for i, item in ipairs(Config.Consumables) do
		local side = i == 1 and -1 or 1
		pedestal(item, c + Vector3.new(-3, 1, side * 6))
	end

	-- Paco, detrás del mostrador, mirando a la puerta
	shopkeeper(c + Vector3.new(-W / 2 + 8, 1, -D / 2 + 2.5), Vector3.new(-1, 0, 0.3))

	shopModel.Parent = workspace
end

return ShopService
