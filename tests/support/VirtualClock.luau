-- Only advance time when the test asks. Equal deadlines keep insertion order.
local VirtualClock = {}
VirtualClock.__index = VirtualClock

function VirtualClock.new()
	return setmetatable({ time = 0, queue = {} }, VirtualClock)
end

function VirtualClock:now()
	return self.time
end

function VirtualClock:pending()
	return #self.queue
end

function VirtualClock:delay(seconds, callback, ...)
	assert(seconds >= 0 and seconds < math.huge, "Invalid timer delay")
	local due = self.time + seconds
	local index = #self.queue + 1
	while index > 1 and self.queue[index - 1].due > due do
		index -= 1
	end
	local event = { due = due, callback = callback, args = table.pack(...) }
	table.insert(self.queue, index, event)
	return event
end

function VirtualClock:cancel(event)
	local index = assert(table.find(self.queue, event), "Timer is not pending")
	table.remove(self.queue, index)
end

function VirtualClock:advance(seconds)
	assert(seconds >= 0 and seconds < math.huge, "Invalid time step")
	local target = self.time + seconds
	local fired = 0
	while self.queue[1] and self.queue[1].due <= target do
		fired += 1
		assert(fired <= 10000, "Too many callbacks in one step. Check for a zero-delay loop.")
		local event = table.remove(self.queue, 1)
		self.time = event.due
		event.callback(table.unpack(event.args, 1, event.args.n))
	end
	self.time = target
end

return VirtualClock
