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

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = board

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 16)
	padding.Parent = gui

	local function label(text, height, color, font)
		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(0.92, 0, 0, height)
		l.BackgroundTransparency = 1
		l.Font = font or Enum.Font.GothamBold
		l.TextScaled = true
		l.TextColor3 = color
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Text = text
		l.Parent = gui
		return l
	end

	local title = label("🏆 MEJORES DEMOLEDORES", 60, Color3.fromRGB(255, 210, 60), Enum.Font.LuckiestGuy)
	title.TextXAlignment = Enum.TextXAlignment.Center
	local subtitle = label("Dinero ganado en total", 28, Color3.fromRGB(180, 180, 190), Enum.Font.Gotham)
	subtitle.TextXAlignment = Enum.TextXAlignment.Center
	local MEDALS = { Color3.fromRGB(255, 210, 60), Color3.fromRGB(210, 210, 220), Color3.fromRGB(220, 140, 80) }
	local rows = {}
	for i = 1, TOP do
		rows[i] = label("", 34, MEDALS[i] or Color3.new(1, 1, 1))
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
			rows[i].Text = entry and (i .. ". " .. nameOf(entry.userId) .. "  —  " .. format(entry.score) .. " $") or ""
		end
	end

	task.spawn(function()
		while true do
			pcall(refresh)
			task.wait(Config.LeaderboardRefresh)
		end
	end)
end

return LeaderboardService
