-- Banco de sons. Cut = corta o som após N segundos; Pitch/Volume = ajuste base.
--
-- Sons de PODERES, de impacto de poderes e de interface: áudios da biblioteca Pro Sound Effects (ProSoundEffects, Creator Store, licença
-- do próprio Roblox) e efeitos "originais" de UI (Iampopo1701 / hhypeblox). Escolhidos pela descrição de cada arquivo (nome, categoria,
-- duração) e NÃO ouvidos antes: se algum não agradar, troque só o Id da linha (os Ids antigos estão em OLD_* abaixo para voltar).
--
-- SISTEMA DE COMBATE CORPO A CORPO: NÃO MEXER (aprovado pelo dono): Swing, Dash (dash básico), Reflect/defesa, Hit, HitTaken, HitConfirm
-- seguem com os arquivos que já vêm com o Roblox, exatamente como estavam.
local function s(name: string, volume: number, pitch: number?, cut: number?)
	return { Id = "rbxasset://sounds/" .. name, Volume = volume, Pitch = pitch or 1, Cut = cut }
end
-- áudio da biblioteca (rbxassetid)
local function a(id: number, volume: number, pitch: number?, cut: number?)
	return { Id = "rbxassetid://" .. id, Volume = volume, Pitch = pitch or 1, Cut = cut }
end

--[[ Ids antigos (rbxasset://sounds/...), caso queira voltar:
	Cast_Attack = swordslash.wav 0.5 x1.2 | Cast_Control = electronicpingshort.wav 0.5 x0.9 | Cast_Mobility = snap.mp3 0.5 | Cast_Defense = bass.wav 0.45 x1.2
	Charge = Launching rocket.wav 0.25 x1.4 cut0.5 | Blink = snap.mp3 0.6 x0.7 | Shield = metal.mp3 0.5 x0.9 | ShieldBreak = collide.wav 0.5 x1.3
	Explosion = impact_explosion_03.mp3 0.55 cut1.4 | Control = collide.wav 0.4 x1.5 | Chain = electronicpingshort.wav 0.4 x1.8
	Evolve = victory.wav 0.6 | UpgradeReady = electronicpingshort.wav 0.5 x1.5 | Pickup = button.wav 0.5 x1.2 | LootOpened = metal.mp3 0.5 x1.2
	CardGranted = switch.wav 0.5 | Elimination = splat.wav 0.6 x0.9 | Announce = bass.wav 0.5 x0.7 | MeteorWarn = action_falling.mp3 0.3 x1.1 cut1.2
	Denied = kerplunk.wav 0.4 x0.8
]]

return {
	-- ===== COMBATE CORPO A CORPO (intocado) =====
	Dash = s("swordslash.wav", 0.5, 0.7),
	Swing = s("swordslash.wav", 0.3, 1.6),
	Reflect = s("metal.mp3", 0.5, 1.6),
	Hit = s("hit.mp3", 0.45, 1),
	HitTaken = s("uuhhh.mp3", 0.6, 0.9),
	HitConfirm = s("clickfast.wav", 0.5, 1.6),
	UIClick = s("button.wav", 0.4, 1),

	-- ===== LANÇAR PODERES =====
	Cast_Attack = a(9114463208, 0.55, 1, 1.2),   -- Flame Licks 7 (Fire - Whooshes, 1,7 s): labareda subindo
	Cast_Control = a(9114337369, 0.45, 1.2, 1.0), -- Energy Pass By Deep Pulsing Synth Drone (Energy)
	Cast_Mobility = a(9114274069, 0.45, 1, 0.8),  -- Electric Whoosh Bys (Whooshes - Bys, 2,6 s)
	Cast_Defense = a(9125990792, 0.45, 1, 1.0),   -- Spirit Whooshes (2,5 s)
	Charge = a(9114226793, 0.3, 1.5, 0.7),        -- Eerie Glowing Constant (Energy, 8,1 s): zumbido de energia carregando

	-- ===== MOBILIDADE / DEFESA =====
	Blink = a(9114274069, 0.5, 1.5, 0.6),
	Shield = a(9114226793, 0.4, 1.2, 1.2),
	ShieldBreak = a(9116273379, 0.5, 0.9, 0.8),   -- Lightning Flashes Quick Electrical Bursts 22 (Electric - Arcs & Zaps)

	-- ===== IMPACTOS / EXPLOSÕES =====
	Explosion = a(9114362135, 0.6, 1, 1.8),            -- Explosions 1 (Explosions, 6,4 s: punchy, light debris)
	Explosion_Meteor = a(9119661511, 0.75, 1, 2.6),    -- Sub Boom Slapback Element 1 (Explosions, 4,7 s): pancada grave de meteoro
	Hit_Fireball = a(9114362135, 0.45, 1.4, 0.9),      -- estouro curto da bola de fogo
	Hit_Singularity = a(9119387345, 0.3, 1, 0.5),      -- Spacecraft Hull Buckle 12 (Rumbles): puxão do buraco negro (toca a cada tick)
	PowerHit = a(9116279560, 0.45, 0.9, 0.8),          -- Lightning Flashes Quick Electrical Bursts 56 (0,8 s): acerto de poder genérico
	PowerHitTaken = a(9116279560, 0.6, 0.8, 0.8),      -- idem, quando é VOCÊ que leva o poder
	PowerDash = a(9114274069, 0.45, 1.3, 0.7),         -- dash de poder (Punho Elétrico)

	-- ===== PUNHO ELÉTRICO =====
	ElectricFist = a(9114237843, 0.5, 1, 1.2),         -- Electric Arcing 8 (Electric - Arcs & Zaps, 3,5 s): mãos faiscando ao ativar
	FistHit = a(9116279560, 0.5, 1.1, 0.8),
	FistHitStrong = a(9116274415, 0.6, 0.85, 0.9),     -- Lightning Flashes Quick Electrical Bursts 36 (2,5 s)
	Chain = a(9116272073, 0.45, 1.2, 0.6),             -- Lightning Flashes Quick Electrical Bursts 1 (2,2 s): salto do raio
	Control = a(9114246318, 0.35, 1, 0.8),             -- Electricity Static 1 (Static, 3 s): atordoar/prender

	-- ===== SINGULARIDADE =====
	SingularityThrow = a(9114337369, 0.5, 1.2, 1.4),
	SingularityOpen = a(9119416893, 0.6, 0.8, 2.4),    -- Spaceship Pass By Deep Humming 10 (3,6 s): buraco negro zumbindo
	SingularityCollapse = a(9119661511, 0.8, 1, 2.2),  -- Sub Boom Slapback Element 1
	SingularityDebris = a(9119387345, 0.5, 0.9, 1.6),  -- Spacecraft Hull Buckle 12: pedaços de casa estalando na explosão

	-- ===== LOOT / CARTAS / PARTIDA / INTERFACE =====
	Evolve = a(72113358333237, 0.55, 1, 2.5),          -- W18_Level_Up_Fanfare (Iampopo1701, original)
	UpgradeReady = a(127265169020005, 0.45, 1, 1.2),   -- W18_Combo_Streak_Up
	Pickup = a(106506164911023, 0.45, 1, 1.0),         -- Sparkle (SFX) (hhypeblox, original Cuelume)
	LootOpened = a(99223312095049, 0.55, 1, 1.6),      -- W18_Chest_Open_Sparkle
	CardGranted = a(77465583825550, 0.5, 1, 1.5),      -- W18_Code_Redeem_Success
	Elimination = a(9125484367, 0.6, 1, 1.8),          -- Deep Hits Big Reverberant Booms Rumbling Tail 2 (Stings, 5,1 s)
	Announce = a(9125484700, 0.45, 1.3, 1.4),          -- Deep Hits Big Reverberant Booms Rumbling Tail 1 (Stings, 4,9 s)
	MeteorWarn = a(9126232192, 0.4, 0.9, 2.2),         -- Whoosh Creak Deep Rumbling Pass By (3,2 s)
	Denied = a(9125540218, 0.45, 1, 0.8),              -- Electronic Tinkles Sharp Relay Falling Beeps (Beeps, 0,8 s)
}
