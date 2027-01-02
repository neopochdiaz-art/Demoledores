--[[
	Crew (cliente): ROMPER CON AMIGOS (FriendService en el servidor).
	- Esconde el aviso "Invitar a mi obra" de tu propio personaje (los demás sí lo ven).
	- Cuando alguien te invita, sale una ventanita con ¡VAMOS! / NO.
	- Mientras ayudas a alguien, abajo sale "Ayudando a ..." con el botón VOLVER.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ui"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local crewRemote = Remotes:WaitForChild("Crew")

local player = Players.LocalPlayer

-- Tu propio aviso no te sirve: se esconde solo para ti
local function hideOwnPrompt(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local prompt = root and root:WaitForChild("Invitar", 10)
	if prompt then
		prompt.Enabled = false
	end
end
player.CharacterAdded:Connect(hideOwnPrompt)
if player.Character then
	task.spawn(hideOwnPrompt, player.Character)
end

local gui = Instance.new("ScreenGui")
gui.Name = "DemoledoresEquipo"
gui.DisplayOrder = 8
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
Ui.fit(gui)

-- Invitación: una ventanita en el centro, arriba
local card = Ui.panel(gui, Ui.calm(Ui.Role.info), 18, {
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromOffset(420, 150),
	Position = UDim2.new(0.5, 0, 0, Ui.isTouch and 120 or 150),
	Visible = false,
})
Ui.outline(card, 4)
local cardText = Ui.text(card, "", { Size = UDim2.new(1, -24, 0, 64), Position = UDim2.fromOffset(12, 8), TextWrapped = true })
local inviter: Player? = nil
local function closeCard()
	card.Visible = false
	inviter = nil
end
Ui.button(card, "¡VAMOS!", Ui.Role.action, { Size = UDim2.fromOffset(186, 62), Position = UDim2.fromOffset(16, 78) }, function()
	if inviter then
		crewRemote:FireServer("accept", inviter)
	end
	closeCard()
end)
Ui.button(card, "NO", Ui.Role.danger, { Size = UDim2.fromOffset(186, 62), Position = UDim2.fromOffset(218, 78) }, closeCard)

crewRemote.OnClientEvent:Connect(function(action, from)
	if action == "invite" and typeof(from) == "Instance" then
		inviter = from
		cardText.Text = "🤝 " .. from.DisplayName .. " te invita a romper su edificio. ¡Cobráis los dos!"
		card.Visible = true
		local pop = card:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", card)
		pop.Scale = 0.6
		TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		local mine = from
		task.delay(25, function()
			if inviter == mine then
				closeCard()
			end
		end)
	end
end)

-- Mientras ayudas: abajo, encima de la barra de estamina
local helping = Ui.panel(gui, Ui.calm(Ui.Role.info), 14, {
	AnchorPoint = Vector2.new(0.5, 1),
	Size = UDim2.fromOffset(340, 46),
	Position = UDim2.new(0.5, 12, 1, -142),
	Visible = false,
})
Ui.outline(helping, 3)
local helpingText = Ui.text(helping, "", { Size = UDim2.new(1, -130, 1, -8), Position = UDim2.fromOffset(10, 4) })
Ui.button(helping, "VOLVER", Ui.Role.action, { Size = UDim2.fromOffset(110, 40), Position = UDim2.new(1, -116, 0, 2) }, function()
	crewRemote:FireServer("leave")
	Remotes.Teleport:FireServer("plot")
end)
local function refresh()
	local name = player:GetAttribute("AyudandoA")
	helping.Visible = name ~= nil
	helpingText.Text = name and "🤝 Ayudando a " .. name or ""
end
player:GetAttributeChangedSignal("AyudandoA"):Connect(refresh)
refresh()
-- En las cinemáticas no se ve nada de esto
player:GetAttributeChangedSignal("Cine"):Connect(function()
	gui.Enabled = not player:GetAttribute("Cine")
end)
