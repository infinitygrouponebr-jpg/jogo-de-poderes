-- Lobby: para onde "Sair da partida" manda o jogador eliminado.
-- O lugar "cidade" é só a partida; o lobby será outro lugar do universo e ainda não existe.
return {
	-- placeId do lugar do lobby. Enquanto for nil, "Sair da partida" não teleporta: o jogador deixa o espectador e fica
	-- aguardando o fim da partida (ele renasce na próxima). Quando o lobby existir, é só colocar o número aqui.
	PlaceId = nil :: number?,
	TeleportCooldown = 5, -- segundos entre duas tentativas de teleporte do mesmo jogador
}
