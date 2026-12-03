-- Relógio único compartilhado entre servidor e clientes (segundos).
local Clock = {}
function Clock.Now(): number
	return workspace:GetServerTimeNow()
end
return Clock
