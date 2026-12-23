--!strict
local Boss = {
	Health = 8400, Height = 12, Respawn = 90, Timeout = 80,
	Fruit = "Veg4", Hits = 6, Phase = .5, SpellDamage = 134, -- dano fixo do Pulso no chefe (= os 1,6% da vida de antes)
	Leash = 65, -- studs da borda do Runebark até a luta acabar (arena + folga). PROVISÓRIO.
}
-- O terceiro golpe fecha as rotas laterais na segunda fase.
function Boss.pattern(turn: number, enraged: boolean)
	local step = (turn-1)%4
	if step == 1 then return "Crush", 8, 1.55 end
	if step == 2 then return "Quake", if enraged then 23 else 18, 1.8 end
	return "Thorns", if enraged then 8 else 7, if enraged then 1.05 else 1.3
end
return Boss
