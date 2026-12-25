--[[
	Sound (cliente): la parte de sonido que no depende de la obra.
	- Música de fondo suave: las canciones van rotando (AJUSTES > Música).
	- Clic al pulsar cualquier botón de la interfaz.
	Los golpes, explosiones y premios suenan en Effects.client.lua.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local player = Players.LocalPlayer

local MUSIC_VOLUME = 0.09 -- bajita, para que no canse

local function newSound(id: string): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Parent = SoundService
	return s
end

------------------------------------------------------------------
-- Efectos de la interfaz
------------------------------------------------------------------

local click = newSound(Config.Sounds.Click)

local function play(sound: Sound, volume: number)
	local setting = player:GetAttribute("Volumen") or 1
	if setting > 0 then
		sound.Volume = volume * Config.SoundVolume * setting
		sound:Play()
	end
end

local playerGui = player:WaitForChild("PlayerGui")
local function addClick(object: Instance)
	if object:IsA("GuiButton") then
		object.Activated:Connect(function()
			play(click, 1)
		end)
	end
end
playerGui.DescendantAdded:Connect(addClick)
for _, object in ipairs(playerGui:GetDescendants()) do
	addClick(object)
end

------------------------------------------------------------------
-- Música
------------------------------------------------------------------

local music = newSound(Config.Music[1])
music.Name = "Musica"
music.Volume = 0

local function wanted(): number
	return player:GetAttribute("Musica") == false and 0 or MUSIC_VOLUME
end

local function fade(volume: number, seconds: number)
	TweenService:Create(music, TweenInfo.new(seconds), { Volume = volume }):Play()
end

player:GetAttributeChangedSignal("Musica"):Connect(function()
	fade(wanted(), 0.5)
end)

local track = math.random(1, #Config.Music)
local function nextTrack()
	track = track % #Config.Music + 1
	music.SoundId = Config.Music[track]
	music.Volume = 0
	music:Play()
	fade(wanted(), 3)
end
music.Ended:Connect(function()
	task.wait(2)
	nextTrack()
end)
nextTrack()