--!strict
local rgb=Color3.fromRGB
local Spells={}
Spells.Order={"Comet","Torrent","Vines","Spark","Bloom","Surge","Pulse"}
Spells.LessonRange=14
Spells.Pulse=rgb(205,233,255)
-- MAGIA NOVA (sistema pronto, 20/12/2026): 1) entrada em Defs com Kind (comportamento no servidor,
-- Lib/TamerMagic): Projectile (projétil + queimadura opcional), Stream (raio canalizado),
-- Heal (cura Runan/Domador), Buff (fúria no Runan em campo); 2) incluir em Order; 3) Shards.Need
-- (ou Rare=true → NeedRare); Source sai do Element; 4) Forms opcionais em Mastery.Forms;
-- 5) textos magic.<id>, magic.desc.<id>, magic.form.<id>.3/.5 em Locale; 6) visual no cliente (SpellFx/SpellIcon).
Spells.Defs={
	Pulse={Color=Spells.Pulse,Cooldown=0},
	Comet={Kind="Projectile", Color=rgb(255,121,62), Element="Igneous", Cooldown=7, Speed=72, Power=2.2, Burn=4, BurnPower=.27, Charges=1},
	-- Charges = cargas elementais por acerto (Config/Reactions; 3 = aplica o estado).
	Vines={Kind="Projectile", Color=rgb(120,214,72), Element="Sylvan", Cooldown=12, Speed=95, Power=1.1, Charges=3}, -- enraíza na hora
	Spark={Kind="Projectile", Color=rgb(236,104,255), Element="Arcane", Cooldown=4, Speed=140, Power=.8, Charges=1},
	Torrent={Kind="Stream", Color=rgb(79,198,255), Element="Abyssal", Cooldown=10, Duration=2.5, Interval=.2, Power=.32, Charges=.35},
	Bloom={Kind="Heal", Color=rgb(128,242,139), Cooldown=16, PetHeal=.25, TamerHeal=.15},
	Surge={Kind="Buff", Rare=true, Color=rgb(255,211,80), Cooldown=18, Duration=8, Damage=.25, Speed=.20},
} :: {[string]:any}
-- Fragmentos de runa (dono, 20/12/2026): a magia é achada em pedaços e a Lyra decifra quando completa.
-- 21/12/2026: os fragmentos continuam caindo depois de aprender; servem para as estrelas (Spells.Stars).
-- O Pulso também recebe fragmentos (de qualquer elemento). Runan mais raro solta mais (Count).
Spells.Shards={ -- PROVISÓRIO
	NeedCommon=3, NeedRare=5, -- padrão por raridade da magia (Defs.Rare)
	Need={}, -- exceções por magia (preenchido abaixo com o padrão)
	Source={Bloom="Sylvan"}, -- elemento do Runan que puxa a magia; padrão = Defs.Element (Buff sem elemento: qualquer)
	Chance=.4, -- chance por vitória (derrotar ou domar)
	BossChance=1, -- chefe (Coroa) sempre solta
	MatchWeight=3, -- peso extra para a magia do elemento do Runan vencido
	Count={Common=1,Uncommon=1,Rare=2,Epic=3,Legendary=4,Secret=5}, -- fragmentos por drop, pela raridade do vencido
	BossCount=4,
	Cap=99, -- teto guardado por magia
}
-- Estrelas das magias (dono, 21/12/2026: "magias com estrelas, igual aos Runans"). A magia aprendida
-- nasce 1★ e sobe com fragmentos dela + essência, na Lyra. O dano sobe mais por estrela que o dos Runans
-- (eles também sobem de nível e raridade; a magia não): sem investir, o Domador fica em ~15–20% do dano
-- do Runan forte; com foco total em magia (5★ + maestria 5 + ramo Arcano), empata com um Lendário 3★.
-- Cura e reforço (Kind Heal/Buff) sobem menos (Support). Visual por estrela: depois (dono). PROVISÓRIO.
Spells.Stars={
	Max=5,
	Damage={1,1.6,2.6,4.2,6.5},
	Support={1,1.1,1.2,1.32,1.45},
	Cost={ -- para chegar a N★
		[2]={Shards=6,Gold=250},
		[3]={Shards=12,Gold=800},
		[4]={Shards=25,Gold=2500},
		[5]={Shards=50,Gold=6000},
	} :: {[number]:{Shards:number,Gold:number}},
}
for id,def in Spells.Defs do
	if id~="Pulse" then
		Spells.Shards.Need[id]=Spells.Shards.Need[id] or (if def.Rare then Spells.Shards.NeedRare else Spells.Shards.NeedCommon)
		Spells.Shards.Source[id]=Spells.Shards.Source[id] or def.Element
	end
end
-- Maestria (dono, 20/12/2026): a magia sobe de nível só de usar em luta. Níveis 2 e 4 dão força;
-- 3 e 5 mudam a forma (Forms). Xp[n] = usos acumulados para chegar ao nível n.
-- Forms: Power/Heal/Damage multiplicam; Duration/Cooldown somam (s); Burn = ticks; Team = cura o time todo;
-- Charges = troca as cargas elementais por acerto.
Spells.Mastery={ -- PROVISÓRIO
	Max=5,
	Xp={0,10,25,45,75},
	PulseRate=.25, -- o Pulso é o ataque básico: cada acerto vale 1/4 de uso
	PowerPerTier=.15, -- +15% nos níveis 2 e 4
	Forms={
		Pulse={[3]={Power=1.2},[5]={Power=1.45}},
		Comet={[3]={Burn=7},[5]={Power=1.6,Cooldown=-2}},
		Torrent={[3]={Duration=1,Charges=.5},[5]={Power=1.35,Cooldown=-3}},
		Vines={[3]={Cooldown=-4},[5]={Power=1.7}},
		Spark={[3]={Charges=1.5},[5]={Power=1.5,Cooldown=-1}},
		Bloom={[3]={Team=true},[5]={Heal=1.5}},
		Surge={[3]={Duration=4},[5]={Damage=2}},
	} :: {[string]:{[number]:{[string]:any}}},
}
export type Book={Known:{[string]:boolean},Slots:{string},Shards:{[string]:number},Mastery:{[string]:number},Stars:{[string]:number}}

-- Estrelas da magia (1..Max). Não aprendida = 1.
function Spells.starsOf(book:any,id:string): number
	local n=type(book)=="table" and type(book.Stars)=="table" and tonumber(book.Stars[id]) or 1
	return math.clamp(math.floor(n or 1),1,Spells.Stars.Max)
end
-- Multiplicador das estrelas: dano (padrão) ou suporte (cura/reforço).
function Spells.starMult(stars:number,id:string): number
	local kind=Spells.Defs[id] and Spells.Defs[id].Kind
	local list=if kind=="Heal" or kind=="Buff" then Spells.Stars.Support else Spells.Stars.Damage
	return list[math.clamp(stars,1,Spells.Stars.Max)]
end
-- Custo para a próxima estrela (nil = já no máximo).
function Spells.nextCost(stars:number): {Shards:number,Gold:number}?
	return Spells.Stars.Cost[stars+1]
end

-- Nível de maestria (1..Max) a partir do XP acumulado.
function Spells.level(xp:number?): number
	local level=1
	for n,need in Spells.Mastery.Xp do
		if (xp or 0)>=need then level=n end
	end
	return math.min(level,Spells.Mastery.Max)
end
function Spells.levelOf(book:any,id:string): number
	return Spells.level(type(book)=="table" and type(book.Mastery)=="table" and book.Mastery[id] or 0)
end
-- Valor da forma (níveis 3/5): a forma mais alta já alcançada que define a chave; senão o padrão.
function Spells.form(level:number,id:string,key:string,default:any): any
	local forms=Spells.Mastery.Forms[id]
	local value=default
	if forms then
		for n=1,level do
			local f=forms[n]
			if f and f[key]~=nil then value=f[key] end
		end
	end
	return value
end
-- Multiplicador de poder: +15% nos níveis 2 e 4, vezes a forma (Power).
function Spells.power(level:number,id:string): number
	local tiers=(if level>=2 then 1 else 0)+(if level>=4 then 1 else 0)
	return (1+Spells.Mastery.PowerPerTier*tiers)*Spells.form(level,id,"Power",1)
end

function Spells.restore(raw:any): Book
	local book:Book={Known={Pulse=true},Slots={"",""},Shards={},Mastery={},Stars={}}
	if type(raw)~="table" or type(raw.Known)~="table" then book.Slots[1]="Pulse" return book end
	for _,id in Spells.Order do
		if raw.Known[id]==true then book.Known[id]=true end
		local shards=type(raw.Shards)=="table" and tonumber(raw.Shards[id])
		local need=Spells.Shards.Need[id]
		if shards and shards==shards then
			if book.Known[id] then
				book.Shards[id]=math.clamp(math.floor(shards),0,Spells.Shards.Cap)
			elseif need then
				book.Shards[id]=math.clamp(math.floor(shards),0,need)
			end
		end
		local stars=type(raw.Stars)=="table" and tonumber(raw.Stars[id])
		if book.Known[id] and stars and stars==stars and stars>1 then book.Stars[id]=math.clamp(math.floor(stars),1,Spells.Stars.Max) end
		local xp=type(raw.Mastery)=="table" and tonumber(raw.Mastery[id])
		if xp and xp==xp and xp>0 then book.Mastery[id]=math.min(xp,Spells.Mastery.Xp[Spells.Mastery.Max]) end
	end
	if type(raw.Slots)=="table" then
		for i=1,2 do
			local id=raw.Slots[i]
			if type(id)=="string" and book.Known[id] and not table.find(book.Slots,id) then book.Slots[i]=id end
		end
	end
	if book.Slots[1]=="" and book.Slots[2]=="" then book.Slots[1]="Pulse" end
	return book
end
function Spells.equip(book:Book,id:string,slot:number)
	if not book.Known[id] or (slot~=1 and slot~=2) then return end
	local old=table.find(book.Slots,id)
	if old then book.Slots[old]=book.Slots[slot] end
	book.Slots[slot]=id
end
return Spells
