--[[
	Config: todos los números del juego en un solo sitio.
	Si quieres cambiar precios, daño, tamaños o recompensas, cámbialos aquí.
]]

local Config = {}

-- Dinero con el que empieza un jugador nuevo
Config.StartingMoney = 0

-- Mazos (se compran una vez y son tuyos para siempre).
-- En la mochila solo llevas uno: el que elijas en el inventario o, si no, el mejor.
--   price    = precio en la tienda (0 = gratis, se da al empezar)
--   damage   = vida que quita a cada bloque golpeado
--   radius   = radio (en studs) del golpe: rompe varios bloques cerca del impacto
--   range    = distancia máxima desde el jugador hasta el punto golpeado
--   cooldown = segundos entre golpes
--   force    = empuje que reciben los bloques que se sueltan
--   rebirths = rebirths que necesitas para poder comprarlo (los mazos de rebirth
--              no se pierden al hacer rebirth)
--   look     = aspecto: colores, materiales, forma y efectos
--     shape = "block" (normal), "round" (cabeza redonda) o "double" (cabeza enorme)
--     cap = remates en los extremos, grip = empuñadura, ring = aro en el centro,
--     spike = pincho por detrás, orb = bola en la punta del mango,
--     glow = luz, sparkles = destellos, trail = estela, rainbow = arcoíris
--
-- Los números de daño, radio, precio... salen de una fórmula según el puesto del
-- mazo en la lista. Para cambiar la dificultad, toca HAMMER_CURVE.
local C = Color3.fromRGB
local Mat = Enum.Material

local HAMMER_CURVE = {
	-- Los primeros mazos, muy baratos: que compres uno casi seguido del otro
	startPrices = { 0, 30, 70, 130, 220, 360, 600 },
	firstPrice = 150, -- desde ahí: firstPrice × priceGrowth ^ (puesto - 2)
	priceGrowth = 1.38, -- cada mazo cuesta esto × el anterior
	damageGrowth = 1.21, -- cada mazo hace esto × el daño del anterior
	firstRadius = 2.5,
	radiusStep = 0.12,
	firstCooldown = 0.6,
	lastCooldown = 0.35,
}

-- Redondea a 2 cifras significativas: 12345 → 12000
local function nice(n: number): number
	if n < 100 then
		return math.floor(n + 0.5)
	end
	local magnitude = 10 ^ (math.floor(math.log10(n)) - 1)
	return math.floor(n / magnitude + 0.5) * magnitude
end

local function round1(n: number): number
	return math.floor(n * 10 + 0.5) / 10
end

-- 30 mazos normales, de más flojo a más fuerte
local NORMAL_HAMMERS = {
	{ "MazoMadera", "Mazo de madera", { handle = C(120, 80, 45), handleMaterial = Mat.Wood, head = C(170, 125, 80), headMaterial = Mat.WoodPlanks } },
	{ "MazoPiedra", "Mazo de piedra", { handle = C(110, 75, 45), handleMaterial = Mat.Wood, head = C(120, 120, 115), headMaterial = Mat.Slate, cap = C(90, 90, 85) } },
	{ "MazoCobre", "Mazo de cobre", { handle = C(100, 70, 45), handleMaterial = Mat.Wood, head = C(190, 110, 70), headMaterial = Mat.Metal, shape = "round" } },
	{ "MazoHierro", "Mazo de hierro", { handle = C(90, 60, 40), handleMaterial = Mat.Wood, head = C(70, 70, 75), headMaterial = Mat.Metal, cap = C(40, 40, 45), grip = C(30, 30, 30) } },
	{ "MazoBronce", "Mazo de bronce", { handle = C(80, 55, 35), handleMaterial = Mat.Wood, head = C(175, 130, 70), headMaterial = Mat.Metal, ring = C(120, 85, 45), grip = C(60, 40, 25) } },
	{ "MazoAcero", "Mazo de acero", { handle = C(35, 35, 40), handleMaterial = Mat.Metal, head = C(90, 120, 160), headMaterial = Mat.DiamondPlate, cap = C(255, 200, 40), capMaterial = Mat.Neon, grip = C(255, 200, 40) } },
	{ "MazoObra", "Mazo de obra", { handle = C(30, 30, 30), handleMaterial = Mat.Metal, head = C(255, 190, 30), headMaterial = Mat.SmoothPlastic, cap = C(30, 30, 30), grip = C(30, 30, 30), spike = C(60, 60, 65) } },
	{ "MazoPlata", "Mazo de plata", { handle = C(40, 40, 50), handleMaterial = Mat.Metal, head = C(210, 215, 225), headMaterial = Mat.Foil, cap = C(160, 170, 190), grip = C(90, 30, 40), shape = "round" } },
	{ "MazoOro", "Mazo de oro", { handle = C(25, 25, 30), handleMaterial = Mat.SmoothPlastic, head = C(255, 195, 50), headMaterial = Mat.Foil, cap = C(255, 240, 180), grip = C(255, 195, 50), glow = C(255, 210, 100), sparkles = C(255, 230, 120) } },
	{ "MazoJade", "Mazo de jade", { handle = C(60, 40, 30), handleMaterial = Mat.Wood, head = C(60, 170, 110), headMaterial = Mat.Marble, ring = C(255, 200, 60), orb = C(255, 200, 60), grip = C(150, 40, 40) } },
	{ "MazoRubi", "Mazo de rubí", { handle = C(20, 20, 25), handleMaterial = Mat.Metal, head = C(220, 20, 60), headMaterial = Mat.Glass, cap = C(255, 80, 110), capMaterial = Mat.Neon, grip = C(200, 200, 210), glow = C(255, 60, 90), sparkles = C(255, 120, 150) } },
	{ "MazoZafiro", "Mazo de zafiro", { handle = C(20, 25, 40), handleMaterial = Mat.Metal, head = C(30, 80, 220), headMaterial = Mat.Glass, cap = C(220, 225, 235), capMaterial = Mat.Foil, grip = C(220, 225, 235), glow = C(80, 130, 255), shape = "round" } },
	{ "MazoEsmeralda", "Mazo de esmeralda", { handle = C(25, 35, 25), handleMaterial = Mat.Metal, head = C(20, 200, 90), headMaterial = Mat.Glass, cap = C(255, 210, 80), capMaterial = Mat.Foil, grip = C(255, 210, 80), glow = C(60, 255, 140), sparkles = C(160, 255, 190) } },
	{ "MazoAmatista", "Mazo de amatista", { handle = C(35, 20, 45), handleMaterial = Mat.Metal, head = C(150, 70, 220), headMaterial = Mat.Glass, spike = C(220, 180, 255), orb = C(200, 140, 255), glow = C(170, 90, 255) } },
	{ "MazoObsidiana", "Mazo de obsidiana", { handle = C(20, 20, 22), handleMaterial = Mat.Basalt, head = C(25, 20, 35), headMaterial = Mat.Glass, cap = C(150, 60, 255), capMaterial = Mat.Neon, grip = C(150, 60, 255), shape = "double" } },
	{ "MazoHielo", "Mazo de hielo", { handle = C(200, 230, 255), handleMaterial = Mat.Ice, head = C(170, 225, 255), headMaterial = Mat.Ice, spike = C(220, 245, 255), glow = C(150, 210, 255), sparkles = C(220, 245, 255), trail = C(170, 225, 255), hit = "hielo" } },
	{ "MazoLava", "Mazo de lava", { handle = C(40, 25, 20), handleMaterial = Mat.Basalt, head = C(60, 30, 25), headMaterial = Mat.CrackedLava, cap = C(255, 110, 20), capMaterial = Mat.Neon, glow = C(255, 100, 20), sparkles = C(255, 150, 40), trail = C(255, 90, 20), hit = "fuego" } },
	{ "MazoToxico", "Mazo tóxico", { handle = C(30, 35, 30), handleMaterial = Mat.Metal, head = C(110, 255, 60), headMaterial = Mat.Neon, ring = C(30, 30, 30), orb = C(160, 255, 90), glow = C(110, 255, 60), sparkles = C(160, 255, 90), shape = "round" } },
	{ "MazoElectrico", "Mazo eléctrico", { handle = C(25, 25, 35), handleMaterial = Mat.Metal, head = C(60, 200, 255), headMaterial = Mat.ForceField, cap = C(255, 255, 120), capMaterial = Mat.Neon, glow = C(120, 220, 255), sparkles = C(255, 255, 160), trail = C(120, 220, 255), hit = "rayo" } },
	{ "MazoDiamante", "Mazo de diamante", { handle = C(230, 235, 245), handleMaterial = Mat.Foil, head = C(185, 240, 255), headMaterial = Mat.Glass, cap = C(255, 255, 255), capMaterial = Mat.Neon, spike = C(220, 250, 255), glow = C(200, 245, 255), sparkles = C(255, 255, 255), shape = "double" } },
	{ "MazoNeon", "Mazo de neón", { handle = C(20, 20, 25), handleMaterial = Mat.Metal, head = C(255, 40, 200), headMaterial = Mat.Neon, cap = C(40, 255, 240), capMaterial = Mat.Neon, ring = C(255, 255, 80), glow = C(255, 60, 220), trail = C(40, 255, 240) } },
	{ "MazoPlasma", "Mazo de plasma", { handle = C(30, 20, 40), handleMaterial = Mat.Metal, head = C(255, 90, 255), headMaterial = Mat.ForceField, orb = C(255, 160, 255), glow = C(255, 90, 255), sparkles = C(255, 180, 255), trail = C(200, 80, 255), shape = "round" } },
	{ "MazoSolar", "Mazo solar", { handle = C(255, 220, 120), handleMaterial = Mat.Foil, head = C(255, 170, 30), headMaterial = Mat.Neon, cap = C(255, 245, 200), capMaterial = Mat.Neon, ring = C(255, 120, 20), glow = C(255, 190, 60), sparkles = C(255, 230, 140), trail = C(255, 170, 30) } },
	{ "MazoLunar", "Mazo lunar", { handle = C(60, 65, 90), handleMaterial = Mat.Metal, head = C(215, 220, 235), headMaterial = Mat.Slate, cap = C(140, 170, 255), capMaterial = Mat.Neon, orb = C(230, 235, 255), glow = C(170, 190, 255), sparkles = C(200, 215, 255), shape = "round" } },
	{ "MazoTrueno", "Mazo del trueno", { handle = C(70, 50, 30), handleMaterial = Mat.Wood, head = C(150, 155, 170), headMaterial = Mat.Metal, cap = C(90, 200, 255), capMaterial = Mat.Neon, grip = C(120, 40, 30), spike = C(255, 255, 140), glow = C(120, 210, 255), trail = C(160, 230, 255), shape = "double", hit = "rayo" } },
	{ "MazoDragon", "Mazo de dragón", { handle = C(60, 20, 20), handleMaterial = Mat.Slate, head = C(150, 20, 20), headMaterial = Mat.Slate, cap = C(255, 170, 40), capMaterial = Mat.Foil, spike = C(255, 200, 80), orb = C(255, 90, 20), glow = C(255, 80, 30), sparkles = C(255, 140, 40), trail = C(255, 60, 20), hit = "fuego" } },
	{ "MazoGalactico", "Mazo galáctico", { handle = C(20, 15, 40), handleMaterial = Mat.Neon, head = C(60, 30, 140), headMaterial = Mat.Glass, cap = C(255, 120, 220), capMaterial = Mat.Neon, ring = C(120, 220, 255), glow = C(140, 90, 255), sparkles = C(200, 180, 255), trail = C(120, 90, 255), shape = "double" } },
	{ "MazoCosmico", "Mazo cósmico", { handle = C(30, 10, 50), handleMaterial = Mat.Neon, head = C(130, 60, 255), headMaterial = Mat.Neon, cap = C(80, 220, 255), capMaterial = Mat.Neon, grip = C(255, 255, 255), glow = C(150, 100, 255), sparkles = C(180, 220, 255), trail = C(80, 220, 255), rainbow = true, hit = "arcoiris" } },
	{ "MazoVacio", "Mazo del vacío", { handle = C(10, 10, 12), handleMaterial = Mat.Neon, head = C(5, 5, 8), headMaterial = Mat.Glass, cap = C(170, 0, 255), capMaterial = Mat.Neon, ring = C(170, 0, 255), spike = C(20, 20, 25), orb = C(170, 0, 255), glow = C(140, 0, 255), sparkles = C(120, 40, 200), trail = C(90, 0, 180), shape = "double", hit = "oscuro" } },
	{ "MazoInfinito", "Mazo infinito", { handle = C(255, 255, 255), handleMaterial = Mat.Neon, head = C(255, 255, 255), headMaterial = Mat.Glass, cap = C(255, 220, 90), capMaterial = Mat.Neon, ring = C(255, 220, 90), orb = C(255, 255, 255), glow = C(255, 245, 200), sparkles = C(255, 255, 255), trail = C(255, 255, 255), rainbow = true, shape = "double", hit = "arcoiris" } },
}

-- 18 mazos de rebirth (hasta el rebirth 20): solo se pueden comprar tras hacer rebirths y no se pierden.
-- { id, nombre, rebirths necesarios, puesto de fuerza (como el mazo normal nº...), aspecto }
-- En el aspecto: hit = efecto al golpear (fuego, rayo, hielo, agua, estrellas, oscuro, arcoiris)
-- y aura = halo de luz alrededor de la cabeza.
local REBIRTH_HAMMERS = {
	{ "MazoFenix", "Mazo del fénix", 1, 14, { handle = C(80, 30, 20), handleMaterial = Mat.Wood, head = C(255, 120, 30), headMaterial = Mat.Neon, cap = C(255, 220, 80), capMaterial = Mat.Neon, spike = C(255, 70, 30), glow = C(255, 130, 40), sparkles = C(255, 200, 80), trail = C(255, 90, 30), hit = "fuego", aura = true } },
	{ "MazoKraken", "Mazo del kraken", 1, 17, { handle = C(20, 60, 70), handleMaterial = Mat.Slate, head = C(20, 140, 150), headMaterial = Mat.Glass, ring = C(240, 210, 130), orb = C(80, 255, 230), glow = C(60, 230, 220), sparkles = C(150, 255, 240), trail = C(40, 200, 220), shape = "round", hit = "agua", aura = true } },
	{ "MazoTitan", "Mazo del titán", 2, 20, { handle = C(70, 70, 75), handleMaterial = Mat.Metal, head = C(110, 110, 120), headMaterial = Mat.DiamondPlate, cap = C(255, 170, 30), capMaterial = Mat.Neon, ring = C(255, 170, 30), grip = C(40, 40, 40), glow = C(255, 170, 30), shape = "double", hit = "estrellas", aura = true } },
	{ "MazoSamurai", "Mazo samurái", 3, 22, { handle = C(25, 25, 30), handleMaterial = Mat.Fabric, head = C(200, 30, 40), headMaterial = Mat.SmoothPlastic, cap = C(240, 200, 90), capMaterial = Mat.Foil, grip = C(240, 240, 240), spike = C(230, 230, 235), glow = C(255, 120, 160), sparkles = C(255, 180, 200), trail = C(255, 120, 160), hit = "estrellas", aura = true } },
	{ "MazoCyber", "Mazo cibernético", 4, 24, { handle = C(15, 15, 20), handleMaterial = Mat.Metal, head = C(25, 25, 35), headMaterial = Mat.Metal, cap = C(0, 255, 200), capMaterial = Mat.Neon, ring = C(255, 0, 140), orb = C(0, 255, 200), glow = C(0, 255, 200), trail = C(0, 255, 200), shape = "double", hit = "rayo", aura = true } },
	{ "MazoAngel", "Mazo del ángel", 5, 26, { handle = C(250, 245, 230), handleMaterial = Mat.Marble, head = C(255, 255, 255), headMaterial = Mat.Marble, cap = C(255, 215, 100), capMaterial = Mat.Foil, ring = C(255, 230, 140), orb = C(255, 240, 180), glow = C(255, 240, 200), sparkles = C(255, 250, 220), trail = C(255, 245, 210), shape = "round", hit = "estrellas", aura = true } },
	{ "MazoDemonio", "Mazo del demonio", 6, 28, { handle = C(30, 5, 5), handleMaterial = Mat.Basalt, head = C(90, 0, 0), headMaterial = Mat.CrackedLava, cap = C(255, 30, 0), capMaterial = Mat.Neon, spike = C(20, 20, 20), orb = C(255, 30, 0), glow = C(255, 20, 0), sparkles = C(255, 80, 20), trail = C(200, 0, 0), shape = "double", hit = "fuego", aura = true } },
	{ "MazoReyDorado", "Mazo del rey dorado", 8, 29, { handle = C(120, 20, 40), handleMaterial = Mat.Fabric, head = C(255, 200, 40), headMaterial = Mat.Foil, cap = C(255, 245, 200), capMaterial = Mat.Neon, ring = C(220, 30, 60), orb = C(255, 60, 90), grip = C(255, 200, 40), glow = C(255, 210, 90), sparkles = C(255, 235, 150), trail = C(255, 200, 40), shape = "double", hit = "estrellas", aura = true } },
	{ "MazoTormenta", "Mazo de la tormenta", 9, 30, { handle = C(40, 45, 60), handleMaterial = Mat.Metal, head = C(70, 80, 110), headMaterial = Mat.Slate, cap = C(140, 220, 255), capMaterial = Mat.Neon, ring = C(255, 255, 140), spike = C(200, 240, 255), glow = C(140, 210, 255), sparkles = C(220, 245, 255), trail = C(140, 210, 255), shape = "double", hit = "rayo", aura = true } },
	{ "MazoSupernova", "Mazo supernova", 10, 31, { handle = C(255, 200, 120), handleMaterial = Mat.Neon, head = C(255, 120, 40), headMaterial = Mat.ForceField, cap = C(255, 255, 220), capMaterial = Mat.Neon, ring = C(120, 200, 255), orb = C(255, 255, 255), spike = C(255, 230, 160), glow = C(255, 190, 120), sparkles = C(255, 240, 200), trail = C(255, 150, 60), rainbow = true, shape = "double", hit = "arcoiris", aura = true } },
	{ "MazoLeviatan", "Mazo del leviatán", 12, 33, { handle = C(10, 40, 60), handleMaterial = Mat.Slate, head = C(0, 90, 160), headMaterial = Mat.Glass, cap = C(80, 255, 220), capMaterial = Mat.Neon, ring = C(255, 215, 120), orb = C(80, 255, 220), spike = C(200, 255, 245), glow = C(40, 200, 255), sparkles = C(160, 240, 255), trail = C(40, 170, 255), shape = "round", hit = "agua", aura = true } },
	{ "MazoGlaciar", "Mazo glaciar", 13, 34, { handle = C(210, 235, 255), handleMaterial = Mat.Ice, head = C(150, 215, 255), headMaterial = Mat.Glacier, cap = C(255, 255, 255), capMaterial = Mat.Neon, spike = C(230, 250, 255), orb = C(200, 240, 255), glow = C(170, 225, 255), sparkles = C(240, 250, 255), trail = C(180, 230, 255), shape = "double", hit = "hielo", aura = true } },
	{ "MazoOmega", "Mazo omega", 15, 36, { handle = C(5, 5, 5), handleMaterial = Mat.Neon, head = C(0, 0, 0), headMaterial = Mat.ForceField, cap = C(255, 255, 255), capMaterial = Mat.Neon, ring = C(255, 255, 255), orb = C(255, 255, 255), spike = C(255, 255, 255), glow = C(255, 255, 255), sparkles = C(255, 255, 255), trail = C(255, 255, 255), rainbow = true, shape = "double", hit = "oscuro", aura = true } },
	{ "MazoSolNegro", "Mazo del sol negro", 16, 37, { handle = C(20, 10, 5), handleMaterial = Mat.Basalt, head = C(15, 10, 10), headMaterial = Mat.CrackedLava, cap = C(255, 150, 0), capMaterial = Mat.Neon, ring = C(255, 90, 0), orb = C(255, 200, 60), spike = C(255, 120, 0), glow = C(255, 120, 20), sparkles = C(255, 190, 80), trail = C(255, 100, 0), shape = "double", hit = "fuego", aura = true } },
	{ "MazoMeteoro", "Mazo meteoro", 17, 38, { handle = C(60, 40, 35), handleMaterial = Mat.Rock, head = C(90, 60, 50), headMaterial = Mat.Basalt, cap = C(255, 90, 30), capMaterial = Mat.Neon, ring = C(255, 200, 80), spike = C(255, 160, 60), orb = C(255, 90, 30), glow = C(255, 110, 40), sparkles = C(255, 200, 120), trail = C(255, 120, 40), shape = "round", hit = "fuego", aura = true } },
	{ "MazoQuasar", "Mazo quásar", 18, 40, { handle = C(15, 10, 40), handleMaterial = Mat.Neon, head = C(40, 20, 120), headMaterial = Mat.ForceField, cap = C(120, 255, 255), capMaterial = Mat.Neon, ring = C(255, 120, 255), orb = C(255, 255, 255), spike = C(180, 255, 255), glow = C(140, 160, 255), sparkles = C(220, 230, 255), trail = C(120, 255, 255), rainbow = true, shape = "double", hit = "rayo", aura = true } },
	{ "MazoCaos", "Mazo del caos", 19, 41, { handle = C(10, 0, 15), handleMaterial = Mat.Neon, head = C(40, 0, 60), headMaterial = Mat.Glass, cap = C(255, 0, 90), capMaterial = Mat.Neon, ring = C(120, 0, 255), orb = C(255, 0, 90), spike = C(255, 60, 160), glow = C(200, 0, 160), sparkles = C(255, 80, 200), trail = C(160, 0, 255), shape = "double", hit = "oscuro", aura = true } },
	{ "MazoDivino", "Mazo divino", 20, 43, { handle = C(255, 250, 235), handleMaterial = Mat.Neon, head = C(255, 230, 150), headMaterial = Mat.Foil, cap = C(255, 255, 255), capMaterial = Mat.Neon, ring = C(255, 210, 80), orb = C(255, 255, 255), spike = C(255, 245, 200), glow = C(255, 240, 180), sparkles = C(255, 255, 230), trail = C(255, 250, 220), rainbow = true, shape = "double", hit = "arcoiris", aura = true } },
}

-- Daño, radio, etc. del mazo que estaría en el puesto "tier" de la lista
local function tierStats(tier: number)
	local K = HAMMER_CURVE
	local t = math.clamp((tier - 1) / 29, 0, 1)
	-- Al principio sube de medio en medio; luego crece cada vez más rápido
	local damage = round1(math.max(0.5 + tier * 0.5, K.damageGrowth ^ (tier - 1)))
	local radius = round1(K.firstRadius + (tier - 1) * K.radiusStep)
	return {
		damage = damage,
		radius = radius,
		range = math.floor(14 + radius * 0.8),
		cooldown = round1((K.firstCooldown + (K.lastCooldown - K.firstCooldown) * t) * 100) / 100,
		force = math.min(260, math.floor(40 + damage * 1.5 + tier * 3)),
	}
end

local function headSizeFor(tier: number, shape: string?): Vector3
	local s = 1 + math.min(tier, 33) * 0.025
	if shape == "double" then
		return Vector3.new(1.5 * s, 1.5 * s, 2.6 * s)
	elseif shape == "round" then
		return Vector3.new(1.3 * s, 1.3 * s, 2.3 * s)
	end
	return Vector3.new(1.2 * s, 1.2 * s, 2.1 * s)
end

Config.Hammers = {}
for i, row in ipairs(NORMAL_HAMMERS) do
	local hammer = tierStats(i)
	hammer.id, hammer.name, hammer.look = row[1], row[2], row[3]
	hammer.tier = i
	hammer.rebirths = 0
	hammer.price = HAMMER_CURVE.startPrices[i] or nice(HAMMER_CURVE.firstPrice * HAMMER_CURVE.priceGrowth ^ (i - 2))
	hammer.look.headSize = hammer.look.headSize or headSizeFor(i, hammer.look.shape)
	table.insert(Config.Hammers, hammer)
end
for k, row in ipairs(REBIRTH_HAMMERS) do
	local tier = row[4]
	local hammer = tierStats(tier)
	hammer.id, hammer.name, hammer.rebirths, hammer.look = row[1], row[2], row[3], row[5]
	hammer.tier = tier
	hammer.price = 0 -- se pone más abajo, cuando ya existe Config.RebirthCost
	hammer.look.headSize = hammer.look.headSize or headSizeFor(tier, hammer.look.shape)
	table.insert(Config.Hammers, hammer)
end
-- Mazo VIP: solo para quien tiene el pase VIP (no se compra con dinero). Fuerte como el nº 18.
do
	local hammer = tierStats(18)
	hammer.id, hammer.name, hammer.vip = "MazoVIP", "Mazo VIP", true
	hammer.tier, hammer.rebirths, hammer.price = 18, 0, -1
	hammer.look = { handle = C(30, 20, 10), handleMaterial = Mat.Wood, head = C(255, 200, 40), headMaterial = Mat.Foil, cap = C(255, 255, 255), capMaterial = Mat.Neon, ring = C(120, 40, 200), orb = C(255, 230, 120), grip = C(120, 40, 200), spike = C(255, 240, 180), glow = C(255, 210, 80), sparkles = C(255, 240, 160), trail = C(255, 200, 60), shape = "double", hit = "estrellas", aura = true }
	hammer.look.headSize = headSizeFor(18, "double")
	table.insert(Config.Hammers, hammer)
end
-- Mazo del reloj: gratis por jugar (Config.PlayGifts, minuto 10). No se compra y no se pierde
-- con el rebirth. Un poco mejor que el de jade: ayuda al empezar, pero se queda atrás pronto.
do
	local hammer = tierStats(10.5)
	hammer.id, hammer.name, hammer.gift = "MazoReloj", "Mazo del reloj", true
	hammer.tier, hammer.rebirths, hammer.price = 10.5, 0, -1
	hammer.look = { handle = C(110, 60, 30), handleMaterial = Mat.Wood, head = C(245, 240, 225), headMaterial = Mat.SmoothPlastic, cap = C(255, 190, 40), capMaterial = Mat.Foil, ring = C(255, 190, 40), orb = C(90, 220, 255), grip = C(255, 190, 40), glow = C(120, 225, 255), trail = C(120, 225, 255), shape = "round" }
	hammer.look.headSize = headSizeFor(10.5, "round")
	table.insert(Config.Hammers, hammer)
end

-- Consumibles: se compran por unidades y se gastan al usarlos.
--   power      = vida que quitan × la resistencia (toughness) del edificio: 2 rompe cualquier
--                pared de un golpe, así que valen igual en la Caseta que en el Palacio
--   priceShare = precio = esta parte de lo que paga tu contrato (ver Config.ItemPrice)
Config.Consumables = {
	{
		id = "Dinamita",
		name = "Dinamita",
		emoji = "🧨",
		power = 2,
		priceShare = 0.1,
		radius = 8,
		range = 60,
		cooldown = 1,
		force = 130,
		color = Color3.fromRGB(200, 40, 40),
		explosive = true, -- se coloca donde apuntas y explota tras la mecha
		fuse = 1.5, -- segundos de mecha
	},
	{
		id = "Bola",
		name = "Bola de demolición",
		emoji = "⚫",
		power = 2,
		priceShare = 0.2,
		radius = 9,
		range = 0,
		cooldown = 1.5,
		force = 90,
		color = Color3.fromRGB(45, 45, 50),
		projectile = true, -- lanza una bola de hierro gigante con física real
		speed = 130, -- velocidad de lanzamiento
		lifetime = 5, -- segundos hasta que la bola desaparece
	},
}

-- GIMNASIO DE OBRA (GymService): la Fuerza SOLO se entrena aquí. Cada repetición da
-- Fuerza = xp de la máquina × combo × racha × rebirths. Las mejores piden Fuerza y rebirths.
--   kind = cómo se entrena (la animación) · look = colores de la carga
--   spots = dónde está: { x a lo largo del gimnasio (de la entrada hacia dentro), lado }
-- Simulado (20 contratos, 1/4 del tiempo en el gimnasio): rebirth 1 ≈ 62 min, el 2 ≈ 29 min y luego algo más largos.
Config.Gym = {
	Position = Vector3.new(-69, 0, 0), -- a un lado de la montaña de huevos, enfrente de la tienda; la entrada mira a +X
	Size = Vector3.new(50, 0, 44),
	RepCooldown = 0.6, -- segundos entre repeticiones
	Stations = {
		{ kind = "sacos", name = "Sacos de cemento", xp = 3, strength = 1, rebirths = 0, spots = { { 15, -1 }, { 15, 1 } } },
		{ kind = "neumatico", name = "Neumático de grúa", xp = 6, strength = 8, rebirths = 0, spots = { { 8, -1 }, { 8, 1 } } },
		{ kind = "sentadilla", name = "Sentadilla con viga", xp = 12, strength = 20, rebirths = 0, spots = { { 1, -1 } } },
		{ kind = "dominadas", name = "Dominadas en andamio", xp = 22, strength = 35, rebirths = 1, spots = { { 1, 1 } } },
		{ kind = "banco", name = "Press de banca de obra", xp = 40, strength = 55, rebirths = 2, spots = { { -6, -1 } } },
		{ kind = "sacos", name = "Palé de ladrillos", xp = 70, strength = 80, rebirths = 3, spots = { { -6, 1 } }, look = "ladrillo" },
		{ kind = "sentadilla", name = "Viga de acero gigante", xp = 120, strength = 110, rebirths = 5, spots = { { -13, -1 } }, look = "acero" },
		{ kind = "banco", name = "Banca de titanio", xp = 220, strength = 150, rebirths = 8, spots = { { -13, 1 } }, look = "titanio" },
	},
}

-- Todas las herramientas juntas (mazos + consumibles)
Config.Tools = {}
for _, hammer in ipairs(Config.Hammers) do
	hammer.kind = "hammer"
	table.insert(Config.Tools, hammer)
end
for _, item in ipairs(Config.Consumables) do
	item.kind = "consumable"
	table.insert(Config.Tools, item)
end


-- Mazos para el catálogo de la tienda, de más flojo a más fuerte
Config.HammersByPower = table.clone(Config.Hammers)
table.sort(Config.HammersByPower, function(a, b)
	if a.tier ~= b.tier then
		return a.tier < b.tier
	end
	return a.rebirths < b.rebirths
end)

-- Busca una herramienta por su id
function Config.GetTool(id: string)
	for _, tool in ipairs(Config.Tools) do
		if tool.id == id then
			return tool
		end
	end
	return nil
end

-- Contratos de demolición: cada uno desbloquea el siguiente.
-- La obra construye el contrato más alto que tenga desbloqueado algún jugador del servidor.
--   floors = plantas, width/depth = bloques de ancho/fondo
--   reward = dinero para CADA jugador que haya ayudado a demolerlo
--   blockMoney = dinero por cada bloque que rompes
--   toughness = multiplica la vida de los bloques (edificios más duros)
--   tnt = bloques de TNT escondidos en las paredes
--   style = ladrillo, acero, cristal, piedra u oro
-- 20 contratos (cada uno dura la mitad que los 10 de antes): el aspecto de cada uno está en
-- BuildingService (LOOKS, por nombre).
Config.Contracts = {
	{ name = "Cobertizo", floors = 1, width = 3, depth = 3, reward = 15, blockMoney = 2, toughness = 1.5, tnt = 0, style = "ladrillo" },
	{ name = "Caseta", floors = 1, width = 4, depth = 4, reward = 30, blockMoney = 2, toughness = 2, tnt = 0, style = "ladrillo" },
	{ name = "Pizzería", floors = 1, width = 5, depth = 4, reward = 52, blockMoney = 2, toughness = 3.4, tnt = 0, style = "ladrillo" },
	{ name = "Casa", floors = 2, width = 6, depth = 5, reward = 90, blockMoney = 2, toughness = 2.5, tnt = 1, style = "ladrillo" },
	{ name = "Gasolinera", floors = 1, width = 6, depth = 5, reward = 130, blockMoney = 2, toughness = 9.3, tnt = 1, style = "acero" },
	{ name = "Bloque de pisos", floors = 3, width = 6, depth = 6, reward = 200, blockMoney = 3, toughness = 5, tnt = 2, style = "ladrillo" },
	{ name = "Pisos con escalera de incendios", floors = 4, width = 5, depth = 4, reward = 300, blockMoney = 3, toughness = 8.5, tnt = 2, style = "ladrillo" },
	{ name = "Torre", floors = 4, width = 5, depth = 5, reward = 450, blockMoney = 3, toughness = 11, tnt = 2, style = "ladrillo" },
	{ name = "Cine", floors = 2, width = 6, depth = 5, reward = 640, blockMoney = 4, toughness = 27.8, tnt = 2, style = "ladrillo" },
	{ name = "Hotel", floors = 4, width = 6, depth = 5, reward = 900, blockMoney = 5, toughness = 20, tnt = 2, style = "ladrillo" },
	{ name = "Fábrica", floors = 2, width = 6, depth = 6, reward = 1300, blockMoney = 7, toughness = 60.6, tnt = 3, style = "acero" },
	{ name = "Rascacielos de acero", floors = 5, width = 5, depth = 4, reward = 1800, blockMoney = 9, toughness = 62.5, tnt = 2, style = "acero" },
	{ name = "Centro comercial", floors = 3, width = 6, depth = 6, reward = 2500, blockMoney = 12, toughness = 96.2, tnt = 2, style = "cristal" },
	{ name = "Torre de cristal", floors = 6, width = 5, depth = 4, reward = 3500, blockMoney = 15, toughness = 100, tnt = 2, style = "cristal" },
	{ name = "Museo", floors = 2, width = 6, depth = 5, reward = 4600, blockMoney = 18, toughness = 232.6, tnt = 2, style = "piedra" },
	{ name = "Fortaleza", floors = 3, width = 6, depth = 6, reward = 6000, blockMoney = 23, toughness = 140, tnt = 3, style = "piedra" },
	{ name = "Torre de la tele", floors = 6, width = 4, depth = 4, reward = 7700, blockMoney = 28, toughness = 196.7, tnt = 3, style = "acero" },
	{ name = "Megatorre", floors = 5, width = 5, depth = 5, reward = 10000, blockMoney = 35, toughness = 280, tnt = 3, style = "acero" },
	{ name = "Gran Teatro", floors = 3, width = 6, depth = 6, reward = 14000, blockMoney = 44, toughness = 360.6, tnt = 3, style = "oro" },
	{ name = "Palacio dorado", floors = 3, width = 6, depth = 6, reward = 20000, blockMoney = 55, toughness = 360, tnt = 3, style = "oro" },
}

-- Rangos: tu nivel es el contrato más alto que tienes desbloqueado.
-- ¡El objetivo final es demoler el Palacio dorado y ser "Dios de la demolición"!
Config.Ranks = {
	"Aprendiz",
	"Peón",
	"Albañil",
	"Capataz",
	"Jefe de obra",
	"Ingeniero",
	"Experto en explosivos",
	"Maestro demoledor",
	"Leyenda",
	"Leyenda de oro",
	"Dios de la demolición", -- tras completar el último contrato
}

-- Hay más contratos que rangos: cada rango dura 2 contratos (el último, al acabarlos todos)
function Config.GetRank(level: number): string
	if level > #Config.Contracts then
		return Config.Ranks[#Config.Ranks]
	end
	local index = math.ceil(level * (#Config.Ranks - 1) / #Config.Contracts)
	return Config.Ranks[math.clamp(index, 1, #Config.Ranks - 1)]
end

-- Clasificación mundial (todos los servidores): quién tiene más rebirths
Config.LeaderboardName = "Demoledores_Rebirths_v1"
Config.LeaderboardRefresh = 30 -- segundos entre actualizaciones del panel

-- ¿Es su primera vez? Sale la bienvenida (Welcome.client.lua) en vez de la
-- presentación del contrato (Effects.client.lua)
function Config.IsNewcomer(player: Player): boolean
	return (player:GetAttribute("Earned") or 0) == 0 and (player:GetAttribute("Rebirths") or 0) == 0
end

-- Los botones aparecen poco a poco, para no agobiar a quien empieza: contrato en el que sale
-- cada uno (por su icono). Los que no están aquí salen siempre. Con un rebirth, todos.
Config.ButtonLevel = {
	-- Menú de la izquierda (INVENTARIO, REGALOS y AJUSTES, siempre)
	mision = 2,
	trofeo = 3,
	amigos = 3,
	pesa = 3, -- STATS y el viaje al GIMNASIO
	ticket = 4,
	rebirth = 6,
	auto = 8, -- uno antes de conseguirlo (Config.AutoSwing)
	-- Viajes (MI OBRA y TIENDA, siempre)
	huevo = 3,
	-- Otros
	eventos = 3, -- cuenta atrás de la hora dorada y la de la suerte
}
function Config.ButtonOpen(player: Player, key: string): boolean
	return (player:GetAttribute("Level") or 1) >= (Config.ButtonLevel[key] or 1)
		or (player:GetAttribute("Rebirths") or 0) >= 1
		or player:GetAttribute("ModoPruebas") == true
end

-- Precio de un explosivo: sube con tu contrato y tus rebirths, igual que lo que ganas
function Config.ItemPrice(item, level: number, rebirths: number): number
	local contract = Config.Contracts[math.clamp(level, 1, #Config.Contracts)]
	return math.max(Config.MinItemPrice, nice(contract.reward * item.priceShare * Config.MoneyMultiplier(rebirths)))
end
Config.MinItemPrice = 15
Config.MaxItems = 10 -- de cada explosivo. Los premios sí pueden pasar de aquí

-- Tienda física
-- EL CENTRO DEL MAPA es simétrico: la montaña de huevos en medio (Pets.ShopPosition), la
-- tienda y el gimnasio a los lados, y una plaza de aparición delante de cada fila de
-- obras, con una fuente a cada lado.
Config.Center = {
	SpawnZ = 58, -- plazas de aparición en (0, ±SpawnZ)
	Fountain = Vector3.new(46, 0, 60), -- fuentes en (±X, ±Z)
	Board = Vector3.new(21, 11, 38), -- paneles de los mejores: uno junto a cada plaza de aparición
}

Config.Shop = {
	Position = Vector3.new(74, 0, 0), -- centro de la tienda; la puerta mira a la montaña de huevos (-X)
	Size = Vector3.new(60, 34, 64), -- ancho (hacia el fondo), alto y largo. Tiene 2 pisos:
	-- abajo mazos (izquierda) y huevos (derecha); arriba, en un altillo, lo de rebirth
	Upstairs = 12, -- el altillo empieza a esta distancia del centro, hacia el fondo...
	UpstairsHeight = 18, -- ...y su suelo está a esta altura
	ConsumableBundles = { 1, 5 }, -- se puede comprar de 1 en 1 o de 5 en 5
}

-- Bloque dorado: uno por edificio, en la planta baja. ¡Rómpelo tú para ganar el premio!
-- Premio = esta parte de la recompensa del contrato
Config.GoldBonusShare = 0.25

-- Construcción
Config.Building = {
	CellSize = 4, -- ancho y fondo de cada bloque (studs)
	WallHeight = 4, -- alto de cada bloque de pared
	WallThickness = 1, -- grosor de las paredes (las esquinas son pilares macizos)
	WallBlocksPerFloor = 2, -- bloques de pared apilados por planta
	SlabHeight = 1, -- grosor del suelo/techo
	WindowChance = 0.25, -- probabilidad de que un bloque de pared sea ventana
	MaxParts = 340, -- límite de piezas por edificio (rendimiento en móvil)
	FurniturePerFloor = 3, -- muebles por planta
	MaxFurnitureParts = 70, -- límite de piezas de muebles por edificio
	WallHealth = 2,
	SlabHealth = 2,
	WindowHealth = 1,
	-- Parcelas: 8 obras, una por jugador, en dos filas a los lados de la plaza
	PlotPositions = {
		Vector3.new(-105, 0, -118),
		Vector3.new(-35, 0, -118),
		Vector3.new(35, 0, -118),
		Vector3.new(105, 0, -118),
		Vector3.new(-105, 0, 118),
		Vector3.new(-35, 0, 118),
		Vector3.new(35, 0, 118),
		Vector3.new(105, 0, 118),
	},
	PlotHalfSize = 26, -- cada parcela mide 52x52 studs
}

-- Demolición
Config.Demolition = {
	CompletePercent = 0.8, -- 80% destruido = contrato completado
	ImpactSpeed = 30, -- velocidad a la que un trozo que cae rompe lo que toca
	CheckInterval = 0.5, -- cada cuánto se calcula el progreso (segundos)
	DebrisLifetime = 10, -- segundos que duran los escombros sueltos
	MaxLooseDebris = 150, -- si hay más escombros que esto, se borran los más viejos
	NextBuildingDelay = 5, -- segundos hasta que aparece el siguiente edificio
}

-- Física de la demolición
Config.Physics = {
	MaxOverhang = 3, -- pasos en horizontal que aguanta un bloque sin apoyo debajo
	CollapseBatch = 25, -- bloques que se sueltan por vuelta (derrumbe en cascada)
	DetachShrink = 0.96, -- al soltarse, el bloque encoge un poco para no atascarse
	Spin = 8, -- giro que reciben los bloques que salen volando
	FragmentScatter = 12, -- fuerza con la que se separan los trozos
	MaxFragments = 160, -- límite de trozos a la vez (rendimiento)
	FragmentLifetime = 6, -- segundos que duran los trozos
}

-- Golpe crítico: de vez en cuando, un golpe de mazo hace más daño
Config.Crit = { Chance = 0.1, Multiplier = 2 }

-- Combos: golpes seguidos rompiendo bloques suben el multiplicador
Config.Combo = {
	Window = 2, -- segundos para seguir el combo
	BlocksPerLevel = 5, -- cada 5 bloques seguidos, +1 al multiplicador
	MaxMultiplier = 5,
}

-- Estadísticas: suben de nivel con experiencia (XP).
--   Fuerza:      más daño con todo. Solo se entrena en el GIMNASIO (cada máquina nueva, más rápido).
--   Resistencia: tu estamina para esprintar (más y se recarga antes). Sube sola corriendo.
-- (Velocidad ya no existe: lo que tuviera una partida guardada se ignora.)
Config.Stats = {
	Order = { "Fuerza", "Resistencia" },
	MaxLevel = 300,
	Info = {
		Fuerza = { icon = "💪", how = "Entrena en las máquinas del GIMNASIO" },
		Resistencia = { icon = "❤️", how = "Corre (Shift o el botón 🏃): sube sola" },
	},
	DamagePerStrength = 0.04, -- +4 % de daño por nivel de Fuerza...
	StrengthBoost = 1.025, -- ...y desde el nivel 20, además ×1,025 por nivel (Config.StrengthMultiplier)
	StaminaPerLevel = 5, -- +5 de stamina máxima por nivel de Resistencia
	RegenPerLevel = 0.02, -- +2 % de recarga de stamina por nivel de Resistencia
	XpPerSprintSecond = 1, -- XP de Resistencia por segundo esprintando
}

-- Cuánto multiplica tu Fuerza el daño (mazos, obreros...). Al principio sube poco a poco;
-- luego mucho: con rebirths altos, sin entrenar en el gimnasio no se avanza.
--   Fuerza 10 → x1,4 · 25 → x2,2 · 50 → x6 · 100 → x36 · 150 → x170 · 200 → x780
function Config.StrengthMultiplier(level: number): number
	local S = Config.Stats
	return (1 + (level - 1) * S.DamagePerStrength) * S.StrengthBoost ^ math.max(0, level - 20)
end

-- XP necesaria para pasar del nivel "level" al siguiente
function Config.XpToNext(level: number): number
	return math.floor(8 * level ^ 1.55)
end

-- Correr
Config.Sprint = {
	WalkSpeed = 16,
	SprintSpeed = 26, -- igual para todos
	BaseStamina = 100,
	Drain = 20, -- stamina por segundo esprintando
	Regen = 18, -- stamina por segundo descansando
	RegenDelay = 1, -- segundos sin correr antes de recuperar
	MinToRestart = 20, -- si te quedas a 0, necesitas esto para volver a correr
}

-- Rebirth: vuelves a empezar (dinero, mazos normales y contratos) a cambio de
-- ganar más dinero para siempre y poder comprar los mazos de rebirth.
-- Se conservan: mazos de rebirth, obreros, estadísticas, explosivos y récords.
-- Dificultad (como los juegos grandes: el coste crece mucho más que lo que ganas):
--   · cada rebirth los edificios son más duros (Hardness) y los mazos más caros
--   · el multiplicador de dinero crece cada vez menos
--   · la Fuerza del gimnasio es lo que te deja seguir avanzando
-- Simulado (20 contratos): rebirth 1 ≈ 60 min, el 2 ≈ 25 min y luego cada uno un poco más largo.
Config.Rebirth = {
	MoneyBonus = 0.6, -- dinero: x(1 + 0,6 × rebirths ^ 0,8) → x1,6 · x2,04 · x2,44 ... x4,8 con 10
	MoneyCurve = 0.8,
	XpBonus = 0.25, -- +25 % de XP de entrenamiento por cada rebirth
	BaseCost = 300000, -- dinero que necesitas para el primer rebirth
	CostGrowth = 1.8, -- cada rebirth cuesta esto × el anterior...
	FirstHardness = 5, -- con 1 rebirth, los bloques aguantan x5...
	HardnessGrowth = 1.3, -- ...y cada rebirth más, x1,3 otra vez
	LateFrom = 8, -- desde este rebirth suben más despacio (si no, sería imposible seguir):
	LateCostGrowth = 1.3,
	LateHardnessGrowth = 1.15,
	HammerShare = 0.5, -- un mazo de rebirth cuesta la mitad del rebirth que lo desbloquea
}

-- Lo que cuesta hacer el rebirth número rebirths + 1
function Config.RebirthCost(rebirths: number): number
	local R = Config.Rebirth
	local cost = R.BaseCost * R.CostGrowth ^ math.min(rebirths, R.LateFrom) * R.LateCostGrowth ^ math.max(0, rebirths - R.LateFrom)
	local magnitude = 10 ^ (math.floor(math.log10(cost)) - 1)
	return math.floor(cost / magnitude + 0.5) * magnitude
end

-- Multiplicador de dinero según los rebirths
function Config.MoneyMultiplier(rebirths: number): number
	local R = Config.Rebirth
	return math.floor((1 + R.MoneyBonus * rebirths ^ R.MoneyCurve) * 100 + 0.5) / 100
end

-- Lo duros que son los edificios con esos rebirths (multiplica la vida de los bloques)
function Config.RebirthHardness(rebirths: number): number
	local R = Config.Rebirth
	if rebirths <= 0 then
		return 1
	end
	local hardness = R.FirstHardness * R.HardnessGrowth ^ (math.min(rebirths, R.LateFrom) - 1) * R.LateHardnessGrowth ^ math.max(0, rebirths - R.LateFrom)
	return math.floor(hardness * 10 + 0.5) / 10
end

-- Precio de los mazos de rebirth: la mitad del rebirth que los desbloquea (fijo: no sube después)
for _, hammer in ipairs(Config.Hammers) do
	if hammer.rebirths > 0 then
		hammer.price = nice(Config.RebirthCost(hammer.rebirths) * Config.Rebirth.HammerShare)
	end
end

-- El contrato tal y como se construye para alguien con esos rebirths (más duro)
function Config.ContractFor(index: number, rebirths: number)
	local contract = table.clone(Config.Contracts[math.clamp(index, 1, #Config.Contracts)])
	contract.toughness = (contract.toughness or 1) * Config.RebirthHardness(rebirths)
	return contract
end

-- Precio real de una herramienta: los mazos normales suben con tus rebirths (ganas más y
-- los edificios son más duros, así que también cuestan más). El resto, su precio.
function Config.ToolPrice(tool, rebirths: number?): number
	if tool.kind ~= "hammer" or (tool.price or 0) == 0 or (rebirths or 0) <= 0 or (tool.rebirths or 0) > 0 then
		return tool.price or 0
	end
	return nice(tool.price * Config.MoneyMultiplier(rebirths :: number) * Config.RebirthHardness(rebirths :: number))
end

-- Cada rebirth cambia el estilo de los edificios. Al acabar la lista, vuelve al principio.
-- Los materiales de cada estilo están en BuildingService (THEMES, con el mismo id).
Config.RebirthThemes = {
	{ id = "neon", name = "NEÓN", color = Color3.fromRGB(110, 235, 255) },
	{ id = "hielo", name = "HIELO", color = Color3.fromRGB(190, 230, 255) },
	{ id = "lava", name = "LAVA", color = Color3.fromRGB(255, 140, 60) },
	{ id = "oro", name = "ORO", color = Color3.fromRGB(255, 215, 80) },
}

-- Estilo de los edificios con esos rebirths (nil = el normal, sin rebirths)
function Config.RebirthTheme(rebirths: number)
	return rebirths > 0 and Config.RebirthThemes[(rebirths - 1) % #Config.RebirthThemes + 1] or nil
end

-- ROMPER CON AMIGOS (FriendService): ayudantes por obra, extra por ir juntos (0.15 = +15 %
-- en el dinero de los bloques y en la paga del contrato) y segundos para aceptar
Config.Crew = { MaxHelpers = 3, Bonus = 0.15, InviteSeconds = 30, MinShare = 0.05 }
-- Premio por invitar (ReferralService): si alguien entra por tu invitación, los dos ganáis
-- huevos especiales. El invitado cobra tras jugar Minutes minutos su primera vez.
Config.Referral = { Minutes = 5, Eggs = 2, EggPower = 3, MaxRewards = 25 }

-- EDIFICIOS RAROS POR SORPRESA: a veces el contrato sale con otro aspecto, brillos,
-- un cartel encima y más premio (reward = multiplica la paga del contrato y de cada bloque).
-- floors = plantas de más (el gigante). Lo pinta BuildingService (makeRare).
Config.RareBuildings = {
	Chance = 0.08, -- 8 % de los edificios (nunca el primero de un jugador nuevo)
	List = {
		{ id = "gigante", name = "GIGANTE", icon = "🏢", reward = 2, floors = 2, color = Color3.fromRGB(255, 196, 40) },
		{ id = "embrujado", name = "EMBRUJO", icon = "👻", reward = 3, color = Color3.fromRGB(140, 255, 120) },
		{ id = "caramelo", name = "CARAMELO", icon = "🍬", reward = 3, color = Color3.fromRGB(255, 140, 200) },
		{ id = "arcoiris", name = "ARCOÍRIS", icon = "🌈", reward = 4, color = Color3.fromRGB(150, 220, 255) },
	},
}

-- Estrellas de rebirth: "⭐⭐", y a partir de 4, "⭐x4"
function Config.RebirthStars(rebirths: number): string
	return rebirths > 3 and "⭐x" .. rebirths or string.rep("⭐", rebirths)
end

-- Cofre de obra: a veces hay uno dentro del edificio. Se ve brillar a través de las paredes.
Config.Chest = {
	Chance = 0.25, -- probabilidad en cada edificio
	Hits = 3, -- golpes de mazo para abrirlo (una explosión lo abre de una vez)
	MoneyShare = 0.5, -- premio en dinero = esta parte de la recompensa del contrato
	MinMoney = 50,
	ItemChance = 0.35, -- probabilidad de que dé explosivos en vez de dinero
}

-- AUTO-GOLPE: el mazo golpea solo mientras miras tu obra, al mismo ritmo que a mano.
-- Se desbloquea al llegar a este nivel o con el primer rebirth (así no se pierde al hacerlo).
Config.AutoSwing = { Level = 9, Rebirths = 1 }

function Config.HasAutoSwing(player: Player): boolean
	return (player:GetAttribute("Level") or 1) >= Config.AutoSwing.Level
		or (player:GetAttribute("Rebirths") or 0) >= Config.AutoSwing.Rebirths
end

-- Bonus de amigos: más dinero por cada amigo de Roblox en el mismo servidor
Config.Friends = { Bonus = 0.1, Max = 0.3 }

function Config.FriendBonus(friends: number): number
	return math.min(friends * Config.Friends.Bonus, Config.Friends.Max)
end

-- Regalo diario: entra cada día para ganar más. Si fallas un día, vuelves al día 1.
-- Ciclo de 7 días que se repite; cada semana seguida, todo x1,25 más (hasta x2).
--   share = dinero: esta parte de lo que paga tu contrato (más tus rebirths)
--   eggs = huevos (eggPower: cuánto mejores que los de los regalos por jugar)
--   items = explosivos · luck = minutos de suerte x2
Config.Daily = {
	{ share = 4 },
	{ share = 6, items = { Dinamita = 3 } },
	{ share = 8, eggs = 2 },
	{ share = 12, items = { Dinamita = 5, Bola = 2 }, luck = 10 },
	{ share = 16, eggs = 3, eggPower = 2 },
	{ share = 20, items = { Bola = 5 }, luck = 15 },
	{ share = 30, eggs = 8, eggPower = 5, luck = 30, items = { Dinamita = 10, Bola = 5 } }, -- ¡el gordo!
}
Config.DailyWeekBonus = 0.25 -- +25 % por cada semana completa de racha...
Config.DailyWeekMax = 2 -- ...hasta x2

-- Lo que vale el regalo del día "streak" de la racha (1, 2, 3...): el premio y el multiplicador
function Config.DailyPrize(streak: number)
	local week = math.floor((math.max(streak, 1) - 1) / #Config.Daily)
	return Config.Daily[(math.max(streak, 1) - 1) % #Config.Daily + 1], math.min(Config.DailyWeekMax, 1 + week * Config.DailyWeekBonus)
end

-- Racha de gimnasio: haz Reps repeticiones en un día y la racha sube (si fallas un día, a 0).
-- Premio al completar el día: huevos, suerte y entrenas más rápido el resto del día.
Config.GymStreak = {
	Reps = 200,
	XpBonus = 0.1, -- +10 % de Fuerza en el gimnasio por día de racha (hasta MaxDays)...
	MaxDays = 10, -- ...es decir, hasta +100 %
	Eggs = 1, -- huevos: 1 + 1 cada 2 días de racha (hasta 5)
	LuckMinutes = 5, -- minutos de suerte por día de racha (hasta 30)
}

-- Regalos por jugar: se desbloquean con los minutos jugados hoy (cada día empiezan de cero).
--   share = dinero: esta parte de lo que paga tu contrato · eggs = huevos (Pets.GiftEgg)
--   items = explosivos · luck = minutos de suerte x2
--   hammer = un mazo, solo la primera vez (quien ya lo tiene, recibe el dinero de share)
Config.PlayGifts = {
	{ minutes = 1, share = 2 },
	{ minutes = 3, eggs = 1 },
	{ minutes = 6, items = { Dinamita = 2 } },
	{ minutes = 10, share = 6, hammer = "MazoReloj" },
	{ minutes = 15, eggs = 3 },
	{ minutes = 22, items = { Bola = 2 } },
	{ minutes = 30, share = 16 },
	{ minutes = 45, eggs = 3, luck = 10 },
}

-- Obreros: se contratan en la tienda, te siguen y golpean solos tu obra.
-- damage = daño a UN bloque por golpe (tu Fuerza también lo sube)
-- share = parte del daño de tu MEJOR mazo que se suma: así sirven también en los edificios duros
-- income = sueldo fijo que te da cada WorkerRules.PayEvery segundos, estés donde estés
Config.Workers = {
	-- Son un REFUERZO: cada uno pega flojo y despacio (share = parte de tu mejor mazo).
	-- Todo el equipo junto queda por debajo de lo que sacas tú golpeando.
	-- rebirths = los que necesitas para contratarlo
	{ id = "Ayudante", name = "Ayudante", avatar = "Obrero1", hammer = "MazoMadera", damage = 2, share = 0.1, cooldown = 1.7, price = 500, income = 5, rebirths = 0, color = Color3.fromRGB(225, 225, 235) },
	{ id = "Picapedrero", name = "Picapedrero", avatar = "Obrero2", hammer = "MazoAcero", damage = 3, share = 0.14, cooldown = 1.6, price = 3000, income = 20, rebirths = 0, color = Color3.fromRGB(120, 225, 130) },
	{ id = "Forzudo", name = "Forzudo", avatar = "Obrero3", hammer = "MazoRubi", damage = 4.5, share = 0.18, cooldown = 1.5, price = 20000, income = 80, rebirths = 0, color = Color3.fromRGB(110, 185, 255) },
	{ id = "Veterano", name = "Veterano", avatar = "Obrero1", hammer = "MazoLava", damage = 8, share = 0.22, cooldown = 1.45, price = 150000, income = 300, rebirths = 1, color = Color3.fromRGB(215, 140, 255) },
	{ id = "Leyenda", name = "Leyenda", avatar = "Obrero2", hammer = "MazoSolar", damage = 15, share = 0.27, cooldown = 1.4, price = 1200000, income = 1200, rebirths = 3, color = Color3.fromRGB(255, 205, 60) },
	{ id = "Titan", name = "Titán", avatar = "Obrero3", hammer = "MazoCyber", damage = 25, share = 0.32, cooldown = 1.35, price = 10000000, income = 5000, rebirths = 6, color = Color3.fromRGB(255, 110, 80) },
}
Config.WorkerRules = {
	Max = 3, -- obreros a la vez (con el pase Obrero, uno más)
	ExtraAtRebirths = { 1, 3 }, -- y uno más al llegar a cada uno de estos rebirths
	PayEvery = 10, -- segundos entre sueldos
	Speed = 18, -- studs por segundo
	SwingDelay = 0.25, -- desde que levantan el mazo hasta que golpea
	CopyCost = 1.5, -- cada obrero repetido del mismo rango cuesta x1.5 que el anterior
}
-- CASCO DE OBRA de los obreros, hecho con piezas redondeadas: cúpula, tres nervios,
-- ala y visera. Sustituye al casco que traían los modelos, que no encajaba en la cabeza.
-- Se pone una vez en cada modelo de ReplicatedStorage.Personas (en el cliente).
-- Medidas en studs desde el centro de la cabeza (-Z = la cara): { tamaño, sitio, claro }
local HELMET_TILT = CFrame.Angles(math.rad(5), 0, 0) -- un poco hacia atrás: se ven los ojos
local HELMET = {
	{ Vector3.new(1.48, 0.86, 1.6), Vector3.new(0, 0.54, 0.02) }, -- cúpula
	{ Vector3.new(0.24, 0.9, 1.64), Vector3.new(0, 0.55, 0.02), true }, -- nervio del centro
	{ Vector3.new(0.14, 0.78, 1.48), Vector3.new(-0.36, 0.55, 0.02), true }, -- nervios de los lados
	{ Vector3.new(0.14, 0.78, 1.48), Vector3.new(0.36, 0.55, 0.02), true },
	{ Vector3.new(1.76, 0.2, 1.88), Vector3.new(0, 0.42, 0.02) }, -- ala (más arriba: se ven los ojos)
	{ Vector3.new(1.3, 0.16, 0.9), Vector3.new(0, 0.42, -0.72) }, -- visera
}
Config.HelmetColor = Color3.fromRGB(255, 200, 40)

-- Pinta el casco (los nervios, algo más claros)
function Config.PaintHelmet(model: Model, color: Color3)
	for _, part in ipairs(model:GetChildren()) do
		if part:IsA("BasePart") and part.Name == "Casco" then
			part.Color = part:GetAttribute("Claro") and color:Lerp(Color3.new(1, 1, 1), 0.4) or color
		end
	end
end

function Config.FixHelmet(model: Model)
	local head = model:FindFirstChild("Head")
	if not head or model:GetAttribute("CascoNuevo") then
		return
	end
	model:SetAttribute("CascoNuevo", true)
	local had = false
	for _, item in ipairs(model:GetDescendants()) do
		if item.Name == "Casco" then
			had = true
			item:Destroy()
		end
	end
	if not had then
		return -- los peatones no llevan
	end
	for _, piece in ipairs(HELMET) do
		local offset = HELMET_TILT * CFrame.new(piece[2])
		local part = Instance.new("Part")
		part.Name = "Casco"
		part.Size = piece[1]
		part.Material = Enum.Material.SmoothPlastic
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CFrame = head.CFrame * offset
		part:SetAttribute("Claro", piece[3])
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere -- ovalada, del tamaño de la pieza
		mesh.Parent = part
		local weld = Instance.new("Weld")
		weld.Part0 = head
		weld.Part1 = part
		weld.C0 = offset
		weld.Parent = part
		part.Parent = model
	end
	Config.PaintHelmet(model, Config.HelmetColor)
end

-- Precio de un obrero (tier) para alguien que ya tiene estos (lista de rangos)
function Config.WorkerPrice(tier: number, owned: { number }): number
	local copies = 0
	for _, t in ipairs(owned) do
		if t == tier then
			copies += 1
		end
	end
	return math.floor(Config.Workers[tier].price * Config.WorkerRules.CopyCost ^ copies)
end
-- Dinero que ganan los obreros mientras no estás conectado
Config.Offline = {
	Share = 0.5, -- parte de lo que ganarían contigo dentro
	MaxSeconds = 8 * 3600, -- como mucho, 8 horas
	MinSeconds = 60, -- menos de esto no cuenta
	BlockHealth = 2, -- vida media de un bloque (× la resistencia del edificio)
	WalkSeconds = 0.8, -- lo que tardan en ir de un bloque a otro
}

-- Camino de un obrero de "from" a "to" rodeando el edificio por sus esquinas.
-- ring = distancia del centro a cada lado por donde se anda.
-- Devuelve la lista de puntos (el último es "to") y lo que mide.
function Config.WorkerRoute(center: Vector3, ring: Vector3, from: Vector3, to: Vector3): ({ Vector3 }, number)
	local FLAT = Vector3.new(1, 0, 1)
	from, to = from * FLAT, to * FLAT
	local function blocked(a: Vector3, b: Vector3): boolean
		local enter, leave = 0, 1
		for _, axis in ipairs({ "X", "Z" }) do
			local start, move, limit = a[axis] - center[axis], b[axis] - a[axis], ring[axis] - 0.5
			if math.abs(move) < 1e-4 then
				if math.abs(start) >= limit then
					return false
				end
			else
				local t1, t2 = (-limit - start) / move, (limit - start) / move
				enter = math.max(enter, math.min(t1, t2))
				leave = math.min(leave, math.max(t1, t2))
			end
		end
		return enter < leave
	end
	if not blocked(from, to) then
		return { to }, (to - from).Magnitude
	end
	local corners = {}
	for i, sign in ipairs({ Vector3.new(1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1), Vector3.new(-1, 0, 1) }) do
		corners[i] = center * FLAT + ring * sign
	end
	local best, bestLength = { to }, math.huge
	local function try(points)
		local length, at = 0, from
		for _, point in ipairs(points) do
			if blocked(at, point) then
				return
			end
			length += (point - at).Magnitude
			at = point
		end
		if length < bestLength then
			best, bestLength = points, length
		end
	end
	for i = 1, 4 do
		try({ corners[i], to })
		try({ corners[i], corners[i % 4 + 1], to })
		try({ corners[i], corners[(i - 2) % 4 + 1], to })
	end
	if bestLength == math.huge then
		bestLength = (to - from).Magnitude -- está dentro: en línea recta
	end
	return best, bestLength
end

-- PASES DE JUEGO (se pagan con Robux). Con id = 0 el pase está apagado: no sale en la tienda.
-- Al publicar, crea el pase en create.roblox.com con este precio (price, en Robux) y pon aquí su número.
-- stand = en qué puesto se vende: "tienda" (junto a la escalera de la tienda), "huevos" (al lado de Lola) o
-- "tienda huevos" (en los dos). Vale igual para los productos de abajo.
Config.GamePasses = {
	{ key = "Dinero", stand = "tienda", id = 2129337279, price = 399, icon = "💰", name = "Doble dinero", text = "Ganas el doble de dinero con todo, siempre" },
	{ key = "VIP", stand = "tienda", id = 2129325232, price = 299, icon = "⭐", name = "VIP", text = "Mazo VIP exclusivo, +10 % de dinero y etiqueta VIP dorada" },
	{ key = "Mascotas", stand = "huevos", id = 2132316830, price = 199, icon = "🐾", name = "+2 mascotas", text = "Lleva 2 mascotas más contigo, siempre" },
	{ key = "Obrero", stand = "tienda", id = 2132592567, price = 149, icon = "👷", name = "Un obrero más", text = "Tu equipo puede tener un obrero más, siempre" },
}
Config.PassMoney = 2 -- por cuánto multiplica el dinero el pase Dinero
Config.VipMoney = 1.1 -- y el pase VIP

-- PRODUCTOS (se pagan con Robux cada vez). Igual que los pases: con id = 0 están apagados.
-- Al publicar, créalos en create.roblox.com (Productos de desarrollador) y pon aquí su número.
--   money = dinero que da al momento: cantidad fija, igual para todos (sin multiplicadores)
--   eggs/eggPower = huevos de regalo · luck = minutos de suerte · once = solo se puede comprar una vez
--   random = da premios al azar (huevos o suerte): en los países donde eso no se puede
--   comprar (PolicyService), ni se enseña ni se da (RewardService y Shop.client.lua). El dinero
--   también lo lleva: con él se compran huevos, y para Roblox eso cuenta como pagar por azar
Config.DevProducts = {
	{ key = "Inicio", stand = "tienda huevos", id = 3750115207, price = 49, icon = "🎁", name = "Pack de inicio", text = "20.000 $, 3 huevos buenos y 15 min de suerte. ¡Solo una vez!", once = true, money = 20000, eggs = 3, eggPower = 3, luck = 15, random = true },
	{ key = "Suerte", stand = "huevos", id = 3750115374, price = 39, icon = "🍀", name = "Poción de suerte", text = "15 min: el DOBLE de probabilidad de mascota Legendaria, Mítica y Secreta", luck = 15, random = true },
	{ key = "Dinero1", stand = "tienda", id = 3750115381, price = 25, icon = "💵", name = "Saco de dinero", text = "Dinero al momento", money = 25000, random = true },
	{ key = "Dinero2", stand = "tienda", id = 3750115386, price = 99, icon = "💰", name = "Caja de dinero", text = "x6 el saco, al momento", money = 150000, random = true },
	{ key = "Dinero3", stand = "tienda", id = 3750115520, price = 299, icon = "🏦", name = "Cámara acorazada", text = "x20 el saco, al momento", money = 500000, random = true },
}
-- El pack de inicio se ofrece solo (Shop.client): una vez al día, hasta comprarlo o hacer un rebirth
Config.StarterOfferMinutes = 4 -- minutos desde que entras
Config.StarterOfferLevel = 2 -- y con al menos un edificio derribado

-- INSIGNIAS de Roblox de cada logro (los ids de Config.Achievements). 0 = apagada.
Config.Badges = {
	bloques1 = 0,
	bloques2 = 0,
	bloques3 = 0,
	edificios1 = 0,
	edificios2 = 0,
	edificios3 = 0,
	dinero1 = 0,
	dinero2 = 0,
	dinero3 = 0,
	mazos1 = 0,
	mazos2 = 0,
	obreros1 = 0,
	fuerza1 = 0,
	fuerza2 = 0,
	rebirths1 = 0,
	rebirths2 = 0,
}

-- ¿Tiene este pase ahora mismo? (el atributo "Pases" lo pone PassService)
function Config.HasPass(player: Player, key: string): boolean
	return string.find("," .. (player:GetAttribute("Pases") or "") .. ",", "," .. key .. ",", 1, true) ~= nil
end

function Config.MaxWorkers(player: Player): number
	local max = Config.WorkerRules.Max + (Config.HasPass(player, "Obrero") and 1 or 0)
	for _, rebirths in ipairs(Config.WorkerRules.ExtraAtRebirths) do
		max += (player:GetAttribute("Rebirths") or 0) >= rebirths and 1 or 0
	end
	return max
end

-- Hora dorada: cada Every segundos de reloj, Duration segundos de dinero x Multiplier
Config.GoldenHour = { Every = 15 * 60, Duration = 2 * 60, Multiplier = 2 }
-- Hora de la suerte: igual, pero con más probabilidad de mascotas raras (empieza Offset segundos después)
Config.LuckyHour = { Every = 20 * 60, Duration = 3 * 60, Offset = 7 * 60, Multiplier = 2 }

-- Logros: cada uno se cobra una vez. stat = lo que cuenta (ver AchievementService)
Config.Achievements = {
	{ id = "bloques1", stat = "bloques", goal = 100, reward = 100, icon = "🧱", name = "Rompe 100 bloques" },
	{ id = "bloques2", stat = "bloques", goal = 1000, reward = 1500, icon = "🧱", name = "Rompe 1.000 bloques" },
	{ id = "bloques3", stat = "bloques", goal = 10000, reward = 20000, icon = "🧱", name = "Rompe 10.000 bloques" },
	{ id = "edificios1", stat = "edificios", goal = 3, reward = 200, icon = "🏠", name = "Demuele 3 edificios" },
	{ id = "edificios2", stat = "edificios", goal = 15, reward = 3000, icon = "🏢", name = "Demuele 15 edificios" },
	{ id = "edificios3", stat = "edificios", goal = 50, reward = 25000, icon = "🏰", name = "Demuele 50 edificios" },
	{ id = "dinero1", stat = "dinero", goal = 1000, reward = 200, icon = "💰", name = "Gana 1.000 $ en total" },
	{ id = "dinero2", stat = "dinero", goal = 100000, reward = 10000, icon = "💰", name = "Gana 100.000 $ en total" },
	{ id = "dinero3", stat = "dinero", goal = 1000000, reward = 50000, icon = "💎", name = "Gana 1 millón de $ en total" },
	{ id = "mazos1", stat = "mazos", goal = 3, reward = 300, icon = "🔨", name = "Ten 3 mazos" },
	{ id = "mazos2", stat = "mazos", goal = 10, reward = 5000, icon = "🔨", name = "Ten 10 mazos" },
	{ id = "obreros1", stat = "obreros", goal = 3, reward = 1000, icon = "👷", name = "Ten 3 obreros" },
	{ id = "fuerza1", stat = "fuerza", goal = 5, reward = 250, icon = "💪", name = "Llega a Fuerza 5" },
	{ id = "fuerza2", stat = "fuerza", goal = 25, reward = 10000, icon = "💪", name = "Llega a Fuerza 25" },
	{ id = "rebirths1", stat = "rebirths", goal = 1, reward = 5000, icon = "🔁", name = "Haz tu primer rebirth" },
	{ id = "rebirths2", stat = "rebirths", goal = 5, reward = 50000, icon = "🔁", name = "Haz 5 rebirths" },
}

-- Códigos: se escriben en el botón 🎟️ CÓDIGOS. Cada uno se canjea una vez.
-- Para añadir uno nuevo, copia una línea y cambia el texto (en MAYÚSCULAS).
Config.Codes = {
	DEMOLEDORES = { money = 500 },
	MAZAZO = { items = { Dinamita = 3 } },
	BOLAGIGANTE = { items = { Bola = 2 } },
	PALACIODORADO = { money = 2500 },
}

-- Siguiente mazo normal más potente que los que ya tiene (owned = "MazoMadera,MazoPiedra…")
function Config.NextHammer(owned: string?)
	local has = {}
	for id in string.gmatch(owned or "", "[^,]+") do
		has[id] = true
	end
	local candidate = nil
	for _, hammer in ipairs(Config.HammersByPower) do -- de menos a más potente
		if hammer.vip then
			continue -- el VIP no cuenta: no se compra con dinero
		elseif has[hammer.id] then
			candidate = nil
		elseif hammer.rebirths == 0 and not hammer.gift and not candidate then
			candidate = hammer
		end
	end
	return candidate
end

-- 1234567 → "1.23M", 45678 → "45.678": que se lea bien aunque sea mucho dinero
function Config.FormatMoney(value: number): string
	value = math.floor(value)
	if value >= 1e9 then
		return string.format("%.2fB", value / 1e9)
	elseif value >= 1e6 then
		return string.format("%.2fM", value / 1e6)
	end
	local text = tostring(value)
	while true do
		local replaced, count = string.gsub(text, "^(%d+)(%d%d%d)", "%1.%2")
		text = replaced
		if count == 0 then
			break
		end
	end
	return text
end

-- Volumen general de los efectos (1 = normal, 0.5 = la mitad)
Config.SoundVolume = 0.35

-- Música de fondo (biblioteca APM, con licencia para juegos de Roblox)
Config.Music = {
	"rbxassetid://1837324424", -- Stepping Up
	"rbxassetid://9038367768", -- Funky Disco Beats
	"rbxassetid://1843404009", -- Happy Song
	"rbxassetid://1837324500", -- Sunrise Workout
}

-- Sonidos (ids de la Creator Store de Roblox)
-- Sonido de ambiente en bucle (Vida.client.lua). "" = apagado
Config.Ambience = {
	-- Biblioteca oficial de Roblox (Pro Sound Effects), como Config.Sounds
	Birds = "rbxassetid://9112831284", -- pájaros de parque (36 s en bucle)
	Sea = "rbxassetid://9119677305", -- olas (40 s)
	Fountain = "rbxassetid://9120557629", -- agua de la fuente (36 s)
	Wings = "rbxassetid://9113444620", -- palomas que salen volando (corto, sin bucle)
}
Config.Sounds = {
	Hit = "rbxassetid://9119049891",
	Break = "rbxassetid://9118588165",
	Debris = "rbxassetid://9118691958",
	Glass = "rbxassetid://9120369181",
	Explosion = "rbxassetid://138533090376585",
	-- Biblioteca oficial de Roblox (Pro Sound Effects y APM): se pueden usar en cualquier juego
	Click = "rbxassetid://9119717523", -- botones
	Cash = "rbxassetid://9113728049", -- comprar
	Sparkle = "rbxassetid://9126073001", -- premios y bloques dorados
	Swing = "rbxassetid://9120972444", -- mazo al aire
	Win = "rbxassetid://1844584698", -- edificio demolido
	LevelUp = "rbxassetid://1845411858", -- rebirth
}

-- Guardado
Config.DataStoreName = "Demoledores_v2" -- v2: nueva progresión (empieza de cero)
Config.AutoSaveInterval = 120

return Config
