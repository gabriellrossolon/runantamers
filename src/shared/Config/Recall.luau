--!strict
-- Retorno à cidade (dono, 22/12/2026: "como o retorno do LoL"). O Domador canaliza parado, vira
-- essência aos poucos, sobe ao céu e reaparece no círculo rúnico da praça da Cidade Central.
-- Tempos e tolerâncias PROVISÓRIOS (aguardam playtest). O visual é só do cliente.

return {
	Channel = 5, -- s canalizando parado (andar, tomar dano ou entrar em luta cancela)
	Ascend = 1.5, -- s do corpo virando essência e subindo antes da tela escurecer de vez
	FadeIn = 0.95, -- s da tela escurecendo (começa no meio da subida)
	LandDelay = 0.45, -- s depois da troca de lugar até a essência descer na praça (vista pelos outros)
	Materialize = 1.25, -- s da essência descendo e o corpo se refazendo na chegada
	MoveTolerance = 1.6, -- studs que o servidor aceita de deslize antes de cancelar
	Cooldown = 0.6, -- s entre pedidos (anti-spam)
	Color = Color3.fromRGB(120, 245, 220), -- mesma essência da moeda e da execução
	Glow = Color3.fromRGB(205, 255, 246),
}
