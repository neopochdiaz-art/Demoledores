--[[
	PetService: los HUEVOS y las MASCOTAS (la lista y los números están en Shared.Pets).

	- Pone los huevos en el mundo (Pets.StandPosition), cada uno con su botón "Abrir".
	- Abre huevos, equipa, desequipa y borra mascotas. Todo lo decide el servidor.
	- Las mascotas equipadas suman dinero: se lo dice a DataService con SetPetBonus.
	- El cliente (Pets.client.lua) lee el atributo "Mascotas" (JSON: lista y equipadas).
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pets = require(ReplicatedStorage.Shared.Pets)
local DataService = require(script.Parent.DataService)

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
end

local function nearEggs(player: Player): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - (Pets.StandPosition + Vector3.new(0, 0, -22))).Magnitude < 45
end

-- Abre un huevo. Devuelve: éxito, id de la mascota o mensaje de error
function PetService.Hatch(player: Player, eggId): (boolean, string)
	local profile = DataService.Get(player)
	local egg = type(eggId) == "string" and Pets.GetEgg(eggId)
	if not profile or not egg then
		return false, "Huevo no encontrado"
	end
	if (egg.rebirths or 0) > profile.rebirths then
		return false, "🔒 Necesitas " .. egg.rebirths .. " rebirth para este huevo"
	end
	if not nearEggs(player) then
		return false, "Acércate a los huevos"
	end
	local list, equipped = petsOf(profile)
	if #list >= Pets.MaxInventory then
		return false, "🎒 Tienes demasiadas mascotas: borra alguna"
	end
	if not DataService.SpendMoney(player, egg.price) then
		return false, "Te faltan " .. Config.FormatMoney(egg.price - profile.money) .. " $"
	end
	local pet = Pets.Roll(egg)
	profile.petUid = (profile.petUid or 0) + 1
	table.insert(list, { uid = profile.petUid, id = pet.id })
	-- Si tiene hueco, se la pone sola: así se nota el premio enseguida
	if #equipped < Pets.MaxEquipped then
		table.insert(equipped, profile.petUid)
	end
	DataService.MarkChanged(player)
	PetService.Sync(player)
	return true, pet.id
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

-- Los huevos en el mundo: pedestal, huevo grande, cartel y botón
local function buildStand()
	local folder = Instance.new("Folder")
	folder.Name = "Huevos"
	folder.Parent = workspace
	local function part(props)
		local p = Instance.new("Part")
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = Enum.Material.SmoothPlastic
		for k, v in pairs(props) do
			p[k] = v
		end
		p.Parent = folder
		return p
	end
	local center = Pets.StandPosition
	-- Parque en cuadrícula: Pets.PerRow huevos por fila, los caros (y con rebirth) al fondo
	local perRow = Pets.PerRow
	local rows = math.ceil(#Pets.Eggs / perRow)
	local gap = Pets.Spacing
	local width = perRow * gap.X
	part({ Name = "Suelo", Size = Vector3.new(width + 2, 0.4, rows * gap.Z + 1), CFrame = CFrame.new(center + Vector3.new(0, 0.05, -(rows - 1) * gap.Z / 2)), Color = Color3.fromRGB(70, 78, 110), Material = Enum.Material.Pebble })
	for i, egg in ipairs(Pets.Eggs) do
		local col = (i - 1) % perRow
		local row = math.floor((i - 1) / perRow)
		local at = center + Vector3.new((col - (perRow - 1) / 2) * gap.X, 0, -row * gap.Z)
		part({ Name = "Pedestal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 4.4, 4.4), CFrame = CFrame.new(at + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(44, 52, 78) })
		part({ Name = "Aro", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 4.8, 4.8), CFrame = CFrame.new(at + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = egg.color, Material = Enum.Material.Neon })
		local shell = part({ Name = egg.id, Shape = Enum.PartType.Ball, Size = Vector3.new(3.6, 3.6, 3.6), CFrame = CFrame.new(at + Vector3.new(0, 3.6, 0)), Color = egg.color, Material = egg.material or Enum.Material.SmoothPlastic, CanCollide = false })
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = Vector3.new(1, 1.3, 1) -- forma de huevo
		mesh.Parent = shell
		shell:SetAttribute("Huevo", egg.id) -- Pets.client.lua lo hace flotar y girar

		local sign = Instance.new("BillboardGui")
		sign.Size = UDim2.fromScale(7, 2) -- en studs: de lejos se ve pequeño y no pisa a los demás
		sign.StudsOffsetWorldSpace = Vector3.new(0, 3.6, 0)
		sign.MaxDistance = 28
		sign.Parent = shell
		local function text(t, y, h, color, font)
			local l = Instance.new("TextLabel")
			l.BackgroundTransparency = 1
			l.Size = UDim2.new(1, 0, h, 0)
			l.Position = UDim2.fromScale(0, y)
			l.Font = font
			l.TextScaled = true
			l.TextColor3 = color
			l.TextStrokeTransparency = 0
			l.Text = t
			l.Parent = sign
		end
		text(egg.name, 0, 0.5, Color3.new(1, 1, 1), Enum.Font.FredokaOne)
		text(Config.FormatMoney(egg.price) .. " $" .. ((egg.rebirths or 0) > 0 and (" · 🔒 " .. egg.rebirths .. " rebirth") or ""), 0.5, 0.5, Color3.fromRGB(255, 210, 60), Enum.Font.LuckiestGuy)

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Abrir"
		prompt.ObjectText = egg.name
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("OpenEgg", egg.id) -- lo abre Pets.client.lua (con su animación)
		prompt.Parent = shell
	end
	-- Cartel grande encima
	local board = part({ Name = "CartelHuevos", Size = Vector3.new(width, 5, 0.4), CFrame = CFrame.new(center + Vector3.new(0, 12, 5)), Color = Color3.fromRGB(30, 34, 50) })
	for _, face in ipairs({ Enum.NormalId.Back, Enum.NormalId.Front }) do -- se lee desde el paseo y desde dentro
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 30
		gui.Parent = board
		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Size = UDim2.fromScale(1, 1)
		title.Font = Enum.Font.LuckiestGuy
		title.TextScaled = true
		title.TextColor3 = Color3.fromRGB(255, 205, 60)
		title.Text = "🥚 HUEVOS DE MASCOTAS 🥚"
		title.Parent = gui
	end
	for _, side in ipairs({ -width / 2 + 0.5, width / 2 - 0.5 }) do
		part({ Name = "Poste", Size = Vector3.new(0.6, 14.5, 0.6), CFrame = CFrame.new(center + Vector3.new(side, 7.25, 5)), Color = Color3.fromRGB(60, 60, 70) })
	end
end

function PetService.Start()
	buildStand()
	local function remote(name: string, handler)
		local r = Instance.new("RemoteFunction")
		r.Name = name
		r.OnServerInvoke = handler
		r.Parent = Remotes
	end
	remote("HatchEgg", function(player, eggId)
		if busy[player] then
			return false, "Espera un momento"
		end
		busy[player] = true
		local ok, result = PetService.Hatch(player, eggId)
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
