--!strict
-- Estrelas das criaturas e Ascensão/Fusão (GDD §13, MVP.md §11).
-- 1★ a 5★. Selvagens nascem com 1★ a 3★; ovos sempre 1★; 4★ e 5★ só por fusão.
-- Fusão: 3 criaturas da mesma espécie e com as mesmas estrelas → a principal ganha +1★;
-- as outras 2 são consumidas. A principal guarda tamanho, variante, nível e XP.
-- PROVISÓRIO: multiplicadores, chances e recompensas aguardam playtest.

local Stars = {
	Max = 5,
	WildMax = 3,
	-- Força e vida por estrela (multiplica o resto: raridade, bioma, variante, tamanho, nível).
	Mult = { 1, 1.45, 2.1, 3.05, 4.4 }, -- PROVISÓRIO
	-- Chance de um selvagem nascer com 1/2/3 estrelas (pesos).
	WildWeights = { 82, 15, 3 }, -- PROVISÓRIO
	-- Ouro ao derrotar um selvagem com N estrelas.
	RewardMult = { 1, 1.6, 2.6 }, -- PROVISÓRIO
	-- Preço de venda: equivale a quantas criaturas de 1★ ela custou (3^(N-1)).
	SellMult = { 1, 3, 9, 27, 81 },
	-- Cor de cada patamar (estrelas na placa, aura no mundo, cartas).
	Colors = {
		Color3.fromRGB(235, 235, 245), -- 1★ branco
		Color3.fromRGB(120, 235, 170), -- 2★ verde-menta
		Color3.fromRGB(90, 190, 255), -- 3★ azul
		Color3.fromRGB(190, 120, 255), -- 4★ violeta
		Color3.fromRGB(255, 200, 70), -- 5★ dourado
	},
	-- Fusão: o jogador precisa estar no Santuário da Fusão (Workspace.World.Hub.FusionSanctum).
	FusionRange = 26, -- studs do altar (servidor valida)
	FusionCooldown = 1.5, -- s entre fusões (anti-spam)
}

function Stars.clamp(n: any): number
	local v = tonumber(n)
	if not v or v ~= v then
		return 1
	end
	return math.clamp(math.floor(v), 1, Stars.Max)
end

function Stars.mult(n: number?): number
	return Stars.Mult[Stars.clamp(n or 1)]
end

function Stars.color(n: number?): Color3
	return Stars.Colors[Stars.clamp(n or 1)]
end

return Stars
