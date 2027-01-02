--[[
	Idioma (cliente): traduce TODOS los textos del juego con la tabla LocalizationService.Textos.
	Roblox solo traduce solo los textos que son exactamente iguales a una fila. Los que
	llevan números o nombres ("Te faltan 30 $ para el Mazo de piedra") no los traduce: aquí
	se usan las filas con huecos ({n}, {p}, {h:translate}...) para traducirlos también.
	  {x}            = se copia tal cual (números, nombres de jugador)
	  {x:translate}  = se traduce también (nombre de un mazo, un huevo, una rareza...)
	Idiomas: inglés (en) y portugués (pt). En español no hace nada. Otro idioma: inglés.
	En Studio se puede probar con workspace:SetAttribute("IdiomaPrueba", "en") o "pt".
]]

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local table_ = LocalizationService:WaitForChild("Textos", 30)
if not table_ then
	return
end

local function pickLanguage(): string
	local test = RunService:IsStudio() and workspace:GetAttribute("IdiomaPrueba")
	local code = string.lower(test or LocalizationService.RobloxLocaleId or "es")
	local lang = string.sub(code, 1, 2)
	if lang == "es" or lang == "pt" then
		return lang
	end
	return "en"
end

local lang = pickLanguage()
local exact = {} -- texto en español -> traducción
local patterns = {} -- { pattern, names, value, size }
local missing = {} -- (solo Studio) textos sin traducir que han salido

local function load()
	exact, patterns = {}, {}
	for _, entry in ipairs(table_:GetEntries()) do
		local value = entry.Values[lang]
		if value and value ~= "" then
			if string.find(entry.Source, "{", 1, true) then
				local names = {}
				-- Escapa lo especial y cambia cada {hueco} por una captura
				local escaped = string.gsub(entry.Source, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
				local pattern = string.gsub(escaped, "{([%w_]+)(:?%a*)}", function(name, kind)
					table.insert(names, { name = name, translate = kind == ":translate" })
					return "(.-)"
				end)
				table.insert(patterns, { pattern = "^" .. pattern .. "$", names = names, value = value, size = #string.gsub(entry.Source, "{[%w_]+:?%a*}", "") })
			else
				exact[entry.Source] = value
			end
		end
	end
	-- Primero las filas con más texto fijo (sin contar los huecos): son las más concretas.
	-- Si no, "{c} · {r}" ganaría a "FUERZA · NIVEL {n}" y lo dejaría en español
	table.sort(patterns, function(a, b)
		return a.size > b.size
	end)
end

local function translate(text: string): string?
	local found = exact[text]
	if found then
		return found
	end
	for _, rule in ipairs(patterns) do
		local captures = { string.match(text, rule.pattern) }
		if #captures > 0 then
			local values = {}
			for i, hole in ipairs(rule.names) do
				local piece = captures[i] or ""
				values[hole.name] = hole.translate and (translate(piece) or piece) or piece
			end
			return (string.gsub(rule.value, "{([%w_]+):?%a*}", function(name)
				return values[name] or ""
			end))
		end
	end
	return nil
end

-- Lo que hemos puesto nosotros, para no traducir dos veces
local mine = setmetatable({}, { __mode = "k" })

local function apply(object: TextLabel)
	if lang == "es" then
		return
	end
	local text = object.Text
	if mine[object] == text or text == "" or not string.find(text, "%a") or string.match(text, "^[%d%.,]+[KMBT]? %$$") then
		return
	end
	local result = translate(text)
	if result then
		mine[object] = result
		object.Text = result
	elseif RunService:IsStudio() then
		missing[text] = true
	end
end

-- Carteles de "pulsa E" (ProximityPrompt): el texto de la acción y el del objeto
local function watchPrompt(prompt: ProximityPrompt)
	local function fix(property: string)
		local text = prompt[property]
		if text ~= "" then
			local result = translate(text) -- ya traducido: no encuentra nada y lo deja
			if result and result ~= text then
				prompt[property] = result
			end
		end
	end
	prompt.AutoLocalize = false
	fix("ActionText")
	fix("ObjectText")
	prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
		fix("ActionText")
	end)
	prompt:GetPropertyChangedSignal("ObjectText"):Connect(function()
		fix("ObjectText")
	end)
end

-- (si algo se quita y se vuelve a poner, no se vigila dos veces)
local watched = setmetatable({}, { __mode = "k" })
local function watch(object: Instance)
	if watched[object] then
		return
	end
	if object:IsA("ProximityPrompt") then
		watched[object] = true
		watchPrompt(object)
	elseif object:IsA("TextBox") then
		-- Solo el texto gris de ayuda: lo que escribe el jugador no se toca
		object.AutoLocalize = false
		object.PlaceholderText = translate(object.PlaceholderText) or object.PlaceholderText
	elseif object:IsA("TextLabel") or object:IsA("TextButton") then
		watched[object] = true
		object.AutoLocalize = false -- lo hacemos aquí, también con números
		apply(object)
		object:GetPropertyChangedSignal("Text"):Connect(function()
			apply(object)
		end)
	end
end

-- Lista de jugadores de Roblox (leaderstats): el nombre de cada columna y el rango. Se cambia
-- solo en esta pantalla; si el servidor manda un rango nuevo, se vuelve a traducir
local function watchStats(other: Player)
	local stats = other:WaitForChild("leaderstats", 60)
	if not stats then
		return
	end
	local function fix(stat: Instance)
		if stat:IsA("StringValue") then
			local function value()
				stat.Value = translate(stat.Value) or stat.Value
			end
			value()
			stat.Changed:Connect(value)
		end
		stat.Name = translate(stat.Name) or stat.Name
	end
	for _, stat in ipairs(stats:GetChildren()) do
		fix(stat)
	end
	stats.ChildAdded:Connect(fix)
end

local function start()
	load()
	for _, other in ipairs(Players:GetPlayers()) do
		task.spawn(watchStats, other)
	end
	Players.PlayerAdded:Connect(watchStats)
	local playerGui = player:WaitForChild("PlayerGui")
	for _, object in ipairs(playerGui:GetDescendants()) do
		watch(object)
	end
	playerGui.DescendantAdded:Connect(watch)
	-- Carteles del mundo (parcelas, tienda, gimnasio...)
	for _, object in ipairs(workspace:GetDescendants()) do
		watch(object)
	end
	workspace.DescendantAdded:Connect(watch)
end

if lang ~= "es" then
	start()
end

-- Para revisar en Studio qué falta: workspace:SetAttribute("IdiomaPrueba", "en") antes de
-- jugar y luego, en la consola del cliente, ver la lista con el atributo IdiomaFaltan
if RunService:IsStudio() then
	task.spawn(function()
		while true do
			task.wait(5)
			local list = {}
			for text in pairs(missing) do
				table.insert(list, text)
			end
			table.sort(list)
			player:SetAttribute("IdiomaFaltan", table.concat(list, "\n"))
		end
	end)
end
