-- Signal mínimo (handlers rodam em threads separadas para isolar erros).
local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _handlers = {} }, Signal)
end

function Signal:Connect(fn)
	local h = { fn = fn }
	table.insert(self._handlers, h)
	return {
		Disconnect = function()
			local i = table.find(self._handlers, h)
			if i then table.remove(self._handlers, i) end
		end,
	}
end

function Signal:Fire(...)
	for _, h in table.clone(self._handlers) do
		task.spawn(h.fn, ...)
	end
end

return Signal
