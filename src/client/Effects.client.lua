--[[
	Effects: todo lo que hace que demoler se SIENTA bien.
	- Polvo, chispas y trozos al golpear
	- Sonidos de golpe, cristal, escombros y explosión
	- Temblor de cámara (más fuerte cuanto más cerca estás)
	- Combos y dinero flotando
	- Celebración con confeti al completar un contrato

	El servidor manda los eventos por Remotes.Effects; aquí solo se dibujan.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local YELLOW = Color3.fromRGB(255, 200, 40)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

------------------------------------------------------------------
-- Utilidades
------------------------------------------------------------------

-- Un punto invisible en el mundo donde poner partículas y sonidos
local function anchorAt(position: Vector3, lifetime: number)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(position)
	p.Parent = workspace
	Debris:AddItem(p, lifetime)
	local attachment = Instance.new("Attachment")
	attachment.Parent = p
	return p, attachment
end

local function burst(parent: Instance, props, count: number)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	e:Emit(count)
	return e
end

local function playSound(parent: Instance, soundId: string, volume: number, speed: number?)
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume
	s.PlaybackSpeed = speed or (0.9 + math.random() * 0.2)
	s.RollOffMaxDistance = 250
	s.Parent = parent
	s:Play()
end

local function dust(attachment: Attachment, size: number, count: number)
	burst(attachment, {
		Texture = SMOKE,
		Color = ColorSequence.new(Color3.fromRGB(200, 185, 165)),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size),
			NumberSequenceKeypoint.new(1, size * 3),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(1, 2),
		Speed = NumberRange.new(3, 9),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
		Acceleration = Vector3.new(0, 2, 0),
		RotSpeed = NumberRange.new(-40, 40),
		Rotation = NumberRange.new(0, 360),
	}, count)
end

local function chunks(attachment: Attachment, color: Color3, count: number)
	burst(attachment, {
		Texture = "rbxasset://textures/particles/explosion01_core_main.dds",
		Color = ColorSequence.new(color),
		Size = NumberSequence.new(0.35),
		Lifetime = NumberRange.new(0.6, 1.2),
		Speed = NumberRange.new(12, 22),
		SpreadAngle = Vector2.new(70, 70),
		Acceleration = Vector3.new(0, -60, 0),
		RotSpeed = NumberRange.new(-300, 300),
		Rotation = NumberRange.new(0, 360),
	}, count)
end

------------------------------------------------------------------
-- Temblor de cámara
------------------------------------------------------------------

local shake = 0

local function addShake(amount: number, position: Vector3?)
	if position then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			local distance = (root.Position - position).Magnitude
			amount *= math.clamp(1 - distance / 90, 0, 1)
		end
	end
	shake = math.min(2.5, math.max(shake, amount))
end

RunService.RenderStepped:Connect(function(dt)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	if shake > 0.01 then
		humanoid.CameraOffset = Vector3.new(
			(math.random() - 0.5) * shake,
			(math.random() - 0.5) * shake,
			(math.random() - 0.5) * shake
		)
		shake *= math.exp(-dt * 8)
	elseif humanoid.CameraOffset ~= Vector3.zero then
		shake = 0
		humanoid.CameraOffset = Vector3.zero
	end
end)

------------------------------------------------------------------
-- Interfaz de combos, dinero flotante y celebración
------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresEfectos"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function makeLabel(props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.LuckiestGuy
	l.TextScaled = true
	l.TextColor3 = YELLOW
	l.TextStrokeTransparency = 0
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = gui
	return l
end

local comboLabel = makeLabel({
	Size = UDim2.fromOffset(260, 60),
	Position = UDim2.new(0.5, 0, 0.72, 0),
	Visible = false,
	Rotation = -4,
})
local comboScale = Instance.new("UIScale")
comboScale.Parent = comboLabel
local comboToken = 0

local MULTIPLIER_COLORS = {
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(255, 220, 60),
	Color3.fromRGB(255, 150, 40),
	Color3.fromRGB(255, 70, 50),
	Color3.fromRGB(220, 80, 255),
}

local function showCombo(count: number, multiplier: number, money: number)
	-- Dinero flotando hacia arriba
	local float = makeLabel({
		Size = UDim2.fromOffset(160, 40),
		Position = UDim2.new(0.5 + (math.random() - 0.5) * 0.12, 0, 0.62, 0),
		Text = "+" .. money .. " $",
		TextColor3 = Color3.fromRGB(120, 255, 120),
	})
	TweenService:Create(float, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = float.Position - UDim2.fromScale(0, 0.12),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(float, 1.1)

	if count < 3 then
		return
	end
	comboLabel.Text = "COMBO " .. count .. (multiplier > 1 and ("  x" .. multiplier) or "")
	comboLabel.TextColor3 = MULTIPLIER_COLORS[math.clamp(multiplier, 1, #MULTIPLIER_COLORS)]
	comboLabel.Visible = true
	comboScale.Scale = 1.4
	TweenService:Create(comboScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
	comboToken += 1
	local myToken = comboToken
	task.delay(Config.Combo.Window, function()
		if comboToken == myToken then
			comboLabel.Visible = false
		end
	end)
end

local function celebrate(center: Vector3, name: string, reward: number)
	-- Gran nube de polvo y confeti
	local p, attachment = anchorAt(center + Vector3.new(0, 6, 0), 6)
	dust(attachment, 4, 60)
	local _, high = anchorAt(center + Vector3.new(0, 30, 0), 6)
	burst(high, {
		Texture = SPARK,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 220, 60)),
			ColorSequenceKeypoint.new(0.66, Color3.fromRGB(80, 200, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 255, 120)),
		}),
		Size = NumberSequence.new(0.8),
		Lifetime = NumberRange.new(2, 3.5),
		Speed = NumberRange.new(20, 40),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -25, 0),
		Drag = 1,
		RotSpeed = NumberRange.new(-200, 200),
	}, 160)
	playSound(p, Config.Sounds.Debris, 1.5, 0.8)
	addShake(2, center)

	-- Cartel gigante
	local banner = makeLabel({
		Size = UDim2.fromOffset(600, 110),
		Position = UDim2.fromScale(0.5, 0.4),
		Text = "¡DEMOLIDO!",
		Rotation = -6,
	})
	local sub = makeLabel({
		Size = UDim2.fromOffset(500, 40),
		Position = UDim2.fromScale(0.5, 0.4),
		Text = name .. " · +" .. reward .. " $",
		TextColor3 = Color3.new(1, 1, 1),
	})
	sub.Position = UDim2.new(0.5, 0, 0.4, 75)
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = banner
	TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(2.5, function()
		for _, l in ipairs({ banner, sub }) do
			TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		Debris:AddItem(banner, 0.6)
		Debris:AddItem(sub, 0.6)
	end)
end

------------------------------------------------------------------
-- Eventos del servidor
------------------------------------------------------------------

Remotes.Effects.OnClientEvent:Connect(function(kind: string, ...)
	if kind == "hit" then
		local position: Vector3, broken: number, glass: boolean = ...
		local p, attachment = anchorAt(position, 3)
		dust(attachment, 0.8, 6 + broken * 4)
		chunks(attachment, glass and Color3.fromRGB(180, 220, 240) or Color3.fromRGB(150, 110, 90), 6 + broken * 3)
		burst(attachment, {
			Texture = SPARK,
			Color = ColorSequence.new(YELLOW),
			Size = NumberSequence.new(0.3, 0),
			Lifetime = NumberRange.new(0.15, 0.3),
			Speed = NumberRange.new(15, 25),
			SpreadAngle = Vector2.new(60, 60),
		}, 8)
		playSound(p, Config.Sounds.Hit, 0.8)
		if glass then
			playSound(p, Config.Sounds.Glass, 0.7)
		end
		if broken > 0 then
			playSound(p, Config.Sounds.Break, 0.6 + 0.1 * broken)
		end
		addShake(0.25 + broken * 0.12, position)
	elseif kind == "dust" then
		local position: Vector3, size: number = ...
		local p, attachment = anchorAt(position, 3)
		dust(attachment, size, 8)
		if math.random() < 0.5 then
			playSound(p, Config.Sounds.Debris, 0.5)
		end
	elseif kind == "explosion" then
		local position: Vector3, radius: number = ...
		local p, attachment = anchorAt(position, 4)
		burst(attachment, {
			Texture = FIRE,
			Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 60, 20)),
			LightEmission = 1,
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, radius * 0.4),
				NumberSequenceKeypoint.new(1, radius * 0.9),
			}),
			Transparency = NumberSequence.new(0, 1),
			Lifetime = NumberRange.new(0.4, 0.8),
			Speed = NumberRange.new(10, 30),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 4,
		}, 40)
		dust(attachment, radius * 0.35, 40)
		chunks(attachment, Color3.fromRGB(90, 80, 70), 30)
		local flash = Instance.new("PointLight")
		flash.Color = Color3.fromRGB(255, 170, 80)
		flash.Range = radius * 4
		flash.Brightness = 4
		flash.Parent = p
		TweenService:Create(flash, TweenInfo.new(0.6), { Brightness = 0 }):Play()
		playSound(p, Config.Sounds.Explosion, 2)
		addShake(2.5, position)
	elseif kind == "gold" then
		local position: Vector3, who: string, bonus: number = ...
		local p, attachment = anchorAt(position, 4)
		burst(attachment, {
			Texture = SPARK,
			Color = ColorSequence.new(Color3.fromRGB(255, 220, 80)),
			LightEmission = 1,
			Size = NumberSequence.new(1, 0),
			Lifetime = NumberRange.new(0.8, 1.5),
			Speed = NumberRange.new(10, 25),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -20, 0),
		}, 60)
		playSound(p, Config.Sounds.Glass, 1, 1.5)
		local label = makeLabel({
			Size = UDim2.fromOffset(520, 50),
			Position = UDim2.fromScale(0.5, 0.55),
			Text = "⭐ " .. who .. " rompió el BLOQUE DORADO +" .. bonus .. " $",
		})
		TweenService:Create(label, TweenInfo.new(2.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.fromScale(0.5, 0.45),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		Debris:AddItem(label, 2.6)
	elseif kind == "combo" then
		showCombo(...)
	elseif kind == "complete" then
		celebrate(...)
	end
end)
