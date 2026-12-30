--[[
	Camara (cliente): después de un salto grande del personaje (MI OBRA, TIENDA, HUEVOS,
	GIMNASIO, aparecer delante de tu obra o reaparecer) pone la cámara detrás de él.
	Si no, la cámara sigue mirando hacia donde miraba antes del salto y puede quedarse
	dentro de un edificio, mirando al jugador de cara.
	Al acabar una cinemática (la visita a la tienda, el derrumbe) también la pone detrás.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local JUMP = 25 -- studs de golpe en un solo fotograma = teletransporte

local last: Vector3? = nil
local pending = false -- hay que colocar la cámara en cuanto vuelva a ser la normal
local customFrames = 0

local function placeBehind(root: BasePart): boolean
	local camera = workspace.CurrentCamera
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then
		return false
	end
	look = look.Unit
	local distance = math.clamp((camera.CFrame.Position - camera.Focus.Position).Magnitude, 10, 20)
	local target = root.Position + Vector3.new(0, 1.5, 0)
	camera.CFrame = CFrame.lookAt(target - look * distance + Vector3.new(0, distance * 0.35, 0), target)
	return true
end

RunService.Heartbeat:Connect(function()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		last = nil
		return
	end
	local position = root.Position
	if last and (position - last).Magnitude > JUMP then
		pending = true
		customFrames = 0
	end
	last = position
	if not pending and workspace.CurrentCamera.CameraType == Enum.CameraType.Custom then
		return
	end
	if workspace.CurrentCamera.CameraType ~= Enum.CameraType.Custom then
		-- Al acabar una cinemática la cámara se queda donde acabó el último plano
		-- (abrir huevos no cuenta: devuelve la cámara justo como el jugador la tenía)
		if not workspace:FindFirstChild("HuevosAbriendose") then
			pending = true
		end
		customFrames = 0
		return
	end
	-- Dos fotogramas con la cámara normal: la cinemática ya ha devuelto la cámara
	customFrames += 1
	if customFrames >= 2 and placeBehind(root) then
		pending = false
	end
end)
