--[[
	PetService: los HUEVOS y las MASCOTAS (la lista y los números están en Shared.Pets).

	- Construye la plaza de huevos al aire libre (Pets.ShopPosition), con Lola en la entrada.
	- Vende huevos (van al inventario), los abre, y equipa, fusiona o borra mascotas.
	  También vende huecos y pociones de suerte. Todo lo decide el servidor.
	- Las mascotas equipadas suman dinero: se lo dice a DataService con SetPetBonus.
	- El cliente lee los atributos "Mascotas" (JSON: lista y equipadas), "Huevos" (JSON:
	  unidades de cada uno) y "MascotasVistas" (ids que ya le han salido, con comas).
]]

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

-- Mascotas que puede llevar a la vez
local function maxEquipped(player: Player, profile): number
	return Pets.BaseSlots + math.min(profile.petSlots, #Pets.SlotUpgrades) + (Config.HasPass(player, "Mascotas") and Pets.PassSlots or 0)
end

local function findPet(list, uid): (any, number?)
	for i, pet in ipairs(list) do
		if pet.uid == uid then
			return pet, i
		end
	end
	return nil, nil
end

-- Manda al cliente su lista y recalcula el bonus de dinero
function PetService.Sync(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local list, equipped = petsOf(profile)
	local slots = maxEquipped(player, profile)
	while #equipped > slots do
		table.remove(equipped)
	end
	local bonus = 0
	for _, uid in ipairs(equipped) do
		local pet = findPet(list, uid)
		bonus += pet and Pets.PetBonus(pet.id, pet.v) or 0
	end
	local completed = Pets.Completed(profile.petsFound)
	local collection = completed * Pets.IndexBonus
	DataService.SetPetBonus(player, bonus + collection)
	player:SetAttribute("Mascotas", HttpService:JSONEncode({ list = list, equipped = equipped }))
	player:SetAttribute("BonusMascotas", bonus)
	player:SetAttribute("BonusColeccion", collection)
	player:SetAttribute("HuecosMascotas", slots)
	player:SetAttribute("HuecosComprados", profile.petSlots)
	player:SetAttribute("SuerteHasta", profile.luckUntil)
	player:SetAttribute("Huevos", HttpService:JSONEncode(profile.eggs))
	local found, auto = {}, {}
	for id in pairs(profile.petsFound) do
		table.insert(found, id)
	end
	for rarity in pairs(profile.autoDelete) do
		table.insert(auto, rarity)
	end
	player:SetAttribute("MascotasVistas", table.concat(found, ","))
	player:SetAttribute("AutoBorrar", table.concat(auto, ","))
	return completed
end

local function changed(player: Player)
	DataService.MarkChanged(player)
	return PetService.Sync(player)
end

local function nearShop(player: Player): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - Pets.ShopPosition).Magnitude < Pets.PlazaRadius + 16 -- toda la montaña y el mostrador de Lola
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
	changed(player)
	return true, "🥚 +" .. count .. " " .. egg.name .. ". ¡Ábrelo!"
end

-- Abre huevos del inventario (1 o 3). Si quedan menos, abre los que haya.
-- Devuelve: éxito y lista de { id, borrada } o mensaje de error
function PetService.Hatch(player: Player, eggId, count): (boolean, any)
	local profile = DataService.Get(player)
	local egg = type(eggId) == "string" and Pets.GetEgg(eggId)
	local allowed = count == 1 or count == Pets.OpenAtOnce
	if not profile or not egg or not allowed then
		return false, "Huevo no encontrado"
	end
	local have = profile.eggs[egg.id] or 0
	count = math.min(count, have)
	if count == 0 then
		return false, "No te quedan huevos de estos"
	end
	local list, equipped = petsOf(profile)
	if #list + count > Pets.MaxInventory then
		return false, "🎒 Tienes demasiadas mascotas: fusiona o borra alguna"
	end
	local slots = maxEquipped(player, profile)
	local before = Pets.Completed(profile.petsFound)
	local luck = Pets.PlayerLuck(player)
	profile.eggs[egg.id] = have > count and have - count or nil
	DataService.LogFunnel(player, DataService.Funnel.FirstEgg)
	local results = {}
	for _ = 1, count do
		local pet = Pets.Roll(egg, luck)
		local new = not profile.petsFound[pet.id]
		local deleted = profile.autoDelete[pet.rarity] == true
		profile.petsFound[pet.id] = true
		if not deleted then
			profile.petUid += 1
			table.insert(list, { uid = profile.petUid, id = pet.id })
			-- Si tiene hueco, se la pone sola: así se nota el premio enseguida
			if #equipped < slots then
				table.insert(equipped, profile.petUid)
			end
		end
		table.insert(results, { id = pet.id, deleted = deleted, new = new })
		if Pets.Rarities[pet.rarity].order >= 5 then
			task.delay(2.4, function() -- cuando acaba la animación, para no chafar la sorpresa
				Remotes.Effects:FireAllClients("petjackpot", player.UserId, player.DisplayName, pet.id)
			end)
		end
	end
	local completed = changed(player)
	if completed > before then
		task.delay(2.4, function()
			Remotes.Effects:FireClient(player, "eggcomplete", egg.name, completed)
		end)
	end
	return true, results
end

-- Equipa o quita una mascota (uid). Con las equipadas llenas, no deja.
function PetService.Toggle(player: Player, uid): (boolean, string?)
	local profile = DataService.Get(player)
	if not profile or type(uid) ~= "number" then
		return false
	end
	local list, equipped = petsOf(profile)
	if not findPet(list, uid) then
		return false
	end
	local index = table.find(equipped, uid)
	local slots = maxEquipped(player, profile)
	if index then
		table.remove(equipped, index)
	elseif #equipped >= slots then
		return false, "Solo puedes llevar " .. slots .. " mascotas"
	else
		table.insert(equipped, uid)
	end
	changed(player)
	return true
end

-- Se pone las mejores que tiene
function PetService.EquipBest(player: Player): boolean
	local profile = DataService.Get(player)
	if not profile then
		return false
	end
	local list, equipped = petsOf(profile)
	local sorted = table.clone(list)
	table.sort(sorted, function(a, b)
		local x, y = Pets.PetBonus(a.id, a.v), Pets.PetBonus(b.id, b.v)
		return x > y or x == y and a.uid < b.uid
	end)
	table.clear(equipped)
	for i = 1, math.min(#sorted, maxEquipped(player, profile)) do
		table.insert(equipped, sorted[i].uid)
	end
	changed(player)
	return true
end

-- Borra una mascota (para hacer sitio). No se puede deshacer: la ventana pregunta antes.
function PetService.Delete(player: Player, uid): boolean
	local profile = DataService.Get(player)
	if not profile or type(uid) ~= "number" then
		return false
	end
	local list, equipped = petsOf(profile)
	local _, i = findPet(list, uid)
	if not i then
		return false
	end
	table.remove(list, i)
	local index = table.find(equipped, uid)
	if index then
		table.remove(equipped, index)
	end
	changed(player)
	return true
end

-- Junta Pets.FuseCount iguales en una de la variante siguiente. Si alguna iba puesta,
-- la nueva ocupa su sitio. Devuelve si ha podido (sin guardar ni avisar)
local function fuseOnce(profile, id: string, v: number): boolean
	local list, equipped = petsOf(profile)
	local same = {}
	for _, pet in ipairs(list) do
		if pet.id == id and (pet.v or 0) == v then
			table.insert(same, pet.uid)
		end
	end
	if #same < Pets.FuseCount or not Pets.Variants[v + 1] then
		return false
	end
	local wasOn = false
	for k = 1, Pets.FuseCount do
		local _, i = findPet(list, same[k])
		table.remove(list, i)
		local index = table.find(equipped, same[k])
		if index then
			table.remove(equipped, index)
			wasOn = true
		end
	end
	profile.petUid += 1
	table.insert(list, { uid = profile.petUid, id = id, v = v + 1 })
	if wasOn then
		table.insert(equipped, profile.petUid)
	end
	return true
end

-- Fusiona. Sin id, fusiona todo lo que se pueda. Devuelve: éxito, cuántas
function PetService.Fuse(player: Player, id, v): (boolean, number)
	local profile = DataService.Get(player)
	if not profile then
		return false, 0
	end
	local made, best = 0, nil
	if type(id) == "string" and type(v) == "number" then
		if Pets.Get(id) and fuseOnce(profile, id, v) then
			made, best = 1, { id, v + 1 }
		end
	else
		for step = 0, #Pets.Variants - 1 do
			local ids = {}
			for _, pet in ipairs(petsOf(profile)) do
				ids[pet.id] = true
			end
			for petId in pairs(ids) do
				while fuseOnce(profile, petId, step) do
					made += 1
					best = { petId, step + 1 }
				end
			end
		end
	end
	if made == 0 then
		return false, 0
	end
	changed(player)
	Remotes.Effects:FireClient(player, "fused", best[1], best[2], made)
	return true, made
end

-- Compra el siguiente hueco de mascota. Devuelve: éxito, mensaje
function PetService.BuySlot(player: Player): (boolean, string)
	local profile = DataService.Get(player)
	local upgrade = profile and Pets.SlotUpgrades[profile.petSlots + 1]
	if not upgrade then
		return false, "Ya tienes todos los huecos"
	end
	if profile.rebirths < upgrade.rebirths then
		return false, "🔒 Haz un rebirth para este hueco"
	end
	if not DataService.SpendMoney(player, upgrade.price) then
		return false, "Te faltan " .. Config.FormatMoney(upgrade.price - profile.money) .. " $"
	end
	profile.petSlots += 1
	PetService.EquipBest(player)
	return true, "🐾 ¡Ya puedes llevar " .. maxEquipped(player, profile) .. " mascotas!"
end

-- Poción de suerte. Si ya hay una en marcha, se suma el tiempo
function PetService.BuyPotion(player: Player): (boolean, string)
	local profile = DataService.Get(player)
	if not profile then
		return false, "Cargando tus datos..."
	end
	local price = Config.ItemPrice({ priceShare = Pets.Luck.PotionShare }, profile.level, profile.rebirths)
	if not DataService.SpendMoney(player, price) then
		return false, "Te faltan " .. Config.FormatMoney(price - profile.money) .. " $"
	end
	profile.luckUntil = math.floor(math.max(profile.luckUntil, workspace:GetServerTimeNow())) + Pets.Luck.PotionSeconds
	changed(player)
	return true, "🍀 ¡Suerte x" .. Pets.Luck.Potion .. "! Abre huevos mientras dure"
end

-- Regalos: huevos y suerte sin pagar (RewardService)
function PetService.GiveEggs(player: Player, eggId: string, count: number)
	local profile = DataService.Get(player)
	if profile then
		profile.eggs[eggId] = math.min((profile.eggs[eggId] or 0) + count, Pets.MaxEggs)
		changed(player)
	end
end
function PetService.GiveLuck(player: Player, seconds: number)
	local profile = DataService.Get(player)
	if profile then
		profile.luckUntil = math.floor(math.max(profile.luckUntil, workspace:GetServerTimeNow())) + seconds
		changed(player)
	end
end

function PetService.SetAutoDelete(player: Player, rarity, on)
	local profile = DataService.Get(player)
	if profile and table.find(Pets.AutoDelete, rarity) then
		profile.autoDelete[rarity] = on == true or nil
		changed(player)
	end
end
-- La Tienda de huevos: un edificio con un huevo gigante en el tejado, diez huevos de
-- muestra y Lola en el mostrador. Al hablar con ella se abre el catálogo (EggShop.client.lua)
local PINK, CREAM, NAVY = Color3.fromRGB(238, 96, 150), Color3.fromRGB(255, 244, 225), Color3.fromRGB(46, 40, 72)

local function buildShop()
	-- MONTAÑA DE HUEVOS (medidas en Pets.Mountain). Aquí va lo fijo: suelo, tierra, camino en
	-- espiral, bordillo, nido con el huevo gigante, arco de entrada y Lola. Los pedestales con
	-- los huevos los pone cada jugador en su pantalla (EggShop.client.lua).
	local model = Instance.new("Model")
	model.Name = "MontanaHuevos"
	local c = Pets.ShopPosition
	local R = Pets.PlazaRadius
	local up = CFrame.Angles(0, 0, math.rad(90)) -- cilindro de pie

	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, props)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = Enum.Material.SmoothPlastic
		p.Size = size
		p.CFrame = cf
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
	local function polar(angle: number, radius: number, y: number): Vector3
		local a = math.rad(angle)
		return c + Vector3.new(math.cos(a) * radius, y, math.sin(a) * radius)
	end
	-- Suelo de piedra clara: queda un paseo alrededor de la montaña
	local mountain = Pets.Mountain
	part("Suelo", Vector3.new(0.4, R * 2, R * 2), CFrame.new(c + Vector3.new(0, 0.2, 0)) * up, CREAM, { Shape = Enum.PartType.Cylinder })

	-- La montaña: tramos cortos que van del suelo al camino. Hierba, y morado en lo de rebirth
	local STEPS = 60 -- tramos por vuelta
	local GRASS, GRASS_DARK = Color3.fromRGB(112, 190, 88), Color3.fromRGB(98, 174, 78)
	local SAND, SAND_DARK = Color3.fromRGB(246, 223, 174), Color3.fromRGB(238, 211, 156)
	local LILAC, LILAC_DARK = Color3.fromRGB(178, 146, 238), Color3.fromRGB(166, 132, 230)
	local rebirthFrom = #Pets.Eggs + 1
	for i, egg in ipairs(Pets.Eggs) do
		if egg.rebirths > 0 then
			rebirthFrom = i
			break
		end
	end
	local rebirthTurn = Pets.EggTurn(rebirthFrom - 0.5)
	local count = math.floor(mountain.Turns * STEPS)
	for i = 1, count do
		local turn = (i - 0.5) / STEPS
		local special = turn > rebirthTurn
		local at = Pets.MountainPath(turn)
		local flat = Vector3.new(at.X, c.Y, at.Z)
		local look = CFrame.lookAt(flat, c) -- su -Z mira al centro
		local radius = (flat - c).Magnitude
		local long = 2 * (radius + mountain.Pitch / 2) * math.tan(math.pi / STEPS) + 0.05
		local band = math.floor(i / 5) % 2 == 0
		local top = at.Y - c.Y
		part("Tierra", Vector3.new(long, top - 0.3, mountain.Pitch), look * CFrame.new(0, (top - 0.3) / 2, 0), special and Color3.fromRGB(116, 80, 176) or band and GRASS or GRASS_DARK)
		part("Sendero", Vector3.new(long, 0.4, mountain.Pitch), look * CFrame.new(0, top - 0.2, 0), special and (band and LILAC or LILAC_DARK) or band and SAND or SAND_DARK)
		-- Bordillo por fuera (se puede saltar: caer solo te baja una vuelta)
		if i % 2 == 0 then
			local edge = Pets.MountainPath((i - 1) / STEPS, mountain.Pitch / 2 - 0.25)
			part("Bordillo", Vector3.new(4 * (radius + mountain.Pitch / 2) * math.tan(math.pi / STEPS), 0.9, 0.5), CFrame.lookAt(edge, Vector3.new(c.X, edge.Y, c.Z)), special and Color3.fromRGB(255, 205, 70) or CREAM)
		end
	end
	-- Matas en la pared, entre huevo y huevo
	for i = 1, #Pets.Eggs - 1, 2 do
		local at = Pets.MountainPath(Pets.EggTurn(i + 0.5), -3.4)
		local size = 2.4 + (i % 3) * 0.4
		part("Mata", Vector3.new(size, size, size), CFrame.new(at + Vector3.new(0, 0.5, 0)), i + 1 >= rebirthFrom and Color3.fromRGB(200, 120, 255) or Color3.fromRGB(80, 164, 70), { Shape = Enum.PartType.Ball, CanCollide = false })
	end

	-- Arriba, el nido con el huevo gigante: se ve desde todas las obras
	local topY = mountain.Base + mountain.Height
	local core = mountain.Radius - mountain.Pitch * (mountain.Turns + 0.5) + 0.6 -- lo que deja libre la última vuelta
	part("Cima", Vector3.new(topY, core * 2, core * 2), CFrame.new(c + Vector3.new(0, topY / 2, 0)) * up, Color3.fromRGB(116, 80, 176), { Shape = Enum.PartType.Cylinder })
	-- La última vuelta no tiene otra encima: su pared se rellena hasta la cima. Sin esto quedaba
	-- un foso entre el camino y la cima del que no se podía salir
	for i = count + 1, count + STEPS do
		local turn = (i - 0.5) / STEPS
		local outside, inside = mountain.Radius - mountain.Pitch * (turn - 0.5), core - 0.6
		if outside > core then
			local angle = math.deg(turn * math.pi * 2)
			local at = polar(angle, (outside + inside) / 2, (topY - 0.05) / 2)
			local long = 2 * outside * math.tan(math.pi / STEPS) + 0.05
			part("Cima", Vector3.new(long, topY - 0.05, outside - inside), CFrame.lookAt(at, Vector3.new(c.X, at.Y, c.Z)), Color3.fromRGB(116, 80, 176))
		end
	end
	local STRAW = { Color3.fromRGB(214, 164, 84), Color3.fromRGB(184, 132, 64), Color3.fromRGB(226, 184, 108) }
	part("Nido", Vector3.new(1.4, core * 1.7, core * 1.7), CFrame.new(c + Vector3.new(0, topY + 0.7, 0)) * up, STRAW[2], { Shape = Enum.PartType.Cylinder })
	for ring = 0, 2 do
		for k = 0, 11 do
			local at = polar(k * 30 + ring * 15, core * 0.8 + ring * 0.25, topY + 0.6 + ring * 0.8)
			local tilt = CFrame.Angles(0, math.rad(k % 2 == 0 and 12 or -12), math.rad(k % 3 * 8 - 8))
			part("Rama", Vector3.new(3.6, 0.8, 0.8), CFrame.lookAt(at, Vector3.new(c.X, at.Y, c.Z)) * tilt, STRAW[(k + ring) % 3 + 1])
		end
	end
	local giant = PetModels.BuildEgg(Pets.Eggs[17])
	PetModels.Scale(giant, 2.6)
	giant:PivotTo(CFrame.new(c + Vector3.new(0, topY + 6.2, 0)))
	giant.Parent = model

	-- Arco a la entrada del camino, del lado de la tienda
	local start = Pets.MountainPath(0) * Vector3.new(1, 0, 1)
	local gate = CFrame.new(start) -- se entra andando hacia +Z
	for _, side in ipairs({ -1, 1 }) do
		part("ColumnaArco", Vector3.new(1, 11, 1), gate * CFrame.new(side * (mountain.Pitch / 2 + 0.2), 5.5, 0), CREAM, { CanCollide = false }) -- sin choque: nadie se engancha al entrar
	end
	part("MarcoLetrero", Vector3.new(14.6, 3.7, 0.4), gate * CFrame.new(0, 12.4, 0), Color3.fromRGB(255, 205, 70))
	local sign = part("Letrero", Vector3.new(14, 3.1, 0.6), gate * CFrame.new(0, 12.4, 0), NAVY)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		write(sign, face, { { "🥚 MONTAÑA DE HUEVOS", 0.06, 0.6, Color3.fromRGB(255, 215, 80) }, { "40 huevos · 200 mascotas", 0.68, 0.26 } })
	end

	-- Lola, al lado de la entrada, mirando a quien llega de la tienda
	local lola = CFrame.lookAlong(polar(-24, R - 5, 0.4), Vector3.xAxis)
	local counter = part("Mostrador", Vector3.new(5, 3, 1.8), lola * CFrame.new(0, 1.5, -2), PINK)
	part("Encimera", Vector3.new(5.6, 0.35, 2.4), lola * CFrame.new(0, 3.15, -2), CREAM)
	write(counter, Enum.NormalId.Front, { { "📖 TODOS LOS HUEVOS", 0.14, 0.5 }, { "Mira qué puede salir", 0.66, 0.22 } })
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ver los " .. #Pets.Eggs .. " huevos"
	prompt.ObjectText = "Lola, la de los huevos"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OpenEggs", true)
	prompt.Parent = counter
	-- Puesto de suerte y mascotas, al lado de Lola: lo que se compra con Robux y va de huevos
	-- (Config: stand = "huevos"). La ventana la abre Shop.client.lua
	local GREEN = Color3.fromRGB(70, 190, 100)
	local stand = CFrame.lookAlong(polar(-42, R - 5, 0.4), Vector3.xAxis)
	local desk = part("PuestoSuerte", Vector3.new(6, 3, 2), stand * CFrame.new(0, 1.5, 0), GREEN)
	part("Encimera", Vector3.new(6.6, 0.35, 2.6), stand * CFrame.new(0, 3.15, 0), CREAM)
	for _, side in ipairs({ -1, 1 }) do
		part("PosteSuerte", Vector3.new(0.5, 9, 0.5), stand * CFrame.new(side * 3.4, 4.5, 0.9), CREAM)
	end
	part("MarcoSuerte", Vector3.new(8.6, 3, 0.4), stand * CFrame.new(0, 9.4, 1), Color3.fromRGB(255, 205, 70))
	write(part("CartelSuerte", Vector3.new(8.2, 2.6, 0.6), stand * CFrame.new(0, 9.4, 1), NAVY), Enum.NormalId.Front, { { "🍀 SUERTE Y MASCOTAS", 0.08, 0.56, Color3.fromRGB(150, 255, 150) }, { "¡Más suerte con los huevos!", 0.68, 0.24 } })
	local sample = PetModels.BuildEgg(Pets.Eggs[9])
	PetModels.Scale(sample, 0.55)
	sample:PivotTo(stand * CFrame.new(1.6, 3.3 + 2.2 * 0.55, 0))
	sample.Parent = model
	-- La poción: frasco redondo, cuello y tapón
	part("Pocion", Vector3.new(1.9, 1.9, 1.9), stand * CFrame.new(-1.6, 4.25, 0), Color3.fromRGB(90, 230, 110), { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon })
	part("Pocion", Vector3.new(1, 0.8, 0.8), stand * CFrame.new(-1.6, 5.4, 0) * up, Color3.fromRGB(215, 245, 255), { Shape = Enum.PartType.Cylinder })
	part("Pocion", Vector3.new(0.4, 0.95, 0.95), stand * CFrame.new(-1.6, 6, 0) * up, Color3.fromRGB(150, 100, 60), { Shape = Enum.PartType.Cylinder })
	local offer = Instance.new("ProximityPrompt")
	offer.ActionText = "Ver suerte y mascotas"
	offer.ObjectText = "Puesto de la suerte"
	offer.HoldDuration = 0
	offer.MaxActivationDistance = 9
	offer.RequiresLineOfSight = false
	offer:SetAttribute("OpenRobux", "huevos")
	offer.Parent = desk
	model.Parent = workspace
	ShopService.Shopkeeper("Lola", "Vera", lola.Position + Vector3.new(0, 0.8, 0), Vector3.xAxis, {
		"¡Hola! ¿Buscas un compañero?",
		"Cuanto más subes, mejores son los huevos",
		"El rayo de luz marca tu próximo huevo",
		"Los míticos salen muy poquitas veces...",
		"Se abren en tu inventario 🎒",
		"¡Arriba del todo están los de rebirth!",
	})
end
function PetService.Start()
	buildShop()
	-- Al demoler la primera obra, un huevo gratis: así todos estrenan mascota enseguida
	DataService.OnEvent(function(player: Player, kind: string)
		local profile = kind == "contract" and DataService.Get(player)
		if profile and profile.contracts == 1 and profile.rebirths == 0 then
			PetService.GiveEggs(player, Pets.Eggs[1].id, 1)
			-- (sin aviso: el objetivo de arriba ya dice que mire su inventario)
		end
	end)
	local function remote(name: string, handler)
		local r = Instance.new("RemoteFunction")
		r.Name = name
		r.OnServerInvoke = handler
		r.Parent = Remotes
	end
	-- Compras: aviso y sonido de caja
	local function purchase(name: string, action)
		remote(name, function(player, ...)
			local ok, message = action(player, ...)
			Remotes.Notify:FireClient(player, message)
			Remotes.Effects:FireClient(player, ok and "buy" or "nobuy")
			return ok
		end)
	end
	purchase("BuyEgg", PetService.BuyEggs)
	purchase("BuyPetSlot", PetService.BuySlot)
	purchase("BuyLuck", PetService.BuyPotion)
	remote("HatchEgg", function(player, eggId, count)
		if busy[player] then
			return false, "Espera un momento"
		end
		busy[player] = true
		local ok, result = PetService.Hatch(player, eggId, count)
		task.delay(0.8, function() -- menos de lo que dura la animación del huevo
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
	remote("DeletePet", PetService.Delete)
	remote("EquipBestPets", PetService.EquipBest)
	remote("FusePets", PetService.Fuse)
	remote("AutoDeletePets", PetService.SetAutoDelete)
	local function watch(player: Player)
		player:GetAttributeChangedSignal("Pases"):Connect(function()
			PetService.Sync(player) -- el pase Mascotas da huecos
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in ipairs(Players:GetPlayers()) do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return PetService