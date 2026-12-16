--[[
	Pets: las MASCOTAS que salen de los huevos (como en los simuladores populares).
	Todos los números están aquí: huevos, precios, probabilidades y bonus de dinero.

	- Cada huevo se compra con dinero y da una mascota al azar según "chance" (suman 100).
	- Cada mascota da +bonus de dinero (0.1 = +10 %). Se suman las que llevas equipadas.
	- El resto lo hacen PetService (servidor) y Pets.client.lua (huevos, ventana y mascotas que te siguen).
]]

local Pets = {}

Pets.MaxEquipped = 3 -- mascotas que te siguen a la vez
Pets.MaxInventory = 60 -- mascotas guardadas como máximo
Pets.StandPosition = Vector3.new(0, 0, -34) -- dónde están los huevos (delante del punto de aparición)

-- Rarezas: color del nombre y del brillo
Pets.Rarities = {
	Comun = { name = "Común", color = Color3.fromRGB(200, 200, 210), order = 1 },
	Raro = { name = "Raro", color = Color3.fromRGB(80, 170, 255), order = 2 },
	Epico = { name = "Épico", color = Color3.fromRGB(190, 90, 255), order = 3 },
	Legendario = { name = "Legendario", color = Color3.fromRGB(255, 190, 40), order = 4 },
	Mitico = { name = "Mítico", color = Color3.fromRGB(255, 70, 120), order = 5 },
}

-- Mascotas. look: colores del cuerpo para dibujarla (body, accent) y forma
--   shape: "cubo" (ladrillo con ojos), "casco" (casco con patas), "robot", "bola"
Pets.List = {
	-- Huevo de ladrillo
	{ id = "Ladrillito", name = "Ladrillito", rarity = "Comun", bonus = 0.05, shape = "cubo", body = Color3.fromRGB(190, 90, 60), accent = Color3.fromRGB(230, 230, 230) },
	{ id = "Cementito", name = "Cementito", rarity = "Comun", bonus = 0.06, shape = "bola", body = Color3.fromRGB(160, 160, 165), accent = Color3.fromRGB(90, 90, 95) },
	{ id = "Cascote", name = "Cascote", rarity = "Raro", bonus = 0.1, shape = "casco", body = Color3.fromRGB(255, 200, 40), accent = Color3.fromRGB(60, 60, 70) },
	{ id = "Martillin", name = "Martillín", rarity = "Epico", bonus = 0.18, shape = "robot", body = Color3.fromRGB(240, 120, 40), accent = Color3.fromRGB(60, 60, 70) },
	-- Huevo de acero
	{ id = "Tornillo", name = "Tornillo", rarity = "Comun", bonus = 0.12, shape = "bola", body = Color3.fromRGB(170, 175, 185), accent = Color3.fromRGB(70, 70, 80) },
	{ id = "Grua", name = "Grúa bebé", rarity = "Raro", bonus = 0.2, shape = "robot", body = Color3.fromRGB(255, 180, 30), accent = Color3.fromRGB(40, 40, 45) },
	{ id = "Excavadorita", name = "Excavadorita", rarity = "Epico", bonus = 0.35, shape = "cubo", body = Color3.fromRGB(250, 200, 30), accent = Color3.fromRGB(30, 30, 35) },
	{ id = "Taladro", name = "Taladro loco", rarity = "Legendario", bonus = 0.6, shape = "robot", body = Color3.fromRGB(40, 120, 220), accent = Color3.fromRGB(255, 220, 60) },
	-- Huevo dorado
	{ id = "Pepita", name = "Pepita de oro", rarity = "Raro", bonus = 0.45, shape = "bola", body = Color3.fromRGB(255, 205, 60), accent = Color3.fromRGB(255, 245, 200) },
	{ id = "Demolebot", name = "Demolebot", rarity = "Epico", bonus = 0.75, shape = "robot", body = Color3.fromRGB(220, 50, 50), accent = Color3.fromRGB(255, 210, 60) },
	{ id = "Dragon", name = "Dragón de hormigón", rarity = "Legendario", bonus = 1.2, shape = "casco", body = Color3.fromRGB(110, 200, 90), accent = Color3.fromRGB(255, 140, 40) },
	{ id = "Rey", name = "Rey de la demolición", rarity = "Mitico", bonus = 2, shape = "cubo", body = Color3.fromRGB(255, 215, 80), accent = Color3.fromRGB(200, 40, 60) },
}

-- Huevos: price = dinero; pets = { id, chance } (las chances suman 100)
Pets.Eggs = {
	{
		id = "HuevoLadrillo",
		name = "Huevo de ladrillo",
		price = 400,
		color = Color3.fromRGB(190, 90, 60),
		pets = { { "Ladrillito", 55 }, { "Cementito", 30 }, { "Cascote", 12 }, { "Martillin", 3 } },
	},
	{
		id = "HuevoAcero",
		name = "Huevo de acero",
		price = 15000,
		color = Color3.fromRGB(150, 160, 175),
		pets = { { "Tornillo", 55 }, { "Grua", 30 }, { "Excavadorita", 13 }, { "Taladro", 2 } },
	},
	{
		id = "HuevoDorado",
		name = "Huevo dorado",
		price = 250000,
		color = Color3.fromRGB(255, 200, 50),
		pets = { { "Pepita", 60 }, { "Demolebot", 30 }, { "Dragon", 9 }, { "Rey", 1 } },
	},
}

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

-- Mascota al azar de un huevo (r = número de 0 a 100; si no se da, se tira)
function Pets.Roll(egg, r: number?)
	r = r or math.random() * 100
	local total = 0
	for _, entry in ipairs(egg.pets) do
		total += entry[2]
		if r < total then
			return byId[entry[1]]
		end
	end
	return byId[egg.pets[#egg.pets][1]]
end

-- Bonus total de una lista de ids de mascotas equipadas (0.25 = +25 %)
function Pets.Bonus(ids: { string }): number
	local sum = 0
	for _, id in ipairs(ids) do
		local pet = byId[id]
		if pet then
			sum += pet.bonus
		end
	end
	return sum
end

return Pets
