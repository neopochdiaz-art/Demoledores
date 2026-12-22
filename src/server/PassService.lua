--[[
	PassService: los PASES DE JUEGO (la lista está en Config.GamePasses).
	Los pases con id = 0 están apagados; si lo están todos, esto no hace nada.

	Pone en el jugador el atributo "Pases" ("Dinero,VIP") y lo que da cada pase lo mira
	quien lo usa, con Config.HasPass. No se guarda nunca: un pase se puede acabar (pruebas
	gratis, devoluciones), así que se pregunta a Roblox al entrar, al comprar y cada minuto.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local CHECK_EVERY = 60 -- segundos. Roblox recuerda la respuesta: preguntar otra vez no cuesta

local PassService = {}

local warned = {} -- pases de los que ya se ha avisado que fallan
local onChanged: (Player) -> () = function() end

-- Etiqueta dorada encima de la cabeza, por encima del nombre
local function updateTag(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local tag = root:FindFirstChild("EtiquetaVIP")
	if not Config.HasPass(player, "VIP") then
		if tag then
			tag:Destroy()
		end
		return
	elseif tag then
		return
	end
	tag = Instance.new("BillboardGui")
	tag.Name = "EtiquetaVIP"
	tag.Size = UDim2.fromScale(2.4, 0.7)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 4.3, 0)
	tag.MaxDistance = 80
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.LuckiestGuy
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 205, 60)
	text.Text = "⭐ VIP"
	text.Parent = tag
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = text
	tag.Parent = root
end

-- Pregunta a Roblox qué pases tiene. bought = id que acaba de comprar.
local function refresh(player: Player, bought: number?)
	if player:GetAttribute("ModoPruebas") then
		return -- en modo pruebas los pases se encienden y apagan a mano
	end
	local owned = {}
	for _, pass in ipairs(Config.GamePasses) do
		if pass.id ~= 0 then
			local ok, has = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.id)
			if not ok then
				if not warned[pass.id] then
					warned[pass.id] = true
					warn("[Demoledores] No se pudo comprobar el pase", pass.key, has)
				end
				has = Config.HasPass(player, pass.key) -- sin respuesta, se queda como estaba
			end
			if has or pass.id == bought then
				table.insert(owned, pass.key)
			end
		end
	end
	local text = table.concat(owned, ",")
	if player.Parent ~= Players or text == (player:GetAttribute("Pases") or "") then
		return
	end
	player:SetAttribute("Pases", text)
	updateTag(player)
	-- El pase VIP trae su mazo: se le da (y se lo pone) la primera vez
	local profile = DataService.Get(player)
	local vip = Config.GetTool("MazoVIP")
	if profile and vip and Config.HasPass(player, "VIP") and not profile.tools[vip.id] then
		DataService.GiveTool(player, vip.id)
		profile.hammer = vip.id
		Remotes.Notify:FireClient(player, "⭐ ¡Tu Mazo VIP ya está en tu mochila!")
	end
	DataService.MarkChanged(player)
	onChanged(player)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		updateTag(player)
	end)
	while player.Parent == Players do
		refresh(player)
		task.wait(CHECK_EVERY)
	end
end

-- changed(player) se llama cuando cambian los pases de un jugador
function PassService.Start(changed: (Player) -> ())
	local active = false
	for _, pass in ipairs(Config.GamePasses) do
		active = active or pass.id ~= 0
	end
	if not active then
		return
	end
	onChanged = changed
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, purchased)
		if not purchased then
			return
		end
		for _, pass in ipairs(Config.GamePasses) do
			if pass.id ~= 0 and pass.id == id then
				refresh(player, id)
				Remotes.Notify:FireClient(player, pass.icon .. " ¡Gracias! Ya tienes el pase " .. pass.name)
				Remotes.Effects:FireClient(player, "buy")
			end
		end
	end)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end
end

return PassService