-- Validação de dados vindos do cliente.
local Validate = {}

function Validate.IsFiniteNumber(n): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Validate.IsInt(n, min: number, max: number): boolean
	return Validate.IsFiniteNumber(n) and n % 1 == 0 and n >= min and n <= max
end

function Validate.IsFiniteVector3(v): boolean
	return typeof(v) == "Vector3" and Validate.IsFiniteNumber(v.X) and Validate.IsFiniteNumber(v.Y) and Validate.IsFiniteNumber(v.Z)
end

return Validate
