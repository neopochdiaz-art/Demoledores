--[[
	EggShop (cliente): el catálogo de la Tienda de huevos. Se abre al hablar con Lola, con los carteles de las zonas
o con los pedestales de la plaza de huevos
	(atributo OpenEggs). A la izquierda, los 40 huevos; a la derecha, la ficha del
	elegido, con lo que puede salir, y los botones de comprar x1, x3 y x10.
	Abajo, la poción de suerte y el botón para abrir los que ya tienes.
	Los huevos comprados van al inventario (Inventory.client.lua).
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Pets = require(Shared:WaitForChild("Pets"))
local PetModels = require(Shared:WaitForChild("PetModels"))
local Ui = require(Shared:WaitForChild("Ui"))
local EggPanel = require(Shared:WaitForChild("EggPanel"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local buyEgg = Remotes:WaitForChild("BuyEgg", 30)
if not buyEgg then
	return -- sin PetService no hay tienda de huevos
end

local window = Ui.window({
	id = "huevos",
	gui = "DemoledoresTiendaHuevos",
	size = Vector2.new(880, 560),
	title = "TIENDA DE HUEVOS",
	icon = "huevo",
	color = Ui.Colors.pink,
	near = { Pets.ShopPosition, Pets.PlazaRadius + 24 },
})
local money = Ui.pill(window.header, "moneda", { Size = UDim2.fromOffset(190, 34), Position = UDim2.new(1, -250, 0, 13) })
local list = Ui.grid(window.body, Vector2.new(116, 138), 9, { Size = UDim2.new(1, -350, 1, -74), Position = UDim2.fromOffset(6, 6) })
local panel = EggPanel.new(window.body, { Size = UDim2.new(0, 330, 1, -16), Position = UDim2.new(1, -338, 0, 8) })

local selected = nil
local filter = nil -- una zona de la plaza (Pets.Sectors) o nil: todos
local cards = {}
local buttons = {}

-- Abajo: poción de suerte y abrir los huevos que ya tienes
local potion = Ui.button(window.body, "", Ui.Colors.green, { Size = UDim2.new(1, -600, 0, 54), Position = UDim2.new(0, 14, 1, -62) }, function()
	Remotes:WaitForChild("BuyLuck"):InvokeServer()
end)
potion.label.Size = UDim2.new(1, -72, 0.6, 0)
potion.label.Position = UDim2.new(0, 60, 0.22, 0)
Ui.icon(potion.face, "suerte", { Size = UDim2.fromOffset(54, 54), Position = UDim2.fromOffset(4, -4), ZIndex = 3 }, true)
local openButton = Ui.button(window.body, "", Ui.Colors.orange, { Size = UDim2.fromOffset(230, 54), Position = UDim2.new(1, -578, 1, -62) }, function()
	player:SetAttribute("AbrirInventario", selected and selected.id or "") -- lo mira Inventory
end)

local function refreshPotion()
	local left = math.max(0, math.ceil((player:GetAttribute("SuerteHasta") or 0) - workspace:GetServerTimeNow()))
	local price = Config.ItemPrice({ priceShare = Pets.Luck.PotionShare }, player:GetAttribute("Level") or 1, player:GetAttribute("Rebirths") or 0)
	local clock = string.format("%d:%02d", math.floor(left / 60), left % 60)
	potion.set((left > 0 and clock .. "  +" or "SUERTE x" .. Pets.Luck.Potion .. "  ") .. Pets.Luck.PotionSeconds / 60 .. " min  " .. Ui.short(price) .. " $")
end

local function refresh()
	local cash = player:GetAttribute("Money") or 0
	local rebirths = player:GetAttribute("Rebirths") or 0
	local ok, owned = pcall(HttpService.JSONDecode, HttpService, player:GetAttribute("Huevos") or "{}")
	owned = ok and type(owned) == "table" and owned or {}
	money.Text = Ui.short(cash) .. " $"
	refreshPotion()
	local total = 0
	for _, count in pairs(owned) do
		total += count
	end
	openButton.set("ABRIR (" .. total .. ")", total > 0 and Ui.Colors.orange or Ui.Colors.grey)
	for egg, card in pairs(cards) do
		local locked = egg.rebirths > rebirths
		card.price.Text = locked and "🔒 " .. egg.rebirths .. " REBIRTHS" or Ui.short(egg.price) .. " $"
		card.price.TextColor3 = locked and Color3.fromRGB(215, 190, 255) or cash >= egg.price and Color3.fromRGB(160, 255, 130) or Color3.fromRGB(255, 130, 130)
		card.count.Text = owned[egg.id] and "x" .. owned[egg.id] or ""
		card.card.Visible = not filter or egg.index >= filter.from and egg.index <= filter.to
		card.edge.Color = egg == selected and Ui.Colors.yellow or Ui.OUTLINE
		card.edge.Thickness = egg == selected and 5 or 3
	end
	if not selected then
		return
	end
	local locked = selected.rebirths > rebirths
	panel.show(selected, locked and "🔒 Necesitas " .. selected.rebirths .. " rebirths" or "Precio: " .. Ui.short(selected.price) .. " $")
	for count, item in pairs(buttons) do
		local total = selected.price * count
		item.set("x" .. count .. "  " .. Ui.short(total) .. " $", locked and Ui.Colors.grey or cash >= total and Ui.Colors.green or Ui.Colors.red)
	end
end

for i, count in ipairs(Pets.Bundles) do
	local wide = (330 - 20 - 8 * (#Pets.Bundles - 1)) / #Pets.Bundles
	buttons[count] = Ui.button(panel.frame, "", Ui.Colors.green, {
		Size = UDim2.fromOffset(wide, 50),
		Position = UDim2.new(0, 10 + (i - 1) * (wide + 8), 1, -58),
	}, function()
		if selected then
			buyEgg:InvokeServer(selected.id, count)
		end
	end)
end

-- Las 40 tarjetas se hacen la primera vez que se abre, unas pocas por fotograma
local built = false
local function build()
	if built then
		return
	end
	built = true
	for i, egg in ipairs(Pets.Eggs) do
		local card = Ui.new("TextButton", nil, { LayoutOrder = i, Text = "", AutoButtonColor = false, BackgroundTransparency = 1 })
		local special = egg.rebirths > 0
		local back = Ui.panel(card, special and Color3.fromRGB(140, 84, 220) or Color3.fromRGB(96, 150, 235), 14, { Size = UDim2.fromScale(1, 1) })
		local edge = Ui.outline(back, 3)
		local view = Ui.new("ViewportFrame", back, { Size = UDim2.new(1, -10, 0, 86), Position = UDim2.fromOffset(5, 4), BackgroundTransparency = 1 })
		Ui.text(back, egg.name, { Size = UDim2.new(1, -10, 0, 18), Position = UDim2.fromOffset(5, 91) })
		cards[egg] = {
			card = card,
			edge = edge,
			price = Ui.text(back, "", { Size = UDim2.new(1, -10, 0, 20), Position = UDim2.fromOffset(5, 112), Font = Ui.TITLE }),
			count = Ui.text(back, "", { Size = UDim2.fromOffset(44, 22), Position = UDim2.new(1, -50, 0, 4), Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3 }),
		}
		card.Activated:Connect(function()
			selected = egg
			refresh()
		end)
		card.Parent = list
		PetModels.Photo(view, PetModels.BuildEgg(egg))
		if i % 4 == 0 then
			refresh()
			task.wait()
		end
	end
end

function window.onOpen()
	window.title.Text = filter and filter.icon .. " ZONA " .. filter.name or "TIENDA DE HUEVOS"
	-- Empieza en el huevo más caro que puedes comprar
	local cash, rebirths = player:GetAttribute("Money") or 0, player:GetAttribute("Rebirths") or 0
	selected = Pets.Eggs[filter and filter.from or 1]
	for _, egg in ipairs(Pets.Eggs) do
		if egg.price <= cash and egg.rebirths <= rebirths and (not filter or egg.index >= filter.from and egg.index <= filter.to) then
			selected = egg
		end
	end
	refresh()
	task.spawn(function()
		build()
		task.wait()
		list.CanvasPosition = Vector2.new(0, filter and 0 or math.max(0, math.floor((selected.index - 1) / 4) - 1) * 147)
	end)
end

-- Al cerrar, la próxima vez se abre con todos
window.gui:GetPropertyChangedSignal("Enabled"):Connect(function()
	if not window.gui.Enabled then
		filter = nil
	end
end)
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt:GetAttribute("OpenEggs") then
		filter = nil
		window.open()
	elseif prompt:GetAttribute("OpenSector") then
		-- El cartel de una zona: solo sus 10 huevos
		filter = Pets.SectorOf(prompt:GetAttribute("OpenSector"))
		if window.gui.Enabled then
			window.onOpen()
		else
			window.open()
		end
	end
end)
player.AttributeChanged:Connect(function(name)
	if window.gui.Enabled and (name == "Money" or name == "Huevos" or name == "Rebirths" or name == "SuerteHasta") then
		refresh()
	end
end)
-- Cuenta atrás de la suerte (y las probabilidades, cuando empieza o acaba)
task.spawn(function()
	while true do
		task.wait(1)
		if window.gui.Enabled then
			refresh()
		end
	end
end)

------------------------------------------------------------------
-- La PLAZA DE HUEVOS (la monta PetService): en cada una de sus 4 zonas, 4 pedestales
-- con los huevos de esa zona que tocan a TU progreso. El siguiente que te falta brilla
-- con rayos de luz: es tu próximo objetivo. Lo monta cada jugador en su pantalla.
------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local zone = Instance.new("Model")
zone.Name = "HuevosExpuestos"
zone.Parent = workspace

local function zonePart(parent: Instance, size: Vector3, cf: CFrame, color: Color3, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local UP = CFrame.Angles(0, 0, math.rad(90))
-- "at" mira al centro de la plaza (su -Z): el cartel va por ese lado
local function eggStand(egg, at: CFrame, scale: number, star: boolean, canBuy: boolean)
	local rebirths = player:GetAttribute("Rebirths") or 0
	local locked = egg.rebirths > rebirths
	local glow = locked and Color3.fromRGB(120, 110, 140) or egg.rebirths > 0 and Color3.fromRGB(175, 110, 255) or egg.color
	local holder = Instance.new("Model")
	holder.Name = egg.id
	local radius = 5
	zonePart(holder, Vector3.new(2, radius, radius), at * CFrame.new(0, 1, 0) * UP, Color3.fromRGB(46, 40, 72), { Shape = Enum.PartType.Cylinder })
	local ring = zonePart(holder, Vector3.new(0.35, radius + 0.4, radius + 0.4), at * CFrame.new(0, 2, 0) * UP, star and Color3.fromRGB(255, 215, 80) or glow, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, CastShadow = false })
	zonePart(holder, Vector3.new(0.4, radius - 0.2, radius - 0.2), at * CFrame.new(0, 2.05, 0) * UP, Color3.fromRGB(255, 244, 225), { Shape = Enum.PartType.Cylinder })
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = star and 14 or 9
	light.Brightness = star and 2 or 1.2
	light.Parent = ring
	if star then
		-- Rayos de luz que suben desde el pedestal: tu siguiente objetivo
		for k = 0, 5 do
			local a = k * math.pi / 3
			zonePart(holder, Vector3.new(0.3, 8, 0.3), at * CFrame.new(math.cos(a) * 2.6, 6, math.sin(a) * 2.6) * CFrame.Angles(math.cos(a) * 0.25, 0, -math.sin(a) * 0.25), Color3.fromRGB(255, 230, 150), { Material = Enum.Material.Neon, Transparency = 0.45, CastShadow = false })
		end
	end
	local display = PetModels.BuildEgg(egg)
	PetModels.Scale(display, scale)
	if locked then
		-- En silueta: se ve la forma, pero no los colores
		for _, item in ipairs(display:GetDescendants()) do
			if item:IsA("BasePart") then
				item.Color = Color3.fromRGB(30, 26, 42)
				item.Material = Enum.Material.SmoothPlastic
			elseif item:IsA("Decal") or item:IsA("Texture") or item:IsA("ParticleEmitter") or item:IsA("Light") then
				item:Destroy()
			end
		end
	end
	display:PivotTo(at * CFrame.new(0, 2.3 + 2.2 * scale, 0))
	display.Parent = holder
	CollectionService:AddTag(display, "ShopSpin")
	-- Cartel inclinado delante, mirando al centro: nombre y precio (verde si te llega)
	local plate = zonePart(holder, Vector3.new(4.8, 2, 0.2), at * CFrame.new(0, 2.6, -(radius / 2 + 0.2)) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(math.rad(-35), 0, 0), Color3.fromRGB(46, 40, 72), { CanCollide = false })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.MaxDistance = 70
	gui.Parent = plate
	local name = Ui.text(gui, egg.name, { Size = UDim2.fromScale(0.94, 0.42), Position = UDim2.fromScale(0.03, 0.04), Font = Ui.TITLE })
	name.TextColor3 = Color3.new(1, 1, 1)
	local priceColor = locked and Color3.fromRGB(215, 190, 255) or canBuy and Color3.fromRGB(160, 255, 130) or Color3.fromRGB(255, 215, 80)
	Ui.text(gui, locked and "🔒 " .. egg.rebirths .. " REBIRTHS" or (star and "⭐ " or "") .. Ui.short(egg.price) .. " $", { Size = UDim2.fromScale(0.94, 0.48), Position = UDim2.fromScale(0.03, 0.48), Font = Ui.TITLE, TextColor3 = priceColor })
	-- Al acercarte: abre la ventana con este huevo elegido
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = locked and "Ver qué tiene" or "Abrir huevo"
	prompt.ObjectText = egg.name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OpenEgg", egg.id)
	prompt.Parent = plate
	holder.Parent = zone
end

local shownKey = nil
local function layout()
	local cash, rebirths = player:GetAttribute("Money") or 0, player:GetAttribute("Rebirths") or 0
	-- El mejor que ya puedes pagar; el siguiente es tu objetivo
	local best = 0
	for i, egg in ipairs(Pets.Eggs) do
		if egg.rebirths <= rebirths and egg.price <= cash then
			best = i
		end
	end
	local goal = math.min(#Pets.Eggs, best + 1)
	-- En cada zona, 4 huevos seguidos: los de tu nivel si caen en ella
	local plan, key = {}, { goal }
	for _, sector in ipairs(Pets.Sectors) do
		local first = math.clamp(best - 1, sector.from, sector.to - Pets.SectorSlots + 1)
		table.insert(plan, { sector, first })
		table.insert(key, first)
	end
	for i = 1, #Pets.Eggs do
		table.insert(key, i <= best and 1 or 0)
	end
	local text = table.concat(key, ",") .. "|" .. rebirths
	if text == shownKey then
		return
	end
	shownKey = text
	zone:ClearAllChildren()
	for _, item in ipairs(plan) do
		local sector, first = item[1], item[2]
		for slot = 1, Pets.SectorSlots do
			local index = first + slot - 1
			local egg = Pets.Eggs[index]
			if egg then
				local star = index == goal and index ~= best
				eggStand(egg, Pets.PlazaSpot(sector, slot), star and 1.1 or 0.95, star, index <= best)
			end
		end
	end
end
task.spawn(function()
	while true do
		layout()
		task.wait(3)
	end
end)
player:GetAttributeChangedSignal("Rebirths"):Connect(function()
	shownKey = nil
	layout()
end)
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local id = prompt:GetAttribute("OpenEgg")
	if id then
		local egg = Pets.GetEgg(id)
		filter = egg and Pets.SectorOf(egg.index) or nil
		window.open()
		selected = Pets.GetEgg(id) or selected
		refresh()
	end
end)