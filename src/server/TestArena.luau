--!strict
-- Temporary Studio yard. Coordinates are in studs on a 200 x 200 plan.
-- North is -Z. The deck sits one stud above the Rojo baseplate.
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local TestArena = {}
local model: Model? = nil
local deck: BasePart? = nil
local pads: { SpawnLocation } = {}
local restoreScene: (() -> ())? = nil

local rgb = Color3.fromRGB
local concrete = Enum.Material.Concrete
local metal = Enum.Material.Metal
local charcoal = rgb(69, 65, 61)
local stone = rgb(157, 145, 133)
local ochre = rgb(227, 167, 48)
local olive = rgb(99, 100, 65)
local oxide = rgb(152, 73, 50)

local function dusk()
	local clock, ambient, outdoor = Lighting.ClockTime, Lighting.Ambient, Lighting.OutdoorAmbient
	local brightness, shift, shadows = Lighting.Brightness, Lighting.ColorShift_Top, Lighting.GlobalShadows
	-- A single low sun and cool shadow fill keep the concrete and olive paint distinct.
	Lighting.ClockTime = 16.6
	Lighting.GlobalShadows = true
	Lighting.Brightness = 2.65
	Lighting.ColorShift_Top = rgb(52, 26, 8)
	Lighting.Ambient = rgb(42, 43, 51)
	Lighting.OutdoorAmbient = rgb(87, 90, 104)

	-- The Studio baseplate template may include a separate spawn with a star decal.
	-- Leave its spawn properties alone and restore its appearance on teardown.
	local hidden: { [BasePart | Decal]: number } = {}
	local spawn = Workspace:FindFirstChild("SpawnLocation")
	if spawn and spawn:IsA("SpawnLocation") then
		hidden[spawn] = spawn.Transparency
		spawn.Transparency = 1
		for _, child in spawn:GetChildren() do
			if child:IsA("Decal") then
				hidden[child] = child.Transparency
				child.Transparency = 1
			end
		end
	end
	local haze: Atmosphere? = nil
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local sky = Instance.new("Atmosphere")
		sky.Color = rgb(226, 211, 192)
		sky.Decay = rgb(121, 129, 150)
		sky.Density = 0.21
		sky.Haze = 0.7
		sky.Glare = 0.05
		sky.Parent = Lighting
		haze = sky
	end
	return function()
		Lighting.ClockTime, Lighting.Ambient, Lighting.OutdoorAmbient = clock, ambient, outdoor
		Lighting.Brightness, Lighting.ColorShift_Top, Lighting.GlobalShadows = brightness, shift, shadows
		for item, transparency in hidden do
			item.Transparency = transparency
		end
		if haze then
			haze:Destroy()
		end
	end
end

-- Small static painted details inherit sunlight and never add collision geometry.
local function surface(part: BasePart, face: Enum.NormalId, width: number, height: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Finish"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(width, height)
	gui.LightInfluence = 1
	gui.MaxDistance = 240
	gui.Parent = part
	return gui
end

local function paint(gui: SurfaceGui, x: number, y: number, w: number, h: number,
	color: Color3, transparency: number, degrees: number?)
	local stripe = Instance.new("Frame")
	stripe.BorderSizePixel = 0
	stripe.BackgroundColor3 = color
	stripe.BackgroundTransparency = transparency
	stripe.Position = UDim2.fromScale(x, y)
	stripe.Size = UDim2.fromScale(w, h)
	stripe.Rotation = degrees or 0
	stripe.Parent = gui
end

-- Paint a continuous, irregular skyline on four invisible, inward-facing surfaces.
-- Short sloped strips trace the crest. Solid fill below them closes gaps at valleys.
local function landscape(panel: BasePart, face: Enum.NormalId, seed: number)
	panel.Transparency = 1
	local canvas = surface(panel, face, 1024, 192)
	canvas.MaxDistance = 440
	canvas.LightInfluence = 0.45
	canvas.ClipsDescendants = true
	local function ridge(heights: { number }, color: Color3)
		local step = 1024 / (#heights - 1)
		for i = 1, #heights - 1 do
			local rise = heights[i + 1] - heights[i]
			local angle = math.atan2(-rise, step)
			local width = math.sqrt(step * step + rise * rise) + 2
			local depth = math.abs(rise) + 2
			local base = math.min(heights[i], heights[i + 1])
			local cx = (i - 0.5) * step - depth / 2 * math.sin(angle)
			local cy = 192 - (heights[i] + heights[i + 1]) / 2 + depth / 2 * math.cos(angle)
			paint(canvas, (cx - width / 2) / 1024, (cy - depth / 2) / 192,
				width / 1024, depth / 192, color, 0, math.deg(angle))
			paint(canvas, (i - 1) * step / 1024, 1 - base / 192, (step + 1) / 1024, base / 192, color, 0)
		end
	end
	local far = { 94, 119, 112, 138, 146, 169, 141, 134, 104, 115, 107, 129, 153, 125, 118, 97, 94 }
	local near = { 68, 88, 94, 79, 64, 82, 105, 114, 91, 84, 62, 76, 68 }
	-- Shift the peaks on each side while keeping adjacent corners at equal heights.
	local function shift(profile: { number })
		for i = 2, #profile - 1 do
			profile[i] += math.floor(10 * math.sin(i * seed))
		end
	end
	shift(far)
	shift(near)
	ridge(far, rgb(116, 122, 143))
	ridge(near, rgb(69, 88, 94))
end

-- A second, closer layer gives the trees parallax as the camera moves.
local function pines(panel: BasePart, face: Enum.NormalId, seed: number)
	panel.Transparency = 1
	local canvas = surface(panel, face, 1024, 192)
	canvas.MaxDistance = 350
	local needles = rgb(31, 54, 46)
	for i, x in { 0.09, 0.15, 0.71, 0.79 } do
		local height = 0.72 + 0.21 * math.sin(seed * 3 + i * 4)
		paint(canvas, x - 0.002, 1 - height, 0.004, height, needles, 0)
		for tier = 1, 5 do
			local y = 1 - height + height * tier * 0.115
			local reach = 0.006 + tier * 0.004
			for _, side in { -1, 1 } do
				paint(canvas, x + side * reach / 2 - reach * 0.8, y, reach * 1.6,
					height * 0.105, needles, 0, side * (62 - tier * 5))
			end
		end
	end
end

local function paintDeck(deck: BasePart)
	local top = surface(deck, Enum.NormalId.Top, 1024, 1024)
	for i = 1, 9 do
		paint(top, i / 10, 0, 0.001, 1, charcoal, 0.56)
		paint(top, 0, i / 10, 1, 0.001, charcoal, 0.56)
	end
	for _, edge in { 0.227, 0.767 } do
		for i = 0, 5 do
			local start = 0.23 + i * 0.09
			paint(top, edge, start, 0.006, 0.078, ochre, 0.25)
			paint(top, start, edge, 0.052, 0.006, ochre, 0.28)
		end
	end
end

local function finishContainer(box: BasePart, inward: Enum.NormalId, endFace: Enum.NormalId)
	for _, face in { inward, Enum.NormalId.Top } do
		local panel = surface(box, face, 256, 96)
		for i = 1, 17 do
			paint(panel, i / 18, 0.035, 0.017, 0.93, charcoal, 0.52)
		end
		for _, edge in { 0, 0.96 } do
			paint(panel, 0, edge, 1, 0.04, stone, 0.56)
		end
		if face == inward then
			for i = 1, 5 do
				paint(panel, 0.1 + i * 0.13, 0.93 - i % 3 * 0.06, 0.024, 0.05, oxide, 0.42, i * 17)
			end
		end
	end
	local doors = surface(box, endFace, 96, 96)
	paint(doors, 0.49, 0, 0.02, 1, charcoal, 0.13)
	for _, x in { 0.28, 0.69 } do
		paint(doors, x, 0.04, 0.03, 0.92, stone, 0.25)
		paint(doors, x - 0.05, 0.65, 0.13, 0.05, charcoal, 0.12)
	end
end

local function brace(box: BasePart, face: Enum.NormalId)
	local panel = surface(box, face, 64, 64)
	local wood = rgb(210, 149, 86)
	for _, edge in { 0, 0.91 } do
		paint(panel, edge, 0, 0.09, 1, wood, 0.28)
		paint(panel, 0, edge, 1, 0.09, wood, 0.28)
	end
	for _, angle in { -45, 45 } do
		paint(panel, -0.055, 0.457, 1.11, 0.086, wood, 0.22, angle)
	end
end

function TestArena.destroy()
	if model then
		model:Destroy()
		model = nil
	end
	if restoreScene then
		restoreScene()
		restoreScene = nil
	end
	pads = {}
	deck = nil
end

function TestArena.build(size: number): ({ SpawnLocation }, BasePart?)
	if model and model.Parent == Workspace then
		return pads, deck
	end
	TestArena.destroy()
	local yard = Instance.new("Model")
	yard.Name = "TestArena"
	local scale = size / 200
	local function folder(name: string)
		local group = Instance.new("Folder")
		group.Name = name
		group.Parent = yard
		return group
	end
	local floor = folder("Floor")
	local perimeter = folder("Perimeter")
	local spawns = folder("SpawnPoints")
	local containers = folder("Containers")
	local cover = folder("ConcreteCover")
	local ruins = folder("CentralRuins")
	local crates = folder("Crates")
	local markings = folder("GroundMarkings")

	-- Y is the base height above the deck. Scale horizontal distances only.
	local function part(group: Folder, name: string, color: Color3, material: Enum.Material,
		x: number, y: number, z: number, w: number, h: number, d: number,
		yaw: number?, decorative: boolean?, wedge: boolean?): BasePart
		local block: BasePart = if wedge then Instance.new("WedgePart") else Instance.new("Part")
		block.Name = name
		block.Anchored = true
		block.Material = material
		block.Color = color
		block.Size = Vector3.new(w * scale, h, d * scale)
		block.Position = Vector3.new(x * scale, 1 + y + h / 2, z * scale)
		block.Orientation = Vector3.new(0, yaw or 0, 0)
		block.TopSurface = Enum.SurfaceType.Smooth
		block.BottomSurface = Enum.SurfaceType.Smooth
		block.CanTouch = false
		if decorative then
			block.CanCollide = false
			block.CanQuery = false
			block.CastShadow = false
		end
		block.Parent = group
		return block
	end

	deck = part(floor, "Deck", rgb(142, 135, 125), concrete, 0, -1, 0, 200, 1, 200)
	paintDeck(deck)
	for _, sign in { -1, 1 } do
		local inward = if sign == -1 then Enum.NormalId.Back else Enum.NormalId.Front
		local side = if sign == -1 then Enum.NormalId.Right else Enum.NormalId.Left
		local endWall = part(perimeter, "Wall", charcoal, concrete, 0, 0, 99 * sign, 200, 16, 2)
		local sideWall = part(perimeter, "Wall", charcoal, concrete, 99 * sign, 0, 0, 2, 16, 196)
		paint(surface(endWall, inward, 512, 48), 0, 0.44, 1, 0.09, ochre, 0.58)
		paint(surface(sideWall, side, 512, 48), 0, 0.44, 1, 0.09, ochre, 0.58)
		local pierColor = rgb(86, 81, 77)
		for _, offset in { -98, -50, 0, 50, 98 } do
			part(perimeter, "Pier", pierColor, concrete, offset, 0, 98 * sign, 5, 17, 5)
		end
		for _, offset in { -50, 0, 50 } do
			part(perimeter, "Pier", pierColor, concrete, 98 * sign, 0, offset, 5, 17, 5)
			local lamp = rgb(255, 208, 146)
			part(perimeter, "Lamp", lamp, Enum.Material.Neon, offset, 13, 95.3 * sign, 2.5, 1, 0.5, 0, true)
			part(perimeter, "Lamp", lamp, Enum.Material.Neon, 95.3 * sign, 13, offset, 0.5, 1, 2.5, 0, true)
		end

		local seed = if sign < 0 then 1 else 3
		landscape(part(perimeter, "Mountains", charcoal, concrete, 0, -1, sign * 248,
			496, 93, 0.1, 0, true), inward, seed)
		landscape(part(perimeter, "Mountains", charcoal, concrete, sign * 248, -1, 0,
			0.1, 93, 496, 0, true), side, seed + 1)
		pines(part(perimeter, "Pines", charcoal, concrete, 0, -1, sign * 151,
			302, 57, 0.1, 0, true), inward, seed)
		pines(part(perimeter, "Pines", charcoal, concrete, sign * 151, -1, 0,
			0.1, 57, 302, 0, true), side, seed + 1)
	end
	part(perimeter, "Factory", charcoal, metal, 115, -1, -185, 60, 34, 32, 0, true)
	for _, x in { 111, 121 } do
		part(perimeter, "Stack", charcoal, metal, x, 33, -185, 5, 26, 5, 0, true)
	end

	-- Each pair of shields meets on the inner diagonal. Leave both outside
	-- ends open so players can choose either flank without jumping.
	for index, signs in { { -1, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 } } do
		local sx, sz = signs[1], signs[2]
		local x, z = 78 * sx, 78 * sz
		local pad = Instance.new("SpawnLocation")
		pad.Name = string.format("Spawn%02d", index)
		pad.Anchored = true
		pad.Neutral = true
		pad.Duration = 0
		pad.Transparency = 1
		pad.CanCollide = false
		pad.CanTouch = false
		pad.CanQuery = false
		pad.CastShadow = false
		pad.Size = Vector3.new(8 * scale, 0.1, 8 * scale)
		pad.Position = Vector3.new(x * scale, 1.05, z * scale)
		pad.Orientation = Vector3.new(0, sx * (if sz < 0 then 135 else 45), 0)
		pad.Parent = spawns
		pads[index] = pad
		for _, edge in { -6, 6 } do
			part(markings, "Corner", ochre, concrete, x + edge, 0, z, 1, 0.04, 11, 0, true)
			part(markings, "Corner", ochre, concrete, x, 0, z + edge, 13, 0.04, 1, 0, true)
		end
		part(cover, "Shield", stone, concrete, 66 * sx, 0, z, 3, 8, 24)
		part(cover, "Shield", stone, concrete, 78.75 * sx, 0, 66 * sz, 22.5, 8, 3)

		local color = if sx == sz then olive else oxide
		local box = part(containers, "Container", color, Enum.Material.CorrodedMetal, 24 * sx, 0, z, 40, 13, 16)
		local inward = if sz < 0 then Enum.NormalId.Back else Enum.NormalId.Front
		finishContainer(box, inward, if sx < 0 then Enum.NormalId.Left else Enum.NormalId.Right)
		if sz < 0 then
			part(cover, "Barricade", stone, concrete, 33 * sx, 0, -50, 26, 5, 4)
		end
		part(cover, "Barricade", stone, concrete, 56 * sx, 0, 20 * sz, 4, 5, 22)
		for _, offset in { -4.5, 4.5, 0 } do
			local y = if offset == 0 then 9 else 0
			local crate = part(crates, "Supply", rgb(137, 88, 48), Enum.Material.WoodPlanks,
				74 * sx + offset, y, 20 * sz, 9, 9, 9)
			brace(crate, Enum.NormalId.Front)
			brace(crate, Enum.NormalId.Back)
			if offset == 0 then
				brace(crate, Enum.NormalId.Top)
			end
		end

		local angle = 12 * sx * sz
		local height = if sx == sz then 8 else 11
		local rubble = rgb(138, 131, 123)
		part(ruins, "BrokenWall", stone, concrete, 16 * sx, 0, 20 * sz, 20, height, 3, angle)
		part(ruins, "Fracture", stone, concrete, 16 * sx, height, 20 * sz, 3, 4, 20, angle + 90 * sx, false, true)
		part(ruins, "Return", rubble, concrete, 25 * sx, 0, 12 * sz, 3, 8, 11)
		part(ruins, "Rebar", charcoal, Enum.Material.CorrodedMetal, 16 * sx, height, 20 * sz, 0.3, 4, 0.3, 0, true)
		part(ruins, "Debris", rubble, concrete, 22 * sx, 0, 24 * sz, 3, 1.3, 2, 34, true)
	end

	restoreScene = dusk()
	yard.Parent = Workspace
	model = yard
	return pads, deck
end

return table.freeze(TestArena)
