--[[
	EventService: la HORA DORADA. Cada cierto tiempo, unos minutos de dinero x2.
	Va con el reloj (no con el arranque del servidor), así que empieza a la vez
	en todos los servidores: a y cuarto, a y media, a menos cuarto y en punto.

	El cliente (Hud.client.lua) lee dos atributos de workspace:
	- DoradaFin: cuándo acaba la que está en marcha (0 = no hay)
	- DoradaProxima: cuándo empieza la siguiente

	Y la HORA DE LA SUERTE: lo mismo, pero con más probabilidad de mascotas raras
	(atributos SuerteFin y SuerteMult; los usa Pets.PlayerLuck).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local EventService = {}

function EventService.Start()
	task.spawn(function()
		local G = Config.GoldenHour
		local L = Config.LuckyHour
		local active, lucky = false, false
		workspace:SetAttribute("SuerteMult", L.Multiplier)
		while true do
			local now = workspace:GetServerTimeNow()
			local phase = now % G.Every
			-- El modo pruebas puede encenderlas a mano (PruebaDorada / PruebaSuerte = hasta cuándo)
			local golden = phase < G.Duration or now < (workspace:GetAttribute("PruebaDorada") or 0)
			workspace:SetAttribute("DoradaProxima", math.floor(now - phase + G.Every + 0.5))
			workspace:SetAttribute("DoradaFin", golden and math.max(math.floor(now - phase + G.Duration + 0.5), workspace:GetAttribute("PruebaDorada") or 0) or 0)
			DataService.SetMoneyBoost(golden and G.Multiplier or 1)
			if golden ~= active then
				active = golden
				if golden then
					Remotes.Effects:FireAllClients("golden", G.Multiplier)
				else
					Remotes.Notify:FireAllClients("🌟 Se acabó la hora dorada. ¡Vuelve en un rato!")
				end
			end
			local luckPhase = (now - L.Offset) % L.Every
			local luck = luckPhase < L.Duration or now < (workspace:GetAttribute("PruebaSuerte") or 0)
			workspace:SetAttribute("SuerteFin", luck and math.max(math.floor(now - luckPhase + L.Duration + 0.5), workspace:GetAttribute("PruebaSuerte") or 0) or 0)
			if luck ~= lucky then
				lucky = luck
				if luck then
					Remotes.Effects:FireAllClients("lucky", L.Multiplier)
				end
			end
			task.wait(0.5)
		end
	end)
end

return EventService