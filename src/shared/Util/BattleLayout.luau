--!strict
-- Onde cada criatura do time fica durante a luta. Compartilhado: o cliente anima até estes pontos e
-- o servidor usa o mesmo cálculo para mirar o golpe avisado na criatura em campo.
--  * Em campo: na frente do selvagem, um pouco girada para o lado do Domador.
--  * Plateia (pedido do dono, 18/12/2026): as outras duas assistem dos lados do Domador, um pouco
--    atrás dele (a câmera fica atrás do jogador e enxerga as duas), longe da briga e viradas para ela.

local BattleLayout = {}

BattleLayout.FighterTurn = 0.94 -- rad de giro em volta do selvagem, a partir da direção do Domador
BattleLayout.FighterSway = 0.28 -- rad de balanço (só no cliente)
BattleLayout.AudienceBack = 0.6 -- studs atrás do Domador (longe do selvagem)
BattleLayout.AudienceSide = 6.3 -- studs para cada lado

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Posição da criatura em campo. sway = balanço em radianos (0 no servidor).
-- extra = distância a mais do estilo de combate (Config/CombatStyles: à distância fica mais longe).
function BattleLayout.fighter(wildPos: Vector3, wildRadius: number, ownerPos: Vector3, width: number, sway: number?, extra: number?): Vector3
	local toOwner = flat(ownerPos - wildPos)
	local angle = (if toOwner.Magnitude > 0.1 then math.atan2(toOwner.Z, toOwner.X) else 0) + BattleLayout.FighterTurn + (sway or 0)
	local radius = wildRadius + 4 + math.max(2, width) + (extra or 0)
	return wildPos + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

-- Posição na plateia. side = -1 (esquerda) ou 1 (direita), vista do Domador olhando para o selvagem.
function BattleLayout.audience(wildPos: Vector3, ownerPos: Vector3, side: number, width: number): Vector3
	local away = flat(ownerPos - wildPos)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.new(0, 0, 1)
	local lateral = away:Cross(Vector3.yAxis)
	return ownerPos + away * BattleLayout.AudienceBack + lateral * side * (BattleLayout.AudienceSide + width)
end

return BattleLayout
