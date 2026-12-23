--!strict
-- A luta controla a reserva, o atordoamento e os danos. As recargas sobrevivem à troca de alvo.
local Shared=game.ReplicatedStorage.Shared
local Config=require(Shared.Config)
local Spells=Config.Spells

local Remote=require(script.Parent.Remote)
local Guard=require(script.Parent.Guard)
local Services=script.Parent.Parent.Services
local Data=require(Services.DataService)
local Team=require(Services.TeamService)
local Tamer=require(Services.TamerService)
local Talents=require(Services.TalentService)
local Sync=require(Services.SyncService)
local Spawn=require(Services.SpawnService)
local Book=require(Services.SpellBookService)
local Economy=require(Services.EconomyService)
local freeAim=require(Shared.Util.FreeAim)
local Magic={}
local roaming:{[Player]:any}={}
function Magic.session(player:Player)
	local s=roaming[player]
	if not s then
		s={Player=player,Magic={}}
		roaming[player]=s
	end
	return s
end
local defs=Spells.Defs
-- Maestria (Config.Spells.Mastery): nível da magia e valor da forma (3/5) para uma chave.
local function lvl(player:Player,id:string): number return Book.level(player,id) end
local function form(player:Player,id:string,key:string,default:any): any return Spells.form(lvl(player,id),id,key,default) end
-- Recarga: base + forma da maestria, menos o Foco (ramo Magia).
local function cooldown(player:Player,id:string): number
	return math.max(1,(defs[id].Cooldown+form(player,id,"Cooldown",0))*(1-Talents.bonus(player,"SpellCooldown")))
end
-- Poder extra pela árvore: todas as magias + afinidade do elemento da magia (Florescer conta como Silvestre).
local function treeBonus(player:Player,id:string): number
	local element=defs[id].Element or Spells.Shards.Source[id]
	return Talents.bonus(player,"SpellDamage")+(if element then Talents.bonus(player,element.."Damage") else 0)
end
local Passives=Config.Talents.Passives
-- Devolve parte da recarga que falta (passivas Coração de Brasa e Ressonância).
local function refund(player:Player,id:string,fraction:number)
	local key="Ready"..id
	local clock=workspace:GetServerTimeNow()
	local ready=player:GetAttribute(key)
	if typeof(ready)=="number" and ready>clock then
		player:SetAttribute(key,clock+(ready-clock)*(1-fraction))
	end
end

local function edit(player:Player,id:unknown,slot:unknown)
	local data=Data.get(player)
	if not data or typeof(id)~="string" or not defs[id] or Tamer.isDown(player) then return end
	if Magic.session(player).Magic.Stream or player:GetAttribute("BattleTarget") or player:GetAttribute("PortalTravel") then
		Sync.notify(player,"magic.busy",nil,"error")
		return
	end
	local book=data.Grimoire
	-- Decifrar (0) e ascender (3) só perto da Lyra, na vila.
	local function nearLyra(): boolean
		local root=Guard.root(player)
		local hub=workspace:FindFirstChild("World") and workspace.World:FindFirstChild("Hub")
		local npc=hub and hub:FindFirstChild("NPCs") and hub.NPCs:FindFirstChild("Mestra")
		return player:GetAttribute("World")=="Hub" and root~=nil and npc~=nil and npc:IsA("Model")
			and (root.Position-npc:GetPivot().Position).Magnitude<=Spells.LessonRange
	end
	if slot==3 then
		-- Estrela da magia (Config.Spells.Stars): fragmentos dela + essência.
		if not nearLyra() then Sync.notify(player,"magic.visitStar",nil,"error") return end
		if not book.Known[id] then return end
		local stars=Spells.starsOf(book,id)
		local cost=Spells.nextCost(stars)
		if not cost then return end
		local have=book.Shards[id] or 0
		if have<cost.Shards then
			Sync.notify(player,"magic.needStarShards",{n=have,m=cost.Shards},"error")
			return
		end
		if not Economy.trySpend(data,cost.Gold) then
			Sync.notify(player,"magic.needGold",{n=cost.Gold},"error")
			return
		end
		book.Shards[id]=if have-cost.Shards>0 then have-cost.Shards else nil
		book.Stars[id]=stars+1
		Sync.fx(player,"SpellAscended",{Id=id,Stars=stars+1})
		Sync.push(player)
		return
	end
	if slot==0 then
		if not nearLyra() then
			Sync.notify(player,"magic.visit",nil,"error")
			return
		end
		if book.Known[id] then return end
		local need=Spells.Shards.Need[id]
		if need and (book.Shards[id] or 0)<need then
			Sync.notify(player,"magic.needShards",{n=book.Shards[id] or 0,m=need},"error")
			return
		end
		book.Shards[id]=nil
		book.Known[id]=true
		local empty=table.find(book.Slots,"")
		if empty then Spells.equip(book,id,empty) end
		Sync.fx(player,"SpellLearned",{Id=id})
	elseif (slot==1 or slot==2) and book.Known[id] then
		Spells.equip(book,id,slot)
	else return end
	Sync.push(player)
end

local function emit(b:any,id:string,phase:string,extra:any?)
	local msg=extra or {}
	msg.Id,msg.Phase,msg.UserId=id,phase,b.Player.UserId
	msg.SpawnId=msg.SpawnId or b.SpawnId
	msg.Mastery=msg.Mastery or lvl(b.Player,id) -- o visual muda de forma nos níveis 3 e 5
	Sync.fxAll("TamerMagic",msg)
end

function Magic.interrupt(b:any)
	local stream=b.Magic.Stream
	if stream then
		b.Magic.Stream=nil
		-- O raio canaliza enquanto o botão fica pressionado; a recarga conta a partir do fim (soltou, acabou ou caiu).
		local player=b.Player
		if player and player.Parent then
			player:SetAttribute("Ready"..stream.Id,workspace:GetServerTimeNow()+cooldown(player,stream.Id))
		end
		emit(b,stream.Id,"Stop")
	end
end

function Magic.clear(b:any)
	Magic.interrupt(b)
	b.Magic.Burn=nil
	b.Magic.Projectile=nil
	if b.Magic.Buff then
		emit(b,b.Magic.Buff.Id,"Stop")
		b.Magic.Buff=nil
	end
end

function Magic.forget(player:Player)
	local s=roaming[player]
	if s then Magic.clear(s) end
	roaming[player]=nil
end

function Magic.bonus(b:any,id:string): (number,number)
	local buff=b.Magic.Buff
	if buff and buff.Pet==id and buff.Finish>os.clock() then
		local def=defs[buff.Id]
		return 1+def.Damage*(buff.Damage or 1),1+(def.Speed or 0)
	end
	return 1,1
end



function Magic.start(battles:any,channels:any,hitWild:any,element:any,_dummyHp:any,pushState:any,begin:any,capturing:any,react:any)
	local function damage(b:any,target:any,id:string,power:number,phase:string)
		local def=defs[id]
		local rel=Config.Elements.relation(def.Element,element(b))
		-- Dano fixo: o do Pulso × Power da magia (o chefe tem o seu). Não depende da vida do alvo.
		local unit=if target.Zone=="Crown" then Config.Runebark.SpellDamage else Config.Combat.Spell.Damage
		local amount=unit*power*Spells.power(lvl(b.Player,id),id)*Book.starMult(b.Player,id)*(1+treeBonus(b.Player,id))*Config.Elements.Multiplier[rel]
		-- Reações elementais: a queima do próprio Cometa não conta carga (só o impacto/raio).
		if phase~="Burn" and def.Element then
			amount*=react(b,def.Element,form(b.Player,id,"Charges",def.Charges or Config.Reactions.Charge.Spell),amount*.5)
		end
		local dealt,shown=hitWild(b,amount)
		if dealt>0 then emit(b,id,phase,{Damage=shown,Element=rel}) end
	end

	local function available(player:Player)
		return player.Parent and not Tamer.isDown(player) and not capturing(player)
			and not player:GetAttribute("PortalTravel") and not player:GetAttribute("Cinema")
	end

	-- A busca de alvos livres usa a mesma oclusão e o mesmo boneco individual do Pulso.
	local function trace(player:Player,root:BasePart,dir:Vector3,locked:any)
		local origin=root.Position+Vector3.yAxis*1.5
		local model,depth,normal=freeAim(player.Character :: Model,origin,dir,locked and locked.Model)
		local target=locked
		if not locked then
			local id=model and model:GetAttribute("SpawnId")
			target=if id=="Dummy" then Spawn.dummyFor(player) elseif id then Spawn.get(id) else nil
			if target and target.State~="Available" then target=nil end
		end
		return target,{Origin=origin,Goal=origin+dir*depth,Normal=normal,Hit=model~=nil and target~=nil},depth
	end

	local function engage(player:Player,target:any,root:BasePart)
		if not target or target.State~="Available" or battles[player] then return nil end
		begin(player,target.Id,root)
		local fight=battles[player]
		if fight and fight.SpawnId==target.Id and target.ReservedBy==player then return fight end
		return nil
	end

	Remote.on("Grimoire",{capacity=6,refill=3},edit)
	Remote.on("Special",{capacity=16,refill=12},function(player,slot,raw)
		local fight=battles[player]
		if fight and not fight.Machine:is("Fighting") then return end
		local b=fight or Magic.session(player)
		local m=b.Magic
		if slot==-1 then Magic.interrupt(b) return end
		local t=os.clock()
		local dir:Vector3?=nil
		if typeof(raw)=="Vector3" and raw.Magnitude>=.5 and raw.Magnitude<=2 then dir=raw.Unit end
		if slot==0 then
			if m.Stream and dir then m.Stream.Dir,m.Stream.AimTime=dir,t end
			return
		end
		if slot~=1 and slot~=2 then return end
		local data=Data.get(player)
		local root=Guard.root(player)
		local target=fight and Spawn.get(b.SpawnId)
		local pet=Team.fighter(player)
		if not data or not root or not player.Character or not available(player)
			or (fight and (not target or target.ReservedBy~=player or t<b.DodgeUntil))
			or m.Stream or t<(m.Lock or 0) then return end
		local held=channels[player]
		if held and t-held.Start<=Config.Combat.Spell.MaxHold then return end
		local id=data.Grimoire.Slots[slot]
		local def=defs[id]
		if not def or id=="Pulse" or not data.Grimoire.Known[id] or ((def.Kind=="Projectile" or def.Kind=="Stream") and not dir) then return end
		local key="Ready"..id
		local clock=workspace:GetServerTimeNow()
		if (player:GetAttribute(key) or 0)>clock then return end
		local kind=def.Kind
		if kind=="Heal" then
			-- Forma 3: cura o time todo (vivos); forma 5: cura mais.
			local mult=Spells.power(lvl(player,id),id)*form(player,id,"Heal",1)*Book.starMult(player,id)*(1+Talents.bonus(player,"SylvanDamage")) -- cura: só a afinidade Silvestre
			local healed=0
			if form(player,id,"Team",false) then
				for _,cid in data.Equipped do
					if Team.hp(player,cid)>0 then healed+=Team.heal(player,cid,def.PetHeal*mult) end
				end
			elseif pet then healed=Team.heal(player,pet,def.PetHeal*mult) end
			local restored=Tamer.heal(player,def.TamerHeal*mult*(1+Talents.bonus(player,"BloomHeal")))
			if healed+restored<=0 then Sync.notify(player,"magic.full",nil,"info") return end
			-- Passiva Bosque Sagrado (Silvestre): em luta, Florescer também enraíza o selvagem.
			if fight and Talents.has(player,"SacredGrove") then
				react(fight,"Sylvan",Passives.SacredGrove.Charges,0)
			end
			pushState(player)
			emit(b,id,"Cast",{CreatureId=pet,Heal=math.round(healed),Tamer=math.round(restored)})
		elseif kind=="Buff" then
			if not pet then Sync.notify(player,"n.noTeam",nil,"error") return end
			if m.Buff then emit(b,m.Buff.Id,"Stop") end
			m.Buff={Id=id,Pet=pet,Finish=t+def.Duration+form(player,id,"Duration",0),Damage=Spells.power(lvl(player,id),id)*form(player,id,"Damage",1)*Book.starMult(player,id)}
			emit(b,id,"Cast",{CreatureId=pet})
		elseif kind=="Projectile" and dir then
			local victim,cast,depth=trace(player,root,dir,target)
			local delayTime=math.max(.12,depth/def.Speed)
			cast.Flight=delayTime
			cast.SpawnId=victim and victim.Id
			emit(b,id,"Cast",cast)
			target=victim
			if cast.Hit and target then
				local shot={}
				local character=player.Character
				m.Projectile=shot
				task.delay(delayTime,function()
					if m.Projectile~=shot then return end
					m.Projectile=nil
					if not available(player) or player.Character~=character or battles[player]~=fight then return end
					local here=Guard.root(player)
					if not here or Spawn.get(target.Id)~=target then return end
					local current=fight or engage(player,target,here)
					if not current or target.ReservedBy~=player or not current.Machine:is("Fighting") then return end
					-- Passivas: alvo já Queimando (Cometa) ou Eletrizado (Faísca) devolve metade da recarga.
					local st,clock=current.Status,os.clock()
					if id=="Comet" and (st.BurnUntil>clock or m.Burn~=nil) and Talents.has(player,"EmberHeart") then
						refund(player,id,Passives.EmberHeart.Refund)
					elseif id=="Spark" and st.ShockUntil>clock and Talents.has(player,"Resonance") then
						refund(player,id,Passives.Resonance.Refund)
					end
					damage(current,target,id,def.Power,"Impact")
					if current.Machine:is("Fighting") then local ticks=form(player,id,"Burn",def.Burn or 0) if ticks>0 then m.Burn={Id=id,Next=os.clock()+1,Left=ticks} end end
				end)
			end
		elseif kind=="Stream" and dir then
			m.Stream={Id=id,Dir=dir,AimTime=t,Next=t,Finish=t+def.Duration+form(player,id,"Duration",0),First=true}
			local _,cast=trace(player,root,dir,target)
			emit(b,id,"Cast",cast)
		else return end
		m.Lock=t+.28
		if kind~="Stream" then player:SetAttribute(key,clock+cooldown(player,id)) end
		-- Maestria: só conta uso em luta (não dá para farmar no vazio).
		if fight then Book.addXp(player,id,1) end
	end)
	function Magic.tick(b:any,target:any,root:BasePart,t:number)
		local m=b.Magic
		if m.Buff and (t>=m.Buff.Finish or Team.fighter(b.Player)~=m.Buff.Pet) then
			local id=m.Buff.Id
			m.Buff=nil
			emit(b,id,"Stop")
		end
		local burn=m.Burn
		if target and burn and t>=burn.Next then
			burn.Next+=1
			burn.Left-=1
			if burn.Left<=0 then m.Burn=nil end
			damage(b,target,burn.Id,defs[burn.Id].BurnPower or 0,"Burn")
		end
		local stream=m.Stream
		if not stream then return end
		if not available(b.Player) or t>=stream.Finish or t-stream.AimTime>.46 then Magic.interrupt(b) return end
		if t>=stream.Next then
			stream.Next+=defs[stream.Id].Interval
			local victim,cast=trace(b.Player,root,stream.Dir,target)
			if victim and not target then
				local opened=if Team.fighter(b.Player) then engage(b.Player,victim,root) else nil
				if opened then b=opened else cast.Hit=false end
			end
			emit(b,stream.Id,"Aim",cast)
			if cast.Hit then
				local player=b.Player
				-- Passiva Encharcar (Abissal): o 1º jato que acerta já deixa o alvo Molhado.
				if stream.First and b.Status and Talents.has(player,"Drench") then
					react(b,"Abyssal",Passives.Drench.Charges,0)
				end
				stream.First=false
				damage(b,victim,stream.Id,defs[stream.Id].Power,"Impact")
				-- Passiva Maré Viva (Abissal): cada jato que acerta cura o Domador e o Runan em campo.
				if Talents.has(player,"LivingTide") then
					local heal=Passives.LivingTide.Heal
					local pet=Team.fighter(player)
					if pet and Team.hp(player,pet)>0 then Team.heal(player,pet,heal) end
					Tamer.heal(player,heal)
				end
			end
		end
	end
	function Magic.tickRoaming()
		for player,s in roaming do
			if battles[player] or not (s.Magic.Buff or s.Magic.Stream) then continue end
			local root=Guard.root(player)
			if not root or not available(player) then Magic.clear(s)
			else Magic.tick(s,nil,root,os.clock()) end
		end
	end
end
return Magic
