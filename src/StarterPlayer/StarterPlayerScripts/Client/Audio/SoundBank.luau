-- Banco de sons TEMPORÁRIO (arquivos que já vêm com o Roblox). Para usar áudio definitivo, troque só os Ids aqui.
-- Cut = corta o som após N segundos; Pitch/Volume = ajuste base.
local function s(name: string, volume: number, pitch: number?, cut: number?)
	return { Id = "rbxasset://sounds/" .. name, Volume = volume, Pitch = pitch or 1, Cut = cut }
end

return {
	Cast_Attack = s("swordslash.wav", 0.5, 1.2),
	Cast_Control = s("electronicpingshort.wav", 0.5, 0.9),
	Cast_Mobility = s("snap.mp3", 0.5, 1),
	Cast_Defense = s("bass.wav", 0.45, 1.2),
	Charge = s("Launching rocket.wav", 0.25, 1.4, 0.5),
	Dash = s("swordslash.wav", 0.5, 0.7),
	Swing = s("swordslash.wav", 0.3, 1.6),
	Blink = s("snap.mp3", 0.6, 0.7),
	Shield = s("metal.mp3", 0.5, 0.9),
	ShieldBreak = s("collide.wav", 0.5, 1.3),
	Reflect = s("metal.mp3", 0.5, 1.6),
	Hit = s("hit.mp3", 0.45, 1),
	HitTaken = s("uuhhh.mp3", 0.6, 0.9),
	HitConfirm = s("clickfast.wav", 0.5, 1.6),
	Explosion = s("impact_explosion_03.mp3", 0.55, 1, 1.4),
	Control = s("collide.wav", 0.4, 1.5),
	Chain = s("electronicpingshort.wav", 0.4, 1.8),
	Evolve = s("victory.wav", 0.6, 1),
	UpgradeReady = s("electronicpingshort.wav", 0.5, 1.5),
	Pickup = s("button.wav", 0.5, 1.2),
	LootOpened = s("metal.mp3", 0.5, 1.2),
	CardGranted = s("switch.wav", 0.5, 1),
	Elimination = s("splat.wav", 0.6, 0.9),
	Announce = s("bass.wav", 0.5, 0.7),
	MeteorWarn = s("action_falling.mp3", 0.3, 1.1, 1.2),
	Denied = s("kerplunk.wav", 0.4, 0.8),
	UIClick = s("button.wav", 0.4, 1),
}
