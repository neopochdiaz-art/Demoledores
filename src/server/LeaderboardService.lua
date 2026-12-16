--[[
	LeaderboardService: panel gigante con los mejores demoledores del mundo
	(clasificación global). Cambia solo entre dos vistas: dinero ganado y bloques rotos.
	Si no hay DataStore (por ejemplo en Studio sin API Services), enseña a
	los jugadores del servidor.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local LeaderboardService = {}

local TOP = 10
local names = {} -- caché userId -> nombre

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	names[userId] = ok and name or ("Jugador " .. userId)
	return names[userId]
end

-- 12345 -> "12.345"
local function format(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1."):reverse()
	return (formatted:gsub("^%.", ""))
end

function LeaderboardService.Start()
	local board = Instance.new("Part")
	board.Name = "Clasificacion"
	board.Anchored = true
	board.Size = Vector3.new(14, 17, 1)
	-- A la izquierda del punto de aparición, mirando hacia él
	board.CFrame = CFrame.new(-26, 11, -6) * CFrame.Angles(0, -math.pi / 2, 0)
	board.Color = Color3.fromRGB(25, 25, 35)
	board.Material = Enum.Material.SmoothPlastic
	board.Parent = workspace
	for _, x in ipairs({ -5, 5 }) do
		local post = Instance.new("Part")
		post.Anchored = true
		post.Size = Vector3.new(0.8, 2.6, 0.8)
		post.CFrame = board.CFrame * CFrame.new(x, -9.8, 0)
		post.Color = Color3.fromRGB(70, 70, 80)
		post.Material = Enum.Material.Metal
		post.Parent = workspace
	end

	-- Marco dorado por detrás
	local frame = Instance.new("Part")
	frame.Anchored = true
	frame.Size = Vector3.new(15, 18, 0.8)
	frame.CFrame = board.CFrame * CFrame.new(0, 0, 0.2)
	frame.Color = Color3.fromRGB(255, 196, 40)
	frame.Material = Enum.Material.SmoothPlastic
	frame.Parent = workspace

	-- Por detrás, el nombre del juego
	local rear = board:Clone()
	rear.Name = "ClasificacionDetras"
	rear.Size = Vector3.new(14, 17, 0.2)
	rear.CFrame = board.CFrame * CFrame.new(0, 0, 0.6)
	rear.Parent = workspace
	local rearGui = Instance.new("SurfaceGui")
	rearGui.Face = Enum.NormalId.Back
	rearGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	rearGui.PixelsPerStud = 40
	rearGui.Parent = rear
	local logo = Instance.new("TextLabel")
	logo.Size = UDim2.fromScale(0.9, 0.5)
	logo.Position = UDim2.fromScale(0.05, 0.25)
	logo.BackgroundTransparency = 1
	logo.Font = Enum.Font.LuckiestGuy
	logo.TextScaled = true
	logo.TextColor3 = Color3.fromRGB(255, 205, 60)
	logo.Text = "DEMOLEDORES"
	logo.Parent = rearGui

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = board

	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(32, 38, 58)
	back.BorderSizePixel = 0
	back.Parent = gui

	local function label(parent, text, position, size, color, font)
		local l = Instance.new("TextLabel")
		l.Position = position
		l.Size = size
		l.BackgroundTransparency = 1
		l.Font = font or Enum.Font.FredokaOne
		l.TextScaled = true
		l.TextColor3 = color
		l.Text = text
		l.Parent = parent
		return l
	end

	local header = Instance.new("Frame")
	header.Size = UDim2.fromScale(1, 0.17)
	header.BackgroundColor3 = Color3.fromRGB(255, 196, 40)
	header.BorderSizePixel = 0
	header.Parent = back
	local title = label(header, "", UDim2.fromScale(0.04, 0.12), UDim2.fromScale(0.92, 0.5), Color3.fromRGB(40, 32, 20), Enum.Font.LuckiestGuy)
	local subtitle = label(header, "", UDim2.fromScale(0.1, 0.64), UDim2.fromScale(0.8, 0.26), Color3.fromRGB(96, 70, 20))

	-- Una fila por puesto: número, nombre y puntos
	local MEDALS = { Color3.fromRGB(255, 205, 60), Color3.fromRGB(205, 212, 225), Color3.fromRGB(224, 146, 88) }
	local WHITE = Color3.new(1, 1, 1)
	local rows = {}
	for i = 1, TOP do
		local row = Instance.new("Frame")
		row.Position = UDim2.fromScale(0.03, 0.185 + (i - 1) * 0.08)
		row.Size = UDim2.fromScale(0.94, 0.072)
		row.BackgroundColor3 = i % 2 == 1 and Color3.fromRGB(50, 58, 86) or Color3.fromRGB(42, 49, 73)
		row.BorderSizePixel = 0
		row.Parent = back
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.25, 0)
		corner.Parent = row
		label(row, tostring(i), UDim2.fromScale(0.01, 0.14), UDim2.fromScale(0.1, 0.72), MEDALS[i] or Color3.fromRGB(150, 160, 190))
		local name = label(row, "", UDim2.fromScale(0.13, 0.16), UDim2.fromScale(0.53, 0.68), MEDALS[i] or WHITE)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local score = label(row, "", UDim2.fromScale(0.67, 0.18), UDim2.fromScale(0.31, 0.64), Color3.fromRGB(130, 240, 140))
		score.TextXAlignment = Enum.TextXAlignment.Right
		rows[i] = { name = name, score = score }
	end

	-- Las dos vistas: field = campo del perfil que puntúa
	local VIEWS = {
		{ field = "earned", title = "🏆 MEJORES DEMOLEDORES", what = "Dinero ganado", unit = " $", color = Color3.fromRGB(130, 240, 140) },
		{ field = "blocks", title = "🧱 ROMPEBLOQUES", what = "Bloques rotos", unit = "", color = Color3.fromRGB(255, 170, 110) },
	}

	local function load(view)
		local entries = DataService.GetTopPlayers(view.field, TOP)
		view.where = "todo el mundo"
		if not entries or #entries == 0 then
			-- Sin DataStore: los jugadores de este servidor
			view.where = "este servidor"
			entries = {}
			for _, player in ipairs(Players:GetPlayers()) do
				local profile = DataService.Get(player)
				if profile then
					names[player.UserId] = player.Name
					table.insert(entries, { userId = player.UserId, score = profile[view.field] })
				end
			end
			table.sort(entries, function(a, b)
				return a.score > b.score
			end)
		end
		for _, entry in ipairs(entries) do
			nameOf(entry.userId) -- lo deja en la caché: al cambiar de vista no hay esperas
		end
		view.entries = entries
	end

	local function show(view)
		title.Text = view.title
		subtitle.Text = view.what .. " · " .. view.where
		for i = 1, TOP do
			local entry = view.entries[i]
			rows[i].name.Text = entry and nameOf(entry.userId) or "---"
			rows[i].score.Text = entry and format(entry.score) .. view.unit or ""
			rows[i].score.TextColor3 = view.color
		end
	end

	task.spawn(function()
		local current = 1
		local started, lastFlip = os.clock(), os.clock()
		while true do
			for _, view in ipairs(VIEWS) do
				pcall(load, view)
			end
			-- Al empezar se actualiza más a menudo, para que no salga vacío
			local nextLoad = os.clock() + (os.clock() - started < 15 and 4 or Config.LeaderboardRefresh)
			repeat
				if os.clock() - lastFlip >= Config.LeaderboardFlip then
					lastFlip = os.clock()
					current = current % #VIEWS + 1
				end
				if VIEWS[current].entries then
					show(VIEWS[current])
				end
				task.wait(1)
			until os.clock() >= nextLoad
		end
	end)
end

return LeaderboardService
