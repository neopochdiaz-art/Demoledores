--[[
	EventService: la HORA DORADA. Cada cierto tiempo, unos minutos de dinero x2.
	Va con el reloj (no con el arranque del servidor), así que empieza a la vez
	en todos los servidores: a y cuarto, a y media, a menos cuarto y en punto.

	El cliente (Hud.client.lua) lee dos atributos de workspace:
	- DoradaFin: cuándo acaba la que está en marcha (0 = no hay)
	- DoradaProxima: cuándo empieza la siguiente
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local EventService = {}

function EventService.Start()
	task.spawn(function()
		local G = Config.GoldenHour
		local active = false
		while true do
			local now = workspace:GetServerTimeNow()
			local phase = now % G.Every
			local golden = phase < G.Duration
			workspace:SetAttribute("DoradaProxima", math.floor(now - phase + G.Every + 0.5))
			workspace:SetAttribute("DoradaFin", golden and math.floor(now - phase + G.Duration + 0.5) or 0)
			DataService.SetMoneyBoost(golden and G.Multiplier or 1)
			if golden ~= active then
				active = golden
				if golden then
					Remotes.Effects:FireAllClients("golden", G.Multiplier)
				else
					Remotes.Notify:FireAllClients("🌟 Se acabó la hora dorada. ¡Vuelve en un rato!")
				end
			end
			task.wait(0.5)
		end
	end)
end

return EventService