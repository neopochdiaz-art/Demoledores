--[[
	EggPanel (cliente): la ficha de un huevo. La usan la Tienda de huevos y el inventario.
	Enseña el huevo en grande, dando vueltas, y sus mascotas (5, y en algunos una
	SECRETA) con la rareza y el porcentaje, que cambia si tienes suerte.
	Las que aún no te han salido se ven en silueta, pero con su nombre: las normas de Roblox
	piden enseñar todos los premios posibles y su probabilidad antes de comprar.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Pets = require(script.Parent.Pets)
local PetModels = require(script.Parent.PetModels)
local Ui = require(script.Parent.Ui)

local EggPanel = {}
local player = Players.LocalPlayer

local function found(id: string): boolean
	return string.find("," .. (player:GetAttribute("MascotasVistas") or "") .. ",", "," .. id .. ",", 1, true) ~= nil
end

-- Crea la ficha. Devuelve { frame, show(egg, subtítulo), egg }. Debajo quedan 58 px para botones
function EggPanel.new(parent: Instance, props)
	local frame = Ui.panel(parent, Color3.fromRGB(88, 98, 184), 14, props)
	Ui.outline(frame, 3)
	local name = Ui.text(frame, "", { Size = UDim2.new(1, -20, 0, 28), Position = UDim2.fromOffset(10, 8), Font = Ui.TITLE })
	local subtitle = Ui.text(frame, "", { Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 38), TextColor3 = Ui.Colors.yellow })
	local big = Ui.new("ViewportFrame", frame, { Size = UDim2.new(1, -20, 0, 118), Position = UDim2.fromOffset(10, 60), BackgroundTransparency = 1 })

	local rows = {}
	for i = 1, 6 do
		local row = Ui.panel(frame, Color3.fromRGB(44, 48, 104), 10, { Size = UDim2.new(1, -20, 0, 42) })
		local edge = Ui.outline(row, 2)
		-- Fondo claro, para que se vea la silueta
		local back = Ui.new("Frame", row, { Size = UDim2.fromOffset(44, 36), Position = UDim2.fromOffset(4, 3), BackgroundColor3 = Color3.fromRGB(150, 160, 225), BorderSizePixel = 0 })
		Ui.round(back, 8)
		rows[i] = {
			frame = row,
			edge = edge,
			photo = Ui.new("ViewportFrame", back, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }),
			name = Ui.text(row, "", { Size = UDim2.new(1, -140, 0, 19), Position = UDim2.fromOffset(56, 3), TextXAlignment = Enum.TextXAlignment.Left }),
			rarity = Ui.text(row, "", { Size = UDim2.new(1, -140, 0, 16), Position = UDim2.fromOffset(56, 23), TextXAlignment = Enum.TextXAlignment.Left }),
			chance = Ui.text(row, "", { Size = UDim2.fromOffset(76, 26), Position = UDim2.new(1, -82, 0, 8), Font = Ui.TITLE, TextXAlignment = Enum.TextXAlignment.Right }),
		}
	end

	local panel = { frame = frame, egg = nil }
	local model = nil
	function panel.show(egg, text: string)
		name.Text = egg.name
		subtitle.Text = text
		if panel.egg ~= egg then
			model = PetModels.Photo(big, PetModels.BuildEgg(egg))
		end
		panel.egg = egg
		-- Con secreta hay 6 filas: el huevo, más pequeño
		local count = #egg.pets
		big.Size = UDim2.new(1, -20, 0, count > 5 and 84 or 118)
		for i, row in ipairs(rows) do
			row.frame.Visible = i <= count
			row.frame.Position = UDim2.fromOffset(10, count > 5 and 146 + (i - 1) * 44 or 182 + (i - 1) * 46)
		end
		local luck = Pets.PlayerLuck(player)
		local chances = Pets.Chances(egg, luck)
		for i, entry in ipairs(egg.pets) do
			local row, cfg = rows[i], Pets.Get(entry[1])
			local rarity = Pets.Rarities[cfg.rarity]
			local known = found(cfg.id)
			local key = cfg.id .. tostring(known)
			if row.key ~= key then
				row.key = key
				PetModels.Photo(row.photo, PetModels.BuildPet(cfg), not known)
			end
			row.name.Text = cfg.name
			row.rarity.Text = rarity.name
			row.rarity.TextColor3 = rarity.color
			row.edge.Color = rarity.color
			row.chance.Text = Ui.percent(chances[i])
			row.chance.TextColor3 = chances[i] > entry[2] and Color3.fromRGB(130, 255, 120) or Color3.new(1, 1, 1)
		end
	end
	RunService.RenderStepped:Connect(function()
		local gui = frame:FindFirstAncestorOfClass("ScreenGui")
		if model and frame.Visible and gui and gui.Enabled then
			model:PivotTo(CFrame.Angles(0, os.clock() * 0.9, math.sin(os.clock() * 2) * 0.06))
		end
	end)
	return panel
end

return EggPanel
