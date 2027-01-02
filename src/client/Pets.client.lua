--[[
	Pets (cliente): las mascotas equipadas de cada jugador van detrás de él.
	Las de tierra andan a saltitos y las que tienen alas vuelan. Son solo dibujo: cada
	jugador las mueve en su pantalla. Los modelos están en PetModels.
	Los datos llegan en el atributo "Mascotas" (JSON) que pone PetService.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pets = require(Shared:WaitForChild("Pets"))
local PetModels = require(Shared:WaitForChild("PetModels"))

local player = Players.LocalPlayer

local VIEW_DISTANCE = 150 -- más lejos no se dibujan
local SIZE = 0.62 -- pequeñas, como en los juegos grandes: que no tapen tu obra
local FEET = 1.58 * SIZE -- de los pies al centro de la mascota
local SLOTS = {
	Vector3.new(-3.4, 0, 3.4), Vector3.new(3.4, 0, 3.4), Vector3.new(0, 0, 5.2),
	Vector3.new(-5.4, 0, 6.2), Vector3.new(5.4, 0, 6.2), Vector3.new(-2.6, 0, 8), Vector3.new(2.6, 0, 8),
}

-- El atributo "Mascotas" puede ser un texto muy largo (cientos de mascotas): solo se lee cuando
-- cambia, no en cada fotograma
local changed = {} -- [player] = true si hay que volver a leerlo
local function watch(owner: Player)
	changed[owner] = true
	owner:GetAttributeChangedSignal("Mascotas"):Connect(function()
		changed[owner] = true
	end)
end
Players.PlayerAdded:Connect(watch)
for _, owner in ipairs(Players:GetPlayers()) do
	watch(owner)
end

local followers = {} -- followers[player] = { key, pets = { { model, rig, position, look, speed } } }
local folder = Instance.new("Folder")
folder.Name = "MascotasVisibles"
folder.Parent = workspace

local function clear(owner: Player)
	local entry = followers[owner]
	followers[owner] = nil
	for _, pet in ipairs(entry and entry.pets or {}) do
		pet.model:Destroy()
	end
end

local function refresh(owner: Player, root: BasePart)
	local entry = followers[owner]
	if entry and not changed[owner] then
		return
	end
	changed[owner] = nil
	local key = owner:GetAttribute("Mascotas") or ""
	if entry and entry.key == key then
		return
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, key)
	data = ok and type(data) == "table" and data or {}
	local byUid, old, pets = {}, {}, {}
	for _, saved in ipairs(data.list or {}) do
		byUid[saved.uid] = saved
	end
	for _, pet in ipairs(entry and entry.pets or {}) do
		old[pet.uid] = pet
	end
	for _, uid in ipairs(data.equipped or {}) do
		local saved = byUid[uid]
		local cfg = saved and Pets.Get(saved.id)
		if old[uid] then -- esta ya te seguía
			table.insert(pets, old[uid])
			old[uid] = nil
		elseif cfg then
			local model = PetModels.BuildPet(cfg, saved.v)
			local size = cfg.rarity == "Secreto" and 1.3 or cfg.rarity == "Mitico" and 1.12 or 1
			PetModels.Scale(model, SIZE * size)
			if Pets.Rarities[cfg.rarity].order >= 4 then
				-- Las muy raras dejan una estela de su color al andar
				local top, low = Instance.new("Attachment"), Instance.new("Attachment")
				top.Position, low.Position = Vector3.new(0, 0.35, 0.6), Vector3.new(0, -0.35, 0.6)
				local trail = Instance.new("Trail")
				trail.Attachment0, trail.Attachment1 = top, low
				trail.Color = ColorSequence.new(Pets.Rarities[cfg.rarity].color)
				trail.Transparency = NumberSequence.new(0.35, 1)
				trail.WidthScale = NumberSequence.new(1, 0)
				trail.LightEmission = 0.8
				trail.Lifetime = 0.45
				trail.FaceCamera = true
				top.Parent, low.Parent, trail.Parent = model.PrimaryPart, model.PrimaryPart, model.PrimaryPart
			end
			model.Parent = folder
			table.insert(pets, {
				uid = uid,
				model = model,
				rig = PetModels.Rig(model),
				feet = FEET * size,
				position = root.Position,
				look = root.CFrame.LookVector,
				speed = 0,
				still = 0, -- segundos parada
				trick = 0, -- momento en que empezó su última pirueta
				move = #pets, -- cuál toca: van cambiando
			})
		end
	end
	for _, pet in pairs(old) do
		pet.model:Destroy()
	end
	followers[owner] = { key = key, pets = pets }
end

local FLAT = Vector3.new(1, 0, 1)
RunService.RenderStepped:Connect(function(dt: number)
	local camera = workspace.CurrentCamera
	local t = os.clock()
	local light = player:GetAttribute("Ligero")
	for _, owner in ipairs(Players:GetPlayers()) do
		local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
		local humanoid = owner.Character and owner.Character:FindFirstChildOfClass("Humanoid")
		local far = not root or not humanoid or not camera or (root.Position - camera.CFrame.Position).Magnitude > VIEW_DISTANCE
		-- En modo ligero solo se ven las tuyas
		if far or (owner ~= player and light) then
			if followers[owner] then
				clear(owner)
			end
			continue
		end
		refresh(owner, root)
		-- Las de otros jugadores, si están lejos, se mueven a la mitad de fotogramas
		local crew = followers[owner]
		if #crew.pets == 0 then
			continue
		end
		crew.waited = (crew.waited or 0) + dt
		if owner ~= player and (root.Position - camera.CFrame.Position).Magnitude > 60 and crew.waited < 1 / 28 then
			continue
		end
		local dt = crew.waited
		crew.waited = 0
		local floor = root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight
		for i, pet in ipairs(followers[owner].pets) do
			local goal = (root.CFrame * CFrame.new(SLOTS[i] or SLOTS[1])).Position
			goal = Vector3.new(goal.X, floor + pet.feet, goal.Z)
			local before = pet.position
			if (goal - before).Magnitude > 45 then
				pet.position = goal -- te has teletransportado
			else
				pet.position = before:Lerp(goal, 1 - math.exp(-7 * dt))
			end
			local moved = (pet.position - before) * FLAT
			local walking = math.clamp(moved.Magnitude / math.max(dt, 1e-3) / 8, 0, 1)
			pet.speed += (walking - pet.speed) * (1 - math.exp(-10 * dt))
			-- Mira hacia donde anda; parada, hacia donde miras tú
			local look = walking > 0.15 and moved.Unit or root.CFrame.LookVector * FLAT
			if look.Magnitude > 0.1 then
				local turned = pet.look:Lerp(look.Unit, 1 - math.exp(-9 * dt)) * FLAT
				pet.look = turned.Magnitude > 0.05 and turned.Unit or look.Unit
			end
			local lift, tilt
			if pet.rig.flies then
				-- Vuela en ochos suaves alrededor de su sitio
				lift, tilt = 1.7 + math.sin(t * 2.6 + i * 2) * 0.35, -0.14 * pet.speed
			else
				local hop = t * 11 + i * 1.7
				lift = math.abs(math.sin(hop)) * 0.85 * pet.speed + (1 + math.sin(t * 3 + i)) * 0.06 * (1 - pet.speed)
				tilt = math.cos(hop) * 0.16 * pet.speed
			end
			-- Parada un rato, hace una gracia (cada una a su ritmo): salto con vuelta, voltereta o baile
			pet.still = pet.speed < 0.1 and pet.still + dt or 0
			if pet.still > 2 and t - pet.trick > 5 + (i % 3) * 1.3 then
				pet.trick = t
				pet.move = pet.move % 3 + 1
				-- Las que brillan sueltan un puñado de chispas al hacer la pirueta
				for _, item in ipairs(pet.model.PrimaryPart:GetChildren()) do
					if item:IsA("ParticleEmitter") then
						item:Emit(8)
					end
				end
			end
			local spin, sway = 0, 0
			local k = (t - pet.trick) / (pet.move == 3 and 1.4 or 0.75)
			if k < 1 and pet.still > 0 then
				local smooth = k * k * (3 - 2 * k)
				if pet.move == 1 then
					spin = smooth * math.pi * 2
					lift += math.sin(k * math.pi) * 1.3
				elseif pet.move == 2 then
					tilt += smooth * math.pi * 2
					lift += math.sin(k * math.pi) * 2
				else
					sway = math.sin(k * math.pi * 6) * 0.3 * math.sin(k * math.pi)
					lift += math.abs(math.sin(k * math.pi * 6)) * 0.35
				end
			end
			local wobble = pet.rig.flies and CFrame.new(math.sin(t * 1.3 + i) * 0.5 * (1 - pet.speed), 0, 0) or CFrame.identity
			PetModels.Animate(pet.rig, CFrame.lookAlong(pet.position + Vector3.new(0, lift, 0), pet.look) * wobble * CFrame.Angles(tilt, spin, sway), t + i * 0.7, pet.speed)
		end
	end
end)
Players.PlayerRemoving:Connect(function(owner)
	clear(owner)
	changed[owner] = nil
end)