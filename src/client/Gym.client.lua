--[[
	Gym (cliente): entrenar en el GIMNASIO (GymService).
	- En un puesto: panel abajo con el puesto, cuánto da cada repetición y los botones
	  LEVANTAR y SALIR. En el ordenador, también clic, E (levantar) y espacio (salir).
	  Con el AUTO encendido levanta solo.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local gui = Ui.new("ScreenGui", player.PlayerGui, { Name = "DemoledoresGimnasio", ResetOnSpawn = false, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
Ui.fit(gui)
local panel = Ui.panel(gui, Ui.calm(Ui.Role.info), 18, { Size = UDim2.fromOffset(420, 150), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24) })
Ui.outline(panel, 4)
Ui.icon(panel, "pesa", { Size = UDim2.fromOffset(84, 84), Position = UDim2.fromOffset(-20, -30), Rotation = -10, ZIndex = 4 }, true)
local title = Ui.text(panel, "", { Size = UDim2.new(1, -90, 0, 30), Position = UDim2.fromOffset(70, 8), Font = Ui.TITLE })
local info = Ui.text(panel, "", { Size = UDim2.new(1, -90, 0, 22), Position = UDim2.fromOffset(70, 40), TextColor3 = Ui.Colors.yellow })
local repsText = Ui.text(panel, "", { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.new(0, 12, 1, -24), TextColor3 = Color3.fromRGB(255, 225, 200) })

local lastLift, reps = 0, 0
local function lift()
	if not player:GetAttribute("Puesto") or os.clock() - lastLift < Config.Gym.RepCooldown then
		return
	end
	lastLift = os.clock()
	reps += 1
	repsText.Text = Ui.isTouch and "Repeticiones: " .. reps or "Repeticiones: " .. reps .. "   ·   Clic o E: levantar   ·   Espacio: salir"
	Remotes:WaitForChild("GymLift"):FireServer()
end
local function leave()
	if player:GetAttribute("Puesto") then
		Remotes:WaitForChild("GymLeave"):FireServer()
	end
end

local liftButton = Ui.button(panel, "¡LEVANTAR!", Ui.Role.action, { Size = UDim2.new(0.62, -16, 0, 52), Position = UDim2.new(0, 12, 0, 68) }, lift)
local pop = Ui.new("UIScale", liftButton.button)
liftButton.button.Activated:Connect(function()
	pop.Scale = 0.88
	TweenService:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end)
Ui.button(panel, "SALIR", Ui.Role.quiet, { Size = UDim2.new(0.38, -12, 0, 52), Position = UDim2.new(0.62, 0, 0, 68) }, leave)

local function refresh()
	local name = player:GetAttribute("Puesto")
	gui.Enabled = name ~= nil
	if name then
		reps = 0
		title.Text = name
		info.Text = "+" .. (player:GetAttribute("PuestoXp") or 1) .. " 💪 por repetición  ·  ¡sin parar = combo!"
		repsText.Text = Ui.isTouch and "Pulsa LEVANTAR" or "Clic o E: levantar   ·   Espacio: salir"
	end
end
player:GetAttributeChangedSignal("Puesto"):Connect(refresh)
refresh()

-- Racha de gimnasio: encima del panel (Config.GymStreak)
local streakPill = Ui.panel(panel, Ui.Colors.dark, 10, { Size = UDim2.fromOffset(330, 26), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -4) })
local streakText = Ui.text(streakPill, "", { Size = UDim2.new(1, -12, 1, -4), Position = UDim2.fromOffset(6, 2) })
local function refreshStreak()
	local S = Config.GymStreak
	local streak, done = player:GetAttribute("GymStreak") or 0, player:GetAttribute("GymDone")
	if done then
		streakText.Text = "🔥 Racha de gym: " .. streak .. (streak == 1 and " día" or " días") .. " · ¡hecho!  ·  +" .. math.floor(S.XpBonus * math.min(streak, S.MaxDays) * 100) .. " % hoy"
		streakText.TextColor3 = Ui.Colors.yellow
	else
		streakText.Text = "🔥 Racha de gym: " .. streak .. (streak == 1 and " día" or " días") .. "  ·  hoy " .. math.min(player:GetAttribute("GymReps") or 0, S.Reps) .. "/" .. S.Reps
		streakText.TextColor3 = Color3.new(1, 1, 1)
	end
end
for _, name in ipairs({ "GymStreak", "GymDone", "GymReps" }) do
	player:GetAttributeChangedSignal(name):Connect(refreshStreak)
end
refreshStreak()

-- Cada repetición: COMBO en grande, la cámara tiembla un poco y sudas
local comboText = Ui.text(gui, "", { Size = UDim2.fromOffset(260, 44), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -212), Font = Ui.TITLE, TextColor3 = Ui.Colors.yellow })
local comboScale = Ui.new("UIScale", comboText)
local shakeUntil = 0
Remotes:WaitForChild("Effects").OnClientEvent:Connect(function(kind, xp, combo)
	if kind ~= "gymrep" then
		return
	end
	if combo >= 3 then
		comboText.Text = "🔥 COMBO x" .. combo .. "  +" .. math.min(combo - 1, 50) .. " %"
		comboText.TextColor3 = Ui.Colors.yellow:Lerp(Color3.fromRGB(255, 80, 200), math.min(combo, 50) / 50)
		comboScale.Scale = 1.3
		TweenService:Create(comboScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	else
		comboText.Text = ""
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local head = character and character:FindFirstChild("Head")
	if humanoid then
		shakeUntil = os.clock() + 0.18
		task.spawn(function()
			while os.clock() < shakeUntil do
				humanoid.CameraOffset = Vector3.new(math.random(-10, 10), math.random(-10, 10), 0) / 70
				task.wait()
			end
			humanoid.CameraOffset = Vector3.zero
		end)
	end
	if head then
		local sweat = head:FindFirstChild("Sudor")
		if not sweat then
			sweat = Instance.new("ParticleEmitter")
			sweat.Name = "Sudor"
			sweat.Enabled = false
			sweat.Color = ColorSequence.new(Color3.fromRGB(170, 220, 255))
			sweat.LightEmission = 0.4
			sweat.Size = NumberSequence.new(0.18, 0.05)
			sweat.Lifetime = NumberRange.new(0.4, 0.7)
			sweat.Speed = NumberRange.new(3, 6)
			sweat.SpreadAngle = Vector2.new(70, 70)
			sweat.Acceleration = Vector3.new(0, -30, 0)
			sweat.Parent = head
		end
		sweat:Emit(combo >= 10 and 6 or 3)
	end
end)
player:GetAttributeChangedSignal("Puesto"):Connect(function()
	comboText.Text = ""
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not player:GetAttribute("Puesto") then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.E then
		lift()
	end
end)
UserInputService.JumpRequest:Connect(leave)

-- Los puestos que aún no puedes usar no te ofrecen "Entrenar": si no, al estar entre dos,
-- la E coge el que tienes delante (quizá uno bloqueado) y no el de al lado. El cartel
-- de cada puesto ya dice lo que pide. (El servidor nunca cambia este alcance.)
local trainPrompts = {}
local function lockOne(prompt: ProximityPrompt)
	local strength = player:GetAttribute("Stat_Fuerza") or 1
	local rebirths = player:GetAttribute("Rebirths") or 0
	for _, def in ipairs(Config.Gym.Stations) do
		if string.sub(prompt.ObjectText, 1, #def.name + 1) == def.name .. " " then
			prompt.MaxActivationDistance = (strength >= def.strength and rebirths >= def.rebirths) and 9 or 0
		end
	end
end
local function lockPrompts()
	for prompt in pairs(trainPrompts) do
		lockOne(prompt)
	end
end
local function watch(prompt: Instance)
	if prompt:IsA("ProximityPrompt") and prompt.ActionText == "Entrenar" and not trainPrompts[prompt] then
		trainPrompts[prompt] = true
		lockOne(prompt)
	end
end
for _, prompt in ipairs(workspace:GetDescendants()) do
	watch(prompt)
end
workspace.DescendantAdded:Connect(watch) -- (los puestos los crea el servidor al empezar)
player:GetAttributeChangedSignal("Stat_Fuerza"):Connect(lockPrompts)
player:GetAttributeChangedSignal("Rebirths"):Connect(lockPrompts)

-- Con el AUTO encendido (y desbloqueado), levanta solo
task.spawn(function()
	while true do
		task.wait(Config.Gym.RepCooldown + 0.02)
		if player:GetAttribute("Puesto") and player:GetAttribute("Auto") and Config.HasAutoSwing(player) then
			lift()
		end
	end
end)
