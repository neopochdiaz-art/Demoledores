--[[
	Pets: las MASCOTAS que salen de los huevos (como en los simuladores populares).
	Todos los números están aquí: huevos, precios, probabilidades y bonus de dinero.

	- Los huevos se compran en la montaña de huevos y se guardan; se abren en el inventario.
	- Cada huevo da una mascota al azar según "chance" (suman 100).
	- Cada mascota da +bonus de dinero (0.1 = +10 %). Se suman las que llevas equipadas.
	- 5 mascotas iguales se fusionan en una DORADA (x2), y 5 doradas en una ARCOÍRIS (x3).
	- Algunos huevos esconden una mascota SECRETA (0.05 %).
	- Conseguir las 5 mascotas de un huevo da dinero extra para siempre (Pets.IndexBonus).
	- El resto: PetService (servidor), PetModels (los dibujos), EggShop.client.lua (catálogo),
	  Inventory.client.lua (inventario) y Pets.client.lua (mascotas que te siguen).
]]

local Pets = {}

Pets.BaseSlots = 3 -- mascotas que te siguen a la vez, al empezar
Pets.SlotUpgrades = { -- huecos que se compran (uno detrás de otro)
	{ price = 60000, rebirths = 0 },
	{ price = 400000, rebirths = 1 },
}
Pets.PassSlots = 2 -- huecos del pase Mascotas
Pets.MaxInventory = 250 -- mascotas guardadas como máximo
Pets.MaxEggs = 99 -- huevos guardados de cada clase
Pets.Bundles = { 1, 3, 10 } -- de cuántos en cuántos se compran
Pets.OpenAtOnce = 3 -- huevos que se pueden abrir a la vez
Pets.OpenWithPass = 8 -- y con el pase Huevos
Pets.FuseCount = 5 -- mascotas iguales que hacen falta para fusionar
Pets.IndexBonus = 0.02 -- +2 % de dinero para siempre por cada huevo completado
Pets.Luck = { Potion = 2, PotionSeconds = 5 * 60, PotionShare = 1.5 } -- poción de suerte: x2 durante 5 min
-- MONTAÑA DE HUEVOS, en el centro del mapa: un camino sube en espiral y a su lado están
-- los 40 huevos, del más barato al más caro; los de rebirth, arriba del todo.
-- La monta PetService (tierra, camino, nido, Lola) y EggShop.client.lua (los huevos).
Pets.ShopPosition = Vector3.new(0, 0, 0) -- centro de la montaña
Pets.PlazaRadius = 36 -- suelo de piedra alrededor, para poder rodearla andando
Pets.Mountain = {
	Turns = 2.5, -- vueltas del camino
	Radius = 27.5, -- del centro a la mitad del camino, abajo del todo
	Pitch = 7.5, -- lo que se acerca al centro en cada vuelta = ancho del camino
	Base = 0.5, -- altura a la que empieza...
	Height = 15, -- ...y lo que sube en total
	-- Empieza (ángulo 0 = +X) del lado de la tienda: igual de lejos de las dos filas de obras
}

-- Punto del camino: turn = vueltas dadas (0..Turns); side = studs hacia fuera (+) o hacia dentro (-)
function Pets.MountainPath(turn: number, side: number?): Vector3
	local m = Pets.Mountain
	local angle, radius = turn * math.pi * 2, m.Radius - m.Pitch * turn + (side or 0)
	return Pets.ShopPosition + Vector3.new(math.cos(angle) * radius, m.Base + m.Height * turn / m.Turns, math.sin(angle) * radius)
end

-- Vueltas dadas al llegar al huevo "index" (1..40): todos a la misma distancia, andando.
-- (largo del camino hasta "turn" = 2 pi (Radius turn - Pitch turn² / 2); aquí se despeja turn)
function Pets.EggTurn(index: number): number
	local m = Pets.Mountain
	local total = m.Radius * m.Turns - m.Pitch * m.Turns ^ 2 / 2
	local walked = total * (index - 0.4) / 40.2
	return (m.Radius - math.sqrt(m.Radius ^ 2 - 2 * m.Pitch * walked)) / m.Pitch
end

-- Pedestal de un huevo: pegado a la pared de la montaña, mirando hacia fuera
function Pets.EggSpot(index: number): CFrame
	local at = Pets.MountainPath(Pets.EggTurn(index), -2.4)
	return CFrame.lookAlong(at, (at - Pets.ShopPosition) * Vector3.new(1, 0, 1))
end

-- El huevo más caro que puedes pagar (0 = ninguno) y el siguiente, que es tu objetivo
function Pets.EggGoal(money: number, rebirths: number): (number, number)
	local best = 0
	for i, egg in ipairs(Pets.Eggs) do
		if egg.rebirths <= rebirths and egg.price <= money then
			best = i
		end
	end
	return best, math.min(#Pets.Eggs, best + 1)
end

-- Rarezas: color del nombre y del brillo
Pets.Rarities = {
	Comun = { name = "Común", color = Color3.fromRGB(200, 200, 210), order = 1 },
	Raro = { name = "Raro", color = Color3.fromRGB(80, 170, 255), order = 2 },
	Epico = { name = "Épico", color = Color3.fromRGB(190, 90, 255), order = 3 },
	Legendario = { name = "Legendario", color = Color3.fromRGB(255, 190, 40), order = 4 },
	Mitico = { name = "Mítico", color = Color3.fromRGB(255, 70, 120), order = 5 },
	Secreto = { name = "SECRETO", color = Color3.fromRGB(60, 255, 225), order = 6 },
}
-- Las que se pueden borrar solas al abrir huevos
Pets.AutoDelete = { "Comun", "Raro", "Epico", "Legendario" }

-- Variantes de una mascota (campo "v" de cada mascota guardada; 0 o nada = normal)
Pets.Variants = {
	[0] = { name = "", mult = 1, color = Color3.new(1, 1, 1) },
	{ name = "DORADA", mult = 2, color = Color3.fromRGB(255, 214, 70) },
	{ name = "ARCOÍRIS", mult = 3, color = Color3.fromRGB(255, 120, 240) },
}

-- Especies: forma de la mascota (la dibuja PetModels). Cada huevo tiene 5,
-- de la más común a la más rara, así hay muchísima variedad como en los juegos grandes.
Pets.Species = {
	{ id = "perro", name = "Perrito" },
	{ id = "gato", name = "Gatito" },
	{ id = "pollito", name = "Pollito" },
	{ id = "conejo", name = "Conejito" },
	{ id = "osito", name = "Osito" },
	{ id = "cerdito", name = "Cerdito" },
	{ id = "rana", name = "Ranita" },
	{ id = "slime", name = "Slime" },
	{ id = "buho", name = "Búho" },
	{ id = "zorro", name = "Zorrito" },
	{ id = "panda", name = "Panda" },
	{ id = "robot", name = "Robot" },
	{ id = "murcielago", name = "Murciélago" },
	{ id = "pinguino", name = "Pingüino" },
	{ id = "dino", name = "Dino" },
	{ id = "dragon", name = "Dragón" },
	{ id = "unicornio", name = "Unicornio" },
	{ id = "fenix", name = "Fénix" },
}
local SPECIES_ORDER = { common = { 1, 2, 3, 4, 5, 6, 7, 8 }, rare = { 9, 10, 11, 12, 13, 14 }, top = { 15, 16, 17, 18 } }

-- Los 40 huevos: nombre del material, color del cuerpo, color de detalles y material
-- (los 10 últimos piden rebirths, como los mazos de rebirth)
local C = Color3.fromRGB
local M = Enum.Material
local THEMES = {
	{ "ladrillo", C(190, 90, 60), C(235, 230, 220), M.SmoothPlastic },
	{ "arena", C(225, 200, 140), C(180, 140, 90), M.SmoothPlastic },
	{ "madera", C(160, 110, 70), C(110, 70, 40), M.Wood },
	{ "hormigón", C(150, 145, 140), C(200, 195, 185), M.Concrete },
	{ "piedra", C(120, 120, 125), C(170, 170, 175), M.Slate },
	{ "barro", C(130, 85, 55), C(90, 60, 40), M.SmoothPlastic },
	{ "cobre", C(200, 110, 60), C(120, 210, 180), M.Metal },
	{ "hierro", C(110, 110, 120), C(70, 70, 75), M.Metal },
	{ "hierba", C(90, 180, 80), C(240, 220, 90), M.SmoothPlastic },
	{ "acero", C(160, 170, 185), C(60, 60, 70), M.DiamondPlate },
	{ "bronce", C(190, 130, 60), C(250, 220, 150), M.Metal },
	{ "nieve", C(235, 245, 255), C(120, 180, 230), M.SmoothPlastic },
	{ "hielo", C(140, 210, 240), C(255, 255, 255), M.Ice },
	{ "plata", C(200, 205, 215), C(140, 150, 170), M.Foil },
	{ "cristal", C(130, 210, 240), C(255, 255, 255), M.Glass },
	{ "jade", C(70, 170, 120), C(230, 240, 220), M.Marble },
	{ "caramelo", C(255, 140, 190), C(255, 240, 120), M.SmoothPlastic },
	{ "chocolate", C(110, 65, 40), C(250, 230, 210), M.SmoothPlastic },
	{ "lava", C(255, 100, 30), C(60, 40, 40), M.CrackedLava },
	{ "esmeralda", C(40, 200, 110), C(200, 255, 220), M.Glass },
	{ "zafiro", C(40, 90, 220), C(170, 210, 255), M.Glass },
	{ "rubí", C(220, 30, 60), C(255, 190, 200), M.Glass },
	{ "oro", C(255, 200, 50), C(255, 245, 200), M.Foil },
	{ "neón", C(40, 255, 200), C(255, 40, 200), M.Neon },
	{ "tóxico", C(140, 255, 60), C(60, 40, 80), M.Neon },
	{ "trueno", C(255, 230, 60), C(80, 120, 255), M.Neon },
	{ "obsidiana", C(35, 30, 45), C(170, 90, 255), M.Basalt },
	{ "diamante", C(170, 240, 255), C(255, 255, 255), M.Glass },
	{ "plasma", C(255, 90, 255), C(90, 200, 255), M.Neon },
	{ "dragón", C(60, 170, 70), C(255, 140, 40), M.Slate },
	-- Con rebirth
	{ "fénix", C(255, 120, 30), C(255, 220, 80), M.Neon },
	{ "kraken", C(30, 140, 150), C(200, 255, 240), M.Glass },
	{ "titán", C(110, 110, 120), C(255, 170, 30), M.DiamondPlate },
	{ "samurái", C(200, 30, 40), C(25, 25, 30), M.SmoothPlastic },
	{ "cibernético", C(20, 20, 30), C(0, 255, 200), M.Metal },
	{ "ángel", C(255, 255, 255), C(255, 215, 100), M.Marble },
	{ "demonio", C(90, 0, 0), C(255, 40, 0), M.CrackedLava },
	{ "rey dorado", C(255, 200, 40), C(220, 30, 60), M.Foil },
	{ "galáctico", C(60, 30, 120), C(120, 220, 255), M.Neon },
	{ "supernova", C(255, 160, 220), C(255, 255, 220), M.Neon },
}

local RARITY_ORDER = { "Comun", "Raro", "Epico", "Legendario", "Mitico" }
local RARITY_POWER = { 1, 1.7, 2.8, 4.8, 9 } -- bonus de cada rareza × el del huevo
local CHANCES = { 55, 30, 11.4, 3.2, 0.4 } -- suman 100
local NORMAL_EGGS = 30

-- Mascotas secretas: una en cada cuarto huevo (4, 8, 12...). nombre, especie
local SECRET_EVERY, SECRET_CHANCE, SECRET_POWER = 4, 0.05, 22
local SECRETS = {
	{ "Capataz Fantasma", "osito" },
	{ "Dragón de Obra", "dragon" },
	{ "Ratón de Cemento", "conejo" },
	{ "Búho de la Luna", "buho" },
	{ "Rana Nuclear", "rana" },
	{ "Gato Infinito", "gato" },
	{ "Rey Dinamita", "dino" },
	{ "Fénix Eterno", "fenix" },
	{ "Robot Omega", "robot" },
	{ "Señor del Cosmos", "unicornio" },
}

local function nice(n: number): number
	local digits = 10 ^ math.max(0, math.floor(math.log10(n)) - 1)
	return math.floor(n / digits + 0.5) * digits
end

Pets.List = {}
Pets.Eggs = {}
for i, theme in ipairs(THEMES) do
	local material, body, accent, partMaterial = theme[1], theme[2], theme[3], theme[4]
	local Material = string.upper(string.sub(material, 1, 1)) .. string.sub(material, 2)
	local egg = {
		id = "Huevo" .. i,
		index = i,
		name = "Huevo de " .. material,
		price = i == 1 and 400 or nice(400 * 1.42 ^ (i - 1)),
		rebirths = i > NORMAL_EGGS and math.ceil((i - NORMAL_EGGS) * 1.2) or 0,
		color = body,
		accent = accent,
		material = partMaterial,
		pets = {},
	}
	local base = 0.05 * 1.085 ^ (i - 1)
	for r, rarity in ipairs(RARITY_ORDER) do
		-- Las comunes van rotando por los animales normales y las raras por los especiales.
		-- (× 5: no tiene factores comunes con 8, 6 ni 4, así salen todas las especies)
		local pool = r <= 2 and SPECIES_ORDER.common or r <= 4 and SPECIES_ORDER.rare or SPECIES_ORDER.top
		local species = Pets.Species[pool[(i + r) * 5 % #pool + 1]]
		local pet = {
			id = "M" .. i .. "_" .. r,
			name = species.name .. " de " .. material,
			rarity = rarity,
			bonus = math.floor(base * RARITY_POWER[r] * 100 + 0.5) / 100,
			shape = species.id,
			body = r == 5 and accent or body,
			accent = r == 5 and body or accent,
			material = r >= 4 and Enum.Material.Neon or partMaterial,
			egg = i,
		}
		table.insert(Pets.List, pet)
		table.insert(egg.pets, { pet.id, CHANCES[r] })
	end
	if i % SECRET_EVERY == 0 then
		local secret = SECRETS[i / SECRET_EVERY]
		local pet = {
			id = "S" .. i,
			name = secret[1],
			rarity = "Secreto",
			bonus = math.floor(base * SECRET_POWER * 100 + 0.5) / 100,
			shape = secret[2],
			body = Color3.fromRGB(34, 28, 58),
			accent = body:Lerp(Color3.fromRGB(60, 255, 225), 0.5),
			material = Enum.Material.Neon,
			egg = i,
		}
		table.insert(Pets.List, pet)
		egg.pets[1][2] -= SECRET_CHANCE
		table.insert(egg.pets, { pet.id, SECRET_CHANCE })
	end
	egg.title = Material
	table.insert(Pets.Eggs, egg)
end

local byId = {}
for _, pet in ipairs(Pets.List) do
	byId[pet.id] = pet
end
local eggById = {}
for _, egg in ipairs(Pets.Eggs) do
	eggById[egg.id] = egg
end

function Pets.Get(id: string)
	return byId[id]
end

function Pets.GetEgg(id: string)
	return eggById[id]
end

-- Probabilidades de un huevo con suerte (2 = el doble): suben las de legendario para
-- arriba y lo que suben se le quita a la común. Devuelve la lista, en el orden de egg.pets
function Pets.Chances(egg, luck: number?): { number }
	luck = luck or 1
	local list, extra = {}, 0
	for i, entry in ipairs(egg.pets) do
		list[i] = entry[2]
		if Pets.Rarities[byId[entry[1]].rarity].order >= 4 then
			list[i] *= luck
			extra += list[i] - entry[2]
		end
	end
	list[1] -= extra
	return list
end

-- Mascota al azar de un huevo (r = número de 0 a 100; si no se da, se tira)
function Pets.Roll(egg, luck: number?, r: number?)
	r = r or math.random() * 100
	local total = 0
	for i, chance in ipairs(Pets.Chances(egg, luck)) do
		total += chance
		if r < total then
			return byId[egg.pets[i][1]]
		end
	end
	return byId[egg.pets[1][1]]
end

-- Lo que suma una mascota con su variante (0.25 = +25 %)
function Pets.PetBonus(id: string, v: number?): number
	local pet = byId[id]
	return pet and pet.bonus * (Pets.Variants[v or 0] or Pets.Variants[0]).mult or 0
end

-- Huevo que se regala: el más caro que valga hasta 4 veces lo que paga tu contrato (reward)
function Pets.GiftEgg(reward: number)
	local best = Pets.Eggs[1]
	for _, egg in ipairs(Pets.Eggs) do
		if egg.rebirths == 0 and egg.price <= reward * 4 then
			best = egg
		end
	end
	return best
end

-- "Pollito de ladrillo DORADA"
function Pets.FullName(id: string, v: number?): string
	return (v or 0) > 0 and byId[id].name .. " " .. Pets.Variants[v].name or byId[id].name
end

-- Huevos con sus 5 mascotas conseguidas (la secreta no hace falta). found = { [id] = true }
function Pets.Completed(found): number
	local count = 0
	for _, egg in ipairs(Pets.Eggs) do
		local all = true
		for i = 1, 5 do
			all = all and found[egg.pets[i][1]] ~= nil
		end
		count += all and 1 or 0
	end
	return count
end

-- Suerte del jugador ahora mismo: la poción y la hora de la suerte se multiplican
function Pets.PlayerLuck(player: Player): number
	local now = workspace:GetServerTimeNow()
	local potion = (player:GetAttribute("SuerteHasta") or 0) > now and Pets.Luck.Potion or 1
	return potion * ((workspace:GetAttribute("SuerteFin") or 0) > now and (workspace:GetAttribute("SuerteMult") or 1) or 1)
end

return Pets
