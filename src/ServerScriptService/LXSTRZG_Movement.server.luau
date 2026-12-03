-- LXSTRZG Movement server: com o atributo MovementTests do workspace, monta a pista de teste (Course).
-- (A jetpack foi removida do jogo.)
if workspace:GetAttribute("MovementTests") == true then
	local course = script:FindFirstChild("Course")
	if course then require(course).build() end
end
