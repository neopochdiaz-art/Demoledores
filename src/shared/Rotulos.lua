--[[
	Rotulos (cliente): las letras grandes de los efectos (combo, "¡DEMOLIDO!", daño, títulos
	de cine) y cuánto encogen en el móvil. Las usan Effects.client.lua y Cine.lua.
]]

local Players = game:GetService("Players")

local Rotulos = {}
local player = Players.LocalPlayer

Rotulos.YELLOW = Color3.fromRGB(255, 200, 40)

function Rotulos.label(parent: Instance, props): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.LuckiestGuy
	l.TextScaled = true
	l.TextColor3 = Rotulos.YELLOW
	l.TextStrokeTransparency = 0
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- En pantallas pequeñas (móvil) los carteles grandes se encogen
function Rotulos.fit(): number
	local camera = workspace.CurrentCamera
	return camera and math.clamp(camera.ViewportSize.Y / 620, 0.6, 1) or 1
end

-- Dónde va la tira de arriba en el móvil (px): centro, ancho y altura. La mide Hud
function Rotulos.band(): (number, number, number)
	local place = player:GetAttribute("AvisosPx")
	if typeof(place) == "Vector3" then
		return place.X, place.Y, place.Z
	end
	local size = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800, 360)
	return size.X / 2, math.min(320, size.X * 0.4), size.Y * 0.15
end

return Rotulos
