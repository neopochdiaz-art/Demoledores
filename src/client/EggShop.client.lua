--[[
	EggShop (cliente): el catálogo de la Tienda de huevos. Se abre al hablar con Lola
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
	near = { Pets.ShopPosition, 40 },
})
local money = Ui.pill(window.header, "moneda", { Size = UDim2.fromOffset(190, 34), Position = UDim2.new(1, -250, 0, 13) })
local list = Ui.grid(window.body, Vector2.new(116, 138), 9, { Size = UDim2.new(1, -350, 1, -74), Position = UDim2.fromOffset(6, 6) })
local panel = EggPanel.new(window.body, { Size = UDim2.new(0, 330, 1, -16), Position = UDim2.new(1, -338, 0, 8) })

local selected = nil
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
	-- Empieza en el huevo más caro que puedes comprar
	local cash, rebirths = player:GetAttribute("Money") or 0, player:GetAttribute("Rebirths") or 0
	selected = Pets.Eggs[1]
	for _, egg in ipairs(Pets.Eggs) do
		if egg.price <= cash and egg.rebirths <= rebirths then
			selected = egg
		end
	end
	refresh()
	task.spawn(function()
		build()
		task.wait()
		list.CanvasPosition = Vector2.new(0, math.max(0, math.floor((selected.index - 1) / 4) - 1) * 147)
	end)
end

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt:GetAttribute("OpenEggs") then
		window.open()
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
