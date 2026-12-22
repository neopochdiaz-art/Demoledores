--[[
	GymService: el GIMNASIO DE OBRA (Config.Gym), al oeste del parque.

	- Puestos compartidos (sacos, neumático, sentadilla, dominadas y banca), dos de cada.
	  Con el ProximityPrompt te colocas; cada repetición (Remotes.GymLift) da
	  Fuerza = xp de tu pesa × mult del puesto × combo. Los mejores piden Fuerza o rebirths.
	- Combo: repeticiones seguidas (sin pararte) suben un +1 % cada una, hasta +50 %.
	- Todos ven a todos: animación de esfuerzo, la carga sube y baja, polvo y golpe
	  metálico al soltarla, y "+N 💪" encima de cada jugador.
	- Decorado de obra: andamios con banderines y guirnaldas de luces, espejos, grúa con
	  una pesa colgando, contenedor-vestuario, estanterías de mancuernas y focos.
	- Marcador "MÁS FUERTES DEL SERVIDOR", Toño el entrenador y Bruno, que vende pesas
	  (abre la pestaña PESAS del inventario: Gym.client.lua).
	- Atributos del jugador: Puesto (nombre del puesto) y PuestoMult.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local ShopService = require(script.Parent.ShopService)
local PetService = require(script.Parent.PetService)
local RewardService = require(script.Parent.RewardService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local GymService = {}

local G = Config.Gym
local C = CFrame.new(G.Position) -- +X = la entrada
local RGB = Color3.fromRGB
local M = Enum.Material
local UP = CFrame.Angles(0, 0, math.rad(90)) -- cilindro de pie
local STEEL, YELLOW, ORANGE, DARK = RGB(150, 158, 170), RGB(255, 196, 40), RGB(245, 120, 30), RGB(40, 42, 50)
local BLACK, RED, CREAM = RGB(25, 25, 30), RGB(200, 40, 50), RGB(230, 222, 205)
local TIER = { RGB(120, 200, 110), RGB(90, 170, 255), RGB(255, 196, 40), RGB(255, 120, 60), RGB(190, 90, 255) }
local COMBO_GAP = 1.6 -- segundos sin levantar que rompen el combo
local COMBO_MAX = 50 -- +1 % por repetición seguida, hasta +50 %

local model = Instance.new("Model")
model.Name = "Gimnasio"

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, props): BasePart
	local p = Instance.new((props and props.Wedge) and "WedgePart" or "Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = M.SmoothPlastic
	p.Size = size
	p.CFrame = cf
	p.Color = color
	for k, v in pairs(props or {}) do
		if k ~= "Wedge" then
			p[k] = v
		end
	end
	p.Parent = model
	return p
end
local function tube(a: Vector3, b: Vector3, thick: number?, color: Color3?)
	local length = (b - a).Magnitude
	return part("Tubo", Vector3.new(length, thick or 0.45, thick or 0.45), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), color or STEEL, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
end
local function ball(cf: CFrame, size: number, color: Color3, props)
	local p = part("Bola", Vector3.one * size, cf, color, props)
	p.Shape = Enum.PartType.Ball
	return p
end
local function weld(to: BasePart, p: BasePart)
	p.Anchored = false
	p.CanCollide = false
	p.Massless = true
	local w = Instance.new("WeldConstraint")
	w.Part0 = to
	w.Part1 = p
	w.Parent = p
end
-- Disco de pesa con su agujero (un buje oscuro) mirando a lo largo del eje X de "cf"
local function disc(cf: CFrame, diameter: number, color: Color3, thick: number?): { BasePart }
	local d = part("Disco", Vector3.new(thick or 0.4, diameter, diameter), cf, color, { Shape = Enum.PartType.Cylinder })
	local rim = part("Borde", Vector3.new((thick or 0.4) + 0.04, diameter * 0.82, diameter * 0.82), cf, color:Lerp(Color3.new(0, 0, 0), 0.25), { Shape = Enum.PartType.Cylinder })
	local hub = part("Agujero", Vector3.new((thick or 0.4) + 0.08, diameter * 0.22, diameter * 0.22), cf, STEEL, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
	return { d, rim, hub }
end
-- Barra con discos a los lados (para la banca y la sentadilla). Devuelve la barra; lo demás va soldado.
local function barbell(cf: CFrame, length: number, diameter: number, color: Color3, plates: number): BasePart
	local bar = part("Carga", Vector3.new(length, 0.32, 0.32), cf, STEEL, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
	for _, side in ipairs({ -1, 1 }) do
		for k = 0, plates - 1 do
			for _, p in ipairs(disc(cf * CFrame.new(side * (length / 2 - 0.9 - k * 0.45), 0, 0), diameter - k * 0.35, color)) do
				weld(bar, p)
			end
		end
		weld(bar, part("Cierre", Vector3.new(0.25, 0.55, 0.55), cf * CFrame.new(side * (length / 2 - 1.25 - plates * 0.45 + 0.45), 0, 0), RED, { Shape = Enum.PartType.Cylinder }))
	end
	return bar
end

local function label(parent: Instance, text: string, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.LuckiestGuy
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
local function surface(target: BasePart, face: Enum.NormalId, ppm: number?): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = ppm or 40
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	gui.Parent = target
	return gui
end
local function write(target: BasePart, face: Enum.NormalId, lines, ppm: number?)
	local gui = surface(target, face, ppm)
	local labels = {}
	for _, line in ipairs(lines) do
		table.insert(labels, label(gui, line[1], {
			Position = UDim2.fromScale(0.04, line[2]),
			Size = UDim2.fromScale(0.92, line[3]),
			TextColor3 = line[4] or Color3.new(1, 1, 1),
			TextXAlignment = line[5] or Enum.TextXAlignment.Center,
		}))
	end
	return labels
end

------------------------------------------------------------------
-- El recinto
------------------------------------------------------------------

local W, D = G.Size.X, G.Size.Z
local function at(x: number, y: number, z: number): CFrame
	return C * CFrame.new(x, y, z)
end

-- Banderines y guirnalda de bombillas colgando entre dos puntos
local BUNTING = { RGB(255, 196, 40), RGB(235, 60, 50), RGB(60, 140, 255), RGB(70, 200, 90), RGB(255, 255, 255) }
local BULBS = { RGB(255, 220, 140), RGB(255, 180, 90) }
local function garland(from: Vector3, to: Vector3)
	local dir = (to - from).Unit
	local length = (to - from).Magnitude
	local normal = dir:Cross(Vector3.yAxis).Unit
	local count = math.floor(length / 2.4)
	for k = 1, count - 1 do
		local t = k / count
		local sag = math.sin(t * math.pi) * 0.9 -- cuelga un poco por el medio
		local spot = from:Lerp(to, t) - Vector3.new(0, sag, 0)
		part("Banderin", Vector3.new(0.9, 0.9, 0.06), CFrame.lookAt(spot - Vector3.new(0, 0.55, 0), spot - Vector3.new(0, 0.55, 0) + normal) * CFrame.Angles(0, 0, math.rad(45)), BUNTING[k % #BUNTING + 1], { CastShadow = false, CanCollide = false })
		if k % 2 == 0 then
			local bulb = ball(CFrame.new(spot - Vector3.new(0, 1.6, 0)), 0.45, BULBS[k % 4 == 0 and 1 or 2], { Material = M.Neon, CastShadow = false, CanCollide = false })
			if k % 6 == 0 then
				local light = Instance.new("PointLight")
				light.Range = 10
				light.Brightness = 0.8
				light.Color = RGB(255, 200, 130)
				light.Parent = bulb
			end
		end
	end
end

local function scaffold(from: Vector3, to: Vector3)
	local dir = (to - from).Unit
	local length = (to - from).Magnitude
	local steps = math.floor(length / 6)
	for k = 0, steps do
		local p = from + dir * (length * k / steps)
		tube(p, p + Vector3.new(0, 15, 0))
		part("Base", Vector3.new(1, 0.3, 1), CFrame.new(p + Vector3.new(0, 0.15, 0)), DARK, { Material = M.Metal })
		if k < steps then -- cruces en X entre los postes
			local q = from + dir * (length * (k + 1) / steps)
			tube(p + Vector3.new(0, 0.6, 0), q + Vector3.new(0, 7.4, 0), 0.25)
		end
	end
	for _, y in ipairs({ 0.4, 7.5, 15 }) do
		tube(from + Vector3.new(0, y, 0), to + Vector3.new(0, y, 0))
	end
	local middle = (from + to) / 2
	part("Tablon", Vector3.new(length, 0.4, 2.6), CFrame.lookAt(middle + Vector3.new(0, 7.8, 0), middle + Vector3.new(0, 7.8, 0) + dir) * CFrame.Angles(0, math.rad(90), 0), RGB(176, 126, 70), { Material = M.WoodPlanks })
	part("Red", Vector3.new(length, 6.4, 0.1), CFrame.lookAt(middle + Vector3.new(0, 11.3, 0), middle + Vector3.new(0, 11.3, 0) + dir) * CFrame.Angles(0, math.rad(90), 0), RGB(80, 190, 90), { Transparency = 0.45, CastShadow = false })
	garland(from + Vector3.new(0, 15, 0), to + Vector3.new(0, 15, 0))
end

-- Foco de obra en un poste, apuntando al centro
local function floodlight(x: number, z: number, height: number)
	part("Poste", Vector3.new(0.6, height, 0.6), at(x, height / 2, z), DARK, { Material = M.Metal })
	local pos = at(x, height, z).Position
	local aim = CFrame.lookAt(pos, G.Position) * CFrame.Angles(math.rad(-25), 0, 0)
	part("Carcasa", Vector3.new(2.8, 1.8, 1.2), aim * CFrame.new(0, 0, 0.5), YELLOW, { Material = M.Metal })
	local lamp = part("Foco", Vector3.new(2.3, 1.3, 0.2), aim * CFrame.new(0, 0, -0.15), RGB(255, 247, 215), { Material = M.Neon })
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Angle = 75
	light.Range = 45
	light.Brightness = 1.6
	light.Color = RGB(255, 240, 210)
	light.Parent = lamp
end

-- Contenedor de obra convertido en vestuario
local function container(cf: CFrame)
	local L, H, Dp = 11, 5.6, 5
	part("Contenedor", Vector3.new(L, H, Dp), cf * CFrame.new(0, H / 2 + 0.4, 0), RGB(30, 110, 170), { Material = M.DiamondPlate })
	for k = 0, 10 do -- nervios de chapa
		for _, z in ipairs({ -Dp / 2 - 0.06, Dp / 2 + 0.06 }) do
			part("Nervio", Vector3.new(0.35, H - 0.4, 0.12), cf * CFrame.new(-L / 2 + 0.5 + k, H / 2 + 0.4, z), RGB(24, 92, 145), { Material = M.Metal, CastShadow = false })
		end
	end
	part("Techo", Vector3.new(L + 0.2, 0.25, Dp + 0.2), cf * CFrame.new(0, H + 0.5, 0), RGB(24, 92, 145), { Material = M.Metal })
	part("Puerta", Vector3.new(0.15, 4.2, 2.2), cf * CFrame.new(L / 2 + 0.05, 2.5, 0), RGB(230, 230, 235), { Material = M.Metal })
	part("Pomo", Vector3.new(0.2, 0.2, 0.5), cf * CFrame.new(L / 2 + 0.15, 2.5, 0.7), YELLOW, { Material = M.Metal })
	local sign = part("CartelVestuario", Vector3.new(6, 1.2, 0.15), cf * CFrame.new(0, H - 0.6, Dp / 2 + 0.2) * CFrame.Angles(0, math.rad(180), 0), DARK)
	write(sign, Enum.NormalId.Front, { { "🚿 VESTUARIO", 0.08, 0.84, YELLOW } }, 30)
	write(sign, Enum.NormalId.Back, { { "🚿 VESTUARIO", 0.08, 0.84, YELLOW } }, 30)
	-- Taquillas y un banco fuera
	for k = 0, 3 do
		part("Taquilla", Vector3.new(1.1, 3.6, 0.9), cf * CFrame.new(-L / 2 + 1.5 + k * 1.2, 2.2, -Dp / 2 - 0.55), k % 2 == 0 and RGB(220, 70, 60) or RGB(240, 180, 40), { Material = M.Metal })
	end
	part("BancoVestuario", Vector3.new(4, 0.35, 1.1), cf * CFrame.new(1.5, 1.2, -Dp / 2 - 0.9), RGB(176, 126, 70), { Material = M.WoodPlanks })
	for _, x in ipairs({ -0.2, 3.2 }) do
		part("Pata", Vector3.new(0.3, 0.8, 0.9), cf * CFrame.new(x, 0.8, -Dp / 2 - 0.9), DARK, { Material = M.Metal })
	end
end

-- Grúa torre al fondo, con una pesa gigante colgando que se balancea
local function crane(x: number, z: number)
	local top = 38
	local tower = Instance.new("TrussPart")
	tower.Name = "Torre"
	tower.Anchored = true
	tower.Size = Vector3.new(2, top, 2)
	tower.CFrame = at(x, top / 2 + 0.4, z)
	tower.Color = YELLOW
	tower.Material = M.Metal
	tower.Parent = model
	part("Zapata", Vector3.new(4, 0.8, 4), at(x, 0.4, z), RGB(150, 150, 145), { Material = M.Concrete })
	local jib = Instance.new("TrussPart")
	jib.Name = "Pluma"
	jib.Anchored = true
	jib.Size = Vector3.new(2, 34, 2)
	jib.CFrame = at(x + 12, top + 1.4, z) * CFrame.Angles(0, 0, math.rad(90))
	jib.Color = YELLOW
	jib.Material = M.Metal
	jib.Parent = model
	part("Cabina", Vector3.new(3, 2.6, 2.6), at(x + 1.2, top - 1, z + 1.6), RGB(240, 240, 240), { Material = M.SmoothPlastic })
	part("Cristal", Vector3.new(0.1, 1.4, 2.2), at(x + 2.75, top - 0.8, z + 1.6), RGB(140, 200, 255), { Material = M.Glass, Transparency = 0.3 })
	part("Contrapeso", Vector3.new(3, 2.2, 2.4), at(x - 4, top + 0.6, z), RGB(150, 150, 145), { Material = M.Concrete })
	local beacon = ball(at(x, top + 2.8, z), 0.6, RGB(255, 60, 40), { Material = M.Neon })
	local light = Instance.new("PointLight")
	light.Color = RGB(255, 60, 40)
	light.Range = 12
	light.Parent = beacon
	-- Gancho y pesa gigante: el conjunto gira despacio colgando del carro
	local hookX = x + 22
	part("Carro", Vector3.new(1.6, 0.8, 2.4), at(hookX, top + 0.2, z), DARK, { Material = M.Metal })
	local pivot = part("Pivote", Vector3.new(0.3, 0.3, 0.3), at(hookX, top - 0.2, z), DARK, { Transparency = 1, CanCollide = false })
	local cableLength = 12
	local cable = part("Cable", Vector3.new(0.12, cableLength, 0.12), pivot.CFrame * CFrame.new(0, -cableLength / 2, 0), BLACK, { CanCollide = false })
	weld(pivot, cable)
	local hook = part("Gancho", Vector3.new(0.6, 1.2, 0.3), pivot.CFrame * CFrame.new(0, -cableLength - 0.6, 0), DARK, { Material = M.Metal, CanCollide = false })
	weld(pivot, hook)
	local big = barbell(pivot.CFrame * CFrame.new(0, -cableLength - 2.2, 0), 9, 4.2, RGB(220, 40, 50), 2)
	big.Name = "PesaGigante"
	weld(pivot, big)
	-- Que se balancee
	TweenService:Create(pivot, TweenInfo.new(4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { CFrame = pivot.CFrame * CFrame.Angles(math.rad(6), math.rad(40), 0) }):Play()
end

-- Estantería con mancuernas de colores
local function rack(cf: CFrame)
	for _, x in ipairs({ -3, 3 }) do
		part("Lateral", Vector3.new(0.3, 2.8, 1.6), cf * CFrame.new(x, 1.8, 0), DARK, { Material = M.Metal })
	end
	for k, y in ipairs({ 1.1, 2.3 }) do
		part("Balda", Vector3.new(6.3, 0.2, 1.5), cf * CFrame.new(0, y, 0) * CFrame.Angles(math.rad(k == 1 and 0 or -12), 0, 0), RGB(70, 72, 80), { Material = M.Metal })
		for i = 0, 4 do
			local cfg = Config.Weights[(k - 1) * 5 + i * 2 + 1] or Config.Weights[1]
			local spot = cf * CFrame.new(-2.4 + i * 1.2, y + 0.5, 0) * CFrame.Angles(0, math.rad(90), 0)
			part("Mango", Vector3.new(1.1, 0.16, 0.16), spot, STEEL, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
			for _, side in ipairs({ -0.45, 0.45 }) do
				part("Bola", Vector3.new(0.3, 0.75, 0.75), spot * CFrame.new(side, 0, 0), cfg.color, { Shape = Enum.PartType.Cylinder, Material = cfg.material or M.SmoothPlastic })
			end
		end
	end
end

local function buildPlace()
	-- Suelo de goma por calles, con borde de rayas amarillas y negras y el pasillo central
	for k = 0, 5 do
		part("Suelo", Vector3.new(W, 0.4, D / 6), at(0, 0.2, -D / 2 + D / 12 + k * D / 6), k % 2 == 0 and RGB(46, 48, 56) or RGB(54, 56, 66), { Material = M.Rubber })
	end
	for i = 0, math.floor(W / 2) - 1 do
		for _, z in ipairs({ -D / 2 + 0.6, D / 2 - 0.6 }) do
			part("Raya", Vector3.new(2, 0.06, 1.2), at(-W / 2 + 1 + i * 2, 0.43, z), i % 2 == 0 and YELLOW or BLACK, { CastShadow = false })
		end
	end
	part("Pasillo", Vector3.new(W - 4, 0.05, 7), at(0, 0.43, 0), RGB(72, 76, 88), { CastShadow = false })
	for _, z in ipairs({ -3.7, 3.7 }) do
		part("LineaPasillo", Vector3.new(W - 4, 0.06, 0.3), at(0, 0.44, z), YELLOW, { Material = M.Neon, CastShadow = false })
	end

	-- Andamios al fondo y a los lados, con banderines y bombillas
	local function pos(x, z)
		return at(x, 0, z).Position
	end
	scaffold(pos(-W / 2, -D / 2), pos(-W / 2, D / 2))
	scaffold(pos(-W / 2, -D / 2), pos(W / 2 - 4, -D / 2))
	scaffold(pos(-W / 2, D / 2), pos(W / 2 - 4, D / 2))

	-- Espejos en la pared del fondo (a los lados del marcador)
	for _, z in ipairs({ -14, 14 }) do
		part("MarcoEspejo", Vector3.new(0.3, 7.6, 6.6), at(-W / 2 + 0.9, 4.6, z), BLACK, { Material = M.Metal })
		part("Espejo", Vector3.new(0.2, 7, 6), at(-W / 2 + 1.05, 4.6, z), RGB(200, 225, 240), { Material = M.Glass, Reflectance = 0.6, Transparency = 0.05 })
	end

	-- Arco de vigas en la entrada con el cartel grande y bombillas alrededor
	for _, z in ipairs({ -10, 10 }) do
		part("Columna", Vector3.new(1.4, 17, 1.4), at(W / 2, 8.5, z), YELLOW, { Material = M.Metal })
		for k = 1, 4 do
			part("Franja", Vector3.new(1.5, 0.7, 1.5), at(W / 2, k * 1.6, z), BLACK, { Material = M.Metal })
		end
		part("Zapata", Vector3.new(2.6, 0.8, 2.6), at(W / 2, 0.4, z), DARK, { Material = M.Concrete })
	end
	part("Viga", Vector3.new(1.6, 1.6, 24), at(W / 2, 17.4, 0), YELLOW, { Material = M.Metal })
	local sign = part("Cartel", Vector3.new(0.8, 5.4, 22), at(W / 2 + 0.2, 13.6, 0), DARK)
	part("MarcoCartel", Vector3.new(0.6, 6.1, 22.7), at(W / 2 + 0.1, 13.6, 0), ORANGE)
	for k = 0, 15 do -- bombillas por el borde del cartel
		local z = -11 + k * (22 / 15)
		for _, y in ipairs({ 10.55, 16.65 }) do
			ball(at(W / 2 + 0.55, y, z), 0.45, k % 2 == 0 and RGB(255, 230, 150) or RGB(255, 170, 70), { Material = M.Neon, CastShadow = false })
		end
	end
	for _, face in ipairs({ Enum.NormalId.Right, Enum.NormalId.Left }) do
		write(sign, face, { { "💪 GIMNASIO", 0.04, 0.62, YELLOW }, { "¡Entrena tu FUERZA con todos!", 0.68, 0.26 } })
	end
	-- Pesas gigantes de adorno encima del arco
	for _, z in ipairs({ -7, 7 }) do
		barbell(at(W / 2, 19.1, z) * CFrame.Angles(0, math.rad(90), 0), 5, 2.4, RED, 1).Name = "Adorno"
	end

	-- Focos, contenedor-vestuario, grúa y estanterías
	for _, corner in ipairs({ { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }) do
		floodlight(corner[1] * (W / 2 - 2), corner[2] * (D / 2 - 2), 18)
	end
	container(at(-W / 2 + 7.5, 0, -D / 2 + 3.6))
	crane(-W / 2 + 4, D / 2 - 4)
	for _, z in ipairs({ -D / 2 + 3, D / 2 - 3 }) do
		rack(at(W / 2 - 6, 0, z) * (z > 0 and CFrame.Angles(0, math.rad(180), 0) or CFrame.identity))
	end

	-- Bidones y palés con sacos
	for i, spot in ipairs({ { -9.5, -19.5 }, { 4.5, -19.5 }, { -9.5, 19.5 }, { 4.5, 19.5 } }) do
		part("Bidon", Vector3.new(3.2, 2.2, 2.2), at(spot[1], 1.8, spot[2]) * UP, i % 2 == 0 and RGB(40, 110, 200) or ORANGE, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
		part("Aro", Vector3.new(0.2, 2.35, 2.35), at(spot[1], 2.4, spot[2]) * UP, DARK, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
	end
	for _, spot in ipairs({ { -2.5, -19.5 }, { -2.5, 19.5 } }) do
		part("Pale", Vector3.new(4, 0.5, 3.4), at(spot[1], 0.65, spot[2]), RGB(190, 150, 95), { Material = M.WoodPlanks })
		for k = 0, 2 do
			part("Saco", Vector3.new(1.6, 0.7, 2.8), at(spot[1] - 1 + (k % 2) * 2, 1.25 + math.floor(k / 2) * 0.7, spot[2]), RGB(222, 215, 198), { Material = M.Fabric })
		end
	end
end

------------------------------------------------------------------
-- Puestos
------------------------------------------------------------------

local stations = {} -- { def, frame, prompt, load, rest, seat, dust, clank, occupant }
local seats = {} -- seats[player] = puesto

local function buildStation(def, tier: number, side: number)
	local pos = (C * CFrame.new(def.x, 0, side * 13)).Position
	local frame = CFrame.lookAt(pos, pos + Vector3.new(0, 0, -side)) -- mira al pasillo
	local function local_(cf: CFrame): CFrame
		return frame * cf
	end
	local color = TIER[tier]
	local pad = part("Tarima", Vector3.new(5.6, 0.3, 5.6), local_(CFrame.new(0, 0.55, 0)), color:Lerp(DARK, 0.55), { Material = M.Rubber })
	for _, x in ipairs({ -2.75, 2.75 }) do -- cantos del color del puesto
		part("Canto", Vector3.new(0.12, 0.32, 5.6), local_(CFrame.new(x, 0.56, 0)), color, { Material = M.Neon, CastShadow = false })
	end
	-- Cartel con el nombre, lo que da y lo que pide
	local plate = part("Placa", Vector3.new(5, 2.2, 0.3), local_(CFrame.new(0, 8.6, 2.7)), DARK)
	part("MarcoPlaca", Vector3.new(5.3, 2.5, 0.2), local_(CFrame.new(0, 8.6, 2.78)), color, { Material = M.Neon })
	tube((local_(CFrame.new(-2.3, 0.6, 2.8))).Position, (local_(CFrame.new(-2.3, 9.6, 2.8))).Position, 0.3, color)
	tube((local_(CFrame.new(2.3, 0.6, 2.8))).Position, (local_(CFrame.new(2.3, 9.6, 2.8))).Position, 0.3, color)
	local need = def.rebirths > 0 and "🔒 " .. def.rebirths .. " rebirth" or def.strength > 1 and "Fuerza " .. def.strength or "¡Para todos!"
	write(plate, Enum.NormalId.Front, { { def.name, 0.04, 0.42, color }, { "x" .. def.mult .. " 💪  ·  " .. need, 0.52, 0.4 } })

	local load, rest, seat
	if def.kind == "sacos" then
		part("Pale", Vector3.new(3, 0.45, 2.4), local_(CFrame.new(-1.9, 0.95, 1.6)), RGB(190, 150, 95), { Material = M.WoodPlanks })
		for k = 0, 4 do
			part("Saco", Vector3.new(2.2, 0.75, 1.4), local_(CFrame.new(-1.9 + (k % 2) * 0.15, 1.5 + k * 0.72, 1.6) * CFrame.Angles(0, math.rad(k * 9), 0)), RGB(222, 215, 198), { Material = M.Fabric })
		end
		rest = CFrame.new(0, 1.15, -1.8)
		load = part("Carga", Vector3.new(2.4, 0.9, 1.4), local_(rest), CREAM, { Material = M.Fabric })
		weld(load, part("Etiqueta", Vector3.new(1.2, 0.5, 0.05), load.CFrame * CFrame.new(0, 0, -0.72), RED, { CanCollide = false }))
		seat = { root = CFrame.new(0, 3.1, 0), load = { CFrame.new(0, 5.9, -0.3), CFrame.new(0, 6.9, -0.3) } }
	elseif def.kind == "neumatico" then
		rest = CFrame.new(0, 1.35, -3) * UP
		load = part("Carga", Vector3.new(1.5, 4.6, 4.6), local_(rest), RGB(30, 30, 34), { Shape = Enum.PartType.Cylinder, Material = M.Rubber })
		weld(load, part("Dibujo", Vector3.new(1.56, 4.2, 4.2), load.CFrame, RGB(45, 45, 50), { Shape = Enum.PartType.Cylinder, Material = M.Rubber }))
		weld(load, part("Llanta", Vector3.new(1.62, 2.2, 2.2), load.CFrame, YELLOW, { Shape = Enum.PartType.Cylinder, Material = M.Metal }))
		weld(load, part("Buje", Vector3.new(1.7, 0.8, 0.8), load.CFrame, DARK, { Shape = Enum.PartType.Cylinder, Material = M.Metal }))
		seat = { root = CFrame.new(0, 3.1, 0), load = { rest, CFrame.new(0, 2.9, -2.6) * CFrame.Angles(0, math.rad(90), 0) } }
	elseif def.kind == "sentadilla" then
		-- Jaula de sentadilla: postes, base, ganchos y una viga con discos
		for _, x in ipairs({ -2.6, 2.6 }) do
			part("Poste", Vector3.new(0.5, 7, 0.5), local_(CFrame.new(x, 4.1, 1.1)), YELLOW, { Material = M.Metal })
			part("Gancho", Vector3.new(0.5, 0.3, 0.7), local_(CFrame.new(x, 4.8, 0.7)), BLACK, { Material = M.Metal })
			for k = 1, 5 do
				part("Agujerito", Vector3.new(0.52, 0.12, 0.12), local_(CFrame.new(x, 2 + k, 0.86)), BLACK, { CastShadow = false })
			end
		end
		part("Travesano", Vector3.new(5.7, 0.4, 0.4), local_(CFrame.new(0, 7.6, 1.1)), YELLOW, { Material = M.Metal })
		part("Base", Vector3.new(5.7, 0.3, 2.4), local_(CFrame.new(0, 0.85, 0.6)), BLACK, { Material = M.Metal })
		rest = CFrame.new(0, 5.1, 0.6)
		load = barbell(local_(rest), 6.6, 2.4, color, 2)
		seat = { root = CFrame.new(0, 3.1, 0.6), drop = 1.3, load = { rest * CFrame.new(0, -1.3, 0), rest } }
	elseif def.kind == "dominadas" then
		for _, x in ipairs({ -2.6, 2.6 }) do
			tube((local_(CFrame.new(x, 0.6, 0))).Position, (local_(CFrame.new(x, 9.4, 0))).Position, 0.5)
			tube((local_(CFrame.new(x, 0.6, 1.8))).Position, (local_(CFrame.new(x, 9.4, 0))).Position, 0.3)
		end
		load = tube((local_(CFrame.new(-2.9, 8.4, 0))).Position, (local_(CFrame.new(2.9, 8.4, 0))).Position, 0.4, color)
		load.Name = "Carga"
		for _, x in ipairs({ -1.1, 1.1 }) do -- empuñaduras de cinta
			part("Cinta", Vector3.new(0.9, 0.48, 0.48), local_(CFrame.new(x, 8.4, 0)), BLACK, { Shape = Enum.PartType.Cylinder, Material = M.Fabric, CanCollide = false })
		end
		part("Cubo", Vector3.new(1.1, 1, 1.1), local_(CFrame.new(2, 1.2, 1.5)), RGB(240, 240, 240), { Shape = Enum.PartType.Cylinder })
		rest = frame:ToObjectSpace(load.CFrame)
		seat = { root = CFrame.new(0, 5.0, 0), rise = 1.6 }
	else -- banco
		-- Banca con patas de acero, dos almohadillas y soportes con ganchos
		part("Bastidor", Vector3.new(0.5, 0.3, 5), local_(CFrame.new(0, 1.05, 0.4)), DARK, { Material = M.Metal })
		for _, z in ipairs({ -1.6, 2.4 }) do
			part("Pata", Vector3.new(1.8, 0.7, 0.3), local_(CFrame.new(0, 0.85, z)), DARK, { Material = M.Metal })
		end
		part("Almohadilla", Vector3.new(1.8, 0.55, 3.3), local_(CFrame.new(0, 1.45, 1.2)), RED, { Material = M.Leather })
		part("Almohadilla", Vector3.new(1.8, 0.55, 1.5), local_(CFrame.new(0, 1.45, -1.3)), RED, { Material = M.Leather })
		for _, x in ipairs({ -2.4, 2.4 }) do
			part("Soporte", Vector3.new(0.4, 4.6, 0.4), local_(CFrame.new(x, 3, -0.6)), STEEL, { Material = M.Metal })
			part("Gancho", Vector3.new(0.4, 0.3, 0.7), local_(CFrame.new(x, 4.7, -0.85)), BLACK, { Material = M.Metal })
			part("Pie", Vector3.new(0.6, 0.3, 2), local_(CFrame.new(x, 0.85, -0.6)), STEEL, { Material = M.Metal })
		end
		rest = CFrame.new(0, 5, -0.6)
		load = barbell(local_(rest), 6.6, 2.4, color, 2)
		-- Tumbado boca arriba: la cabeza hacia el fondo del puesto
		seat = { root = CFrame.new(0, 2.7, 0.4) * CFrame.Angles(math.rad(90), 0, 0), load = { CFrame.new(0, 3.9, -0.6), CFrame.new(0, 5.1, -0.6) } }
	end

	-- Polvo y golpe metálico al soltar la carga (lo ven y oyen todos)
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.new(0, 0.3, 0)
	attachment.Parent = pad
	local dust = Instance.new("ParticleEmitter")
	dust.Enabled = false
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(RGB(215, 200, 175))
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	dust.Size = NumberSequence.new(1.2, 3.2)
	dust.Lifetime = NumberRange.new(0.6, 1.1)
	dust.Speed = NumberRange.new(4, 8)
	dust.SpreadAngle = Vector2.new(80, 80)
	dust.Acceleration = Vector3.new(0, -3, 0)
	dust.Parent = attachment
	local clank = Instance.new("Sound")
	clank.SoundId = Config.Sounds.Hit
	clank.Volume = 0.3
	clank.PlaybackSpeed = 0.55
	clank.RollOffMaxDistance = 45
	clank.Parent = pad

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Entrenar"
	prompt.ObjectText = def.name .. " · x" .. def.mult
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad
	local station = { def = def, frame = frame, prompt = prompt, load = load, rest = rest, seat = seat, dust = dust, clank = clank }
	table.insert(stations, station)
	return station
end

------------------------------------------------------------------
-- Ponerse, levantar y quitarse
------------------------------------------------------------------

-- Brazos: animaciones de Roblox que ya trae todo avatar (el rig nuevo usa
-- AnimationConstraint y no deja moverlos con C0). La pista va en el Animator del
-- personaje: la ven todos.
local ANIMATIONS = { lift = "rbxassetid://507770677", hang = "rbxassetid://507765644" } -- celebrar y trepar
local tracks = {} -- tracks[player][nombre]

local function track(player: Player, name: string): AnimationTrack?
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local list = tracks[player]
	if not list or list.animator ~= animator then
		list = { animator = animator }
		tracks[player] = list
	end
	if not list[name] then
		local animation = Instance.new("Animation")
		animation.AnimationId = ANIMATIONS[name]
		local ok, loaded = pcall(animator.LoadAnimation, animator, animation)
		if not ok then
			return nil
		end
		loaded.Priority = Enum.AnimationPriority.Action
		list[name] = loaded
	end
	return list[name]
end

local function stopTracks(player: Player)
	for name, loaded in pairs(tracks[player] or {}) do
		if name ~= "animator" then
			loaded:Stop(0.2)
		end
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local combos = {} -- combos[player] = { count, last }

local function free(station)
	station.occupant = nil
	station.prompt.Enabled = true
	station.load.CFrame = station.frame * station.rest
end

function GymService.Leave(player: Player)
	local station = seats[player]
	if not station then
		return
	end
	seats[player] = nil
	combos[player] = nil
	free(station)
	player:SetAttribute("Puesto", nil)
	player:SetAttribute("PuestoMult", nil)
	local character = player.Character
	local root = rootOf(player)
	if character and root then
		stopTracks(player)
		root.Anchored = false
		character:PivotTo(station.frame * CFrame.new(0, 3.2, -4.5) * CFrame.Angles(0, math.rad(180), 0))
	end
end

local function sit(player: Player, station)
	local def = station.def
	local profile = DataService.Get(player)
	local root = rootOf(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not profile or not root or not humanoid or humanoid.Health <= 0 or station.occupant then
		return
	end
	if profile.rebirths < def.rebirths then
		Remotes.Notify:FireClient(player, "🔒 Necesitas " .. def.rebirths .. " rebirth para este puesto")
		return
	end
	local strength = DataService.GetStatLevel(player, "Fuerza")
	if strength < def.strength then
		Remotes.Notify:FireClient(player, "🔒 Necesitas Fuerza " .. def.strength .. " (tienes " .. strength .. ")")
		return
	end
	GymService.Leave(player)
	seats[player] = station
	station.occupant = player
	station.prompt.Enabled = false
	humanoid:UnequipTools()
	root.Anchored = true
	player.Character:PivotTo(station.frame * station.seat.root)
	if station.seat.rise then -- colgado de la barra
		local hang = track(player, "hang")
		if hang then
			hang.Looped = true
			hang:Play(0.2)
		end
	end
	if station.seat.load then
		station.load.CFrame = station.frame * station.seat.load[station.seat.drop and 2 or 1]
	end
	player:SetAttribute("Puesto", def.name)
	player:SetAttribute("PuestoMult", def.mult)
end

-- "+N 💪" encima del jugador: lo ven todos. Con combo alto, más grande y de otro color.
local function floatText(root: BasePart, text: string, combo: number)
	local hot = math.clamp(combo / COMBO_MAX, 0, 1)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(150 + hot * 60, 44 + hot * 16)
	gui.StudsOffset = Vector3.new(math.random(-12, 12) / 10, 3.4, 0)
	gui.MaxDistance = 70
	local labelText = label(gui, text, {
		Size = UDim2.fromScale(1, 1),
		TextColor3 = RGB(255, 190, 80):Lerp(RGB(255, 70, 200), hot),
		TextStrokeTransparency = 0,
		TextStrokeColor3 = RGB(60, 20, 10),
		Rotation = math.random(-8, 8),
	})
	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = labelText
	gui.Parent = root
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(gui, TweenInfo.new(1, Enum.EasingStyle.Quad), { StudsOffset = gui.StudsOffset + Vector3.new(0, 2.6, 0) }):Play()
	TweenService:Create(labelText, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.1, gui.Destroy, gui)
end

-- Una repetición: baja y sube (la carga, el cuerpo y los brazos), con polvo y golpe al final
local function animate(player: Player, station)
	local seat = station.seat
	local root = rootOf(player)
	if not root then
		return
	end
	local down, up = TweenInfo.new(0.22, Enum.EasingStyle.Quad), TweenInfo.new(0.3, Enum.EasingStyle.Back)
	local arms = not seat.rise and track(player, "lift")
	if arms then
		arms:Play(0.08)
		task.delay(0.42, arms.Stop, arms, 0.2)
	end
	local base = station.frame * seat.root
	if seat.drop then -- sentadilla: baja el cuerpo con la viga
		TweenService:Create(root, down, { CFrame = base * CFrame.new(0, -seat.drop, 0) }):Play()
		TweenService:Create(station.load, down, { CFrame = station.frame * seat.load[1] }):Play()
		task.wait(0.24)
		TweenService:Create(root, up, { CFrame = base }):Play()
		TweenService:Create(station.load, up, { CFrame = station.frame * seat.load[2] }):Play()
	elseif seat.rise then -- dominadas: sube el cuerpo hasta la barra
		TweenService:Create(root, up, { CFrame = base * CFrame.new(0, seat.rise, 0) }):Play()
		task.wait(0.3)
		TweenService:Create(root, down, { CFrame = base }):Play()
	else
		TweenService:Create(station.load, up, { CFrame = station.frame * seat.load[2] }):Play()
		task.wait(0.3)
		TweenService:Create(station.load, down, { CFrame = station.frame * seat.load[1] }):Play()
	end
	task.wait(0.22)
	station.dust:Emit(seat.rise and 3 or 9)
	if not seat.rise then
		station.clank.PlaybackSpeed = 0.5 + math.random() * 0.12
		station.clank:Play()
	end
end

local lastRep = {}
local function lift(player: Player)
	local station = seats[player]
	local profile = DataService.Get(player)
	local root = rootOf(player)
	if not station or not profile or not root then
		return
	end
	local now = os.clock()
	if lastRep[player] and now - lastRep[player] < G.RepCooldown * 0.85 then
		return
	end
	lastRep[player] = now
	-- Combo: repeticiones seguidas suben un 1 % cada una (hasta +50 %)
	local combo = combos[player]
	if combo and now - combo.last <= COMBO_GAP then
		combo.count += 1
	else
		combo = { count = 1 }
		combos[player] = combo
	end
	combo.last = now
	local weight = Config.GetTool(profile.weight)
	local bonus = 1 + math.min(combo.count - 1, COMBO_MAX) / 100
	-- Racha de gimnasio: hoy completada = entrenas más rápido el resto del día
	local S, day = Config.GymStreak, math.floor(os.time() / 86400)
	if profile.gymDay == day then
		bonus *= 1 + S.XpBonus * math.min(profile.gymStreak, S.MaxDays)
	end
	if profile.gymRepsDay ~= day then
		profile.gymRepsDay, profile.gymReps = day, 0
	end
	profile.gymReps += 1
	player:SetAttribute("GymReps", profile.gymReps)
	if profile.gymReps >= S.Reps and profile.gymDay < day then
		profile.gymStreak = profile.gymDay == day - 1 and profile.gymStreak + 1 or 1
		profile.gymDay = day
		local streak = profile.gymStreak
		local egg = RewardService.GiftEgg(profile, 2)
		local eggs = math.min(5, S.Eggs + math.floor(streak / 2))
		PetService.GiveEggs(player, egg.id, eggs)
		PetService.GiveLuck(player, math.min(30, S.LuckMinutes * streak) * 60)
		player:SetAttribute("GymStreak", streak)
		player:SetAttribute("GymDone", true)
		DataService.MarkChanged(player)
		Remotes.Effects:FireClient(player, "buy")
		Remotes.Notify:FireClient(player, "🔥 ¡Racha de gimnasio: " .. streak .. " día" .. (streak == 1 and "" or "s") .. "! +" .. eggs .. " " .. egg.name .. ", " .. math.min(30, S.LuckMinutes * streak) .. " min de suerte y +" .. math.floor(S.XpBonus * math.min(streak, S.MaxDays) * 100) .. " % de Fuerza hoy")
	end
	local xp = math.floor((weight and weight.xp or 1) * station.def.mult * bonus * 10 + 0.5) / 10
	local level = DataService.AddXp(player, "Fuerza", xp)
	Remotes.Effects:FireClient(player, "gymrep", xp, combo.count)
	if level then
		Remotes.Effects:FireClient(player, "statup", "Fuerza", level)
	end
	floatText(root, "+" .. xp .. " 💪", combo.count)
	task.spawn(animate, player, station)
end

------------------------------------------------------------------
-- Marcador, entrenador y tienda de pesas
------------------------------------------------------------------

local rows = {}
local function buildBoard()
	local board = part("Marcador", Vector3.new(0.6, 11, 16), at(-W / 2 + 1.2, 9.4, 0), DARK)
	part("MarcoMarcador", Vector3.new(0.5, 11.8, 16.8), at(-W / 2 + 1.1, 9.4, 0), YELLOW, { Material = M.Neon })
	for k = 0, 9 do -- bombillas arriba
		ball(at(-W / 2 + 1.5, 15.6, -7.2 + k * 1.6), 0.5, k % 2 == 0 and RGB(255, 230, 150) or RGB(255, 120, 60), { Material = M.Neon, CastShadow = false })
	end
	local gui = surface(board, Enum.NormalId.Right, 30)
	local header = Instance.new("Frame")
	header.Size = UDim2.fromScale(1, 0.16)
	header.BackgroundColor3 = ORANGE
	header.BorderSizePixel = 0
	header.Parent = gui
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(RGB(255, 200, 60), RGB(240, 90, 30))
	gradient.Rotation = 90
	gradient.Parent = header
	label(header, "💪 MÁS FUERTES DEL SERVIDOR", { Size = UDim2.fromScale(0.94, 0.8), Position = UDim2.fromScale(0.03, 0.1), TextStrokeTransparency = 0 })
	local MEDALS = { "🥇", "🥈", "🥉" }
	for i = 1, 8 do
		local row = Instance.new("Frame")
		row.Size = UDim2.fromScale(0.96, 0.093)
		row.Position = UDim2.fromScale(0.02, 0.18 + (i - 1) * 0.102)
		row.BackgroundColor3 = i == 1 and RGB(110, 85, 20) or i % 2 == 0 and RGB(52, 55, 66) or RGB(44, 46, 56)
		row.BorderSizePixel = 0
		row.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.25, 0)
		corner.Parent = row
		local nameLabel = label(row, "", { Size = UDim2.fromScale(0.64, 0.8), Position = UDim2.fromScale(0.03, 0.1), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = i == 1 and YELLOW or Color3.new(1, 1, 1) })
		local valueLabel = label(row, "", { Size = UDim2.fromScale(0.3, 0.8), Position = UDim2.fromScale(0.67, 0.1), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = RGB(255, 160, 90) })
		rows[i] = { frame = row, name = nameLabel, value = valueLabel, medal = MEDALS[i] or (i .. ".") }
	end
end
local function refreshBoard()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if DataService.Get(player) then
			table.insert(list, { player.DisplayName, DataService.GetStatLevel(player, "Fuerza") })
		end
	end
	table.sort(list, function(a, b)
		return a[2] > b[2]
	end)
	for i, row in ipairs(rows) do
		local entry = list[i]
		row.frame.Visible = entry ~= nil
		if entry then
			row.name.Text = row.medal .. " " .. entry[1]
			row.value.Text = "💪 " .. entry[2]
		end
	end
end

local function buildPeople()
	-- Toño, el entrenador, junto a la entrada
	ShopService.Shopkeeper("Toño", "Obrero3", at(W / 2 - 5, 0.4, -6).Position, Vector3.new(1, 0, 0), {
		"¡Vamos, que ese saco no se levanta solo!",
		"Más Fuerza = más daño con el mazo 💥",
		"Yo de joven levantaba hormigoneras",
		"¡Una más! ¡Y otra! ¡Y otra!",
		"Mejor pesa = subes más rápido",
		"Si te cansas, bebe agua... y sigue",
		"Los puestos del fondo son para los duros",
		"Sin parar = COMBO: ¡hasta +50 %!",
		"Tras cada rebirth, los edificios son más duros: ¡entrena!",
	})
	-- Bruno vende pesas, al fondo, detrás de su mostrador
	local counter = part("Mostrador", Vector3.new(3, 3.2, 9), at(-W / 2 + 7, 2, 0), ORANGE, { Material = M.Metal })
	part("Encimera", Vector3.new(3.6, 0.35, 9.6), at(-W / 2 + 7, 3.75, 0), DARK)
	for _, z in ipairs({ -4.3, 4.3 }) do
		part("Esquina", Vector3.new(3.1, 3.2, 0.4), at(-W / 2 + 7, 2, z), BLACK, { Material = M.Metal })
	end
	write(counter, Enum.NormalId.Right, { { "🏋️ PESAS", 0.1, 0.5, YELLOW }, { "¡Sube más rápido!", 0.64, 0.26 } })
	for k = 0, 2 do -- pesas de muestra encima
		local cfg = Config.Weights[k * 6 + 3]
		local spot = at(-W / 2 + 7, 4.4, -3 + k * 3) * CFrame.Angles(0, math.rad(90), 0)
		part("Muestra", Vector3.new(2.6, 0.2, 0.2), spot, STEEL, { Shape = Enum.PartType.Cylinder, Material = M.Metal })
		for _, x in ipairs({ -1, 1 }) do
			disc(spot * CFrame.new(x * 0.9, 0, 0), cfg.size * 0.55, cfg.color, 0.25)
		end
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ver las " .. #Config.Weights .. " pesas"
	prompt.ObjectText = "Bruno, el de las pesas"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OpenWeights", true)
	prompt.Parent = counter
	ShopService.Shopkeeper("Bruno", "Max", at(-W / 2 + 3.6, 0.4, 0).Position, Vector3.new(1, 0, 0), {
		"¿Buscas una pesa mejor?",
		"Tengo " .. #Config.Weights .. " pesas, de hierro a infinita",
		"La pesa multiplica todo lo que entrenas",
		"Las mejores piden rebirths, ¡ojo!",
		"Esta de lava quema, no la toques",
	})
end

-- Quita la hierba del terreno (atraviesa el suelo) y los árboles que caían dentro
local function clearArea()
	local half = Vector3.new(W / 2 + 4, 0, D / 2 + 4)
	local region = Region3.new(G.Position - half - Vector3.new(0, 8, 0), G.Position + half + Vector3.new(0, 4, 0)):ExpandToGrid(4)
	for _, material in ipairs({ Enum.Material.Grass, Enum.Material.LeafyGrass }) do
		workspace.Terrain:ReplaceMaterial(region, 4, material, Enum.Material.Ground)
	end
	local world = workspace:FindFirstChild("Mundo")
	local nature = world and world:WaitForChild("Naturaleza", 30)
	if not nature then
		return
	end
	task.wait(3) -- WorldService la llena poco a poco
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { nature }
	for _, hit in ipairs(workspace:GetPartBoundsInBox(C * CFrame.new(0, 8, 0), Vector3.new(W + 4, 16, D + 4), params)) do
		local top = hit
		while top.Parent and top.Parent ~= nature do
			top = top.Parent
		end
		if top.Parent then
			top:Destroy()
		end
	end
end

function GymService.Start()
	task.spawn(clearArea)
	buildPlace()
	for tier, def in ipairs(G.Stations) do
		for _, side in ipairs({ -1, 1 }) do
			local station = buildStation(def, tier, side)
			station.prompt.Triggered:Connect(function(player)
				sit(player, station)
			end)
		end
	end
	buildBoard()
	model.Parent = workspace
	buildPeople()
	CollectionService:AddTag(model, "Gimnasio")

	local liftRemote = Instance.new("RemoteEvent")
	liftRemote.Name = "GymLift"
	liftRemote.OnServerEvent:Connect(lift)
	liftRemote.Parent = Remotes
	local leaveRemote = Instance.new("RemoteEvent")
	leaveRemote.Name = "GymLeave"
	leaveRemote.OnServerEvent:Connect(GymService.Leave)
	leaveRemote.Parent = Remotes

	local function watch(player: Player)
		player.CharacterRemoving:Connect(function()
			local station = seats[player]
			if station then
				seats[player] = nil
				combos[player] = nil
				free(station)
				player:SetAttribute("Puesto", nil)
				player:SetAttribute("PuestoMult", nil)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in ipairs(Players:GetPlayers()) do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local station = seats[player]
		if station then
			free(station)
		end
		seats[player] = nil
		lastRep[player] = nil
		combos[player] = nil
		tracks[player] = nil
	end)
	task.spawn(function()
		while true do
			refreshBoard()
			task.wait(4)
		end
	end)
end

return GymService
