--[[
	Derrumbe: las dos cuentas del derrumbe que no dependen del resto del edificio.

	- Unsupported(parts): qué bloques se han quedado sin apoyo.
	- Fade(part): desvanece una pieza (con sus adornos) y la borra.

	Quién suelta los bloques, cuándo y con qué empujón lo decide BuildingService.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Derrumbe = {}

local P = Config.Physics

--[[
	Apoyo estructural. Recorre el edificio desde los cimientos: subir o bajar
	no cuesta, moverse en horizontal cuesta 1. Lo que esté a más de
	MaxOverhang pasos en horizontal (o no tenga camino) no tiene apoyo.

	parts = { [Part] = { welds, foundationWeld, links = { [vecino] = ¿está encima o debajo? } } }
	(al soltar un bloque, BuildingService lo quita de los links de sus vecinos)
	Devuelve la lista de los que hay que soltar, de abajo arriba.
]]
function Derrumbe.Unsupported(parts): { BasePart }
	local cost = {}
	local buckets = {}
	for c = 0, P.MaxOverhang do
		buckets[c] = {}
	end
	for part, info in pairs(parts) do
		if info.foundationWeld then
			cost[part] = 0
			table.insert(buckets[0], part)
		end
	end
	for c = 0, P.MaxOverhang do
		local bucket = buckets[c]
		local i = 1
		while i <= #bucket do
			local part = bucket[i]
			i += 1
			if cost[part] == c then
				for neighbor, vertical in pairs(parts[part].links) do
					local nc = vertical and c or c + 1
					if nc <= P.MaxOverhang and parts[neighbor] and (cost[neighbor] == nil or nc < cost[neighbor]) then
						cost[neighbor] = nc
						table.insert(buckets[nc], neighbor)
					end
				end
			end
		end
	end

	local unsupported = {}
	local height = {} -- la altura se lee una vez por bloque, no en cada comparación
	for part, info in pairs(parts) do
		if not cost[part] and #info.welds > 0 then
			table.insert(unsupported, part)
			height[part] = part.Position.Y
		end
	end
	-- Primero lo más bajo: así se ve caer de abajo arriba
	table.sort(unsupported, function(a, b)
		return height[a] < height[b]
	end)
	return unsupported
end

--[[
	Desvanecer: antes cada pieza tenía su TweenService en el servidor, y cada fotograma de
	cada tween (y de cada adorno pegado) viajaba por la red a todos los jugadores. Al acabar
	un edificio son cientos a la vez. Ahora van todas juntas en unos pocos pasos, con la
	misma curva y casi el mismo tiempo.
]]
local FADE_STEP = 0.15 -- segundos entre pasos
local FADE_TO = { 0.4375, 0.75, 0.9375 } -- cuánto se ha ido en cada paso; en el siguiente, se borra

local fading = {} -- { part, pieces = { [pieza] = transparencia que tenía }, step }

local function fadeStep()
	local still = {}
	for _, item in ipairs(fading) do
		item.step += 1
		local gone = FADE_TO[item.step]
		if not gone then
			item.part:Destroy()
		elseif item.part.Parent then -- (si no, ya se ha borrado con su edificio)
			for piece, from in pairs(item.pieces) do
				piece.Transparency = from + (1 - from) * gone
			end
			table.insert(still, item)
		end
	end
	fading = still
end

function Derrumbe.Fade(part: BasePart)
	local pieces = { [part] = part.Transparency }
	for _, trim in ipairs(part:GetChildren()) do
		if trim:IsA("BasePart") then
			pieces[trim] = trim.Transparency
		end
	end
	table.insert(fading, { part = part, pieces = pieces, step = 0 })
	if #fading == 1 then
		task.spawn(function()
			while #fading > 0 do
				task.wait(FADE_STEP)
				local ok, err = pcall(fadeStep) -- si una pieza falla, las demás siguen
				if not ok then
					warn("[Demoledores] Error al desvanecer escombros:", err)
				end
			end
		end)
	end
end

return Derrumbe
