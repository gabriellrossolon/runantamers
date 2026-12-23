--!strict
-- Boneco de treino da cidade (pedido do dono, 19/12/2026). Fora do escopo do MVP.md: ferramenta de
-- teste de dano para jogadores e para o dono. Existe um boneco só no mapa, mas cada jogador luta com o
-- seu (luta, vida e elemento próprios). É um inimigo normal (decisão do dono, 19/12/2026): parado,
-- não revida, não foge, não dá recompensa e a vida nunca acaba. O extra é o medidor de DPS.

return {
	-- Vida mostrada na placa e na barra da luta. Quando esvazia, enche de novo na hora. PROVISÓRIO.
	MaxHp = 2000,
	-- As reações elementais (Config/Reactions) tiram fração da vida máxima do alvo. No boneco, a conta usa
	-- esta vida de referência (um selvagem comum da Floresta). O Pulso e as magias têm dano fixo. PROVISÓRIO.
	SpellHp = 0, -- 0 = calcula (Formulas.wildMaxHp de um Comum, tamanho normal, Floresta)
	-- Luta longa: só termina ao se afastar ou ao tocar em "Encerrar".
	Timeout = 1800,
	-- Elementos que o jogador pode escolher (nil = sem elemento, tudo neutro).
	Elements = { "Sylvan", "Igneous", "Abyssal", "Titanic", "Arcane", "Void", "Astral" },
	-- Medidor: janela do "DPS agora" e quanto tempo parado até o relógio pausar.
	WindowSeconds = 5,
	IdlePause = 3,
}
