--[[
	Offline (cliente): "Mientras no estabas, tus obreros ganaron X $".
	Sale al entrar si tienes dinero por cobrar (atributo OfflineDinero, WorkerService).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local window = Ui.window({
	id = "offline",
	gui = "DemoledoresOffline",
	size = Vector2.new(520, 360),
	title = "¡BIENVENIDO DE VUELTA!",
	icon = "casco",
	color = Ui.Colors.yellow,
	order = 8,
})
Ui.text(window.body, "Mientras no estabas, tus obreros ganaron", { Size = UDim2.new(1, -40, 0, 28), Position = UDim2.fromOffset(20, 22) })
local amountLabel = Ui.text(window.body, "", { Size = UDim2.new(1, -40, 0, 82), Position = UDim2.fromOffset(20, 58), Font = Ui.TITLE, TextColor3 = Color3.fromRGB(140, 255, 110) })
amountLabel:FindFirstChildOfClass("UIStroke").Thickness = 4
local timeLabel = Ui.text(window.body, "", { Size = UDim2.new(1, -40, 0, 22), Position = UDim2.fromOffset(20, 146), TextColor3 = Color3.fromRGB(215, 222, 255) })

-- Monedas que saltan del botón y vuelan hasta el contador de dinero
local function coins(from: GuiObject)
	local target = player.PlayerGui:FindFirstChild("Dinero", true)
	local gui = Ui.new("ScreenGui", player.PlayerGui, { Name = "DemoledoresMonedas", DisplayOrder = 20, ResetOnSpawn = false })
	local start = from.AbsolutePosition + from.AbsoluteSize / 2
	local finish = target and target.AbsolutePosition + Vector2.new(18, target.AbsoluteSize.Y / 2) or start - Vector2.new(0, 300)
	for i = 1, player:GetAttribute("Ligero") and 8 or 24 do
		local coin = Ui.panel(gui, Color3.fromRGB(255, 205, 50), 16, { Size = UDim2.fromOffset(32, 32), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(start.X, start.Y) })
		Ui.outline(coin, 3, Color3.fromRGB(175, 105, 15))
		Ui.text(coin, "$", { Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), Font = Ui.TITLE })
		task.spawn(function()
			local out = TweenService:Create(coin, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(start.X + math.random(-230, 230), start.Y + math.random(-190, 90)),
			})
			out:Play()
			out.Completed:Wait()
			task.wait(i * 0.025)
			local back = TweenService:Create(coin, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(finish.X, finish.Y) })
			back:Play()
			back.Completed:Wait()
			coin:Destroy()
			if i % 3 == 0 then
				Ui.sound(Config.Sounds.Cash, 0.35, 1.2 + i * 0.015)
			end
		end)
	end
	task.delay(3, gui.Destroy, gui)
end

local claiming = false
local claim
claim = Ui.button(window.body, "¡COBRAR!", Ui.Colors.green, { Size = UDim2.fromOffset(300, 76), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -20) }, function()
	if claiming then
		return
	end
	claiming = true
	coins(claim.button)
	Remotes:WaitForChild("ClaimOffline"):InvokeServer()
	window.close()
	claiming = false
end)

local function timeText(seconds: number): string
	local hours, minutes = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
	if hours >= Config.Offline.MaxSeconds / 3600 then
		return "Tiempo: " .. hours .. " h (el máximo)"
	end
	return "Tiempo: " .. (hours > 0 and hours .. " h " or "") .. minutes .. " min"
end

local shown = false
local function check()
	local money = player:GetAttribute("OfflineDinero") or 0
	if shown or money <= 0 then
		return
	end
	shown = true
	-- Espera a que acaben el regalo del día (Progress), la bienvenida y las cinemáticas
	task.wait(1)
	while player.PlayerGui:FindFirstChild("DemoledoresBienvenida") or player:GetAttribute("Cine") or not player:GetAttribute("RegaloVisto") do
		task.wait(0.3)
	end
	task.wait(0.8)
	amountLabel.Text = "+0 $"
	timeLabel.Text = timeText(player:GetAttribute("OfflineSegundos") or 0)
	window.open()
	-- El número sube contando
	local start = os.clock()
	while os.clock() - start < 1.2 do
		local t = (os.clock() - start) / 1.2
		amountLabel.Text = "+" .. Config.FormatMoney(math.floor(money * (1 - (1 - t) ^ 3))) .. " $"
		task.wait()
	end
	amountLabel.Text = "+" .. Config.FormatMoney(money) .. " $"
	shown = false
end
player:GetAttributeChangedSignal("OfflineDinero"):Connect(check)
check()
