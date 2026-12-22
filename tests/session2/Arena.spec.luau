-- Inspect the actual Studio startup and generated objects, without rendering.
local function start(newWorld, options)
	local w = newWorld(options)
	w:start()
	local model = w.workspace:FindFirstChildOfClass("Model")
	assert(model and model.Name == "TestArena", "Studio startup did not create the yard")
	return w, model
end

return {
	H01 = function(newWorld)
		local w, model = start(newWorld)
		local pads = w:arena().build(200)
		assert(#pads == 4, "Expected four pads")
		local corners = {}
		for i, pad in pads do
			assert(pad.ClassName == "SpawnLocation" and pad.Parent.Parent == model, "Missing pad")
			local x, z = pad.Position.X, pad.Position.Z
			assert(math.abs(x) == 78 and math.abs(z) == 78, "Pad outside protected corner")
			assert(not corners[x .. "/" .. z], "Duplicate corner")
			corners[x .. "/" .. z] = true
			if i == 2 then
				assert(x == -pads[1].Position.X and z == -pads[1].Position.Z, "First pair must be opposite")
			end
		end
	end,

	H02 = function(newWorld)
		local w = start(newWorld)
		local walls, deck = 0, nil
		for _, item in w.objects do
			if item.Name == "Deck" then
				deck = item
			elseif item.Name == "Wall" then
				walls += 1
				local p, s = item.Position, item.Size
				assert(s.Y == 16 and ((math.abs(p.X) == 99 and p.Z == 0 and s.X == 2 and s.Z == 196)
					or (math.abs(p.Z) == 99 and p.X == 0 and s.Z == 2 and s.X == 200)), "Broken perimeter")
			end
		end
		assert(walls == 4 and deck and deck.Size.X == 200 and deck.Size.Z == 200, "Wrong arena bounds")
		assert(deck.Position.Y + deck.Size.Y / 2 == 1, "Deck must clear the baseplate")
	end,

	H03 = function(newWorld)
		local w, model = start(newWorld, { templateSpawn = true })
		local spawn = w.workspace:FindFirstChild("SpawnLocation")
		local mark = spawn:FindFirstChildOfClass("Decal")
		assert(spawn.Enabled and spawn.Transparency == 1 and mark.Transparency == 1, "Visible template spawn")
		assert(w.lighting.GlobalShadows and w.lighting.Brightness > 2, "Missing direct light")
		local arena = w:arena()
		local before = #w.objects
		local pads = arena.build(200)
		assert(arena.build(200) == pads and #w.objects == before, "Duplicate build")
		assert(w.lighting.ClockTime ~= 12, "Missing dusk lighting")
		arena.destroy()
		assert(spawn.Enabled and spawn.Transparency == 0 and mark.Transparency == 0.25, "Spawn appearance leaked")
		assert(not w.lighting.GlobalShadows and not w.lighting.Brightness, "Sunlight settings leaked")
		assert(not model.Parent and w.lighting.ClockTime == 12, "Yard or lighting left behind")
		assert(not w.lighting:FindFirstChildOfClass("Atmosphere"), "Haze leaked")
		assert(arena.build(200)[1] ~= pads[1], "Rebuilt arena reused a destroyed pad")
	end,

	H04 = function(newWorld)
		local w = start(newWorld)
		local total, counts = 0, {}
		for _, item in w.objects do
			if item.ClassName == "Part" or item.ClassName == "WedgePart" or item.ClassName == "SpawnLocation" then
				assert(item.Anchored, "Unanchored " .. item.Name)
				if item.Name == "Mountains" or item.Name == "Pines" then
					assert(not item.CanCollide and not item.CastShadow and item.Transparency == 1, "Backdrop geometry visible")
					assert(item:FindFirstChildOfClass("SurfaceGui"), "Missing landscape")
				end
				total += 1
				counts[item.Name] = (counts[item.Name] or 0) + 1
			end
		end
		assert(counts.Mountains == 4 and counts.Pines == 4 and not counts.Ridge, "Incomplete panorama")
		assert(total >= 100 and total <= 120, "Outside arena budget: " .. total)
		assert(counts.Shield == 8 and counts.Container == 4 and counts.Supply == 12, "Missing cover")
		assert(counts.BrokenWall == 4 and counts.Corner == 16, "Missing ruins or pad markings")
	end,
}
