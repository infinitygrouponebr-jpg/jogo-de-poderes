-- Cria e expõe todos os RemoteEvents. Poucos remotes, payloads pequenos.
local RS = game:GetService("ReplicatedStorage")
local folder = RS:WaitForChild("Remotes")

local NAMES = {
	"CastPower",      -- C→S (slot, origem, direção)
	"EquipSwap",      -- C→S (slot a substituir)
	"SwapSlots",
	"DropPower",      -- C→S (slot, powerId): joga o poder do slot no chão como orbe
	"DropCard",       -- C→S (uid): joga a carta no chão (desligado: Config/Loot Drop.Cards)      -- C→S (slot a, slot b): troca dois poderes de lugar (muda a tecla de cada um)
	"UseConsumable",  -- C→S (slot): usa o consumível do slot (teclas numéricas)
	"SwapConsumable", -- C→S (slot a, slot b): troca duas consumíveis de lugar (muda a tecla de cada uma)
	"ChooseUpgrade",  -- C→S (slot, escolha)
	"DiscardCard",    -- C→S (uid da carta)
	"Sprint",         -- C→S (boolean: correndo ou não)
	"Melee",          -- C→S (sem argumentos: o servidor decide o golpe do combo)
	"Block",          -- C→S (boolean)
	"BasicDash",      -- C→S (direção desejada)
	"FistDash",       -- C→S (direção): esquiva com o Punho Elétrico ativo vira descarga
	"SwapActivate",   -- C→S (sem argumentos): agachar com um alvo marcado pela Troca = trocar você com ele
	"ChainRelease",   -- C→S (sem argumentos): solta o balanço da Corrente
	"PropThrow",      -- C→S (direção): arremessa o objeto que está na mão (o servidor confere posse, direção e cadência)
	"PropCharge",     -- C→S (sem argumentos): começou a segurar o botão de arremesso (o servidor mede a força)
	"PropDrop",       -- C→S (sem argumentos): solta o objeto da mão
	"StaminaUse",     -- C→S (tipo: "Dodge" | "AirDash" | "DoubleJump"): o servidor cobra o custo dele
	"StateSync",      -- S→C (inventário, energia)
	"CombatFeedback", -- S→C (eventos para VFX/UI)
	"ApplyMotion",    -- S→C (dash / knockback do próprio jogador)
	"MatchState",     -- S→C (estado da partida)
	"DropControl",    -- S→C (inicia/termina o planeio da queda)
	"Spectate",       -- C→S (ação: "Killer" | "Next" | "Prev" | "Stop"): quem foi eliminado escolhe quem assistir
	"LeaveMatch",     -- C→S (sem argumentos): eliminado sai da partida (lobby, quando existir)
	"SpectateState",  -- S→C (tabela: fase, quem eliminou, quem está sendo assistido...)
}

local Remotes = {}
for _, name in NAMES do
	local ev = folder:FindFirstChild(name)
	if not ev then
		ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = folder
	end
	Remotes[name] = ev
end

return Remotes
