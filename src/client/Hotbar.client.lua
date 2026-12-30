--!strict
-- Barra de herramientas propia (sustituye a la mochila de Roblox): casillas grandes con el modelo
-- 3D real de cada herramienta (gira la que llevas), su número en la esquina y borde iluminado en la que llevas.
-- Teclas 1-9 o toque para coger / soltar.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local SLOT = 78
local GAP = 10
local ORDER = { hammer = 1, consumable = 2 }
local KEYS = {
	[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5, [Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7, [Enum.KeyCode.Eight] = 8, [Enum.KeyCode.Nine] = 9,
}
local GLOW = Ui.Role.selected

-- La mochila de Roblox, siempre escondida (a veces tarda en dejarse)
task.spawn(function()
	for _ = 1, 20 do
		if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, false) then
			break
		end
		task.wait(0.5)
	end
end)

local gui = Ui.new("ScreenGui", nil, { Name = "DemoledoresBarra", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 2 })
Ui.fit(gui)
-- Entrenando en el gimnasio, el panel del gimnasio ocupa su sitio. Y en las cinemáticas
-- (atributo Cine: tienda, contrato, huevos...) no se ve: taparía el texto de abajo
local function refreshVisible()
	gui.Enabled = player:GetAttribute("Puesto") == nil and not player:GetAttribute("Cine")
end
player:GetAttributeChangedSignal("Puesto"):Connect(refreshVisible)
player:GetAttributeChangedSignal("Cine"):Connect(refreshVisible)
local bar = Ui.new("Frame", gui, {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.fromOffset(0, SLOT),
	AutomaticSize = Enum.AutomaticSize.X,
	BackgroundTransparency = 1,
})
Ui.new("UIListLayout", bar, {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	Padding = UDim.new(0, GAP),
	SortOrder = Enum.SortOrder.LayoutOrder,
})
gui.Parent = playerGui

type Slot = { tool: Tool, button: TextButton, stroke: UIStroke, scale: UIScale, model: Model?, center: CFrame, spin: number, pieces: number, renamed: RBXScriptConnection }
local slots: { Slot } = {}

local function kindOf(tool: Tool): string
	local cfg = Config.GetTool(tool:GetAttribute("ToolId") or "")
	return cfg and cfg.kind or "otro"
end

local function humanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function toggle(index: number)
	local slot = slots[index]
	local hum = humanoid()
	if not slot or not hum or hum.Health <= 0 then
		return
	end
	if slot.tool.Parent == player.Character then
		hum:UnequipTools()
	else
		hum:EquipTool(slot.tool)
	end
end

-- Copia solo las piezas de la herramienta (sin scripts ni partículas) para la vista 3D
local function preview(tool: Tool, viewport: ViewportFrame): (Model?, CFrame)
	local model = Instance.new("Model")
	for _, part in ipairs(tool:GetDescendants()) do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local copy = part:Clone()
			copy:ClearAllChildren()
			for _, child in ipairs(part:GetChildren()) do
				if child:IsA("DataModelMesh") or child:IsA("Decal") or child:IsA("SurfaceAppearance") then
					child:Clone().Parent = copy
				end
			end
			copy.Anchored = true
			copy.Parent = model
		end
	end
	if #model:GetChildren() == 0 then
		model:Destroy()
		return nil, CFrame.identity
	end
	local box, size = model:GetBoundingBox()
	model:PivotTo(CFrame.new(-box.Position) * model:GetPivot()) -- centrado en el origen
	model.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	local distance = size.Magnitude / 2 / math.tan(math.rad(20)) * 0.8
	camera.CFrame = CFrame.lookAt(Vector3.new(0, distance * 0.25, distance), Vector3.zero)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return model, model:GetPivot()
end

local function pose(slot: Slot)
	if slot.model then
		slot.model:PivotTo(CFrame.Angles(0, slot.spin, 0) * CFrame.Angles(0, 0, math.rad(-25)) * slot.center)
	end
end

local function paint()
	local character = player.Character
	for _, slot in ipairs(slots) do
		local on = character ~= nil and slot.tool.Parent == character
		slot.stroke.Color = on and GLOW or Ui.OUTLINE
		slot.stroke.Thickness = on and 5 or 4
		slot.scale.Scale = on and 1.1 or 1
		slot.button.BackgroundColor3 = on and Color3.fromRGB(70, 62, 120) or Color3.fromRGB(40, 38, 70)
	end
end

-- Cuántas piezas tiene: si cambia, es que aún estaba llegando del servidor y hay que rehacer su foto
local function pieces(tool: Tool): number
	local count = 0
	for _, item in ipairs(tool:GetDescendants()) do
		count += item:IsA("BasePart") and 1 or 0
	end
	return count
end

-- ¿La barra ya tiene justo estas herramientas, en este orden?
local function same(tools: { Tool }): boolean
	if #slots ~= math.min(#tools, 9) then
		return false
	end
	for index, slot in ipairs(slots) do
		if slot.tool ~= tools[index] or slot.pieces ~= pieces(slot.tool) then
			return false
		end
	end
	return true
end

local function rebuild()
	local tools: { Tool } = {}
	for _, holder in ipairs({ player:FindFirstChild("Backpack"), player.Character }) do
		for _, child in ipairs(holder and holder:GetChildren() or {}) do
			if child:IsA("Tool") then
				table.insert(tools, child)
			end
		end
	end
	table.sort(tools, function(a, b)
		local ka, kb = ORDER[kindOf(a)] or 9, ORDER[kindOf(b)] or 9
		if ka ~= kb then
			return ka < kb
		end
		return a.Name < b.Name
	end)
	-- Coger o soltar una herramienta la cambia de sitio pero son las mismas: basta con pintar el borde
	if same(tools) then
		paint()
		return
	end
	for _, slot in ipairs(slots) do
		slot.renamed:Disconnect()
		slot.button:Destroy()
	end
	table.clear(slots)
	for index, tool in ipairs(tools) do
		if index > 9 then
			break
		end
		local button = Ui.new("TextButton", bar, {
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = index,
			Size = UDim2.fromOffset(SLOT, SLOT),
			BackgroundColor3 = Color3.fromRGB(40, 38, 70),
		}) :: TextButton
		Ui.round(button, 16)
		local stroke = Ui.outline(button, 4)
		local scale = Ui.new("UIScale", button) :: UIScale
		Ui.new("UIGradient", button, { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 190)) })
		local viewport = Ui.new("ViewportFrame", button, {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(200, 200, 210),
			LightColor = Color3.new(1, 1, 1),
			LightDirection = Vector3.new(-1, -1, -1),
		}) :: ViewportFrame
		local model, center = preview(tool, viewport)
		Ui.text(button, tostring(index), {
			Font = Ui.TITLE,
			Size = UDim2.fromOffset(24, 24),
			Position = UDim2.fromOffset(5, 3),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 3,
		})
		local name = Ui.text(button, tool.Name, {
			Size = UDim2.new(1, -8, 0, 15),
			Position = UDim2.new(0, 4, 1, -17),
			ZIndex = 3,
		})
		local slot: Slot = { tool = tool, button = button, stroke = stroke, scale = scale, model = model, center = center, spin = index * 1.3, pieces = pieces(tool), renamed = tool:GetPropertyChangedSignal("Name"):Connect(function()
			name.Text = tool.Name -- al gastar un explosivo: "x3" → "x2"
		end) }
		pose(slot)
		table.insert(slots, slot)
		button.Activated:Connect(function()
			toggle(index)
		end)
	end
	paint()
end

-- Rehace la barra una sola vez aunque cambien varias cosas a la vez
local pending = false
local function schedule()
	if pending then
		return
	end
	pending = true
	task.defer(function()
		pending = false
		rebuild()
	end)
end

local connections: { RBXScriptConnection } = {}
local function watch()
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, holder in ipairs({ player:WaitForChild("Backpack"), player.Character }) do
		if holder then
			table.insert(connections, holder.ChildAdded:Connect(function(child)
				if child:IsA("Tool") then
					schedule()
				end
			end))
			table.insert(connections, holder.ChildRemoved:Connect(function(child)
				if child:IsA("Tool") then
					schedule()
				end
			end))
		end
	end
	schedule()
end
player.CharacterAdded:Connect(watch)
watch()

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or UserInputService:GetFocusedTextBox() then
		return
	end
	local index = KEYS[input.KeyCode]
	if index then
		toggle(index)
	end
end)

-- Solo gira la que llevas en la mano: se ve cuál es, y las demás no se redibujan en cada fotograma
RunService.RenderStepped:Connect(function(dt)
	if not gui.Enabled then
		return
	end
	local character = player.Character
	for _, slot in ipairs(slots) do
		if slot.model and character and slot.tool.Parent == character then
			slot.spin += dt * 1.6
			pose(slot)
		end
	end
end)
