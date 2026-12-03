-- Entrada de TOQUE dos botões de poder. Não mira nada: o toque só pede o cast, e a direção sai do MESMO cálculo do PC
-- (CastController.getAim: raio da câmera pelo centro da tela, que é onde fica a retícula do combate; no PC com Ctrl é
-- o mesmo centro). Quem mira é o jogador, movendo a câmera com o dedo. O botão MIRA (TouchControls) liga o Shift Lock
-- (CustomShiftLock/SmoothShiftLock), que põe a câmera no ombro e mostra a retícula original (LXSTRZG_Movement/Reticle).
-- Não existe seleção automática de inimigo, correção de direção nem retícula própria aqui.
local CastController = require(script.Parent.CastController)

local TouchAim = {}

-- Toque no botão = cast imediato (InputBegan responde antes do Activated), igual a apertar Q/E/R no PC.
function TouchAim.Attach(btn: GuiButton, slot: number)
	btn.InputBegan:Connect(function(io)
		if io.UserInputType ~= Enum.UserInputType.Touch then return end
		CastController.Cast(slot)
	end)
end

return TouchAim
