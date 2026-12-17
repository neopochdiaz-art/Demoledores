--[[
	Inventory (cliente): botón INVENTARIO y su ventana, con cuatro pestañas:
	- HUEVOS: los que has comprado. Ves lo que puede salir y los abres (x1 o x3).
	- MASCOTAS: ponértelas, quitártelas y borrarlas.
	- MAZOS: los tuyos, y cuál llevas.
	- PESAS: comprar mejores (entrenas más rápido) y elegir cuál llevas.
	Los datos llegan en atributos del jugador (Main.server y PetService).
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Pets = require(Shared:WaitForChild("Pets"))
local PetModels = require(Shared:WaitForChild("PetModels"))
local Ui = require(Shared:WaitForChild("Ui"))
local EggPanel = require(Shared:WaitForChild("EggPanel"))
local Hatch = require(Shared:WaitForChild("Hatch"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
if not Remotes:WaitForChild("HatchEgg", 30) then
	return
end

local function readJson(name: string)
	local ok, data = pcall(HttpService.JSONDecode, HttpService, player:GetAttribute(name) or "{}")
	return ok and type(data) == "table" and data or {}
end
local function readSet(name: string)
	local set = {}
	for id in string.gmatch(player:GetAttribute(name) or "", "[^,]+") do
		set[id] = true
	end
	return set
end

------------------------------------------------------------------
-- Botón: sexto icono de la fila de la izquierda
------------------------------------------------------------------

local buttonGui = Ui.new("ScreenGui", nil, { Name = "DemoledoresMascotas", ResetOnSpawn = false, DisplayOrder = 2 })
local buttonScale = Ui.new("UIScale", buttonGui)
local function fitButton()
	local camera = workspace.CurrentCamera
	if camera then
		buttonScale.Scale = math.clamp(camera.ViewportSize.Y / 720, Ui.isTouch and 0.72 or 0.6, 1.15)
	end
end
fitButton()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitButton)
end
buttonGui.Parent = player:WaitForChild("PlayerGui")

local window = Ui.window({
	id = "inventario",
	gui = "DemoledoresInventario",
	size = Vector2.new(880, 560),
	title = "🎒 INVENTARIO",
	color = Ui.Colors.orange,
})

local button = Ui.button(buttonGui, "", Ui.Colors.pink, {
	Name = "BotonInventario",
	Size = UDim2.fromOffset(58, 60),
	Position = UDim2.new(0, 12 + 5 * 64, 0.5, Ui.isTouch and 8 or 100),
}, function()
	if window.gui.Enabled then
		window.close()
	else
		window.open()
	end
end)
Ui.text(button.face, "🎒", { Size = UDim2.new(1, -16, 0, 32), Position = UDim2.fromOffset(8, 3) })
Ui.text(button.face, "INVENTARIO", { Size = UDim2.new(1, -2, 0, 17), Position = UDim2.new(0, 1, 1, -19), Font = Ui.TITLE })
-- Bolita roja con los huevos sin abrir
local badge = Ui.panel(button.button, Ui.Colors.red, 12, { Size = UDim2.fromOffset(24, 24), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), ZIndex = 4, Visible = false })
Ui.outline(badge, 2)
local badgeText = Ui.text(badge, "", { Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), ZIndex = 5 })

------------------------------------------------------------------
-- Pestañas
------------------------------------------------------------------

local tabs = {} -- tabs[nombre] = { page, button, refresh }
local current = "huevos"
local TABS = {
	{ "huevos", "🥚 HUEVOS", Ui.Colors.pink },
	{ "mascotas", "🐾 MASCOTAS", Ui.Colors.purple },
	{ "mazos", "🔨 MAZOS", Ui.Colors.blue },
	{ "pesas", "💪 PESAS", Ui.Colors.green },
}
local function refresh()
	tabs[current].refresh()
end
local function showTab(name: string)
	current = name
	for _, tab in ipairs(TABS) do
		local on = tab[1] == name
		tabs[tab[1]].page.Visible = on
		tabs[tab[1]].button.set(nil, on and tab[3] or Ui.Colors.dark)
	end
	refresh()
end
for i, tab in ipairs(TABS) do
	local page = Ui.new("Frame", window.body, { Size = UDim2.new(1, -16, 1, -66), Position = UDim2.fromOffset(8, 60), BackgroundTransparency = 1, Visible = false })
	tabs[tab[1]] = {
		page = page,
		button = Ui.button(window.body, tab[2], tab[3], { Size = UDim2.new(0.25, -12, 0, 46), Position = UDim2.new((i - 1) * 0.25, 8, 0, 8) }, function()
			showTab(tab[1])
		end),
	}
end

-- Tarjeta de color con una foto, un nombre y una línea debajo
local function newCard(parent: Instance, color: Color3, order: number, photoHeight: number)
	local card = Ui.new("TextButton", nil, { LayoutOrder = order, Text = "", AutoButtonColor = false, BackgroundTransparency = 1 })
	local back, gradient = Ui.panel(card, color, 14, { Size = UDim2.fromScale(1, 1) })
	local item = {
		card = card,
		back = back,
		gradient = gradient,
		edge = Ui.outline(back, 3),
		photo = Ui.new("ViewportFrame", back, { Size = UDim2.new(1, -10, 0, photoHeight), Position = UDim2.fromOffset(5, 4), BackgroundTransparency = 1 }),
		name = Ui.text(back, "", { Size = UDim2.new(1, -10, 0, 19), Position = UDim2.fromOffset(5, photoHeight + 6) }),
		info = Ui.text(back, "", { Size = UDim2.new(1, -10, 0, 16), Position = UDim2.fromOffset(5, photoHeight + 27) }),
		corner = Ui.text(back, "", { Size = UDim2.fromOffset(60, 22), Position = UDim2.new(1, -66, 0, 5), Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3 }),
	}
	card.Parent = parent
	return item
end

------------------------------------------------------------------
-- Huevos
------------------------------------------------------------------

do
	local page = tabs.huevos.page
	local list = Ui.grid(page, Vector2.new(120, 134), 9, { Size = UDim2.new(1, -340, 1, 0) })
	local panel = EggPanel.new(page, { Size = UDim2.new(0, 330, 0, 418), Position = UDim2.new(1, -330, 0, 0) })
	-- Esta ficha es más baja que la de la tienda: todo un poco más junto
	Ui.new("UIScale", panel.frame, { Scale = 0.9 })
	panel.frame.Size = UDim2.new(0, 366, 1.11, 0)
	panel.frame.Position = UDim2.new(1, -330, 0, 0)
	local empty = Ui.text(page, "Aún no tienes huevos.\n¡Ve a la Tienda de huevos y habla con Lola!", { Size = UDim2.new(0.8, 0, 0, 70), Position = UDim2.new(0.1, 0, 0.24, 0) })
	local travel = Ui.button(page, "🥚 IR A LA TIENDA", Ui.Colors.pink, { Size = UDim2.fromOffset(280, 60), Position = UDim2.new(0.5, -140, 0.5, 0) }, function()
		window.close()
		Remotes:WaitForChild("Teleport"):FireServer("pets")
	end)
	local cards = {} -- cards[egg]
	local selected = nil

	local openButtons = {}
	local function open(count: number)
		if not selected or Hatch.isBusy() then
			return
		end
		local egg = selected
		local ok, ids = Remotes.HatchEgg:InvokeServer(egg.id, count)
		if ok then
			Hatch.play(egg, ids)
			window.open() -- vuelve al inventario para seguir abriendo
		end
	end
	for i, count in ipairs({ 1, Pets.OpenAtOnce }) do
		openButtons[count] = Ui.button(panel.frame, count == 1 and "ABRIR" or "ABRIR x" .. count, Ui.Colors.green, { Size = UDim2.new(0.5, -14, 0, 50), Position = UDim2.new((i - 1) * 0.5, i == 1 and 10 or 4, 1, -56) }, function()
			open(count)
		end)
	end

	tabs.huevos.refresh = function()
		local owned = readJson("Huevos")
		local first = nil
		for _, egg in ipairs(Pets.Eggs) do
			local count = owned[egg.id] or 0
			local item = cards[egg]
			if count > 0 and not item then
				item = newCard(list, egg.rebirths > 0 and Color3.fromRGB(140, 84, 220) or Color3.fromRGB(96, 150, 235), egg.index, 92)
				item.name.Text = egg.name
				item.info.Text = ""
				item.name.Size = UDim2.new(1, -10, 0, 22)
				PetModels.Photo(item.photo, PetModels.BuildEgg(egg))
				item.card.Activated:Connect(function()
					selected = egg
					refresh()
				end)
				cards[egg] = item
			end
			if item then
				item.card.Visible = count > 0
				item.corner.Text = "x" .. count
			end
			if count > 0 then
				first = first or egg
			end
		end
		if not selected or not owned[selected.id] then
			selected = first
		end
		for egg, item in pairs(cards) do
			item.edge.Color = egg == selected and Ui.Colors.yellow or Ui.OUTLINE
			item.edge.Thickness = egg == selected and 5 or 3
		end
		empty.Visible = selected == nil
		travel.button.Visible = selected == nil
		panel.frame.Visible = selected ~= nil
		if selected then
			local count = owned[selected.id]
			panel.show(selected, "Tienes " .. count)
			openButtons[Pets.OpenAtOnce].set(nil, count >= Pets.OpenAtOnce and Ui.Colors.orange or Ui.Colors.grey)
		end
	end
end

------------------------------------------------------------------
-- Mascotas
------------------------------------------------------------------

do
	local page = tabs.mascotas.page
	local header = Ui.text(page, "", { Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 0), TextColor3 = Ui.Colors.yellow })
	local list = Ui.grid(page, Vector2.new(126, 174), 9, { Size = UDim2.new(1, 0, 1, -32), Position = UDim2.fromOffset(0, 32) })
	local empty = Ui.text(page, "Aún no tienes mascotas. ¡Abre un huevo!", { Size = UDim2.new(0.8, 0, 0, 40), Position = UDim2.new(0.1, 0, 0.4, 0) })
	local cards = {} -- cards[uid]
	local armed = nil -- uid con la papelera pulsada una vez: pide confirmación

	tabs.mascotas.refresh = function()
		local data = readJson("Mascotas")
		local pets, equipped = data.list or {}, data.equipped or {}
		header.Text = "Puestas " .. #equipped .. "/" .. Pets.MaxEquipped .. "   ·   +" .. math.floor((player:GetAttribute("BonusMascotas") or 0) * 100 + 0.5) .. " % de dinero   ·   " .. #pets .. "/" .. Pets.MaxInventory
		empty.Visible = #pets == 0
		local alive = {}
		for _, pet in ipairs(pets) do
			local cfg = Pets.Get(pet.id)
			if not cfg then
				continue
			end
			alive[pet.uid] = true
			local rarity = Pets.Rarities[cfg.rarity]
			local item = cards[pet.uid]
			if not item then
				item = newCard(list, rarity.color:Lerp(Color3.fromRGB(60, 60, 110), 0.35), 0, 92)
				item.name.Text = cfg.name
				item.info.Text = rarity.name .. " · +" .. math.floor(cfg.bonus * 100 + 0.5) .. " %"
				PetModels.Photo(item.photo, PetModels.BuildPet(cfg))
				item.state = Ui.text(item.back, "", { Size = UDim2.new(1, -46, 0, 20), Position = UDim2.new(0, 6, 1, -26), Font = Ui.TITLE, TextColor3 = Color3.fromRGB(170, 255, 140), TextXAlignment = Enum.TextXAlignment.Left })
				item.trash = Ui.button(item.back, "🗑", Ui.Colors.red, { Size = UDim2.fromOffset(32, 30), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -5, 1, -4), ZIndex = 4 }, function()
					if armed == pet.uid then
						armed = nil
						Remotes:WaitForChild("DeletePet"):InvokeServer(pet.uid)
					else
						armed = pet.uid
						refresh()
					end
				end)
				item.card.Activated:Connect(function()
					armed = nil
					Remotes:WaitForChild("TogglePet"):InvokeServer(pet.uid)
					refresh()
				end)
				cards[pet.uid] = item
			end
			local on = table.find(equipped, pet.uid) ~= nil
			-- Primero las puestas y luego de más a menos bonus
			item.card.LayoutOrder = (on and -1000000 or 0) - math.floor(cfg.bonus * 1000)
			item.state.Text = armed == pet.uid and "" or on and "✔ PUESTA" or "PONER"
			item.state.TextColor3 = on and Color3.fromRGB(170, 255, 140) or Color3.new(1, 1, 1)
			item.edge.Color = on and Ui.Colors.green or Ui.OUTLINE
			item.edge.Thickness = on and 5 or 3
			item.trash.button.Size = UDim2.fromOffset(armed == pet.uid and 114 or 32, 30)
			item.trash.set(armed == pet.uid and "¿BORRAR?" or "🗑")
		end
		for uid, item in pairs(cards) do
			if not alive[uid] then
				item.card:Destroy()
				cards[uid] = nil
			end
		end
	end
end

------------------------------------------------------------------
-- Mazos y pesas
------------------------------------------------------------------

-- Foto de una herramienta, tumbada en diagonal
local function toolPhoto(view: ViewportFrame, model: Model)
	model:PivotTo(CFrame.Angles(0, 0, math.rad(-38)) * CFrame.Angles(0, math.rad(58), 0))
	model.Parent = view
	local center, size = model:GetBoundingBox()
	local camera = Ui.new("Camera", view, { FieldOfView = 40 })
	local distance = math.max(size.X, size.Y, size.Z) * 1.42
	camera.CFrame = CFrame.lookAt(center.Position + Vector3.new(0, 0.5, distance), center.Position + Vector3.new(0, 0.2, 0))
	view.Ambient = Color3.fromRGB(170, 170, 180)
	view.CurrentCamera = camera
end

local function equip(id: string)
	Remotes:WaitForChild("EquipTool"):InvokeServer(id)
	refresh()
end

do
	local list = Ui.grid(tabs.mazos.page, Vector2.new(152, 172), 10, { Size = UDim2.fromScale(1, 1) })
	local cards = {}
	tabs.mazos.refresh = function()
		local owned, carried = readSet("OwnedTools"), player:GetAttribute("MazoPuesto")
		local previews = ReplicatedStorage:FindFirstChild("MazosVista")
		for order, cfg in ipairs(Config.HammersByPower) do
			local item = cards[cfg.id]
			if owned[cfg.id] and not item then
				item = newCard(list, cfg.rebirths > 0 and Color3.fromRGB(140, 84, 220) or Color3.fromRGB(96, 150, 235), -order, 96)
				item.name.Text = cfg.name
				item.info.Text = "💥 " .. cfg.damage .. "   ⭕ " .. cfg.radius
				local source = previews and previews:FindFirstChild(cfg.id)
				if source then
					toolPhoto(item.photo, source:Clone())
				end
				item.state = Ui.text(item.back, "", { Size = UDim2.new(1, -12, 0, 24), Position = UDim2.new(0, 6, 1, -29), Font = Ui.TITLE })
				item.card.Activated:Connect(function()
					equip(cfg.id)
				end)
				cards[cfg.id] = item
			end
			if item then
				local on = cfg.id == carried
				item.card.Visible = owned[cfg.id] == true
				item.state.Text = on and "✔ LO LLEVAS" or "LLEVAR"
				item.state.TextColor3 = on and Color3.fromRGB(170, 255, 140) or Color3.new(1, 1, 1)
				item.edge.Color = on and Ui.Colors.green or Ui.OUTLINE
				item.edge.Thickness = on and 5 or 3
			end
		end
	end
end

-- Dibujo de una pesa, como la que lleva el personaje (ToolService)
local function weightModel(cfg): Model
	local model = Instance.new("Model")
	local function disc(x: number, width: number, size: number, color: Color3, material: Enum.Material?)
		Ui.new("Part", model, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(width, size, size), CFrame = CFrame.new(x, 0, 0), Color = color, Material = material or Enum.Material.SmoothPlastic, Anchored = true })
	end
	disc(0, 3.4, 0.3, Color3.fromRGB(200, 200, 210), Enum.Material.Metal)
	for _, side in ipairs({ -1, 1 }) do
		for i = 1, cfg.plates do
			local size, x = cfg.size * (1 - (i - 1) * 0.18), side * (0.85 + (i - 1) * 0.34)
			disc(x, 0.3, size, cfg.color, cfg.material)
			disc(x + side * 0.02, 0.32, size * 0.45, Color3.fromRGB(235, 235, 240), Enum.Material.Metal)
		end
	end
	return model
end

do
	local page = tabs.pesas.page
	Ui.text(page, "Cuanto mejor es la pesa, más rápido sube tu Fuerza 💪", { Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 0), TextColor3 = Ui.Colors.yellow })
	local list = Ui.grid(page, Vector2.new(196, 196), 10, { Size = UDim2.new(1, 0, 1, -30), Position = UDim2.fromOffset(0, 30) })
	local cards = {}
	tabs.pesas.refresh = function()
		local owned, carried = readSet("Pesas"), player:GetAttribute("PesaPuesta")
		local money, rebirths = player:GetAttribute("Money") or 0, player:GetAttribute("Rebirths") or 0
		for order, cfg in ipairs(Config.Weights) do
			local item = cards[cfg.id]
			if not item then
				item = newCard(list, cfg.color:Lerp(Color3.fromRGB(110, 130, 210), 0.45), order, 92)
				item.name.Text = cfg.name
				item.info.Text = "Entrenas x" .. cfg.xp
				local model = weightModel(cfg)
				model.Parent = item.photo
				model:PivotTo(CFrame.Angles(0, math.rad(-32), math.rad(14)))
				item.photo.CurrentCamera = Ui.new("Camera", item.photo, { FieldOfView = 30, CFrame = CFrame.lookAt(Vector3.new(0, 1.2, -6.6), Vector3.zero) })
				item.photo.Ambient = Color3.fromRGB(170, 170, 180)
				item.action = Ui.button(item.back, "", Ui.Colors.green, { Size = UDim2.new(1, -16, 0, 42), Position = UDim2.new(0, 8, 1, -49) }, function()
					if readSet("Pesas")[cfg.id] then
						equip(cfg.id)
					else
						Remotes:WaitForChild("BuyTool"):InvokeServer(cfg.id)
						refresh()
					end
				end)
				cards[cfg.id] = item
			end
			local on = cfg.id == carried
			item.edge.Color = on and Ui.Colors.green or Ui.OUTLINE
			item.edge.Thickness = on and 5 or 3
			if on then
				item.action.set("✔ LA LLEVAS", Ui.Colors.dark)
			elseif owned[cfg.id] then
				item.action.set("LLEVAR", Ui.Colors.blue)
			elseif cfg.rebirths > rebirths then
				item.action.set("🔒 " .. cfg.rebirths .. " REBIRTHS", Ui.Colors.grey)
			else
				item.action.set(Ui.short(cfg.price) .. " $", money >= cfg.price and Ui.Colors.green or Ui.Colors.red)
			end
		end
	end
end

------------------------------------------------------------------

function window.onOpen()
	showTab(current)
end

local function refreshBadge()
	local total = 0
	for _, count in pairs(readJson("Huevos")) do
		total += count
	end
	badge.Visible = total > 0
	badgeText.Text = total > 99 and "99+" or tostring(total)
end
refreshBadge()

local USED = { Huevos = true, Mascotas = true, BonusMascotas = true, MascotasVistas = true, OwnedTools = true, MazoPuesto = true, Pesas = true, PesaPuesta = true, Money = true, Rebirths = true }
local pending = false
player.AttributeChanged:Connect(function(name)
	if name == "Huevos" then
		refreshBadge()
	end
	if USED[name] and window.gui.Enabled and not pending and (name ~= "Money" or current == "pesas") then
		pending = true -- varios cambios a la vez, un solo repaso
		task.defer(function()
			pending = false
			refresh()
		end)
	end
end)
