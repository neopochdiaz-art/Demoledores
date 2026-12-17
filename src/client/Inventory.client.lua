--[[
	Inventory (cliente): la ventana del INVENTARIO, con cinco pestañas:
	- HUEVOS: los que has comprado. Ves lo que puede salir y los abres (x1, x3, x8 o AUTO).
	- MASCOTAS: ponértelas, fusionarlas (5 iguales = una dorada o arcoíris) y borrarlas.
	- COLECCIÓN: las que te han salido de cada huevo. Completar uno da dinero para siempre.
	- MAZOS: los tuyos, y cuál llevas.
	- PESAS: comprar mejores (entrenas más rápido) y elegir cuál llevas.
	Los datos llegan en atributos del jugador (Main.server y PetService).
]]

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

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
-- Ventana y pestañas (el botón INVENTARIO está en Hud.client.lua)
------------------------------------------------------------------

local window = Ui.window({
	id = "inventario",
	gui = "DemoledoresInventario",
	size = Vector2.new(880, 560),
	title = "INVENTARIO",
	icon = "mochila",
	color = Ui.Colors.orange,
})
local multiplier = Ui.pill(window.header, "moneda", { Size = UDim2.fromOffset(150, 34), Position = UDim2.new(1, -210, 0, 13) })

local tabs = {} -- tabs[nombre] = { page, button, refresh }
local current = "huevos"
local TABS = {
	{ "huevos", "HUEVOS", Ui.Colors.pink },
	{ "mascotas", "MASCOTAS", Ui.Colors.purple },
	{ "coleccion", "COLECCIÓN", Ui.Colors.yellow },
	{ "mazos", "MAZOS", Ui.Colors.blue },
	{ "pesas", "PESAS", Ui.Colors.green },
}
local function refresh()
	local total = 1 + (player:GetAttribute("BonusMascotas") or 0) + (player:GetAttribute("BonusColeccion") or 0)
	multiplier.Text = "x" .. (string.format("%.2f", total):gsub("0$", ""))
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
		button = Ui.button(window.body, tab[2], tab[3], { Size = UDim2.new(1 / #TABS, -10, 0, 46), Position = UDim2.new((i - 1) / #TABS, 5, 0, 8) }, function()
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
		corner = Ui.text(back, "", { Size = UDim2.fromOffset(60, 24), Position = UDim2.new(1, -66, 0, 5), Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3 }),
	}
	card.Parent = parent
	return item
end
local function mark(item, on: boolean, color: Color3)
	item.edge.Color = on and color or Ui.OUTLINE
	item.edge.Thickness = on and 5 or 3
end
local NORMAL, SPECIAL = Color3.fromRGB(96, 150, 235), Color3.fromRGB(140, 84, 220)

------------------------------------------------------------------
-- Huevos: abrir x1, x3, x8 (con el pase) o sin parar
------------------------------------------------------------------

local selectedEgg = nil
do
	local page = tabs.huevos.page
	local list = Ui.grid(page, Vector2.new(113, 134), 9, { Size = UDim2.new(1, -340, 1, -56) })
	local panel = EggPanel.new(page, { Size = UDim2.new(0, 366, 1.11, 0), Position = UDim2.new(1, -330, 0, 0) })
	-- Esta ficha es más baja que la de la tienda: todo un poco más junto
	Ui.new("UIScale", panel.frame, { Scale = 0.9 })
	local empty = Ui.text(page, "Aún no tienes huevos.\n¡Ve a la Tienda de huevos y habla con Lola!", { Size = UDim2.new(0.8, 0, 0, 70), Position = UDim2.new(0.1, 0, 0.2, 0) })
	local travel = Ui.button(page, "IR A LA TIENDA", Ui.Colors.pink, { Size = UDim2.fromOffset(280, 60), Position = UDim2.new(0.5, -140, 0.44, 0) }, function()
		window.close()
		Remotes:WaitForChild("Teleport"):FireServer("pets")
	end)
	local cards = {} -- cards[egg]

	-- Abre huevos. auto = seguir hasta que se acaben, se llene o pulses PARAR
	local opening = false
	local function open(count: number, auto: boolean?)
		if not selectedEgg or opening then
			return
		end
		opening = true
		local egg = selectedEgg
		repeat
			local called, ok, results = pcall(Remotes.HatchEgg.InvokeServer, Remotes.HatchEgg, egg.id, count)
			local again = called and ok and Hatch.play(egg, results, auto)
		until not again
		Hatch.hide()
		opening = false
		window.open() -- vuelve al inventario para seguir abriendo
	end
	local function bestCount(): number
		return Config.HasPass(player, "Huevos") and Pets.OpenWithPass or Pets.OpenAtOnce
	end

	-- El botón x8 solo sale si el pase existe o ya lo tienes
	local pass = nil
	for _, entry in ipairs(Config.GamePasses) do
		pass = entry.key == "Huevos" and entry or pass
	end
	local withPass = pass.id ~= 0 or Config.HasPass(player, "Huevos")
	local openButtons = {}
	local choices = withPass and { 1, Pets.OpenAtOnce, Pets.OpenWithPass } or { 1, Pets.OpenAtOnce }
	local wide = 346 / (#choices + 1)
	for i, count in ipairs(choices) do
		openButtons[count] = Ui.button(panel.frame, i == 1 and "ABRIR" or "x" .. count, Ui.Colors.green, { Size = UDim2.new(0, wide - 8, 0, 48), Position = UDim2.new(0, 14 + (i - 1) * wide, 1, -54) }, function()
			if count == Pets.OpenWithPass and not Config.HasPass(player, "Huevos") then
				MarketplaceService:PromptGamePassPurchase(player, pass.id)
			else
				open(count)
			end
		end)
	end
	Ui.button(panel.frame, "AUTO", Ui.Colors.blue, { Size = UDim2.new(0, wide - 8, 0, 48), Position = UDim2.new(0, 14 + #choices * wide, 1, -54) }, function()
		open(bestCount(), true)
	end)

	-- Borrar solas las rarezas que elijas
	local strip = Ui.panel(page, Color3.fromRGB(48, 54, 116), 12, { Size = UDim2.new(1, -346, 0, 46), Position = UDim2.new(0, 3, 1, -48) })
	Ui.outline(strip, 3)
	Ui.icon(strip, "papelera", { Size = UDim2.fromOffset(38, 38), Position = UDim2.fromOffset(6, 4) }, true)
	Ui.text(strip, "Borrar\nsolas", { Size = UDim2.fromOffset(54, 36), Position = UDim2.fromOffset(44, 5) })
	local toggles = {}
	local WIDTHS, x = { 0.2, 0.18, 0.2, 0.42 }, 0 -- LEGENDARIO es largo: más sitio
	for i, rarity in ipairs(Pets.AutoDelete) do
		local w = WIDTHS[i]
		toggles[rarity] = Ui.button(strip, Pets.Rarities[rarity].name, Ui.Colors.dark, { Size = UDim2.new(w, -104 * w - 6, 0, 34), Position = UDim2.new(x, 104 * (1 - x), 0, 6) }, function()
			Remotes:WaitForChild("AutoDeletePets"):InvokeServer(rarity, not readSet("AutoBorrar")[rarity])
		end)
		x += w
	end

	tabs.huevos.refresh = function()
		local owned = readJson("Huevos")
		local first = nil
		for _, egg in ipairs(Pets.Eggs) do
			local count = owned[egg.id] or 0
			local item = cards[egg]
			if count > 0 and not item then
				item = newCard(list, egg.rebirths > 0 and SPECIAL or NORMAL, egg.index, 92)
				item.name.Text = egg.name
				item.info.Text = ""
				item.name.Size = UDim2.new(1, -10, 0, 22)
				PetModels.Photo(item.photo, PetModels.BuildEgg(egg))
				item.card.Activated:Connect(function()
					selectedEgg = egg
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
		if not selectedEgg or not owned[selectedEgg.id] then
			selectedEgg = first
		end
		for egg, item in pairs(cards) do
			mark(item, egg == selectedEgg, Ui.Colors.yellow)
		end
		empty.Visible = selectedEgg == nil
		travel.button.Visible = selectedEgg == nil
		panel.frame.Visible = selectedEgg ~= nil
		local auto = readSet("AutoBorrar")
		for rarity, item in pairs(toggles) do
			item.set((auto[rarity] and "✔ " or "") .. Pets.Rarities[rarity].name, auto[rarity] and Ui.Colors.red or Ui.Colors.dark)
		end
		if selectedEgg then
			local count = owned[selectedEgg.id]
			local luck = Pets.PlayerLuck(player)
			panel.show(selectedEgg, luck > 1 and "Tienes " .. count .. "  ·  SUERTE x" .. luck or "Tienes " .. count)
			for size, item in pairs(openButtons) do
				item.set(nil, size > 1 and (count < size and Ui.Colors.grey or Ui.Colors.orange) or Ui.Colors.green)
			end
		end
	end
end

------------------------------------------------------------------
-- Mascotas: las iguales van juntas en una tarjeta
------------------------------------------------------------------

-- Fondo de la tarjeta: dorado, arcoíris o el color de la rareza
local function petColors(cfg, v: number): ColorSequence
	if v == 1 then
		return ColorSequence.new(Color3.fromRGB(255, 226, 110), Color3.fromRGB(220, 130, 20))
	elseif v == 2 then
		local keys = {}
		for k = 0, 5 do
			keys[k + 1] = ColorSequenceKeypoint.new(k / 5, Color3.fromHSV(k / 6, 0.65, 1))
		end
		return ColorSequence.new(keys)
	end
	local color = Pets.Rarities[cfg.rarity].color:Lerp(Color3.fromRGB(60, 60, 110), 0.35)
	return ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.12), color:Lerp(Color3.new(), 0.18))
end
local function percent(bonus: number): string
	return "+" .. math.floor(bonus * 100 + 0.5) .. " %"
end

do
	local page = tabs.mascotas.page
	local worn = Ui.pill(page, "mascota", { Size = UDim2.fromOffset(120, 36), Position = UDim2.fromOffset(12, 5) })
	local slotButton = Ui.button(page, "", Ui.Colors.blue, { Size = UDim2.fromOffset(170, 42), Position = UDim2.fromOffset(142, 2) }, function()
		Remotes:WaitForChild("BuyPetSlot"):InvokeServer()
	end)
	local stored = Ui.pill(page, "mochila", { Size = UDim2.fromOffset(128, 36), Position = UDim2.fromOffset(334, 5) })
	Ui.button(page, "PONER LAS MEJORES", Ui.Colors.green, { Size = UDim2.fromOffset(176, 42), Position = UDim2.new(1, -368, 0, 2) }, function()
		Remotes:WaitForChild("EquipBestPets"):InvokeServer()
	end)
	Ui.button(page, "FUSIONAR TODO", Ui.Colors.yellow, { Size = UDim2.fromOffset(180, 42), Position = UDim2.new(1, -183, 0, 2) }, function()
		local _, made = Remotes:WaitForChild("FusePets"):InvokeServer()
		if made == 0 then
			Ui.sound(Config.Sounds.Hit, 0.5, 0.6)
		end
	end)
	local list = Ui.grid(page, Vector2.new(122, 146), 9, { Size = UDim2.new(1, -280, 1, -52), Position = UDim2.fromOffset(0, 52) })
	local empty = Ui.text(page, "Aún no tienes mascotas. ¡Abre un huevo!", { Size = UDim2.new(0.8, 0, 0, 40), Position = UDim2.new(0.1, 0, 0.4, 0) })

	-- Ficha de la elegida
	local detail = Ui.panel(page, Color3.fromRGB(88, 98, 184), 14, { Size = UDim2.new(0, 268, 1, -54), Position = UDim2.new(1, -270, 0, 52) })
	Ui.outline(detail, 3)
	local big = Ui.new("ViewportFrame", detail, { Size = UDim2.new(1, -20, 0, 132), Position = UDim2.fromOffset(10, 6), BackgroundTransparency = 1 })
	local name = Ui.text(detail, "", { Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 140), Font = Ui.TITLE })
	local info = Ui.text(detail, "", { Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 168) })
	local bonusText = Ui.text(detail, "", { Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 190), Font = Ui.TITLE, TextColor3 = Color3.fromRGB(150, 255, 130) })
	local fuseBar = Ui.bar(detail, Ui.Colors.yellow, { Size = UDim2.new(1, -28, 0, 22), Position = UDim2.fromOffset(14, 228) })

	local cards = {} -- cards[clave] = tarjeta; clave = id de la mascota y variante
	local groups = {} -- groups[clave] = { cfg, v, uids, on = { uids puestas }, bonus }
	local selected, shown = nil, nil
	local armed = 0 -- la papelera pide confirmación: hasta cuándo vale
	local model = nil

	local equipButton = Ui.button(detail, "PONER", Ui.Colors.green, { Size = UDim2.new(1, -84, 0, 46), Position = UDim2.new(0, 10, 1, -54) }, function()
		local group = groups[selected]
		if group then
			local off = nil
			for _, uid in ipairs(group.uids) do
				off = off or not table.find(group.on, uid) and uid
			end
			local full = #(readJson("Mascotas").equipped or {}) >= (player:GetAttribute("HuecosMascotas") or Pets.BaseSlots)
			-- Si caben más y te queda alguna sin poner, la pone; si no, quita una
			Remotes:WaitForChild("TogglePet"):InvokeServer(off and not (full and #group.on > 0) and off or group.on[1] or off)
		end
	end)
	local trashButton
	trashButton = Ui.button(detail, "", Ui.Colors.red, { Size = UDim2.fromOffset(56, 46), Position = UDim2.new(1, -66, 1, -54) }, function()
		local group = groups[selected]
		if not group then
			return
		elseif os.clock() < armed then
			armed = 0
			Remotes:WaitForChild("DeletePet"):InvokeServer(group.uids[#group.uids])
		else
			armed = os.clock() + 2.5
			trashButton.set("¿BORRAR?")
			task.delay(2.6, function()
				if os.clock() > armed then
					trashButton.set("")
				end
			end)
		end
	end)
	Ui.icon(trashButton.face, "papelera", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(34, 34), ZIndex = 1 }, true)
	trashButton.label.ZIndex = 3
	local fuseButton = Ui.button(detail, "FUSIONAR", Ui.Colors.yellow, { Size = UDim2.new(1, -20, 0, 42), Position = UDim2.new(0, 10, 1, -102) }, function()
		local group = groups[selected]
		if group then
			Remotes:WaitForChild("FusePets"):InvokeServer(group.cfg.id, group.v)
		end
	end)

	local run = 0 -- si cambia mientras se hacen tarjetas, la vuelta vieja para
	tabs.mascotas.refresh = function()
		run += 1
		local myRun = run
		local data = readJson("Mascotas")
		local pets, equipped = data.list or {}, data.equipped or {}
		local slots = player:GetAttribute("HuecosMascotas") or Pets.BaseSlots
		worn.Text = #equipped .. "/" .. slots
		stored.Text = #pets .. "/" .. Pets.MaxInventory
		local upgrade = Pets.SlotUpgrades[(player:GetAttribute("HuecosComprados") or 0) + 1]
		slotButton.button.Visible = upgrade ~= nil
		if upgrade then
			local locked = upgrade.rebirths > (player:GetAttribute("Rebirths") or 0)
			slotButton.set(locked and "+1 HUECO · 🔒 REBIRTH" or "+1 HUECO · " .. Ui.short(upgrade.price) .. " $", locked and Ui.Colors.grey or (player:GetAttribute("Money") or 0) >= upgrade.price and Ui.Colors.blue or Ui.Colors.red)
		end
		empty.Visible = #pets == 0
		detail.Visible = #pets > 0

		table.clear(groups)
		local order = {}
		for _, pet in ipairs(pets) do
			local cfg = Pets.Get(pet.id)
			if cfg then
				local key = pet.id .. "_" .. (pet.v or 0)
				local group = groups[key]
				if not group then
					group = { key = key, cfg = cfg, v = pet.v or 0, uids = {}, on = {}, bonus = Pets.PetBonus(pet.id, pet.v) }
					groups[key] = group
					table.insert(order, group)
				end
				table.insert(group.uids, pet.uid)
				if table.find(equipped, pet.uid) then
					table.insert(group.on, pet.uid)
				end
			end
		end
		table.sort(order, function(a, b)
			if (#a.on > 0) ~= (#b.on > 0) then
				return #a.on > 0
			end
			return a.bonus > b.bonus or a.bonus == b.bonus and a.key < b.key
		end)
		if not groups[selected] then
			selected = order[1] and order[1].key
		end
		for key, item in pairs(cards) do
			if not groups[key] then
				item.card:Destroy()
				cards[key] = nil
			end
		end

		local group = groups[selected]
		if group then
			local cfg, v = group.cfg, group.v
			local rarity = Pets.Rarities[cfg.rarity]
			if shown ~= selected then
				shown = selected
				model = PetModels.Photo(big, PetModels.BuildPet(cfg, v))
			end
			name.Text = Pets.FullName(cfg.id, v)
			info.Text = rarity.name .. "  ·  x" .. #group.uids
			info.TextColor3 = rarity.color
			bonusText.Text = percent(group.bonus) .. " 💰"
			local nextVariant = Pets.Variants[v + 1]
			fuseBar.frame.Visible = nextVariant ~= nil
			fuseButton.button.Visible = nextVariant ~= nil
			if nextVariant then
				local ready = #group.uids >= Pets.FuseCount
				fuseBar.set(#group.uids / Pets.FuseCount, math.min(#group.uids, Pets.FuseCount) .. "/" .. Pets.FuseCount .. "  →  " .. nextVariant.name)
				fuseButton.set(nil, ready and Ui.Colors.yellow or Ui.Colors.grey)
			end
			local remove = #group.on > 0 and (#group.on == #group.uids or #equipped >= slots)
			equipButton.set(remove and "QUITAR" or "PONER", remove and Ui.Colors.orange or Ui.Colors.green)
		end

		task.spawn(function()
			local made = 0
			for i, entry in ipairs(order) do
				if run ~= myRun then
					return
				end
				local item = cards[entry.key]
				if not item then
					item = newCard(list, NORMAL, 0, 90)
					item.gradient.Color = petColors(entry.cfg, entry.v)
					item.name.Text = entry.cfg.name
					item.worn = Ui.text(item.back, "", { Size = UDim2.fromOffset(60, 20), Position = UDim2.fromOffset(6, 6), Font = Ui.TITLE, TextColor3 = Color3.fromRGB(150, 255, 130), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3 })
					PetModels.Photo(item.photo, PetModels.BuildPet(entry.cfg, entry.v))
					item.card.Activated:Connect(function()
						armed = 0
						trashButton.set("")
						selected = entry.key
						refresh()
					end)
					cards[entry.key] = item
					made += 1
				end
				item.card.LayoutOrder = i
				item.info.Text = percent(entry.bonus)
				item.corner.Text = #entry.uids > 1 and "x" .. #entry.uids or ""
				item.worn.Text = #entry.on > 0 and "✔" .. (#entry.on > 1 and " " .. #entry.on or "") or ""
				mark(item, entry.key == selected or #entry.on > 0, entry.key == selected and Ui.Colors.yellow or Ui.Colors.green)
				if made >= 6 then -- unas pocas por fotograma: que no se note el tirón
					made = 0
					task.wait()
				end
			end
		end)
	end
	RunService.RenderStepped:Connect(function()
		if model and window.gui.Enabled and page.Visible then
			local t = os.clock()
			model:PivotTo(CFrame.new(0, math.abs(math.sin(t * 3)) * 0.12, 0) * CFrame.Angles(0, math.rad(-24) + math.sin(t * 1.4) * 0.5, 0))
		end
	end)
end

------------------------------------------------------------------
-- Colección: las mascotas de cada huevo que te han salido alguna vez
------------------------------------------------------------------

do
	local page = tabs.coleccion.page
	local progress = Ui.bar(page, Ui.Colors.yellow, { Size = UDim2.new(1, -352, 0, 28), Position = UDim2.fromOffset(8, 4) })
	local reward = Ui.text(page, "", { Size = UDim2.new(1, -352, 0, 20), Position = UDim2.fromOffset(8, 38), TextColor3 = Color3.fromRGB(160, 255, 140) })
	local list = Ui.grid(page, Vector2.new(116, 128), 9, { Size = UDim2.new(1, -340, 1, -64), Position = UDim2.fromOffset(0, 64) })
	local panel = EggPanel.new(page, { Size = UDim2.new(0, 366, 1.11, 0), Position = UDim2.new(1, -330, 0, 0) })
	Ui.new("UIScale", panel.frame, { Scale = 0.9 })
	local cards = {}
	local selected = Pets.Eggs[1]
	local built = false

	local function countOf(egg, found): number
		local count = 0
		for i = 1, 5 do
			count += found[egg.pets[i][1]] and 1 or 0
		end
		return count
	end
	tabs.coleccion.refresh = function()
		local found = readSet("MascotasVistas")
		local total, completed = 0, 0
		for _ in pairs(found) do
			total += 1
		end
		if not built then
			built = true
			task.spawn(function()
				for i, egg in ipairs(Pets.Eggs) do
					local item = newCard(list, egg.rebirths > 0 and SPECIAL or NORMAL, i, 84)
					item.name.Text = egg.name
					item.card.Activated:Connect(function()
						selected = egg
						refresh()
					end)
					PetModels.Photo(item.photo, PetModels.BuildEgg(egg))
					cards[egg] = item
					if i % 4 == 0 then
						refresh()
						task.wait()
					end
				end
			end)
		end
		for _, egg in ipairs(Pets.Eggs) do
			local count, item = countOf(egg, found), cards[egg]
			completed += count == 5 and 1 or 0
			if item then
				item.info.Text = count == 5 and "¡COMPLETO!" or count .. "/5"
				item.info.TextColor3 = count == 5 and Color3.fromRGB(150, 255, 130) or Color3.new(1, 1, 1)
				mark(item, egg == selected, Ui.Colors.yellow)
			end
		end
		progress.set(total / #Pets.List, total .. " / " .. #Pets.List)
		reward.Text = "Huevos completados: " .. completed .. "  ·  " .. percent(completed * Pets.IndexBonus) .. " 💰 para siempre"
		local count = countOf(selected, found)
		panel.show(selected, count == 5 and "¡COMPLETO!  " .. percent(Pets.IndexBonus) .. " 💰" or count .. "/5  →  " .. percent(Pets.IndexBonus) .. " 💰 para siempre")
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

local USED = { Huevos = true, Mascotas = true, BonusMascotas = true, MascotasVistas = true, AutoBorrar = true, HuecosMascotas = true, SuerteHasta = true, OwnedTools = true, MazoPuesto = true, Pesas = true, PesaPuesta = true, Money = true, Rebirths = true }
local pending = false
player.AttributeChanged:Connect(function(name)
	if USED[name] and window.gui.Enabled and not pending and (name ~= "Money" or current == "pesas" or current == "mascotas") then
		pending = true -- varios cambios a la vez, un solo repaso
		task.defer(function()
			pending = false
			refresh()
		end)
	end
end)

-- La abren el botón INVENTARIO (valor "") y la tienda de huevos (id del huevo elegido)
player:GetAttributeChangedSignal("AbrirInventario"):Connect(function()
	local id = player:GetAttribute("AbrirInventario")
	if not id then
		return
	end
	player:SetAttribute("AbrirInventario", nil)
	if id == "pesas" then -- Bruno, en el gimnasio
		current = "pesas"
	elseif id ~= "" then
		current = "huevos"
		selectedEgg = Pets.GetEgg(id) or selectedEgg
	elseif window.gui.Enabled then
		window.close()
		return
	end
	window.open()
end)