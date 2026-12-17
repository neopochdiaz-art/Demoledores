--[[
	PetService: los HUEVOS y las MASCOTAS (la lista y los números están en Shared.Pets).

	- Construye la Tienda de huevos (Pets.ShopPosition), con Lola en el mostrador.
	- Vende huevos (van al inventario), los abre, y equipa o borra mascotas. Todo lo
	  decide el servidor.
	- Las mascotas equipadas suman dinero: se lo dice a DataService con SetPetBonus.
	- El cliente lee los atributos "Mascotas" (JSON: lista y equipadas), "Huevos" (JSON:
	  unidades de cada uno) y "MascotasVistas" (ids que ya le han salido, con comas).
]]

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pets = require(ReplicatedStorage.Shared.Pets)
local PetModels = require(ReplicatedStorage.Shared.PetModels)
local DataService = require(script.Parent.DataService)
local ShopService = require(script.Parent.ShopService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PetService = {}

local busy = {} -- busy[player] = true mientras abre un huevo (sin dobles clics)

-- Lista y equipadas del perfil (se crean si es un perfil viejo)
local function petsOf(profile)
	profile.pets = profile.pets or {}
	profile.petsEquipped = profile.petsEquipped or {}
	return profile.pets, profile.petsEquipped
end

local function equippedIds(profile): { string }
	local list, equipped = petsOf(profile)
	local ids = {}
	for _, uid in ipairs(equipped) do
		for _, pet in ipairs(list) do
			if pet.uid == uid then
				table.insert(ids, pet.id)
			end
		end
	end
	return ids
end

-- Manda al cliente su lista y recalcula el bonus de dinero
function PetService.Sync(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local list, equipped = petsOf(profile)
	DataService.SetPetBonus(player, Pets.Bonus(equippedIds(profile)))
	player:SetAttribute("Mascotas", HttpService:JSONEncode({ list = list, equipped = equipped }))
	player:SetAttribute("BonusMascotas", Pets.Bonus(equippedIds(profile)))
	player:SetAttribute("Huevos", HttpService:JSONEncode(profile.eggs))
	local found = {}
	for id in pairs(profile.petsFound) do
		table.insert(found, id)
	end
	player:SetAttribute("MascotasVistas", table.concat(found, ","))
end

local function nearShop(player: Player): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - Pets.ShopPosition).Magnitude < 40
end

-- Compra huevos en la tienda: van al inventario. Devuelve: éxito, mensaje
function PetService.BuyEggs(player: Player, eggId, count): (boolean, string)
	local profile = DataService.Get(player)
	local egg = type(eggId) == "string" and Pets.GetEgg(eggId)
	if not profile or not egg or not table.find(Pets.Bundles, count) then
		return false, "Huevo no encontrado"
	end
	if egg.rebirths > profile.rebirths then
		return false, "🔒 Necesitas " .. egg.rebirths .. " rebirths para este huevo"
	end
	if not nearShop(player) then
		return false, "Ve a la Tienda de huevos para comprar"
	end
	local have = profile.eggs[egg.id] or 0
	if have + count > Pets.MaxEggs then
		return false, "🎒 Solo puedes guardar " .. Pets.MaxEggs .. " de cada huevo"
	end
	local total = egg.price * count
	if not DataService.SpendMoney(player, total) then
		return false, "Te faltan " .. Config.FormatMoney(total - profile.money) .. " $"
	end
	profile.eggs[egg.id] = have + count
	DataService.MarkChanged(player)
	PetService.Sync(player)
	return true, "🥚 +" .. count .. " " .. egg.name .. ". ¡Ábrelo en tu inventario!"
end

-- Abre huevos del inventario (1 o Pets.OpenAtOnce).
-- Devuelve: éxito, lista de ids de las mascotas o mensaje de error
function PetService.Hatch(player: Player, eggId, count): (boolean, any)
	local profile = DataService.Get(player)
	local egg = type(eggId) == "string" and Pets.GetEgg(eggId)
	if not profile or not egg or (count ~= 1 and count ~= Pets.OpenAtOnce) then
		return false, "Huevo no encontrado"
	end
	local have = profile.eggs[egg.id] or 0
	if have < count then
		return false, "No tienes tantos huevos de estos"
	end
	local list, equipped = petsOf(profile)
	if #list + count > Pets.MaxInventory then
		return false, "🎒 Tienes demasiadas mascotas: borra alguna"
	end
	profile.eggs[egg.id] = have > count and have - count or nil
	local ids = {}
	for _ = 1, count do
		local pet = Pets.Roll(egg)
		profile.petUid = (profile.petUid or 0) + 1
		table.insert(list, { uid = profile.petUid, id = pet.id })
		table.insert(ids, pet.id)
		profile.petsFound[pet.id] = true
		-- Si tiene hueco, se la pone sola: así se nota el premio enseguida
		if #equipped < Pets.MaxEquipped then
			table.insert(equipped, profile.petUid)
		end
	end
	DataService.MarkChanged(player)
	PetService.Sync(player)
	return true, ids
end
-- Equipa o quita una mascota (uid). Con las equipadas llenas, no deja.
function PetService.Toggle(player: Player, uid): (boolean, string?)
	local profile = DataService.Get(player)
	if not profile or type(uid) ~= "number" then
		return false
	end
	local list, equipped = petsOf(profile)
	local found = false
	for _, pet in ipairs(list) do
		found = found or pet.uid == uid
	end
	if not found then
		return false
	end
	local index = table.find(equipped, uid)
	if index then
		table.remove(equipped, index)
	elseif #equipped >= Pets.MaxEquipped then
		return false, "Solo puedes llevar " .. Pets.MaxEquipped .. " mascotas"
	else
		table.insert(equipped, uid)
	end
	DataService.MarkChanged(player)
	PetService.Sync(player)
	return true
end

-- Borra una mascota (para hacer sitio). No se puede deshacer: la ventana pregunta antes.
function PetService.Delete(player: Player, uid): boolean
	local profile = DataService.Get(player)
	if not profile or type(uid) ~= "number" then
		return false
	end
	local list, equipped = petsOf(profile)
	for i, pet in ipairs(list) do
		if pet.uid == uid then
			table.remove(list, i)
			local index = table.find(equipped, uid)
			if index then
				table.remove(equipped, index)
			end
			DataService.MarkChanged(player)
			PetService.Sync(player)
			return true
		end
	end
	return false
end

-- La Tienda de huevos: un edificio con un huevo gigante en el tejado, diez huevos de
-- muestra y Lola en el mostrador. Al hablar con ella se abre el catálogo (EggShop.client.lua)
local PINK, CREAM, NAVY = Color3.fromRGB(238, 96, 150), Color3.fromRGB(255, 244, 225), Color3.fromRGB(46, 40, 72)

local function buildShop()
	local model = Instance.new("Model")
	model.Name = "TiendaHuevos"
	local c = Pets.ShopPosition
	local W, H, D = Pets.ShopSize.X, Pets.ShopSize.Y, Pets.ShopSize.Z
	local door = 12 -- hueco de la entrada (ancho) y su altura
	local doorTop = 10
	local front = D / 2

	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, props)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = Enum.Material.SmoothPlastic
		p.Size = size
		p.CFrame = CFrame.new(c) * cf
		p.Color = color
		for k, v in pairs(props or {}) do
			p[k] = v
		end
		p.Parent = model
		return p
	end
	local function write(target: Part, face: Enum.NormalId, lines)
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		gui.Parent = target
		for _, line in ipairs(lines) do
			local l = Instance.new("TextLabel")
			l.BackgroundTransparency = 1
			l.Position = UDim2.fromScale(0.04, line[2])
			l.Size = UDim2.fromScale(0.92, line[3])
			l.Font = Enum.Font.LuckiestGuy
			l.TextScaled = true
			l.TextColor3 = line[4] or Color3.new(1, 1, 1)
			l.TextStrokeTransparency = 0.5
			l.Text = line[1]
			l.Parent = gui
		end
	end
	local up = CFrame.Angles(0, 0, math.rad(90)) -- cilindro de pie
	local CYLINDER = { Shape = Enum.PartType.Cylinder }

	-- Edificio
	part("Suelo", Vector3.new(W, 1, D), CFrame.new(0, 0.5, 0), Color3.fromRGB(214, 196, 232))
	for i = 0, 3 do -- franjas del suelo
		part("Franja", Vector3.new(W - 1, 0.06, 4), CFrame.new(0, 1.02, -D / 2 + 5 + i * 8), Color3.fromRGB(244, 234, 250), { CastShadow = false })
	end
	part("Pared", Vector3.new(W, H, 1), CFrame.new(0, H / 2, -D / 2), CREAM, { Material = Enum.Material.Plaster })
	local wing = (W - door) / 2
	for _, side in ipairs({ -1, 1 }) do
		part("Pared", Vector3.new(1, H, D), CFrame.new(side * W / 2, H / 2, 0), CREAM, { Material = Enum.Material.Plaster })
		local x = side * (W / 2 - wing / 2)
		part("Fachada", Vector3.new(wing, H, 1), CFrame.new(x, H / 2, front), PINK)
		part("Marco", Vector3.new(wing - 3, 6.6, 0.5), CFrame.new(x, 6, front + 0.5), CREAM)
		part("Escaparate", Vector3.new(wing - 3.8, 5.8, 0.6), CFrame.new(x, 6, front + 0.52), Color3.fromRGB(130, 200, 225), { Material = Enum.Material.Glass, Reflectance = 0.15 })
		part("Jamba", Vector3.new(0.8, doorTop, 1.6), CFrame.new(side * door / 2, doorTop / 2, front), CREAM)
		part("Esquina", Vector3.new(1.4, H, 1.6), CFrame.new(side * (W / 2 - 0.2), H / 2, front), CREAM)
	end
	part("Dintel", Vector3.new(door, H - doorTop, 1), CFrame.new(0, (H + doorTop) / 2, front), PINK)
	part("Techo", Vector3.new(W + 2, 1, D + 2), CFrame.new(0, H + 0.5, 0), NAVY)
	part("Cielo", Vector3.new(W - 1, 0.2, D - 1), CFrame.new(0, H - 0.1, 0), Color3.fromRGB(250, 214, 232), { CastShadow = false })
	part("Cornisa", Vector3.new(W + 2.4, 0.8, 1.8), CFrame.new(0, H - 0.2, front + 0.3), CREAM)
	-- Toldo redondeado de rayas
	for i = 0, 7 do
		local w = (door + 2) / 8
		local color = i % 2 == 0 and PINK or CREAM
		part("Toldo", Vector3.new(w, 0.25, 4), CFrame.new(-(door + 2) / 2 + (i + 0.5) * w, doorTop + 0.2, front + 2.2) * CFrame.Angles(math.rad(22), 0, 0), color)
		part("Faldon", Vector3.new(0.3, w, w), CFrame.new(-(door + 2) / 2 + (i + 0.5) * w, doorTop - 0.6, front + 4.05) * CFrame.Angles(0, math.rad(90), 0), color, CYLINDER)
	end
	local sign = part("Letrero", Vector3.new(22, 4.4, 0.8), CFrame.new(0, H - 2.9, front + 0.9), NAVY)
	part("MarcoLetrero", Vector3.new(22.7, 5.1, 0.6), CFrame.new(0, H - 2.9, front + 0.8), Color3.fromRGB(255, 205, 70))
	write(sign, Enum.NormalId.Back, { { "🥚 TIENDA DE HUEVOS", 0.06, 0.6, Color3.fromRGB(255, 215, 80) }, { "¡40 huevos y 200 mascotas!", 0.68, 0.24 } })

	-- Huevo gigante en el tejado: se ve desde toda la plaza
	part("Nido", Vector3.new(2, 11, 11), CFrame.new(0, H + 1.8, 4) * up, Color3.fromRGB(190, 140, 80), { Shape = Enum.PartType.Cylinder, Material = Enum.Material.WoodPlanks })
	local giant = PetModels.BuildEgg(Pets.Eggs[17])
	PetModels.Scale(giant, 3.4)
	giant:PivotTo(CFrame.new(c + Vector3.new(0, H + 8.4, 4)))
	giant.Parent = model

	-- Diez huevos de muestra, girando, en dos filas a los lados
	for i = 0, 9 do
		local egg = Pets.Eggs[i * 4 + 2]
		local side = i % 2 == 0 and -1 or 1
		local at = CFrame.new(side * (W / 2 - 4), 1, front - 6 - math.floor(i / 2) * 5.4)
		part("Pedestal", Vector3.new(1.8, 3.5, 3.5), at * CFrame.new(0, 0.9, 0) * up, NAVY, CYLINDER)
		part("Aro", Vector3.new(0.3, 3.9, 3.9), at * CFrame.new(0, 1.9, 0) * up, egg.rebirths > 0 and Color3.fromRGB(175, 110, 255) or egg.color, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon })
		part("Tapa", Vector3.new(0.3, 3.5, 3.5), at * CFrame.new(0, 2.02, 0) * up, CREAM, CYLINDER) -- del aro solo se ve el borde
		local display = PetModels.BuildEgg(egg)
		PetModels.Scale(display, 0.82)
		display:PivotTo(CFrame.new(c) * at * CFrame.new(0, 4.1, 0))
		display.Parent = model
		CollectionService:AddTag(display, "ShopSpin")
	end

	-- Luces
	for _, z in ipairs({ -8, 8 }) do
		local lamp = part("Lampara", Vector3.new(0.4, 5, 5), CFrame.new(0, H - 0.3, z) * up, Color3.fromRGB(235, 215, 190), { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon })
		local light = Instance.new("PointLight")
		light.Range = 28
		light.Brightness = 0.7
		light.Color = Color3.fromRGB(255, 235, 215)
		light.Parent = lamp
	end

	-- Mostrador y letrero de la pared
	local counter = part("Mostrador", Vector3.new(11, 3.2, 3), CFrame.new(0, 2.6, -D / 2 + 8), PINK)
	part("Encimera", Vector3.new(11.6, 0.35, 3.6), CFrame.new(0, 4.35, -D / 2 + 8), CREAM)
	write(counter, Enum.NormalId.Back, { { "📖 ELIGE TU HUEVO", 0.14, 0.5 }, { "Mira qué puede salir", 0.66, 0.22 } })
	for i, index in ipairs({ 3, 9, 23 }) do
		local small = PetModels.BuildEgg(Pets.Eggs[index])
		PetModels.Scale(small, 0.34)
		small:PivotTo(CFrame.new(c + Vector3.new(-5.6 + i * 1.5, 5.3, -D / 2 + 8)))
		small.Parent = model
	end
	local board = part("Cartel", Vector3.new(20, 4.4, 0.4), CFrame.new(0, 11.4, -D / 2 + 0.8), NAVY)
	local rarities = {}
	for _, rarity in pairs(Pets.Rarities) do
		rarities[rarity.order] = rarity
	end
	local lines = { { "¿QUÉ TE TOCARÁ?", 0.06, 0.42, Color3.fromRGB(255, 215, 80) } }
	write(board, Enum.NormalId.Back, lines)
	for i, rarity in ipairs(rarities) do -- bolas de colores: una por rareza
		part("Rareza", Vector3.new(0.5, 1.3, 1.3), CFrame.new(-8 + (i - 1) * 4, 10.3, -D / 2 + 1.1) * CFrame.Angles(0, math.rad(90), 0), rarity.color, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, CastShadow = false })
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ver los " .. #Pets.Eggs .. " huevos"
	prompt.ObjectText = "Lola, la de los huevos"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OpenEggs", true)
	prompt.Parent = counter
	model.Parent = workspace

	part("Tarima", Vector3.new(9, 0.8, 4), CFrame.new(0, 1.4, -D / 2 + 4.4), Color3.fromRGB(190, 140, 80), { Material = Enum.Material.WoodPlanks })
	ShopService.Shopkeeper("Lola", "Vera", c + Vector3.new(1.4, 1.8, -D / 2 + 4.6), Vector3.new(0, 0, 1), {
		"¡Hola! ¿Buscas un compañero?",
		"Tengo 40 huevos distintos",
		"Te enseño qué puede salir de cada uno",
		"Los míticos salen muy poquitas veces...",
		"Se abren en tu inventario 🎒",
		"¡Cuanto más caro, mejores mascotas!",
	})
end
function PetService.Start()
	buildShop()
	local function remote(name: string, handler)
		local r = Instance.new("RemoteFunction")
		r.Name = name
		r.OnServerInvoke = handler
		r.Parent = Remotes
	end
	remote("BuyEgg", function(player, eggId, count)
		local ok, message = PetService.BuyEggs(player, eggId, count)
		Remotes.Notify:FireClient(player, message)
		Remotes.Effects:FireClient(player, ok and "buy" or "nobuy")
		return ok
	end)
	remote("HatchEgg", function(player, eggId, count)
		if busy[player] then
			return false, "Espera un momento"
		end
		busy[player] = true
		local ok, result = PetService.Hatch(player, eggId, count)
		task.delay(0.8, function() -- lo que dura la animación del huevo
			busy[player] = nil
		end)
		if not ok then
			Remotes.Notify:FireClient(player, result)
		end
		return ok, result
	end)
	remote("TogglePet", function(player, uid)
		local ok, message = PetService.Toggle(player, uid)
		if message then
			Remotes.Notify:FireClient(player, message)
		end
		return ok
	end)
	remote("DeletePet", function(player, uid)
		return PetService.Delete(player, uid)
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return PetService
