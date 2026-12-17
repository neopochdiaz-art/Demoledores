--[[
	Quests (cliente): botón MISIONES y la ventana con las misiones del día.
	Los datos llegan en el atributo "Quests" (JSON) desde QuestService.
	Cuando una misión avanza, el botón da un saltito.
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))

local player = Players.LocalPlayer

local window = Ui.window({
	id = "misiones",
	gui = "DemoledoresMisiones",
	size = Vector2.new(600, 430),
	title = "MISIONES DE HOY",
	icon = "mision",
	color = Ui.Colors.yellow,
})
local button = Ui.menuTile(4, "mision", "MISIONES", Ui.Colors.yellow, function()
	window.toggle()
end)
local resetLabel = Ui.text(window.body, "", { Size = UDim2.new(1, -40, 0, 22), Position = UDim2.new(0, 20, 1, -32), TextColor3 = Color3.fromRGB(200, 208, 255) })

local rows = {}
for i = 1, 3 do
	local row = Ui.panel(window.body, Color3.fromRGB(88, 98, 184), 14, { Size = UDim2.new(1, -24, 0, 96), Position = UDim2.fromOffset(12, 12 + (i - 1) * 106) })
	Ui.outline(row, 3)
	rows[i] = {
		frame = row,
		text = Ui.text(row, "", { Size = UDim2.new(1, -200, 0, 28), Position = UDim2.fromOffset(16, 12), TextXAlignment = Enum.TextXAlignment.Left }),
		reward = Ui.pill(row, "moneda", { Size = UDim2.fromOffset(152, 32), Position = UDim2.new(1, -164, 0, 10) }),
		bar = Ui.bar(row, Ui.Colors.yellow, { Size = UDim2.new(1, -32, 0, 30), Position = UDim2.fromOffset(16, 52) }),
	}
	rows[i].reward.TextColor3 = Color3.fromRGB(150, 255, 130)
end

local lastDone = -1
local lastTotal = -1
local function refresh()
	local ok, quests = pcall(function()
		return HttpService:JSONDecode(player:GetAttribute("Quests") or "[]")
	end)
	if not ok or type(quests) ~= "table" then
		return
	end
	local done, total = 0, 0
	for i, row in ipairs(rows) do
		local q = quests[i]
		row.frame.Visible = q ~= nil
		if q then
			total += q.progress / q.goal
			row.text.Text = (q.done and "✅ " or "") .. q.text
			row.reward.Text = "+" .. Ui.short(q.reward) .. " $"
			local nextIn = q.next and math.max(0, q.next - os.time())
			row.bar.set(q.progress / q.goal, nextIn and string.format("¡HECHA! Otra en %d:%02d", math.floor(nextIn / 60), nextIn % 60) or q.done and "¡HECHA!" or q.progress .. " / " .. q.goal, q.done and Ui.Colors.green or Ui.Colors.yellow)
			if q.done then
				done += 1
			end
		end
	end
	button.set(#quests > 0 and done == #quests and "¡HECHAS!" or "MISIONES")
	-- Saltito del botón cuando algo avanza (no la primera vez)
	if lastTotal >= 0 and (total > lastTotal + 0.001 or done ~= lastDone) then
		button.scale.Scale = 1.2
		TweenService:Create(button.scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	lastDone, lastTotal = done, total
end
player:GetAttributeChangedSignal("Quests"):Connect(refresh)
refresh()
window.onOpen = refresh

-- Cuenta atrás hasta las misiones nuevas
task.spawn(function()
	while true do
		if window.gui.Enabled then
			local left = math.max(0, (player:GetAttribute("QuestsReset") or 0) - os.time())
			refresh()
			resetLabel.Text = string.format("Misiones nuevas en %d h %02d min", math.floor(left / 3600), math.floor(left / 60) % 60)
		end
		task.wait(0.5)
	end
end)