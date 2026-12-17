--[[
	Achievements (cliente): botón LOGROS y su ventana, con la lista para bajar.
	La lista está en Config.Achievements; lo conseguido llega en los atributos
	"Logros" y "Logro_<stat>" desde AchievementService.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))

local player = Players.LocalPlayer

local window = Ui.window({
	id = "logros",
	gui = "DemoledoresLogros",
	size = Vector2.new(820, 520),
	title = "LOGROS",
	icon = "trofeo",
	color = Ui.Colors.blue,
})
Ui.menuTile(5, "trofeo", "LOGROS", Ui.Colors.blue, function()
	window.toggle()
end)
local totalBar = Ui.bar(window.header, Ui.Colors.yellow, { Size = UDim2.fromOffset(240, 30), Position = UDim2.new(1, -300, 0, 15) })
local list = Ui.grid(window.body, Vector2.new(382, 92), 10, { Size = UDim2.new(1, -8, 1, -12), Position = UDim2.fromOffset(4, 6) })

-- Icono de cada tipo de logro
local ICONS = { bloques = "mazo", edificios = "casa", dinero = "moneda", mazos = "mazo", obreros = "casco", fuerza = "pesa", rebirths = "rebirth" }

local rows = {}
for i, achievement in ipairs(Config.Achievements) do
	local row, gradient = Ui.panel(list, Color3.fromRGB(88, 98, 184), 14, { LayoutOrder = i })
	Ui.outline(row, 3)
	Ui.icon(row, ICONS[achievement.stat] or "estrella", { Size = UDim2.fromOffset(66, 66), Position = UDim2.fromOffset(10, 12) })
	Ui.text(row, achievement.name, { Size = UDim2.new(1, -96, 0, 22), Position = UDim2.fromOffset(84, 8), TextXAlignment = Enum.TextXAlignment.Left })
	Ui.text(row, "+" .. Config.FormatMoney(achievement.reward) .. " $", {
		Size = UDim2.new(1, -96, 0, 20),
		Position = UDim2.fromOffset(84, 32),
		Font = Ui.TITLE,
		TextColor3 = Color3.fromRGB(150, 255, 130),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	rows[i] = { frame = row, gradient = gradient, bar = Ui.bar(row, Ui.Colors.yellow, { Size = UDim2.new(1, -100, 0, 22), Position = UDim2.fromOffset(84, 58) }) }
end

local function refresh()
	local done = {}
	for id in string.gmatch(player:GetAttribute("Logros") or "", "[^,]+") do
		done[id] = true
	end
	local total = 0
	for i, achievement in ipairs(Config.Achievements) do
		local row = rows[i]
		local won = done[achievement.id]
		total += won and 1 or 0
		local value = math.min(player:GetAttribute("Logro_" .. achievement.stat) or 0, achievement.goal)
		row.bar.set(won and 1 or value / achievement.goal, won and "¡CONSEGUIDO!" or Config.FormatMoney(value) .. " / " .. Config.FormatMoney(achievement.goal), won and Ui.Colors.green or Ui.Colors.yellow)
		row.frame.LayoutOrder = won and i + 100 or i -- los que faltan, primero
	end
	totalBar.set(total / #Config.Achievements, total .. " / " .. #Config.Achievements)
end
window.onOpen = refresh
player.AttributeChanged:Connect(function(name)
	if window.gui.Enabled and string.sub(name, 1, 5) == "Logro" then
		refresh()
	end
end)