-- Log de partida (Server/Core/MatchLog). Só o servidor usa; fica em Shared por convenção do projeto (toda a config junta).
return {
	Enabled = true,
	MaxEvents = 40000,        -- eventos guardados por partida (as estatísticas continuam somando depois do teto)
	KeepReports = 3,          -- quantas partidas ficam guardadas na memória do servidor
	PrintReport = true,       -- imprime o relatório completo no fim da partida (Output / log do servidor)
	StoreInstances = nil,     -- guarda relatório e eventos em ServerStorage/MatchLogs (StringValue). nil = só no Studio
	ChunkChars = 150000,      -- tamanho máximo de cada StringValue (limite seguro)
	TopDamage = 10,           -- linhas da tabela "maiores danos"
	-- Estes atributos do Workspace (só Studio) ligam o log detalhado em tempo real, uma linha por evento:
	--   DevLogVerbose = true
}
