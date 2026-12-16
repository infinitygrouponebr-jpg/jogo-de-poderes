local RS = game:GetService("ReplicatedStorage")
local ProjectileService = require(script.Parent.Parent.Parent.Combat.ProjectileService)
local CastAnimations = require(RS.Shared.Config.CastAnimations)

-- Origem padrão: peito + 2 studs à frente. Poderes com `HandOffset` em Config/CastAnimations (hoje a Bola de Fogo) nascem
-- na mão: o ponto onde a bola de fogo da animação de preparo está no instante do lançamento, medido no referencial do
-- corpo (HRP virado para a mira). Calculado no servidor só com a posição/orientação do HRP (não depende da pose do
-- braço replicada). Só muda o ponto de partida: direção, hitbox e dano seguem iguais. Qualquer dúvida cai na origem padrão.
local HAND_MAX_FROM_CHEST = 5
local HAND_MIN_FACING_DOT = 0.7 -- o corpo precisa estar virado (±45°) para a mira; senão a animação não aponta para ela

local function handOrigin(caster, powerId: string, dir: Vector3, default: Vector3): Vector3
	local anim = CastAnimations[powerId]
	local offset = anim and anim.HandOffset
	if not offset then return default end
	local root = caster.Root
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	local aim = Vector3.new(dir.X, 0, dir.Z)
	if look.Magnitude < 0.1 or aim.Magnitude < 0.1 or look.Unit:Dot(aim.Unit) < HAND_MIN_FACING_DOT then return default end
	local chest = root.Position + Vector3.new(0, 1.5, 0)
	local candidate = CFrame.lookAt(root.Position, root.Position + look):PointToWorldSpace(offset)
	if (candidate - chest).Magnitude > HAND_MAX_FROM_CHEST then return default end
	-- não atravessa parede: do peito até a mão não pode haver obstáculo
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { caster.Model }
	if workspace:Raycast(chest, candidate - chest, params) then return default end
	return candidate
end

return {
	HandOrigin = handOrigin, -- (Swap também lança da mão)
	Execute = function(ctx)
		local s = ctx.Stats
		local caster = ctx.Caster
		local default = caster.Root.Position + Vector3.new(0, 1.5, 0) + ctx.Dir * 2
		local origin = handOrigin(caster, ctx.Def.Id, ctx.Dir, default)
		ProjectileService.Spawn({
			Owner = caster, PowerId = ctx.Def.Id, Origin = origin, Direction = ctx.Dir,
			Speed = s.ProjectileSpeed, Radius = s.ProjectileRadius or 1, Range = s.Range,
			Damage = s.Damage or 0, ControlKind = s.ControlKind, ControlDuration = s.ControlDuration,
			AreaRadius = s.AreaRadius or 0,
			-- AlwaysExplode: explode na área marcada desde o nível 1 (acertando alguém, o chão/parede ou no fim do alcance)
			Flags = (s.AlwaysExplode and (s.AreaRadius or 0) > 0) and (function()
				local f = table.clone(ctx.Flags or {}); f.Explode = true; return f
			end)() or ctx.Flags,
		})
	end,
}
