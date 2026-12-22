--[[
	Pruebas (cliente): el MODO PRUEBAS. Solo lo ve el creador del juego (y en Studio):
	el servidor pone el atributo "PuedeProbar" y lo comprueba en cada petición.
	Lo que pruebes no se guarda: al salir vuelve tu partida de antes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Ui = require(ReplicatedStorage.Shared:WaitForChild("Ui"))

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

if not player:GetAttribute("PuedeProbar") then
	player:GetAttributeChangedSignal("PuedeProbar"):Wait()
end

local function ask(action: string, arg)
	local ok, result = pcall(function()
		return Remotes:WaitForChild("Pruebas"):InvokeServer(action, arg)
	end)
	return ok and result
end

local window = Ui.window({
	id = "pruebas",
	gui = "DemoledoresPruebas",
	size = Vector2.new(880, 520),
	title = "🧪 MODO PRUEBAS",
	icon = "engranaje",
	color = Ui.Colors.purple or Color3.fromRGB(150, 90, 230),
})
Ui.text(window.body, "Nada de esto se guarda: al SALIR vuelve tu partida de antes.", { Size = UDim2.new(1, -40, 0, 24), Position = UDim2.fromOffset(20, 8) })
local list = Ui.grid(window.body, Vector2.new(196, 58), 10, { Size = UDim2.new(1, -20, 1, -44), Position = UDim2.fromOffset(10, 38) })

local passButtons = {}
local function add(order: number, text: string, color: Color3, action: string, arg)
	local item = Ui.button(list, text, color, { LayoutOrder = order }, function()
		ask(action, arg)
	end)
	return item
end

add(1, "💰 +DINERO x10", Ui.Colors.green, "money", 10)
add(2, "💰 +DINERO x1000", Ui.Colors.green, "money", 1000)
add(3, "💪 +5 FUERZA", Ui.Colors.red, "fuerza")
add(4, "🔄 +1 REBIRTH", Ui.Colors.blue, "rebirth")
add(5, "🏗️ CONTRATO +1", Ui.Colors.yellow, "contract", 1)
add(6, "🏗️ CONTRATO -1", Ui.Colors.yellow, "contract", -1)
add(7, "🔨 TODOS LOS MAZOS", Ui.Colors.blue, "hammers")
add(8, "🥚 10 HUEVOS DE CADA", Ui.Colors.green, "eggs")
add(9, "🐾 MASCOTA DE CADA RAREZA", Ui.Colors.green, "pets")
add(10, "👷 MEJORES OBREROS", Ui.Colors.yellow, "workers")
add(11, "🏋️ RACHA DEL GIMNASIO", Ui.Colors.red, "gym")
add(12, "🌈 EDIFICIO RARO", Ui.Colors.blue, "rare")
add(13, "🌟 HORA DORADA", Ui.Colors.yellow, "golden")
add(14, "🍀 HORA DE LA SUERTE", Ui.Colors.green, "lucky")
for i, pass in ipairs(Config.GamePasses) do
	passButtons[pass.key] = { pass = pass, item = add(20 + i, "", Ui.Colors.grey, "pass", pass.key) }
end
add(40, "🚪 SALIR", Ui.Colors.red, "exit")

local function refreshPasses()
	for key, b in pairs(passButtons) do
		local on = Config.HasPass(player, key)
		b.item.set(b.pass.icon .. " " .. string.upper(b.pass.name) .. ": " .. (on and "SÍ" or "NO"), on and Ui.Colors.green or Ui.Colors.grey)
	end
end
player:GetAttributeChangedSignal("Pases"):Connect(refreshPasses)

function window.onOpen()
	refreshPasses()
	if not player:GetAttribute("ModoPruebas") then
		ask("start")
	end
end

-- Botón para abrirlo (al lado del de Robux) y cartel arriba mientras estás probando
local gui = Ui.new("ScreenGui", nil, { Name = "DemoledoresBotonPruebas", ResetOnSpawn = false, DisplayOrder = 3 })
Ui.fit(gui)
Ui.button(gui, "🧪 PRUEBAS", Color3.fromRGB(150, 90, 230), Ui.isTouch and { Size = UDim2.fromOffset(110, 40), Position = UDim2.new(0.4, 18, 0, -50) } or { Size = UDim2.fromOffset(170, 46), Position = UDim2.new(0, 22, 0.5, -240) }, window.toggle)
local banner = Ui.text(gui, "🧪 MODO PRUEBAS · no se guarda nada", {
	Size = UDim2.fromOffset(420, 30),
	AnchorPoint = Vector2.new(0.5, 0),
	Position = Ui.isTouch and UDim2.new(0.5, 0, 1, -30) or UDim2.new(0.5, 0, 1, -122), -- encima de la barra de abajo
	TextColor3 = Color3.fromRGB(220, 180, 255),
	Visible = false,
})
local function refresh()
	gui.Enabled = not player:GetAttribute("Cine")
	banner.Visible = player:GetAttribute("ModoPruebas") == true
end
player:GetAttributeChangedSignal("Cine"):Connect(refresh)
player:GetAttributeChangedSignal("ModoPruebas"):Connect(refresh)
refresh()
gui.Parent = player:WaitForChild("PlayerGui")
