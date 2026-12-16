--[[
	LeaderboardService: panel gigante con los mejores demoledores del mundo
	(clasificación global por dinero ganado en total).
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
	label(header, "🏆 MEJORES DEMOLEDORES", UDim2.fromScale(0.04, 0.12), UDim2.fromScale(0.92, 0.5), Color3.fromRGB(40, 32, 20), Enum.Font.LuckiestGuy)
	local subtitle = label(header, "", UDim2.fromScale(0.1, 0.64), UDim2.fromScale(0.8, 0.26), Color3.fromRGB(96, 70, 20))

	-- Una fila por puesto: número, nombre y dinero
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

	local function refresh()
		local entries = DataService.GetTopPlayers(TOP)
		if entries and #entries > 0 then
			subtitle.Text = "Dinero ganado en total · todo el mundo"
		else
			-- Sin DataStore: los jugadores de este servidor
			subtitle.Text = "Dinero ganado · este servidor"
			entries = {}
			for _, player in ipairs(Players:GetPlayers()) do
				local profile = DataService.Get(player)
				if profile then
					names[player.UserId] = player.Name
					table.insert(entries, { userId = player.UserId, score = profile.earned })
				end
			end
			table.sort(entries, function(a, b)
				return a.score > b.score
			end)
		end
		for i = 1, TOP do
			local entry = entries[i]
			rows[i].name.Text = entry and nameOf(entry.userId) or "---"
			rows[i].score.Text = entry and format(entry.score) .. " $" or ""
		end
	end

	task.spawn(function()
		-- Al empezar, varias pasadas seguidas para que el panel no salga vacío
		for _ = 1, 4 do
			pcall(refresh)
			task.wait(4)
		end
		while true do
			pcall(refresh)
			task.wait(Config.LeaderboardRefresh)
		end
	end)
end

return LeaderboardService
