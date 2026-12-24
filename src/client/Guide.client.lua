--[[
	Guide (cliente): ayuda a los jugadores nuevos con una flecha de luz en el suelo.
	1. Si aún no has ganado nada: te lleva a tu obra.
	2. Si ya te llega para el siguiente mazo: te lleva a la tienda.
	3. Si estás lejos de tu obra: te lleva de vuelta.
	Solo en los primeros niveles; luego desaparece para no molestar.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local player = Players.LocalPlayer

local COLOR = Color3.fromRGB(255, 210, 60)

-- Punto de destino con su cartel
local target = Instance.new("Part")
target.Name = "GuiaDestino"
target.Anchored = true
target.CanCollide = false
target.CanQuery = false
target.CanTouch = false
target.Transparency = 1
target.Size = Vector3.new(1, 1, 1)
local targetAttachment = Instance.new("Attachment")
targetAttachment.Parent = target
local sign = Instance.new("BillboardGui")
sign.Size = UDim2.fromOffset(260, 60)
sign.StudsOffset = Vector3.new(0, 1, 0) -- más arriba lo tapa el panel del contrato
sign.AlwaysOnTop = true
sign.Parent = target
local text = Instance.new("TextLabel")
text.Size = UDim2.fromScale(1, 1)
text.BackgroundTransparency = 1
text.Font = Enum.Font.LuckiestGuy
text.TextScaled = true
text.TextColor3 = COLOR
text.TextStrokeTransparency = 0
text.Parent = sign

local beam = Instance.new("Beam")
beam.Color = ColorSequence.new(COLOR)
beam.LightEmission = 1
beam.Width0 = 0.3 -- fina junto al jugador, para no tapar la vista
beam.Width1 = 1.2
beam.FaceCamera = true
beam.Segments = 20
beam.CurveSize0 = 0
beam.CurveSize1 = 0
beam.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.2, 0.45),
	NumberSequenceKeypoint.new(0.9, 0.35),
	NumberSequenceKeypoint.new(1, 1),
})
beam.Attachment1 = targetAttachment
beam.Parent = target

local function ownsBetterThanWood(): boolean
	for id in string.gmatch(player:GetAttribute("OwnedTools") or "", "[^,]+") do
		if id ~= Config.Hammers[1].id then
			return true
		end
	end
	return false
end

-- Devuelve el destino y el texto, o nada si no hace falta guiar
local function goal(): (Vector3?, string?)
	if (player:GetAttribute("Rebirths") or 0) > 0 or (player:GetAttribute("Level") or 1) > 3 then
		return nil, nil
	end
	local center = player:GetAttribute("PlotCenter")
	if (player:GetAttribute("Earned") or 0) == 0 and typeof(center) == "Vector3" then
		return center, "¡GOLPEA TU OBRA!"
	end
	local hammer = Config.NextHammer(player:GetAttribute("OwnedTools"))
	if hammer and not ownsBetterThanWood() and (player:GetAttribute("Money") or 0) >= hammer.price then
		return Config.Shop.Position, "¡COMPRA UN MAZO MEJOR!"
	end
	-- Después de comprar (o si se pierde), de vuelta a su obra
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and typeof(center) == "Vector3" and (root.Position - center).Magnitude > 55 then
		return center, "¡VUELVE A TU OBRA!"
	end
	return nil, nil
end

local accumulated = 0
RunService.Heartbeat:Connect(function(dt)
	accumulated += dt
	if accumulated < 0.25 then
		return
	end
	accumulated = 0
	local position, message = goal()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local rootAttachment = root and root:FindFirstChild("RootAttachment")
	if not position or not rootAttachment then
		target.Parent = nil
		return
	end
	local close = (Vector3.new(root.Position.X, position.Y, root.Position.Z) - position).Magnitude < 22
	target.Position = position + Vector3.new(0, 2, 0)
	text.Text = message
	-- Sin cartel si ya lo dice la bienvenida o el objetivo de arriba: basta la flecha
	sign.Enabled = not player:GetAttribute("AvisoFijo") and message ~= "¡COMPRA UN MAZO MEJOR!"
	beam.Attachment0 = rootAttachment
	beam.Enabled = not close
	target.Parent = workspace
end)
