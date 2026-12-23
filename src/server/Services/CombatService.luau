--!strict
-- Batalha autoritativa (GDD §5). Orquestra a sessão de luta; vida do time e líder ficam no
-- TeamService e os efeitos dos poderes no SkillService (Strategy).
-- Sessões com máquina de estados (ARCHITECTURE.md §3) e limpeza por Trove (§18):
--   Luta: Fighting <-> Stunned -> Ended
-- O primeiro Pulso acertado abre a luta. Só o servidor seleciona o alvo.
-- Estado público para animação: Player.BattleTarget = SpawnId | Player.ActiveCreature = CreatureId |
-- Model.HP / MaxHP / Stunned / StrikeEpoch. Para o dono: remote BattleState.
-- Fx: WildRush, BattleStarted, BattleHit, SkillCast, SkillLaunch, SkillUsed, SkillFizzled, SpellCast, SpellConfirmed, WildCharge,
--     WildImpact, ChargeCancelled, Stunned, Recovered, Defeated, CreatureFainted, CreatureSwapped,
--     CreatureEscaped, BattleEnded, WildTrick, WildTrickUsed, WildTrickCancelled, WildHeal, WildThornsHit, FoeCleansed.
-- Artimanhas dos selvagens (Config/WildTricks, docs/INIMIGOS.md): Model.Wb<Efeito> (efeito no selvagem) e
-- Player.Fd<Efeito> (efeito no Runan em campo) = fim em tempo do servidor.
-- Eventos de servidor (Lib/Events): BattleStarted, BattleEnded, CreatureDefeated, GoldChanged.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local Log = require(Shared.Util.Log)
local StateMachine = require(Shared.Util.StateMachine)
local Trove = require(Shared.Util.Trove)
local castWorld = require(Shared.Util.CastWorld)
local freeAim = require(Shared.Util.FreeAim)
local BattleLayout = require(Shared.Util.BattleLayout)
local Remote = require(script.Parent.Parent.Lib.Remote)
local Guard = require(script.Parent.Parent.Lib.Guard)
local Events = require(script.Parent.Parent.Lib.Events)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local EconomyService = require(script.Parent.EconomyService)
local SpawnService = require(script.Parent.SpawnService)
local CaptureService = require(script.Parent.CaptureService)
local TeamService = require(script.Parent.TeamService)
local TamerService = require(script.Parent.TamerService)
local SkillService = require(script.Parent.SkillService)
local TalentService = require(script.Parent.TalentService)

local log = Log.new("CombatService")
local Cfg = Config.Combat
local Magic = require(script.Parent.Parent.Lib.TamerMagic)
local SpellBookService = require(script.Parent.SpellBookService)
local ST = Cfg.Status
local RX = Config.Reactions
local WT = Config.WildTricks
local dummySpellHp: () -> number -- definida mais abaixo (vida de referência do boneco)

type Battle = {
	Player: Player,
	SpawnId: string,
	Machine: any, -- StateMachine: Fighting | Stunned | Ended
	Magic: any,
	Trove: Trove.Trove, -- atrasos pendentes da luta (projéteis da magia)
	Deadline: number,
	StunUntil: number,
	NextSlam: number,
	NextHit: number,
	NextCounter: number,
	SlamCount: number,
	HitCount: number, -- botes do básico do Runan em campo (sequência do estilo, Config/CombatStyles)
	Energy: { [string]: number }, -- Energia Rúnica por Runan (Despertar); zera no fim da luta e no desmaio
	-- OnCreature: o golpe mira a criatura em campo (CreatureId); senão mira o Domador.
	Slam: { Windup: number, Move: string?, Branches: {Vector3}?, Position: Vector3, At: number, Radius: number, Heavy: boolean, OnCreature: boolean, CreatureId: string, Marked: boolean? }?,
	ShieldUntil: number,
	DodgeUntil: number, -- invencibilidade da esquiva contra o golpe avisado
	Casting: number, -- os.clock() em que a carga do poder termina (0 = livre)
	Cooldowns: { [number]: number },
	SpellCharge: number,
	FinishLeft: number,
	FinishTotal: number, -- Pulsos para derrubar o atordoado (Cfg.FinishHits menos o Golpe de Graça)
	NextSwap: number,
	LeashOut: number, -- os.clock() em que saiu do raio (0 = dentro); passa de LeashGrace = fim
	LeashRadius: number, -- raio da fuga desta luta (borda do selvagem + distância do bioma/chefe)
	Status: Status, -- efeitos dos poderes no selvagem (docs/PODERES.md)
	-- Efeitos de equipe (Config/Classes): efeito -> fim em os.clock(). Ficam na luta, não no Runan, então
	-- valem para quem estiver em campo e continuam depois da troca.
	Team: { [string]: number },
	Beam: any?, -- raio em canalização { CreatureId, Slot, Cooldown, Released }; o golpe avisado ou soltar o botão interrompe
	BeamCast: number?, -- fim da carga do raio pedido (para soltar antes de ele sair)
	BeamReleased: number?,
	-- Poderes do selvagem (Config/WildTricks): o kit da espécie, ao acaso, numa versão selvagem.
	TrickKit: { string }, -- poderes que ele usa (vazio = não usa: Orvalho, chefe, boneco)
	TrickCd: { [string]: number }, -- recarga de cada poder (os.clock)
	Trick: { Skill: string, At: number, CreatureId: string }?, -- em aviso; prender/atordoar antes de At cancela
	NextTrick: number,
	Wild: { [string]: number }, -- efeitos do selvagem nele mesmo (Fortify/Thorns/Haste) -> fim
	Foe: { [string]: number }, -- efeitos no Runan em campo (Vulnerable/Weaken/Root/Mark) -> fim; a troca limpa
	HealLeft: number, -- pulsos de cura que faltam
	HealNext: number,
	HealAmount: number,
}

-- Tempos em os.clock(); 0 = sem o efeito.
type Status = {
	Poison: number, -- acúmulos
	PoisonUntil: number,
	PoisonNext: number,
	PoisonPower: number, -- poder da criatura que envenenou por último (já com o elemento)
	PoisonRel: string?, -- relação elemental de quem envenenou (texto do pulso)
	SlowUntil: number,
	RootUntil: number,
	VulnUntil: number,
	MarkUntil: number,
	-- Reações elementais (Config/Reactions): cargas por elemento e os estados novos.
	Charges: { [string]: number },
	ChargeAt: { [string]: number },
	BurnUntil: number,
	BurnNext: number,
	BurnDamage: number,
	WetUntil: number,
	ShockUntil: number,
	FrozenUntil: number,
	-- Efeitos de classe no selvagem (Config/Classes).
	WeakenUntil: number,
	StunUntil: number,
	TauntUntil: number,
}

local CombatService = {}

local battles: { [Player]: Battle } = {}
local cooldown: { [Player]: number } = {}
local channels: { [Player]: { Start: number, Battle: Battle?, Stunned: boolean } } = {}
local rng = Random.new()

local function now(): number
	return os.clock()
end

-- os.clock -> tempo do servidor compartilhado com o cliente (para desenhar recargas).
local function toServerTime(t: number): number
	return workspace:GetServerTimeNow() + (t - os.clock())
end

-- Relógio dos botes da criatura (o cliente anima por ele): o contato cai em Epoch + Period × n, e o
-- próximo é exatamente b.NextHit. Publicado a cada mudança de NextHit e a cada bote, com o intervalo
-- real (SPD, Acelerar, magia): com um período fixo no cliente, a mordida e o dano escorregavam até 1–2 s.
-- cycles = quantos períodos antes de NextHit fica a época (1 = descansa até o preparo; 2 = acabou de
-- bater, mostra a volta). No boneco de treino o modelo é de todos, então o relógio vai no jogador.
local function setStrike(player: Player, spawn: any, nextHit: number, period: number, cycles: number?)
	local epoch = toServerTime(nextHit - period * (cycles or 1))
	local holder: Instance = if spawn.Dummy then player else spawn.Model
	local prefix = if spawn.Dummy then "DummyStrike" else "StrikeEpoch"
	-- Tipo do próximo golpe (bote ou tiro), pela sequência do estilo do Runan em campo.
	local kind = "Melee"
	local b = battles[player]
	local id = TeamService.active(player)
	local data = DataService.get(player)
	local rec = b and id and data and data.Creatures[id]
	if b and rec then
		kind = Config.CombatStyles.kindAt(rec.Species, rec.Stage, b.HitCount + 1)
	end
	holder:SetAttribute(prefix, epoch)
	holder:SetAttribute(prefix .. "Period", period)
	holder:SetAttribute(prefix .. "Kind", kind)
end

local function isStunned(b: Battle): boolean
	return b.Machine:is("Stunned")
end

local function pushState(player: Player)
	if not DataService.get(player) then
		return
	end
	local b = battles[player]
	Remote.fire("BattleState", player, {
		InBattle = b ~= nil,
		SpawnId = if b then b.SpawnId else nil,
		Active = TeamService.active(player),
		Team = TeamService.snapshot(player),
		Cd1 = if b then toServerTime(b.Cooldowns[1] or 0) else 0,
		Cd2 = if b then toServerTime(b.Cooldowns[2] or 0) else 0,
		Cd3 = if b then toServerTime(b.Cooldowns[3] or 0) else 0,
		Swap = if b then toServerTime(b.NextSwap) else 0,
		Shield = if b then toServerTime(b.ShieldUntil) else 0,
		Deadline = if b then toServerTime(b.Deadline) else 0,
		LeashAt = if b and b.LeashOut > 0 then toServerTime(b.LeashOut + Cfg.LeashGrace) else 0,
		LeashRadius = if b then b.LeashRadius else 0,
		Spell = toServerTime(cooldown[player] or 0),
		SpellCharge = if b then b.SpellCharge else 0,
		Casting = if b and b.Casting > now() then toServerTime(b.Casting) else 0,
		Recover = if b and isStunned(b) then toServerTime(b.StunUntil) else 0,
		Impact = if b and b.Slam then toServerTime(b.Slam.At) else 0,
		Marked = if b and b.Slam and b.Slam.OnCreature then b.Slam.CreatureId else nil,
		Branches = if b and b.Slam then b.Slam.Branches else nil,
		Windup = if b and b.Slam then b.Slam.Windup else nil,
		BossMove = if b and b.Slam then b.Slam.Move else nil,
		ImpactCenter = if b and b.Slam then b.Slam.Position else nil,
		ImpactRadius = if b and b.Slam then b.Slam.Radius else 0,
		Heavy = b ~= nil and b.Slam ~= nil and b.Slam.Heavy,
		Stunned = b ~= nil and isStunned(b),
		Energy = if b then b.Energy else nil, -- Energia Rúnica por Runan (Despertar, Config.Combat.Awakening)
	})
end

-- Energia Rúnica (A3): só o Runan em campo carrega; cheia, avisa uma vez (som/brilho no cliente).
local function charge(player: Player, b: Battle, id: string?, amount: number)
	if not id or amount <= 0 or battles[player] ~= b then
		return
	end
	local A = Cfg.Awakening
	local before = b.Energy[id] or 0
	if before >= A.Max then
		return
	end
	local after = math.min(A.Max, before + amount)
	b.Energy[id] = after
	if after >= A.Max then
		SyncService.fxAll("AwakenReady", { UserId = player.UserId, CreatureId = id })
	end
	pushState(player)
end

local function newStatus(): Status
	return { Poison = 0, PoisonUntil = 0, PoisonNext = 0, PoisonPower = 0, SlowUntil = 0, RootUntil = 0, VulnUntil = 0, MarkUntil = 0,
		Charges = {}, ChargeAt = {}, BurnUntil = 0, BurnNext = 0, BurnDamage = 0, WetUntil = 0, ShockUntil = 0, FrozenUntil = 0,
		WeakenUntil = 0, StunUntil = 0, TauntUntil = 0 }
end

-- Regra de acumulação dos efeitos de classe (Config/Classes): efeito igual não soma; aplicar de novo
-- só renova a duração (fica a mais longa), até MaxDuration a partir de agora.
local Classes = Config.Classes
local extend = Classes.renew

local function teamOn(b: Battle, effect: string): boolean
	return now() < (b.Team[effect] or 0)
end

-- Valor do efeito de equipe se ativo (Config.Classes.Effects[effect].Value), senão 0.
local function teamValue(b: Battle, effect: string): number
	return if teamOn(b, effect) then Classes.Effects[effect].Value else 0
end

-- Publica os efeitos de equipe no jogador (Tm<Efeito> = fim em tempo do servidor): HUD do dono e
-- efeito no corpo do Runan em campo, para todos.
local function showTeam(b: Battle)
	local player, t = b.Player, now()
	for _, effect in Classes.TeamOrder do
		local at = b.Team[effect] or 0
		player:SetAttribute("Tm" .. effect, if at > t then toServerTime(at) else nil)
	end
end

local function clearTeam(player: Player)
	for _, effect in Classes.TeamOrder do
		player:SetAttribute("Tm" .. effect, nil)
	end
end

-- Dano que o lado do Domador recebe do selvagem: Enfraquecido (no selvagem) e Fortificado (no time).
local function incomingMult(b: Battle): number
	local weak = if now() < b.Status.WeakenUntil then 1 - Classes.Effects.Weaken.Value else 1
	return weak * (1 - teamValue(b, "Fortify"))
end

-- ARTIMANHAS DOS SELVAGENS (Config/WildTricks, docs/INIMIGOS.md) ---------------------------------
local function wildOn(b: Battle, effect: string): boolean
	return now() < (b.Wild[effect] or 0)
end

local function foeOn(b: Battle, effect: string): boolean
	return now() < (b.Foe[effect] or 0)
end

-- Publica os efeitos das artimanhas: Wb<Efeito> no modelo do selvagem (placa e corpo) e Fd<Efeito> no
-- jogador (faixa do time e corpo do Runan em campo). Fim em tempo do servidor.
local function showTricks(b: Battle)
	local t = now()
	local spawn = SpawnService.get(b.SpawnId)
	if spawn and not spawn.Dummy then
		for _, effect in WT.SelfOrder do
			local at = b.Wild[effect] or 0
			spawn.Model:SetAttribute("Wb" .. effect, if at > t then toServerTime(at) else nil)
		end
	end
	for _, effect in WT.FoeOrder do
		local at = b.Foe[effect] or 0
		b.Player:SetAttribute("Fd" .. effect, if at > t then toServerTime(at) else nil)
	end
end

-- Vulnerável (artimanha): o Runan em campo leva mais dano.
local function foeHurtMult(b: Battle): number
	return if foeOn(b, "Vulnerable") then 1 + WT.Values.Vulnerable else 1
end

-- Enfraquecido (artimanha): o Runan em campo causa menos dano.
local function foeDealMult(b: Battle): number
	return if foeOn(b, "Weaken") then 1 - WT.Values.Weaken else 1
end

-- Selvagem Acelerado (artimanha): revide e golpe avisado mais frequentes (o aviso não muda).
local function wildPace(b: Battle): number
	return if wildOn(b, "Haste") then 1 / (1 + WT.Values.Haste) else 1
end

-- Corta a artimanha em aviso (prender/atordoar/congelar, atordoamento, fim da luta). Tenta de novo depois.
local function cancelTrick(b: Battle, interrupted: boolean)
	if not b.Trick then
		return
	end
	b.Trick = nil
	b.NextTrick = now() + WT.RetryAfter
	SyncService.fxAll("WildTrickCancelled", { SpawnId = b.SpawnId, UserId = b.Player.UserId, Interrupted = interrupted })
end

-- Troca ou desmaio: o que a artimanha pôs no Runan que saiu some (trocar é a resposta).
local function cleanseFoe(b: Battle, prevId: string?)
	local t, effects = now(), {}
	for _, effect in WT.FoeOrder do
		if (b.Foe[effect] or 0) > t then
			table.insert(effects, effect)
		end
	end
	b.Foe = {}
	showTricks(b)
	if #effects > 0 then
		SyncService.fxAll("FoeCleansed", { UserId = b.Player.UserId, SpawnId = b.SpawnId, CreatureId = prevId, Effects = effects })
	end
end

-- Zera tudo das artimanhas (atordoado ou fim da luta).
local function clearTricks(b: Battle)
	cancelTrick(b, false)
	b.Wild, b.Foe, b.HealLeft = {}, {}, 0
	showTricks(b)
end

-- Status no modelo do selvagem (todo mundo vê os efeitos): StPoison = acúmulos; os outros = fim em
-- tempo do servidor.
local function showStatus(b: Battle)
	local spawn = SpawnService.get(b.SpawnId)
	if not spawn then
		return
	end
	local st, t, model = b.Status, now(), spawn.Model
	local function untilAt(at: number): number?
		return if at > t then toServerTime(at) else nil
	end
	model:SetAttribute("StPoison", if st.Poison > 0 then st.Poison else nil)
	model:SetAttribute("StSlow", untilAt(st.SlowUntil))
	model:SetAttribute("StRoot", untilAt(st.RootUntil))
	model:SetAttribute("StVuln", untilAt(st.VulnUntil))
	model:SetAttribute("StMark", untilAt(st.MarkUntil))
	model:SetAttribute("StBurn", untilAt(st.BurnUntil))
	model:SetAttribute("StWet", untilAt(st.WetUntil))
	model:SetAttribute("StShock", untilAt(st.ShockUntil))
	model:SetAttribute("StFrozen", untilAt(st.FrozenUntil))
	model:SetAttribute("StWeaken", untilAt(st.WeakenUntil))
	model:SetAttribute("StStun", untilAt(st.StunUntil))
	model:SetAttribute("StTaunt", untilAt(st.TauntUntil))
end

local function clearStatus(b: Battle)
	b.Status = newStatus()
	b.Beam = nil
	showStatus(b)
end

-- Segura o selvagem por alguns segundos (raiz, choque, congelar): corta o golpe avisado leve e adia
-- o próximo golpe e o revide.
-- hard = atordoar: corta até o golpe pesado.
local function hold(b: Battle, seconds: number, applied: { [string]: any }?, hard: boolean?)
	local t = now()
	local slam = b.Slam
	if slam and t < slam.At then
		if slam.Heavy and not hard then
			if applied then applied.Resisted = true end
		else
			b.Slam = nil
			SyncService.fxAll("ChargeCancelled", { SpawnId = b.SpawnId, Interrupted = true })
			if applied then applied.Interrupted = true end
		end
	end
	-- Artimanha em aviso: prender, atordoar ou congelar cancela (é a resposta do Controlador).
	if b.Trick and t < b.Trick.At then
		cancelTrick(b, true)
		if applied then applied.Interrupted = true end
	end
	b.NextSlam = math.max(b.NextSlam, t + seconds + 0.4)
	b.NextCounter = math.max(b.NextCounter, t + seconds + 0.4)
	b.NextTrick = math.max(b.NextTrick, t + seconds + 0.4)
end

-- Aplica os status do poder no selvagem. Devolve o que pegou (para o texto flutuante), ou nil.
local function applyStatus(b: Battle, skill: any, power: number, rel: string?): { [string]: any }?
	local st, t = b.Status, now()
	local spawn = SpawnService.get(b.SpawnId)
	if not spawn then
		return nil
	end
	local applied: { [string]: any } = {}
	if skill.Poison then
		if st.Poison <= 0 then
			st.PoisonNext = t + ST.PoisonTick
		end
		st.Poison = math.min(ST.PoisonMax, st.Poison + skill.Poison)
		st.PoisonUntil = t + ST.PoisonDuration
		st.PoisonPower = power
		st.PoisonRel = rel
		applied.Poison = st.Poison
	end
	if skill.Slow then
		st.SlowUntil = math.max(st.SlowUntil, t + skill.Slow)
		applied.Slow = true
	end
	if skill.Vulnerable then
		st.VulnUntil = math.max(st.VulnUntil, t + skill.Vulnerable)
		applied.Vulnerable = true
	end
	if skill.Mark then
		st.MarkUntil = math.max(st.MarkUntil, t + skill.Mark)
		applied.Mark = true
	end
	if skill.Root then
		if spawn.Zone == "Crown" then
			-- O chefe não fica preso.
			applied.Resisted = true
		else
			st.RootUntil = math.max(st.RootUntil, t + skill.Root)
			applied.Root = true
			hold(b, st.RootUntil - t, applied)
		end
	end
	-- Efeitos de classe (Config/Classes): renovam, não somam.
	if skill.Weaken then
		st.WeakenUntil = extend(st.WeakenUntil, t, skill.Weaken)
		applied.Weaken = true
	end
	if skill.Taunt then
		st.TauntUntil = extend(st.TauntUntil, t, skill.Taunt)
		applied.Taunt = true
	end
	if skill.Stun then
		if spawn.Zone == "Crown" then
			applied.Resisted = true -- o chefe não fica atordoado (como na raiz e no congelar)
		elseif t >= st.StunUntil then
			-- Já atordoado: não renova (golpes múltiplos não esticam além de StunMax nem prendem em cadeia).
			st.StunUntil = extend(st.StunUntil, t, math.min(skill.Stun, Classes.StunMax))
			applied.Stun = true
			hold(b, st.StunUntil - t, applied, true)
		end
	end
	if next(applied) == nil then
		return nil
	end
	showStatus(b)
	return applied
end

-- Cura uma fração da vida máxima de cada criatura viva do time. Devolve { [id] = vida curada }.
local function healTeam(player: Player, fraction: number): { [string]: number }
	local data = DataService.get(player)
	local out = {}
	if not data then
		return out
	end
	for _, cid in data.Equipped do
		if data.Creatures[cid] and TeamService.hp(player, cid) > 0 then
			local healed = TeamService.heal(player, cid, fraction)
			if healed >= 0.5 then
				out[cid] = math.floor(healed + 0.5)
			end
		end
	end
	return out
end

local function distanceTo(player: Player, spawnId: string): (number?, number)
	local root = Guard.root(player)
	local spawn = SpawnService.get(spawnId)
	local position = SpawnService.position(spawnId)
	if not root or not spawn or not position then
		return nil, 0
	end
	local extent = spawn.Model:GetExtentsSize().Magnitude / 2
	return (root.Position - position).Magnitude, extent
end

-- Onde a criatura em campo está (mesmo cálculo do cliente, sem o balanço). nil se o modelo sumiu.
local function fighterSpot(player: Player, b: Battle, id: string, root: BasePart): Vector3?
	local spawn = SpawnService.get(b.SpawnId)
	local wildPos = SpawnService.position(b.SpawnId)
	local folder = workspace:FindFirstChild("Followers")
	local mine = folder and folder:FindFirstChild(tostring(player.UserId))
	if not spawn or not wildPos or not mine then
		return nil
	end
	for _, model in mine:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("CreatureId") == id then
			local ext = model:GetExtentsSize()
			-- Estilo de combate: à distância fica mais longe (mesma conta do cliente, Lib/FighterBrain).
			local data = DataService.get(player)
			local rec = data and data.Creatures[id]
			local extra = if rec then Config.CombatStyles.def(rec.Species, rec.Stage).Range else 0
			return BattleLayout.fighter(wildPos, spawn.Model:GetExtentsSize().Magnitude / 2, root.Position, math.max(ext.X, ext.Z) / 2, 0, extra)
		end
	end
	return nil
end

-- Encerra a luta. release=true devolve o monstro ao mundo (vida cheia).
local function stop(player: Player, reason: string, release: boolean)
	local b = battles[player]
	if not b then
		return
	end
	Magic.clear(b)
	battles[player] = nil
	channels[player] = nil
	b.Machine:transition("Ended")
	b.Machine:destroy()
	b.Trove:clean()
	clearStatus(b)
	clearTricks(b)
	b.Team = {}
	clearTeam(player)
	if b.Slam then
		SyncService.fxAll("ChargeCancelled", { SpawnId = b.SpawnId })
	end
	TeamService.setInBattle(player, false)
	player:SetAttribute("BattleTarget", nil)
	if release then
		SpawnService.release(b.SpawnId)
	end
	if reason ~= "Silent" then
		SyncService.fx(player, "BattleEnded", { SpawnId = b.SpawnId, Reason = reason })
	end
	Events.BattleEnded:Fire(player, b.SpawnId, reason)
	pushState(player)
end

-- Estados da luta. Entrar em Stunned marca o atordoamento; voltar a Fighting recupera o monstro.
local BATTLE_STATES = {
	Fighting = {
		To = { "Stunned", "Ended" },
		Enter = function(b: Battle, from: string?)
			if from ~= "Stunned" then
				return
			end
			-- Ninguém escolheu domar/derrotar: o monstro se recupera e a luta segue.
			local spawn = SpawnService.get(b.SpawnId)
			local t = now()
			channels[b.Player] = nil
			b.FinishLeft = 0
			SpawnService.setStunned(b.SpawnId, nil)
			if spawn then
				SpawnService.setHp(b.SpawnId, spawn.MaxHp * Cfg.RecoverTo)
				setStrike(b.Player, spawn, t + Cfg.BasicPeriod, Cfg.BasicPeriod)
			end
			b.NextSlam = t + 1
			b.NextHit = t + Cfg.BasicPeriod
			b.NextCounter = t + Cfg.CounterPeriod * 0.5
			b.NextTrick = t + WT.RetryAfter
			SyncService.fxAll("Recovered", { SpawnId = b.SpawnId })
		end,
	},
	Stunned = {
		To = { "Fighting", "Ended" },
		Enter = function(b: Battle)
			Magic.clear(b)
			b.StunUntil = now() + Cfg.StunDuration
			b.SpellCharge = 0
			channels[b.Player] = nil
			b.FinishTotal = math.max(1, Cfg.FinishHits - math.floor(TalentService.bonus(b.Player, "FinishHits")))
			b.FinishLeft = b.FinishTotal
			b.Slam = nil
			clearStatus(b)
			clearTricks(b)
			SpawnService.setStunned(b.SpawnId, b.Player)
			SyncService.fxAll("Stunned", { UserId = b.Player.UserId, SpawnId = b.SpawnId, Duration = Cfg.StunDuration })
		end,
	},
	Ended = { To = {} },
}

-- Elementos (Config/Elements): relação e multiplicador da criatura contra o selvagem desta luta.
local Elements = Config.Elements
-- Força do golpe do selvagem: raridade da espécie (a da variante só pesa na domesticação e no Gold).
local function speciesRarity(spawn: any): string
	local sp = Config.Species.ById[spawn.Species]
	return if sp then sp.Rarity else spawn.Rarity
end
local function wildElement(b: Battle): string?
	local spawn = SpawnService.get(b.SpawnId)
	if spawn and spawn.Dummy then
		-- Boneco de treino: o elemento que o dono da luta escolheu (DummyElement).
		return b.Player:GetAttribute("DummyElement") :: string?
	end
	return if spawn then spawn.Model:GetAttribute("Element") :: string? else nil
end
local function versusWild(b: Battle, rec: any): (number, string)
	local rel = Elements.relation(Formulas.elementOf(rec), wildElement(b))
	return Elements.Multiplier[rel], rel
end
local function fromWild(b: Battle, rec: any): (number, string)
	local rel = Elements.relation(wildElement(b), Formulas.elementOf(rec))
	return Elements.Multiplier[rel], rel
end

-- A vida interna é fracionária. O número flutuante acompanha a diferença da barra.
local function hitWild(b: Battle, amount: number): (number, number)
	local spawn = SpawnService.get(b.SpawnId)
	if not spawn or not b.Machine:is("Fighting") then
		return 0, 0
	end
	if now() < b.Status.VulnUntil then
		amount *= 1 + ST.VulnerableBonus
	end
	if now() < b.Status.ShockUntil then
		amount *= 1 + RX.ShockBonus
	end
	-- Selvagem Fortificado (artimanha do Guardião): leva menos de tudo.
	if wildOn(b, "Fortify") then
		amount *= 1 - WT.Values.Fortify
	end
	if spawn.Dummy then
		-- Boneco: nunca atordoa nem cai; quando a vida esvazia, enche de novo (vida infinita).
		-- A vida é de cada jogador: vai num atributo dele (DummyHP) e o cliente mostra no modelo.
		local before = spawn.Hp
		local hp = before - amount
		local shown = math.ceil(before) - math.ceil(math.max(hp, 0))
		if hp <= 0 then
			hp = spawn.MaxHp
		end
		SpawnService.setHp(b.SpawnId, hp)
		b.Player:SetAttribute("DummyHP", math.ceil(hp))
		return amount, shown
	end
	local threshold = spawn.MaxHp * Cfg.stunThreshold(spawn.Rarity)
	local before = spawn.Hp
	local hp = math.max(before - amount, threshold)
	SpawnService.setHp(b.SpawnId, hp)
	if hp <= threshold then
		b.Machine:transition("Stunned")
		pushState(b.Player)
	end
	return before - hp, math.ceil(before) - math.ceil(hp)
end

-- Executa um poder já validado (botão ou ataque de entrada). Fase 1: carga (a criatura recua e junta
-- energia; o ataque básico pausa). Fase 2: soltura (cura/escudo aqui). Fase 3: contatos (dano, status,
-- cura do time, dreno). Raio (Beam) canaliza: o golpe avisado na criatura ou a troca cortam o resto.
-- Soltou o botão do raio: corta a canalização e a recarga conta daqui (como a Torrente do Domador).
-- REAÇÕES ELEMENTAIS (Config/Reactions). Chamada antes de cada golpe com elemento: dispara a reação
-- se o alvo tem o estado certo (consome o estado) ou soma cargas até aplicar o estado do elemento.
-- Devolve o multiplicador deste golpe. power = poder de quem bateu (para o veneno).
local function reactive(st: Status, state: string, t: number): boolean
	if state == "Burn" then return t < st.BurnUntil
	elseif state == "Wet" then return t < st.WetUntil
	elseif state == "Root" then return t < st.RootUntil
	elseif state == "Shock" then return t < st.ShockUntil
	elseif state == "Poison" then return st.Poison > 0
	elseif state == "Chill" then return t < st.SlowUntil
	elseif state == "Crack" then return t < st.VulnUntil
	elseif state == "Frozen" then return t < st.FrozenUntil end
	return false
end
local function consume(st: Status, state: string)
	if state == "Burn" then st.BurnUntil = 0
	elseif state == "Wet" then st.WetUntil = 0
	elseif state == "Root" then st.RootUntil = 0
	elseif state == "Shock" then st.ShockUntil = 0
	elseif state == "Poison" then st.Poison = 0
	elseif state == "Chill" then st.SlowUntil = 0
	elseif state == "Crack" then st.VulnUntil = 0
	elseif state == "Frozen" then st.FrozenUntil = 0 end
end
-- Passiva Raízes Famintas (caminho Silvestre): alvo Enraizado = o Runan cura parte do dano que causa.
local function rootLeech(b: Battle, id: string, record: any, dealt: number)
	local player = b.Player
	if dealt <= 0 or now() >= b.Status.RootUntil or not TalentService.has(player, "HungryRoots") then
		return
	end
	if TeamService.hp(player, id) <= 0 then
		return
	end
	TeamService.heal(player, id, dealt * Config.Talents.Passives.HungryRoots.Leech / TeamService.maxHp(player, record))
end

local function react(b: Battle, element: string?, charge: number, power: number): number
	local state = element and RX.States[element]
	local spawn = SpawnService.get(b.SpawnId)
	if not state or not spawn or not b.Machine:is("Fighting") or charge <= 0 then
		return 1
	end
	local st, t = b.Status, now()
	local boss = spawn.Zone == "Crown"
	local refHp = (if spawn.Dummy then dummySpellHp() else spawn.MaxHp) * (if boss then RX.BossScale else 1)
	local player = b.Player
	local mult = 1
	-- 1) Reação: o primeiro par (estado no alvo, elemento do golpe) da ordem.
	for _, rid in RX.Order do
		local rx = RX.List[rid]
		if rx.By ~= element or not reactive(st, rx.Status, t) then continue end
		local burst = (rx.Burst or 0) * refHp
		if rx.BurnLeft then
			burst += math.ceil((st.BurnUntil - t) / RX.Burn.Tick) * st.BurnDamage * rx.BurnLeft
		end
		if rx.PerStack then
			burst += st.Poison * rx.PerStack * refHp
		end
		-- Catalisador (ramo Magia): reações mais fortes (explosão e multiplicador).
		local catalyst = 1 + TalentService.bonus(player, "ReactionDamage")
		burst *= catalyst
		local stacks = st.Poison
		consume(st, rx.Status)
		local event: any = { SpawnId = b.SpawnId, UserId = player.UserId, Id = rid, Element = element }
		if rx.Mult then mult = 1 + (rx.Mult - 1) * catalyst end
		if rx.Hold then hold(b, rx.Hold) end
		if rx.Freeze then
			if boss then
				event.Resisted = true
			else
				st.FrozenUntil = t + rx.Freeze
				hold(b, rx.Freeze)
			end
		end
		if rx.PoisonDouble then
			st.Poison = math.min(ST.PoisonMax, math.max(1, stacks) * 2)
			st.PoisonUntil = t + ST.PoisonDuration
			st.PoisonNext = t + ST.PoisonTick
			st.PoisonPower = math.max(st.PoisonPower, power)
			event.Stacks = st.Poison
		end
		if rx.Then == "Burn" then
			st.BurnUntil, st.BurnNext, st.BurnDamage = t + RX.Duration.Burn, t + RX.Burn.Tick, RX.Burn.Fraction * refHp
		end
		if burst > 0 then
			local _, shown = hitWild(b, burst)
			event.Damage = shown
		end
		showStatus(b)
		SyncService.fxAll("Reaction", event)
		return mult
	end
	-- 2) Cargas do elemento (zeram sem golpe por ChargeDecay s).
	if t - (st.ChargeAt[element :: string] or 0) > RX.ChargeDecay then st.Charges[element :: string] = 0 end
	st.ChargeAt[element :: string] = t
	local charges = (st.Charges[element :: string] or 0) + charge
	if charges < RX.Threshold then
		st.Charges[element :: string] = charges
		return mult
	end
	st.Charges[element :: string] = 0
	local duration = RX.Duration[state] or 5
	if state == "Burn" then
		st.BurnUntil, st.BurnNext, st.BurnDamage = t + duration, t + RX.Burn.Tick, RX.Burn.Fraction * refHp
	elseif state == "Wet" then
		st.WetUntil = t + duration
	elseif state == "Shock" then
		st.ShockUntil = t + duration
	elseif state == "Root" then
		applyStatus(b, { Root = duration }, power, nil)
	elseif state == "Poison" then
		applyStatus(b, { Poison = RX.PoisonStacks }, power, nil)
	elseif state == "Chill" then
		applyStatus(b, { Slow = duration }, power, nil)
	elseif state == "Crack" then
		applyStatus(b, { Vulnerable = duration }, power, nil)
	end
	showStatus(b)
	SyncService.fxAll("ElementState", { SpawnId = b.SpawnId, UserId = player.UserId, State = state, Element = element })
	return mult
end

local function releaseBeam(player: Player)
	local b = battles[player]
	if not b then return end
	local beam = b.Beam
	if not beam then
		if b.BeamCast and b.BeamCast > now() then b.BeamReleased = b.BeamCast end
		return
	end
	b.Beam = nil
	b.Casting = 0
	b.Cooldowns[beam.Slot] = now() + beam.Cooldown
	b.NextHit = math.min(b.NextHit, now() + Cfg.SkillRecover + Cfg.BasicPeriod)
	local spawn = SpawnService.get(b.SpawnId)
	if spawn then setStrike(player, spawn, b.NextHit, Cfg.BasicPeriod) end
	SyncService.fxAll("SkillInterrupted", { UserId = player.UserId, CreatureId = beam.CreatureId, SpawnId = b.SpawnId, Released = true })
	pushState(player)
end

-- Espinhos do selvagem (artimanha): definida depois de hurtActive.
local wildThorns: (player: Player, b: Battle, id: string, dealt: number) -> ()

local function perform(player: Player, b: Battle, id: string, rec: any, skill: any, slot: number, windup: number)
	local t = now()
	local castEnd = t + windup
	b.Casting = castEnd
	b.BeamCast = if skill.Kind == "Beam" then castEnd else nil
	b.BeamReleased = nil
	local hits = skill.Hits or 1
	local travel = skill.Travel or 0
	local interval = skill.Interval or 0
	local persist = Config.Skills.Persist[skill.Kind] == true
	-- Zona, invocação, chuva e cura no tempo seguem sozinhas: a criatura volta a bater logo.
	local channel = if persist and skill.Kind ~= "Projectile" then math.min(travel, 0.4) else travel + (hits - 1) * interval
	local resume = castEnd + channel + Cfg.SkillRecover
	b.NextHit = resume + Cfg.BasicPeriod
	local spawn = SpawnService.get(b.SpawnId)
	if spawn then
		setStrike(player, spawn, b.NextHit, Cfg.BasicPeriod)
	end
	local cast = {
		UserId = player.UserId,
		SpawnId = b.SpawnId,
		CreatureId = id,
		Species = rec.Species,
		Skill = skill.Id,
		Kind = skill.Kind,
		VfxAs = skill.VfxAs,
		Heavy = skill.Heavy == true,
		Slot = slot,
		Windup = windup,
	}
	SyncService.fxAll("SkillCast", table.clone(cast) :: any)
	local payload = cast :: any
	pushState(player)
	b.Trove:delay(windup, function()
		if battles[player] ~= b then
			return
		end
		if b.Casting == castEnd then
			b.Casting = 0
		end
		local current = DataService.get(player)
		local record = current and current.Creatures[id]
		if not b.Machine:is("Fighting") or TeamService.active(player) ~= id or not record or TeamService.hp(player, id) <= 0 then
			SyncService.fxAll("SkillFizzled", { UserId = player.UserId, CreatureId = id, SpawnId = b.SpawnId })
			pushState(player)
			return
		end
		-- Projéteis e raios partem da posição de combate, não do pivô de spawn do seguidor.
		if (skill.Kind=="Projectile" or skill.Kind=="Beam") and spawn and player.Character then
			local root = Guard.root(player)
			local spot = root and fighterSpot(player,b,id,root)
			if spot then
				local origin = spot + Vector3.yAxis*2
				local goal = spawn.Model:GetPivot().Position + Vector3.yAxis*spawn.Model:GetExtentsSize().Y*.5
				local wall = castWorld(player.Character,origin,goal-origin)
				if wall then
					payload.Surface, payload.Normal = wall.Position, wall.Normal
					payload.Hits, payload.Travel, payload.Interval = hits, travel, interval
					SyncService.fxAll("SkillLaunch",payload)
					if skill.Kind=="Beam" then
						b.Cooldowns[slot]=now()+skill.Cooldown/Formulas.spdMult(record)
						b.BeamReleased=nil
						b.NextHit=now()+Cfg.SkillRecover+Cfg.BasicPeriod
						setStrike(player, spawn, b.NextHit, Cfg.BasicPeriod)
					end
					pushState(player)
					return
				end
			end
		end
		-- Alvo marcado: este poder sai crítico e consome a marca.
		local marked = skill.Damage > 0 and now() < b.Status.MarkUntil
		local result = SkillService.cast({
			Player = player,
			CreatureId = id,
			Record = record,
			GrantShield = function(seconds)
				b.ShieldUntil = now() + seconds
			end,
			GrantTeam = function(effect, seconds)
				local t = now()
				b.Team[effect] = extend(b.Team[effect] or 0, t, seconds)
				if effect == "Inspire" then
					-- Inspirar já adianta a próxima troca (é ela que aproveita o efeito).
					b.NextSwap = math.min(b.NextSwap, t + math.max(0, b.NextSwap - t) * (1 - Classes.InspireSwap))
				end
			end,
			Rng = rng,
			ForceCrit = marked,
		}, skill)
		if result.Team then
			showTeam(b)
			payload.Team = result.Team
			SyncService.fxAll("TeamBuff", { UserId = player.UserId, CreatureId = id, SpawnId = b.SpawnId, Effects = result.Team })
		end
		if marked then
			b.Status.MarkUntil = 0
			showStatus(b)
			payload.MarkUsed = true
		end
		-- Energia Rúnica: poder Q/R/F conta UMA vez por uso (multi-acerto, zona e cura no tempo não somam).
		-- Cura, escudo ou efeito de equipe na soltura já contam; dano/status contam no 1º contato.
		local charged = slot < 1 or slot > Config.Skills.SlotCount
		local function chargeOnce()
			-- Só o Runan em campo carrega (zona que segue depois da troca não enche quem saiu).
			if not charged and TeamService.active(player) == id then
				charged = true
				charge(player, b, id, Cfg.Awakening.Skill)
			end
		end
		if result.Team or result.Healed > 0 or result.Shield then
			chargeOnce()
		end
		payload.Crit = result.Crit
		payload.Healed = math.floor(result.Healed + 0.5)
		payload.Shield = result.Shield
		payload.Hits, payload.Travel, payload.Interval = hits, travel, interval
		local beam: any = nil
		if skill.Kind == "Beam" then
			-- Raio canaliza enquanto o botão fica pressionado (soltar corta; ver releaseBeam).
			beam = { CreatureId = id, Slot = slot, Cooldown = skill.Cooldown / Formulas.spdMult(record), Released = b.BeamReleased == castEnd }
			b.BeamReleased = nil
			b.Beam = beam
			b.Casting = now() + travel + (hits - 1) * interval
		end
		SyncService.fxAll("SkillLaunch", payload)
		local elemMult, elemRel = versusWild(b, record)
		payload.Element = elemRel
		-- O elemento entra no poder: dano, veneno e detonar.
		-- Fortalecer (efeito de equipe) vale na hora da soltura.
		local boost = Magic.bonus(b,id) * (1 + teamValue(b, "Empower"))
		local power = Formulas.creaturePower(record) * boost * elemMult
		local effects = result.Damage > 0 or skill.TeamHeal or skill.Poison or skill.Slow or skill.Root or skill.Vulnerable or skill.Mark
			or skill.Weaken or skill.Stun or skill.Taunt
		if effects then
			-- Ramp: as parcelas crescem até a última valer (1 + Ramp) × a primeira; o total não muda.
			local weights, total = {}, 0
			for i = 1, hits do
				weights[i] = 1 + (skill.Ramp or 0) * (if hits > 1 then (i - 1) / (hits - 1) else 0)
				total += weights[i]
			end
			for i = 1, hits do
				local function contact()
					if battles[player] ~= b then return end
					if not b.Machine:is("Fighting") and skill.Kind ~= "Regen" then return end
					if not persist and TeamService.active(player) ~= id then return end
					if beam and b.Beam ~= beam then return end
					local event = table.clone(payload)
					event.Index = i
					event.Damage = 0
					local landed, healedAny = false, false
					if result.Damage > 0 and b.Machine:is("Fighting") then
						local amount = result.Damage * boost * elemMult * weights[i] / total * foeDealMult(b)
							* react(b, Formulas.elementOf(record), RX.Charge.Skill / hits, power)
						if skill.Detonate and b.Status.Poison > 0 then
							event.Detonated = b.Status.Poison
							amount += b.Status.Poison * skill.Detonate * power
							b.Status.Poison = 0
							showStatus(b)
						end
						local dealt, shown = hitWild(b, amount)
						rootLeech(b, id, record, dealt)
						wildThorns(player, b, id, dealt)
						if dealt > 0 then
							landed = true
							event.Damage = shown
							if skill.Drain and TeamService.active(player) == id and TeamService.hp(player, id) > 0 then
								local drained = TeamService.heal(player, id, dealt * skill.Drain / TeamService.maxHp(player, record))
								if drained >= 0.5 then
									event.Drained = math.floor(drained + 0.5)
									healedAny = true
								end
							end
						end
					end
					if b.Machine:is("Fighting") then
						local applied = applyStatus(b, skill, power, elemRel)
						if applied then
							event.Applied = applied
							landed = true
						end
					end
					if skill.TeamHeal then
						local healed = healTeam(player, skill.TeamHeal)
						if next(healed) ~= nil then
							event.TeamHealed = healed
							landed, healedAny = true, true
						end
					end
					if landed then
						SyncService.fxAll("SkillUsed", event)
						chargeOnce()
					end
					if beam and i == hits and b.Beam == beam then
						b.Beam = nil
					elseif beam and beam.Released and b.Beam == beam then
						-- Soltou durante a carga: o primeiro contato sai e o raio corta.
						releaseBeam(player)
					end
					if (healedAny or event.Applied) and battles[player] == b then
						pushState(player)
					end
				end
				local delayTime = travel + (i - 1) * interval
				if delayTime > 0 then b.Trove:delay(delayTime, contact) else contact() end
			end
		end
		if battles[player] == b then
			pushState(player)
		end
	end)
end

-- Troca em luta (manual ou depois de um desmaio): quem sai pula para a plateia; quem entra salta para
-- o campo e já solta o ataque de entrada da espécie (Config.Skills.entranceFor). O salto é a carga.
local function enter(player: Player, b: Battle, id: string, prevId: string?, auto: boolean)
	local data = DataService.get(player)
	local rec = data and data.Creatures[id]
	TeamService.setActive(player, id)
	b.Beam = nil
	cleanseFoe(b, prevId) -- a troca limpa o que a artimanha do selvagem pôs no Runan
	b.HitCount = 0 -- o estilo do básico (Config/CombatStyles) recomeça a sequência com quem entra
	if not rec then
		return
	end
	-- Inspirar (Suporte): quem entra já vem com as recargas pela metade; o efeito é consumido.
	if teamOn(b, "Inspire") then
		local t = now()
		local cut = Classes.Effects.Inspire.Value
		for slot, at in b.Cooldowns do
			if at > t then
				b.Cooldowns[slot] = t + (at - t) * (1 - cut)
			end
		end
		b.Team.Inspire = 0
		showTeam(b)
		SyncService.fxAll("Inspired", { UserId = player.UserId, CreatureId = id })
	end
	local skill = Config.Skills.entranceFor(rec.Species)
	local arrive = skill.Arrive or Cfg.EntranceLeap
	SyncService.fxAll("CreatureSwapped", {
		UserId = player.UserId, CreatureId = id, PrevId = prevId, SpawnId = b.SpawnId, Species = rec.Species,
		LandAt = toServerTime(now() + arrive), Leap = arrive, Entrance = skill.Id, Entry = skill.Entry or "Slam", Auto = auto,
	})
	if b.Machine:is("Fighting") then
		perform(player, b, id, rec, skill, 0, arrive)
	else
		pushState(player)
	end
end

-- Dano na criatura em campo; desmaio troca para a próxima; todos desmaiados = derrota.
local function hurtActive(player: Player, b: Battle, amount: number)
	local id = TeamService.active(player)
	if not id then
		return
	end
	-- DEF (Config/Attributes): divide o dano recebido.
	local data = DataService.get(player)
	local rec = data and data.Creatures[id]
	if rec then
		amount /= Formulas.defMult(rec)
	end
	-- Espinhos (efeito de equipe) devolve parte do dano ao selvagem. Fortificar e Enfraquecer já
	-- entraram no valor (incomingMult), antes do número mostrado.
	local reflect = amount * teamValue(b, "Thorns")
	if reflect > 0 and b.Machine:is("Fighting") then
		local dealt, shown = hitWild(b, reflect)
		if dealt > 0 then
			SyncService.fxAll("ThornsHit", { UserId = player.UserId, SpawnId = b.SpawnId, CreatureId = id, Damage = shown })
		end
	end
	-- Levar dano carrega a Energia Rúnica (Guardião na frente também enche), com teto por golpe.
	if rec then
		local A = Cfg.Awakening
		local percent = amount / math.max(1, TeamService.maxHp(player, rec)) * 100
		charge(player, b, id, math.min(A.HurtCap, percent * A.HurtPerPercent))
	end
	if TeamService.damage(player, id, amount) > 0 then
		return
	end
	b.Energy[id] = nil -- desmaiado perde a energia
	SyncService.fxAll("CreatureFainted", { UserId = player.UserId, CreatureId = id })
	local nextId = TeamService.firstAlive(player)
	if nextId then
		enter(player, b, nextId, id, true)
	else
		TeamService.setActive(player, nil)
	end
	if not nextId then
		local spawn = SpawnService.get(b.SpawnId)
		SyncService.notify(player, "n.teamFainted", { name = if spawn then spawn.Species else "?" }, "error")
		stop(player, "Lost", true)
	end
end

-- Espinhos do selvagem (artimanha do Guardião): parte do dano dos golpes do Runan volta para ele, um
-- instante depois (os espinhos voam de volta). O Pulso do Domador e o veneno não ativam.
function wildThorns(player: Player, b: Battle, id: string, dealt: number)
	if dealt <= 0 or not wildOn(b, "Thorns") then
		return
	end
	local amount = dealt * WT.Values.Thorns
	b.Trove:delay(0.18, function()
		if battles[player] ~= b or not b.Machine:is("Fighting") or TeamService.active(player) ~= id then
			return
		end
		local before = TeamService.hp(player, id)
		local data = DataService.get(player)
		local rec = data and data.Creatures[id]
		if before <= 0 or not rec then
			return
		end
		local shown = math.ceil(before) - math.ceil(math.max(0, before - amount / Formulas.defMult(rec)))
		SyncService.fxAll("WildThornsHit", { UserId = player.UserId, SpawnId = b.SpawnId, CreatureId = id, Damage = shown })
		hurtActive(player, b, amount)
		if battles[player] == b then
			pushState(player)
		end
	end)
end

-- Solta o poder que estava em aviso. Ele mira o Runan que estava em campo no começo do aviso: se o
-- jogador trocou, o golpe e o efeito no Runan erram ("escapou"); o escudo do Runan bloqueia os dois.
local function resolveTrick(player: Player, b: Battle, spawn: any, trick: { Skill: string, At: number, CreatureId: string })
	local def = WT.BySkill[trick.Skill]
	local skill = Config.Skills.ById[trick.Skill]
	if not def or not skill then
		return
	end
	local t = now()
	local id = trick.CreatureId
	local data = DataService.get(player)
	local rec = data and data.Creatures[id]
	local onTarget = rec ~= nil and TeamService.active(player) == id and TeamService.hp(player, id) > 0
	local blocked = onTarget and t < b.ShieldUntil
	local event: { [string]: any } = {
		SpawnId = b.SpawnId, UserId = player.UserId, CreatureId = id, Skill = trick.Skill,
		Kind = skill.Kind, Heavy = skill.Heavy == true,
	}
	if def.Self then
		b.Wild[def.Self] = extend(b.Wild[def.Self] or 0, t, WT.Duration)
		event.Self = def.Self
	end
	if def.Heal and def.Heal > 0 then
		b.HealLeft, b.HealNext, b.HealAmount = WT.HealTicks, t + 0.25, spawn.MaxHp * def.Heal / WT.HealTicks
		event.Heal = true
	end
	if def.Hit or def.Foe then
		if not onTarget then
			event.Saved = true -- trocou a tempo
		elseif blocked then
			event.Blocked = true -- escudo do Runan (Casca Grossa, Casulo...)
		end
	end
	local damage = 0
	if def.Hit and onTarget and not blocked and rec then
		local mult = fromWild(b, rec)
		local base = (Cfg.WildSlamDamage[speciesRarity(spawn)] or 20) * spawn.Power
		local mark = if foeOn(b, "Mark") then 1 + WT.Values.Mark else 1
		damage = base * def.Hit * mult * incomingMult(b) * foeHurtMult(b) * mark
		if mark > 1 then
			b.Foe.Mark = nil
			event.MarkUsed = true
		end
		local before = TeamService.hp(player, id)
		event.Damage = math.ceil(before) - math.ceil(math.max(0, before - damage / Formulas.defMult(rec)))
		local _, rel = fromWild(b, rec)
		event.Element = rel
	end
	if def.Foe and onTarget and not blocked then
		b.Foe[def.Foe] = extend(b.Foe[def.Foe] or 0, t, WT.FoeDuration)
		event.Foe = def.Foe
	elseif def.Foe then
		event.FoeMissed = def.Foe
	end
	showTricks(b)
	SyncService.fxAll("WildTrickUsed", event)
	if damage > 0 then
		-- Raio Drenante: o selvagem rouba parte do que causou.
		if def.Drain and def.Drain > 0 then
			local healed = math.min(spawn.MaxHp - spawn.Hp, damage * def.Drain)
			if healed > 0 then
				SpawnService.setHp(b.SpawnId, spawn.Hp + healed)
				SyncService.fxAll("WildHeal", { SpawnId = b.SpawnId, UserId = player.UserId, Amount = math.max(1, math.floor(healed + 0.5)) })
			end
		end
		hurtActive(player, b, damage)
	end
end

local function begin(player: Player, spawnId: string, root: BasePart, ambush: boolean?)
	local data = DataService.get(player)
	if not data or CaptureService.isCapturing(player) or TamerService.isDown(player) then
		return
	end
	local spawn = SpawnService.get(spawnId)
	if not spawn then
		return
	end
	if battles[player] then return end
	if spawn.State ~= "Available" then
		SyncService.notify(player, "n.battleBusy", nil, "error")
		return
	end
	local dist, extent = distanceTo(player, spawnId)
	if not dist or dist > Cfg.Spell.Range + extent or (spawn.Zone == "Crown" and dist > 38) then
		return
	end
	if not spawn.Dummy and not Formulas.isBiomeOpen(spawn.Biome) then
		SyncService.notify(player, "n.biomeSoon", nil, "error")
		return
	end
	local fighter = TeamService.fighter(player)
	if not fighter then
		SyncService.notify(player, if data.Starter ~= "Hatched" then "n.hatchFirst" elseif #data.Equipped == 0 then "n.noTeam" else "n.teamDown", nil, "error")
		return
	end
	if not SpawnService.reserve(spawnId, player) then
		SyncService.notify(player, "n.battleBusy", nil, "error")
		return
	end
	local from = SpawnService.position(spawnId) or spawn.Model:GetPivot().Position
	local flat = (root.Position - from) * Vector3.new(1, 0, 1)
	local run = if spawn.Zone == "Crown" or spawn.Dummy then 0 else math.max(0, flat.Magnitude - Cfg.ChargeStop - extent)
	local approach = math.min(run / Cfg.ChargeSpeed, 1.2)
	if run > 0.1 then
		local dir = flat.Unit
		local spot = from + dir * run
		local ground = SpawnService.groundAt(spot) or spot
		SpawnService.moveTo(spawnId, CFrame.lookAt(ground, ground + dir), approach)
		SyncService.fxAll("WildRush", { UserId = player.UserId, SpawnId = spawnId, Duration = approach })
	end
	local t = now() + approach
	local b: Battle = {
		Player = player,
		SpawnId = spawnId,
		Machine = nil :: any,
		Magic = Magic.session(player).Magic,
		Trove = Trove.new(),
		Deadline = t + (if spawn.Dummy then Config.Dummy.Timeout elseif spawn.Zone == "Crown" then Config.Runebark.Timeout else Cfg.BattleTimeout),
		StunUntil = 0,
		NextHit = t + Cfg.BasicPeriod,
		NextCounter = t + Cfg.CounterPeriod * 0.5,
		SlamCount = 0,
		HitCount = 0,
		Energy = {},
		NextSlam = t + Cfg.FirstStrike,
		Slam = nil,
		ShieldUntil = 0,
		DodgeUntil = 0,
		Casting = 0,
		Cooldowns = {},
		NextSwap = 0,
		LeashOut = 0,
		LeashRadius = 0,
		Status = newStatus(),
		Team = {},
		Beam = nil,
		-- Poderes do selvagem: o kit da espécie; Orvalho (começo seguro), chefe e boneco não usam.
		TrickKit = if spawn.Dummy or WT.OffZones[spawn.Zone or ""] then {} else WT.kitFor(Config.Skills.forSpecies(spawn.Species)),
		TrickCd = {},
		Trick = nil,
		NextTrick = t + rng:NextNumber(WT.FirstAt[1], WT.FirstAt[2]),
		Wild = {},
		Foe = {},
		HealLeft = 0,
		HealNext = 0,
		HealAmount = 0,
		FinishLeft = 0,
		FinishTotal = Cfg.FinishHits,
		SpellCharge = 0,
	}
	b.Machine = StateMachine.new("Battle", BATTLE_STATES :: any, "Fighting", b)
	battles[player] = b
	setStrike(player, spawn, b.NextHit, Cfg.BasicPeriod)
	TeamService.setActive(player, fighter)
	TeamService.setInBattle(player, true)
	player:SetAttribute("BattleTarget", spawnId)
	SyncService.fxAll("BattleStarted", { UserId = player.UserId, SpawnId = spawnId, CreatureId = fighter, Ambush = ambush == true })
	Events.BattleStarted:Fire(player, spawnId, fighter)
	pushState(player)
end

-- Comando CastSkill.
local function useSkill(player: Player, rawSlot: unknown)
	if rawSlot == "Release" then
		releaseBeam(player)
		return
	end
	local awaken = Config.Skills.AwakeningSlot
	local slot = if rawSlot == 1 or rawSlot == 2 or rawSlot == 3 or rawSlot == awaken then rawSlot :: number else nil
	local b = battles[player]
	local data = DataService.get(player)
	local id = TeamService.active(player)
	if not slot or not b or not data or not id or not b.Machine:is("Fighting") then
		return
	end
	local rec = data.Creatures[id]
	if not rec or TeamService.hp(player, id) <= 0 then
		return
	end
	local t = now()
	-- Despertar Rúnico (A3): sem recarga; sai com a Energia Rúnica cheia e zera a energia.
	if slot == awaken then
		local skill = Config.Skills.awakeningFor(rec.Species)
		if not skill or t < b.Casting or (b.Energy[id] or 0) < Cfg.Awakening.Max then
			return
		end
		b.Energy[id] = 0
		local windup = (Cfg.SkillWindup[skill.Kind] or 0.6) + Cfg.HeavySkillExtra
		perform(player, b, id, rec, skill, slot, windup)
		return
	end
	if t < (b.Cooldowns[slot] or 0) or t < b.Casting then
		return
	end
	local skill = SkillService.skillFor(rec.Species, slot)
	if not skill then
		return
	end
	local windup = (Cfg.SkillWindup[skill.Kind] or 0.6) + (if skill.Heavy then Cfg.HeavySkillExtra else 0)
	-- Raio: a recarga conta do fim da canalização (soltar antes adianta; ver releaseBeam).
	local channelTime = if skill.Kind == "Beam" then windup + (skill.Travel or 0) + ((skill.Hits or 1) - 1) * (skill.Interval or 0) else 0
	b.Cooldowns[slot] = t + channelTime + skill.Cooldown / Formulas.spdMult(rec) -- SPD encurta a recarga
	perform(player, b, id, rec, skill, slot, windup)
end

-- A finalização usa a mesma reserva e a mesma recompensa de derrota.
local function defeat(player: Player, b: Battle)
	local spawnId = b.SpawnId
	local data = DataService.get(player)
	local spawn = SpawnService.get(spawnId)
	if not data or not spawn or spawn.ReservedBy ~= player or battles[player] ~= b or not isStunned(b) then return end
	local reward = math.round(Formulas.defeatReward(spawn.Species, spawn.Variant, spawn.Biome) * spawn.Reward * (1 + TalentService.bonus(player, "Gold")))
	local position = SpawnService.markCaptured(spawnId, "Defeated")
	if not position then return end
	stop(player, "Silent", false)
	SyncService.fxAll("Defeated", {
		UserId = player.UserId, SpawnId = spawnId, Position = position,
		Amount = reward, Species = spawn.Species, Rarity = spawn.Rarity,
	})
	EconomyService.addGold(player, reward)
	if spawn.Zone == "Crown" and EconomyService.grantFood(player, Config.Runebark.Fruit, 1) > 0 then
		SyncService.notify(player, "boss.drop", nil, "success")
	end
	data.Stats.Defeats += 1
	local xp = Config.Levels.xpReward(spawn.Rarity, spawn.Level)
	TeamService.grantXp(player, xp)
	TalentService.grantXp(player, xp * Config.Levels.Tamer.XpShare)
	SyncService.push(player)
	Events.CreatureDefeated:Fire(player, spawn.Species, spawn.Rarity, reward)
	if not spawn.Dummy then
		SpellBookService.rollShard(player, Formulas.elementOf({ Species = spawn.Species, Element = spawn.Variant }), spawn.Zone == "Crown", position, spawn.Rarity)
		require(script.Parent.LabService).onVictory(player, spawn.Rarity, spawn.Zone == "Crown")
		require(script.Parent.EggService).onVictory(player, spawn.Species, spawn.Variant, spawn.Rarity, spawn.Zone == "Crown", position)
	end
	-- Eco Vital: quando a essência termina de entrar no Domador (~2 s, Lib/EssenceFx), cura o time.
	local echo = TalentService.bonus(player, "EssenceHeal")
	if echo > 0 then
		task.delay(2, function()
			local d = DataService.get(player)
			if not d or not player.Parent then return end
			local healed = {}
			for _, id in d.Equipped do
				if TeamService.hp(player, id) > 0 then
					local n = TeamService.heal(player, id, echo)
					if n >= 1 then healed[id] = math.floor(n + 0.5) end
				end
			end
			if next(healed) then
				SyncService.fxAll("EssenceHeal", { UserId = player.UserId, Healed = healed })
				pushState(player)
			end
		end)
	end
end

-- Vida de referência do Pulso no boneco de treino (Config.Dummy.SpellHp; 0 = um Comum da Floresta).
function dummySpellHp(): number
	if Config.Dummy.SpellHp > 0 then
		return Config.Dummy.SpellHp
	end
	for _, sp in Config.Species.List do
		if sp.Rarity == "Common" then
			return Formulas.wildMaxHp(sp.Id, "Normal", "Forest")
		end
	end
	return 100
end

local function castSpell(player: Player, rawDir: unknown)
	if rawDir == "Cancel" then channels[player] = nil return end
	local root = Guard.root(player)
	local character = player.Character
	if not root or not character or not DataService.get(player) or CaptureService.isCapturing(player)
		or TamerService.isDown(player) or player:GetAttribute("Cinema") or player:GetAttribute("PortalTravel") then return end
	local t, S = now(), Cfg.Spell
	if t < (cooldown[player] or 0) then return end
	local b = battles[player]
	local magic = Magic.session(player).Magic
	if magic.Stream or t < (magic.Lock or 0) then return end
	local finishing = b ~= nil and isStunned(b)
	if finishing then return end -- atordoado: só a tecla F executa (Remote "Execute")
	local book = DataService.get(player).Grimoire
	if not finishing and not table.find(book.Slots,"Pulse") then return end
	if rawDir == "Begin" or rawDir == "Finish" then
		if finishing ~= (rawDir == "Finish") then return end
		channels[player] = { Start = t, Battle = b, Stunned = finishing }
		return
	end
	local channel = channels[player]
	channels[player] = nil
	if not channel or channel.Battle ~= b or channel.Stunned ~= finishing or typeof(rawDir) ~= "Vector3" then return end
	local held = t - channel.Start
	if held < S.ChargeTime - S.ChargeGrace or held > S.MaxHold + S.ChargeGrace then return end
	local mag = rawDir.Magnitude
	if mag ~= mag or mag < 0.5 or mag > 2 then return end
	local dir = rawDir.Unit
	local origin = root.Position + Vector3.yAxis * 1.5
	local target = b and SpawnService.get(b.SpawnId)
	if b and (not target or target.ReservedBy ~= player) then return end
	local model, travel, normal = freeAim(character, origin, dir, target and target.Model)
	local targetId: string? = if model then (if b then b.SpawnId else model:GetAttribute("SpawnId")) else nil
	if targetId == "Dummy" then
		local mine = SpawnService.dummyFor(player)
		targetId = if mine then mine.Id else nil
	end
	local flight = math.max(S.MinFlight, travel / S.Speed)
	local charged = b ~= nil and not finishing and b.SpellCharge >= S.ChargeHits
	if b and (charged or not targetId) then b.SpellCharge = 0 end
	cooldown[player] = t + S.Cooldown
	SyncService.fxAll("SpellCast", {
		UserId = player.UserId, SpawnId = targetId, Origin = origin, Dir = dir,
		Distance = travel, Normal = normal, Charged = charged, Hit = targetId ~= nil, Flight = flight, Finishing = finishing,
	})
	pushState(player)
	local id = targetId
	if not id then return end
	local function contact()
		if not player.Parent or player.Character ~= character or battles[player] ~= b
			or CaptureService.isCapturing(player) or TamerService.isDown(player) or player:GetAttribute("PortalTravel") then return end
		local currentRoot = Guard.root(player)
		local spawn = SpawnService.get(id)
		if not currentRoot or not spawn then return end
		if not b then
			if spawn.State ~= "Available" then return end
			begin(player, id, currentRoot)
		end
		local fight = battles[player]
		if not fight or fight.SpawnId ~= id or spawn.ReservedBy ~= player or finishing ~= isStunned(fight) then return end
		local shown: number
		if finishing then
			if now() >= fight.StunUntil then return end
			fight.FinishLeft = math.max(0, fight.FinishLeft - 1)
			local hp = spawn.MaxHp * Cfg.stunThreshold(spawn.Rarity) * fight.FinishLeft / fight.FinishTotal
			shown = math.ceil(spawn.Hp) - math.ceil(hp)
			SpawnService.setHp(id, hp)
		else
			-- Dano fixo (Config.Combat.Spell.Damage) × estrelas do Pulso × maestria × talentos; o chefe tem
			-- o seu (Config.Runebark.SpellDamage).
			local amount = (if spawn.Zone == "Crown" then Config.Runebark.SpellDamage else S.Damage) * (if charged then S.ChargedMultiplier * (1 + TalentService.bonus(player, "SparkCharged")) else 1)
				* (1 + TalentService.bonus(player, "SpellDamage")) * Config.Spells.power(SpellBookService.level(player, "Pulse"), "Pulse")
				* SpellBookService.starMult(player, "Pulse")
			-- Passiva Combustão (caminho Ígneo): alvo Queimando (reação ou queima do Cometa) leva mais.
			local burning = fight.Status.BurnUntil > now() or (fight.Magic ~= nil and fight.Magic.Burn ~= nil)
			if burning and TalentService.has(player, "Combustion") then
				amount *= 1 + Config.Talents.Passives.Combustion.Bonus
			end
			local dealt, loss = hitWild(fight, amount)
			-- Passiva Pulso Arcano: o tiro carregado põe cargas Arcanas (eletriza; combina com a Faísca).
			if dealt > 0 and charged and TalentService.has(player, "ArcanePulse") then
				react(fight, "Arcane", Config.Talents.Passives.ArcanePulse.Charges, amount)
			end
			if dealt > 0 then
				SpellBookService.addXp(player, "Pulse", Config.Spells.Mastery.PulseRate)
			end
			if dealt <= 0 then return end
			shown = loss
			if not charged and not isStunned(fight) then
				fight.SpellCharge = math.min(S.ChargeHits, fight.SpellCharge + 1)
			end
		end
		SyncService.fxAll("SpellConfirmed", {
			UserId = player.UserId, SpawnId = id, Charged = charged, Damage = shown, Finishing = finishing,
		})
		if finishing and fight.FinishLeft == 0 then
			defeat(player, fight)
		else
			pushState(player)
		end
	end
	if b then b.Trove:delay(flight, contact) else task.delay(flight, contact) end
end
-- Comando SwitchCreature (também escolhe o líder fora de luta).
local function swap(player: Player, rawIndex: unknown)
	local index = if type(rawIndex) == "number" and rawIndex == rawIndex then math.floor(rawIndex) else nil
	local b = battles[player]
	local data = DataService.get(player)
	if not index or not data then
		return
	end
	local id = data.Equipped[index]
	if not id or id == TeamService.active(player) or TeamService.hp(player, id) <= 0 then
		return
	end
	if b then
		if now() < b.NextSwap or (b.Slam and now() >= b.Slam.At) then
			return
		end
		b.NextSwap = now() + Cfg.SwapCooldown
		enter(player, b, id, TeamService.active(player), false)
		return
	end
	TeamService.setActive(player, id)
	SyncService.fxAll("CreatureSwapped", { UserId = player.UserId, CreatureId = id })
	pushState(player)
end

local function tame(player: Player, spawnId: string)
	local b = battles[player]
	if not b or b.SpawnId ~= spawnId or not isStunned(b) then
		return
	end
	local spawn = SpawnService.get(spawnId)
	if spawn and spawn.Zone == "Crown" then
		local data = DataService.get(player)
		if not data or (data.Food[Config.Runebark.Fruit] or 0) < 1 then
			SyncService.notify(player, "boss.need", nil, "error")
			return
		end
	end
	-- A luta acaba sem liberar: a sessão de domesticação assume a reserva.
	stop(player, "Silent", false)
	SpawnService.setStunned(spawnId, nil)
	if not CaptureService.choose(player, spawnId) then
		SpawnService.release(spawnId)
	end
end

local function tickBattle(player: Player, b: Battle)
	local spawn = SpawnService.get(b.SpawnId)
	local data = DataService.get(player)
	if not spawn or not data or spawn.ReservedBy ~= player then
		stop(player, "Lost", false)
		return
	end
	if TamerService.isDown(player) then
		stop(player, "TamerDown", true)
		return
	end
	local dist, extent = distanceTo(player, b.SpawnId)
	local radius = extent + (if spawn.Zone == "Crown" then Config.Runebark.Leash else Cfg.LeashDistance)
	if b.LeashRadius ~= radius then
		b.LeashRadius = radius
		pushState(player)
	end
	if not dist then
		stop(player, "Leash", true)
		return
	end
	if dist > radius then
		-- Fora do raio: conta LeashGrace s (a HUD mostra a contagem) antes de encerrar.
		if b.LeashOut == 0 then
			b.LeashOut = now()
			pushState(player)
		elseif now() - b.LeashOut >= Cfg.LeashGrace then
			stop(player, "Leash", true)
			return
		end
	elseif b.LeashOut > 0 then
		b.LeashOut = 0
		pushState(player)
	end
	local t = now()
	if isStunned(b) then
		if t >= b.StunUntil then
			b.Machine:transition("Fighting")
			pushState(player)
		end
		return
	end
	if t >= b.Deadline and spawn.Dummy then
		b.Deadline = t + Config.Dummy.Timeout
	elseif t >= b.Deadline then
		SyncService.fxAll("CreatureEscaped", { SpawnId = b.SpawnId })
		SyncService.notify(player, "n.fled", { name = spawn.Species }, "error")
		stop(player, "Fled", true)
		return
	end
	local id = TeamService.active(player)
	local rec = id and data.Creatures[id]
	if not id or not rec or not table.find(data.Equipped, id) or TeamService.hp(player, id) <= 0 then
		local nextId = TeamService.firstAlive(player)
		TeamService.setActive(player, nextId)
		if not nextId then
			stop(player, "Lost", true)
		end
		return
	end

	local caster = Guard.root(player)
	if caster and b.Machine:is("Fighting") then
		Magic.tick(b,spawn,caster,t)
		if isStunned(b) then return end
	end

	-- Status no selvagem: veneno pulsa; os outros só expiram.
	local st = b.Status
	if st.Poison > 0 and t >= st.PoisonUntil then
		st.Poison = 0
		showStatus(b)
	elseif st.Poison > 0 and t >= st.PoisonNext then
		st.PoisonNext += ST.PoisonTick
		local dealt, shown = hitWild(b, st.PoisonPower * ST.PoisonPerStack * st.Poison)
		if dealt > 0 then
			SyncService.fxAll("StatusTick", { SpawnId = b.SpawnId, UserId = player.UserId, Kind = "Poison", Damage = shown, Stacks = st.Poison, Element = st.PoisonRel })
		end
		if isStunned(b) then
			return
		end
	end
	if st.BurnUntil > 0 and t >= st.BurnUntil then
		st.BurnUntil = 0
		showStatus(b)
	elseif st.BurnUntil > 0 and t >= st.BurnNext then
		st.BurnNext += RX.Burn.Tick
		local dealt, shown = hitWild(b, st.BurnDamage)
		if dealt > 0 then
			SyncService.fxAll("StatusTick", { SpawnId = b.SpawnId, UserId = player.UserId, Kind = "Burn", Damage = shown })
		end
		if isStunned(b) then
			return
		end
	end
	-- Cura da artimanha (Broto Curativo, Acorde): pulsos de 1 s.
	if b.HealLeft > 0 and t >= b.HealNext then
		b.HealLeft -= 1
		b.HealNext += 1
		local before = spawn.Hp
		SpawnService.setHp(b.SpawnId, math.min(spawn.MaxHp, before + b.HealAmount))
		local shown = math.ceil(spawn.Hp) - math.ceil(before)
		if shown > 0 then
			SyncService.fxAll("WildHeal", { SpawnId = b.SpawnId, UserId = player.UserId, Amount = shown })
		end
	end
	local trickExpired = false
	for _, list in { b.Wild, b.Foe } do
		for effect, at in list do
			if at > 0 and t >= at then
				list[effect] = nil
				trickExpired = true
			end
		end
	end
	if trickExpired then
		showTricks(b)
	end
	local expired = false
	for _, field in { "SlowUntil", "RootUntil", "VulnUntil", "MarkUntil", "WetUntil", "ShockUntil", "FrozenUntil", "WeakenUntil", "StunUntil", "TauntUntil" } do
		local at = (st :: any)[field]
		if at > 0 and t >= at then
			(st :: any)[field] = 0
			expired = true
		end
	end
	if expired then
		showStatus(b)
	end
	local teamExpired = false
	for effect, at in b.Team do
		if at > 0 and t >= at then
			b.Team[effect] = 0
			teamExpired = true
		end
	end
	if teamExpired then
		showTeam(b)
	end
	local slowed = t < st.SlowUntil
	local rooted = t < st.RootUntil or t < st.FrozenUntil or t < st.StunUntil
	local taunted = t < st.TauntUntil

	-- Os botes seguem o relógio da luta. O dano médio por segundo continua sendo o poder da criatura.
	local changed = false
	if t >= b.NextHit and foeOn(b, "Root") then
		-- Preso pela artimanha (Prisão): o básico para até soltar; os poderes continuam.
		b.NextHit = b.Foe.Root
		setStrike(player, spawn, b.NextHit, Cfg.BasicPeriod)
	elseif t >= b.NextHit then
		local boost, speed = Magic.bonus(b,id)
		boost *= 1 + teamValue(b, "Empower") -- Fortalecer
		-- SPD (Config/Attributes) e Acelerar (efeito de equipe) encurtam o intervalo do básico.
		-- Ritmo do estilo (Config/CombatStyles): intervalo e dano de cada golpe × rhythm, DPS igual.
		local rhythm = Config.CombatStyles.rhythm(rec.Species)
		local kind = Config.CombatStyles.kindAt(rec.Species, rec.Stage, b.HitCount + 1)
		b.HitCount += 1
		local period = Cfg.BasicPeriod * rhythm / (speed * Formulas.spdMult(rec) * (1 + teamValue(b, "Haste")))
		b.NextHit += period
		setStrike(player, spawn, b.NextHit, period, 2)
		local crit = rng:NextNumber() < Cfg.CritChance
		local elemMult, elemRel = versusWild(b, rec)
		local rxMult = react(b, Formulas.elementOf(rec), RX.Charge.Basic * rhythm, Formulas.creaturePower(rec) * boost * elemMult)
		local dealt, shown = hitWild(b, Formulas.creaturePower(rec) * boost * elemMult * rxMult * Cfg.BasicPeriod * rhythm * (if crit then Cfg.CritMultiplier else 1) * foeDealMult(b))
		rootLeech(b, id, rec, dealt)
		wildThorns(player, b, id, dealt)
		if dealt > 0 then
			SyncService.fxAll("BattleHit", { SpawnId = b.SpawnId, CreatureId = id, UserId = player.UserId,
				Damage = shown, Crit = crit, Element = elemRel, Kind = kind })
			charge(player, b, id, Cfg.Awakening.Basic * rhythm)
		end
		if isStunned(b) then
			return
		end
	end
	-- O boneco não revida nem dá golpe avisado.
	if spawn.Dummy then
		return
	end
	local boss = spawn.Zone == "Crown"
	local enraged = boss and spawn.Hp <= spawn.MaxHp * Config.Runebark.Phase
	local slamBase = if boss then 70 else (Cfg.WildSlamDamage[speciesRarity(spawn)] or 20) * spawn.Power
	-- O selvagem mira a criatura que estava em campo ao iniciar o bote.
	-- Uma troca, atordoamento ou fim da luta cancela aquele contato.
	if not boss and not rooted and not b.Trick and t >= b.NextCounter - Cfg.CounterWindup and not b.Slam and t + Cfg.CounterWindup < b.NextSlam then
		b.NextCounter = t + Cfg.CounterWindup + Cfg.CounterPeriod * (if slowed then 1 + ST.SlowFactor else 1) * wildPace(b)
		local event = { UserId = player.UserId, SpawnId = b.SpawnId, CreatureId = id }
		SyncService.fxAll("CounterStart", event)
		b.Trove:delay(Cfg.CounterWindup, function()
			if battles[player] ~= b or not b.Machine:is("Fighting") or TeamService.active(player) ~= id then return end
			local before = TeamService.hp(player, id)
			local elemMult, elemRel = fromWild(b, rec)
			local amount = math.min(before, slamBase * elemMult * Cfg.WildChipFraction * Cfg.CounterPeriod * incomingMult(b) * foeHurtMult(b))
			if amount <= 0 then return end
			SyncService.fxAll("CounterHit", {
				UserId = player.UserId, SpawnId = b.SpawnId, CreatureId = id, Element = elemRel,
				Damage = math.ceil(before) - math.ceil(before - amount),
			})
			hurtActive(player, b, amount)
			if battles[player] == b then pushState(player) end
		end)
	end

	-- Artimanha (Config/WildTricks): aviso com o ícone do poder, depois o efeito. Nunca junto com o golpe
	-- avisado: ela empurra o próximo golpe para depois dela.
	local trick = b.Trick
	if trick and t >= trick.At then
		b.Trick = nil
		resolveTrick(player, b, spawn, trick)
		if battles[player] ~= b or isStunned(b) then
			return
		end
		changed = true
	elseif not trick and #b.TrickKit > 0 and not b.Slam and not rooted and t >= b.NextTrick then
		-- Sorteia entre os poderes do kit que já recarregaram.
		local ready = {}
		for _, sid in b.TrickKit do
			if t >= (b.TrickCd[sid] or 0) then
				table.insert(ready, sid)
			end
		end
		if #ready == 0 then
			b.NextTrick = t + 1
		else
			local sid = ready[rng:NextInteger(1, #ready)]
			local skill = Config.Skills.ById[sid]
			local heavy = skill.Heavy == true
			local windup = if heavy then WT.HeavyWindup else WT.Windup
			local pace = if slowed then 1 + ST.SlowFactor else 1
			b.TrickCd[sid] = t + windup + skill.Cooldown * WT.CooldownMult
			b.Trick = { Skill = sid, At = t + windup, CreatureId = id }
			b.NextTrick = t + windup + rng:NextNumber(WT.Gap[1], WT.Gap[2]) * pace
			b.NextSlam = math.max(b.NextSlam, t + windup + WT.SlamGap)
			b.NextCounter = math.max(b.NextCounter, t + windup + 0.3)
			SyncService.fxAll("WildTrick", {
				SpawnId = b.SpawnId, UserId = player.UserId, CreatureId = id, Skill = sid, Heavy = heavy,
				Delay = windup, Impact = toServerTime(t + windup),
			})
		end
	end

	-- Golpe avisado: marca onde o jogador está; impacta depois do aviso.
	local slam = b.Slam
	if slam and t >= slam.At then
		b.Slam = nil
		changed = true
		local root = Guard.root(player)
		if not root then
			stop(player, "Lost", true)
			return
		end
		local delta = (root.Position - slam.Position) * Vector3.new(1, 0, 1)
		local inside = delta.Magnitude <= slam.Radius
		if slam.Branches then
			for _,pos in slam.Branches do
				if ((root.Position-pos)*Vector3.new(1,0,1)).Magnitude <= slam.Radius then inside = true end
			end
		end
		-- Mirando a criatura: ela leva o golpe (a não ser que tenha saído de campo na troca). O Domador só
		-- apanha se estiver dentro do círculo. Mirando o Domador: os dois apanham se ele não sair.
		local petTarget = if slam.OnCreature then slam.CreatureId == id else inside
		local blocked = (inside or petTarget) and slam.At <= b.ShieldUntil
		local dodged = inside and not blocked and slam.At <= b.DodgeUntil
			and b.DodgeUntil - Config.Movement.Dodge.IFrames <= slam.At
		if dodged then
			b.SpellCharge = Cfg.Spell.ChargeHits
		end
		local tamerHit = inside and not blocked and not dodged
		local petHit = not blocked and (if slam.OnCreature then petTarget else tamerHit)
		-- Raio em canalização: o golpe na criatura corta o resto.
		if petHit and b.Beam and b.Beam.CreatureId == id then
			b.Beam = nil
			b.Casting = 0
			SyncService.fxAll("SkillInterrupted", { UserId = player.UserId, CreatureId = id, SpawnId = b.SpawnId })
		end
		local hit = tamerHit or petHit
		local slamMult, slamRel = fromWild(b, rec)
		-- Marcado (poder do selvagem): golpe no Runan marcado pesa mais; a marca se gasta.
		local markMult = if slam.Marked and slam.OnCreature then 1 + WT.Values.Mark else 1
		if slam.Marked and b.Foe.Mark then
			b.Foe.Mark = nil
			showTricks(b)
		end
		local damage = (if slam.Heavy then slamBase * 1.25 else slamBase) * (if slam.OnCreature then Cfg.SlamOnCreatureMultiplier else 1) * slamMult
			* incomingMult(b) * foeHurtMult(b) * markMult
		-- MVP: o golpe em área atinge "a criatura ativa e/ou o Domador".
		local tamerDamage = 0
		if tamerHit then
			local Tamer = Config.Tamer
			local power = if boss then .62 else spawn.Power
			tamerDamage = math.round((Tamer.SlamDamage[speciesRarity(spawn)] or 14) * power * (if slam.Heavy then Tamer.HeavyMultiplier else 1)
				* incomingMult(b)) -- Fortificar protege o Domador também
		end
		local petHp = TeamService.hp(player, id)
		local tamerHp = TamerService.hp(player)
		SyncService.fxAll("WildImpact", {
			SpawnId = b.SpawnId, UserId = player.UserId, Position = slam.Position, Radius = slam.Radius,
			Move = slam.Move, Branches = slam.Branches, Heavy = slam.Heavy, Marked = slam.Marked,
			Hit = hit, PetHit = petHit, TamerHit = tamerHit, OnCreature = slam.OnCreature,
			Saved = slam.OnCreature and slam.CreatureId ~= id,
			Blocked = blocked, Dodged = dodged, CreatureId = id, Element = if petHit then slamRel else nil,
			Damage = if petHit and tamerDamage < tamerHp then math.ceil(petHp) - math.ceil(math.max(0, petHp - damage)) else 0,
			TamerDamage = math.min(math.ceil(tamerHp), tamerDamage),
		})
		if tamerHit and TamerService.damage(player, tamerDamage, slam.Position) <= 0 then
			stop(player, "TamerDown", true)
			return
		end
		if petHit then
			hurtActive(player, b, damage)
		end
	elseif not slam and t >= b.NextSlam then
		local root = Guard.root(player)
		if root then
			b.SlamCount += 1
			local heavy = b.SlamCount % 2 == 0
			local windup = if heavy then Cfg.HeavyWindup else Cfg.SlamWindup
			local radius = if heavy then Cfg.HeavyRadius else Cfg.SlamRadius
			-- Na maioria das vezes o selvagem mira a criatura em campo; às vezes, o Domador.
			local move: string? = nil
			if boss then
				move, radius, windup = Config.Runebark.pattern(b.SlamCount, enraged)
				heavy = move == "Quake"
			end
			-- Lento: o aviso dura mais e o próximo golpe demora.
			if slowed then
				windup *= 1 + ST.SlowWindup
			end
			-- Provocado (Guardião): mira sempre o Runan em campo, nunca o Domador. A Marca do selvagem não
			-- muda o alvo: só pesa se o golpe for no Runan.
			local marked = foeOn(b, "Mark")
			local spot = if move == "Crush" or taunted or (not boss and rng:NextNumber() >= Cfg.SlamOnTamerChance)
				then fighterSpot(player, b, id, root) else nil
			local onCreature = spot ~= nil
			local aim = spot or root.Position
			local ground = SpawnService.groundAt(aim) or aim - Vector3.yAxis * 3
			local branches: {Vector3}? = nil
			if boss then
				local origin = spawn.Home.Position
				ground = if heavy then origin else Vector3.new(aim.X,origin.Y,aim.Z)
				if move == "Thorns" and enraged then
					local v = ground - origin
					local side = if v.Magnitude > .1 then v.Unit:Cross(Vector3.yAxis) else Vector3.xAxis
					branches = {ground+side*13,ground-side*13}
				end
			end
			b.NextSlam = t + (if boss then (if enraged then 3 else 3.9) else Cfg.SlamInterval) * (if slowed then 1 + ST.SlowFactor else 1) * wildPace(b)
			if not boss and player.Character then
				local from = spawn.Model:GetPivot().Position + Vector3.yAxis * spawn.Model:GetExtentsSize().Y*.8
				local wall = castWorld(player.Character,from,ground+Vector3.yAxis*.5-from)
				if wall then
					-- A bola se desfaz no obstáculo. Não marcar área de dano nem prender a criatura.
					local flight = math.min(.45,windup)
					b.Trove:delay(windup-flight,function()
						if battles[player]~=b or not b.Machine:is("Fighting") or now()<b.Status.RootUntil then return end
						SyncService.fxAll("WildBlocked",{SpawnId=b.SpawnId, Origin=from, Position=wall.Position,
							Normal=wall.Normal, Flight=flight, Heavy=heavy})
					end)
					if changed then pushState(player) end
					return
				end
			end
			b.Slam = { Windup = windup, Move = move, Branches = branches, Position = ground, At = t + windup, Radius = radius, Heavy = heavy, OnCreature = onCreature, CreatureId = id, Marked = marked and onCreature }
			changed = true
			SyncService.fxAll("WildCharge", {
				SpawnId = b.SpawnId, UserId = player.UserId, Position = ground, OnCreature = onCreature, CreatureId = id,
				Move = move, Branches = branches, Radius = radius, Delay = windup, Impact = toServerTime(t + windup), Heavy = heavy,
				Marked = marked and onCreature,
			})
		end
	end
	if changed and battles[player] == b then
		pushState(player)
	end
end

-- Compatibilidade: outros serviços chamam por aqui.
-- Encerra a luta do jogador, se houver (DevReset). O selvagem volta ao mundo.
function CombatService.stopFor(player: Player, reason: string)
	stop(player, reason, true)
end

function CombatService.ensureStarter(player: Player)
	TeamService.ensureStarter(player)
end

function CombatService.refresh(player: Player)
	TeamService.refresh(player)
end

-- Esquiva: o cliente já se moveu; aqui só valida o cooldown e abre a invencibilidade curta.
-- Tolerância de 15% no cooldown para a latência não engolir esquivas legítimas.
local lastDodge: { [Player]: number } = {}
local function dodge(player: Player)
	local Dodge = Config.Movement.Dodge
	local t = now()
	local b = battles[player]
	local cooldown = (if b then Dodge.CooldownCombat else Dodge.CooldownExplore) * (1 - TalentService.bonus(player, "DodgeRecovery"))
	if t - (lastDodge[player] or -math.huge) < cooldown * 0.85 then
		return
	end
	lastDodge[player] = t
	Magic.interrupt(b or Magic.session(player))
	if b then
		b.DodgeUntil = t + Dodge.IFrames
	end
end

function CombatService.isBattling(player: Player): boolean
	return battles[player] ~= nil
end

-- Pode ser atacado por um selvagem agressivo agora? (sem avisos: a IA consulta isto sem parar)
function CombatService.canEngage(player: Player): boolean
	return DataService.get(player) ~= nil and battles[player] == nil and not CaptureService.isCapturing(player)
		and not TamerService.isDown(player) and not player:GetAttribute("Cinema") and not player:GetAttribute("PortalTravel")
		and TeamService.fighter(player) ~= nil and Guard.root(player) ~= nil
end

-- Selvagem agressivo abre a luta (emboscada). Mesmas regras e reserva do ataque do Domador.
function CombatService.engage(player: Player, spawnId: string): boolean
	local root = Guard.root(player)
	if not root or not CombatService.canEngage(player) then
		return false
	end
	begin(player, spawnId, root, true)
	return battles[player] ~= nil
end

function CombatService.Start()
	Magic.start(battles,channels,hitWild,wildElement,dummySpellHp,pushState,begin,CaptureService.isCapturing,react)
	SpawnService.TameRequested:Connect(tame)
	Remote.on("BattleSkill", { capacity = 6, refill = 4 }, useSkill)
	Remote.on("BattleSwap", { capacity = 4, refill = 2 }, swap)
	Remote.on("BattleSpell", { capacity = 8, refill = 5 }, castSpell)
	-- Execução direta (decisão do dono, 20/12/2026): atordoado + F = vira Essência na hora.
	Remote.on("Execute", { capacity = 3, refill = 1 }, function(player)
		local b = battles[player]
		if not b or not isStunned(b) or now() >= b.StunUntil then return end
		if CaptureService.isCapturing(player) or TamerService.isDown(player) or player:GetAttribute("Cinema") then return end
		local spawn = SpawnService.get(b.SpawnId)
		if not spawn or spawn.ReservedBy ~= player then return end
		defeat(player, b)
	end)
	Remote.on("Dodge", { capacity = 3, refill = 2 }, dodge)
	-- Boneco de treino: escolher o elemento do meu boneco e encerrar a luta com ele.
	Remote.on("DummyElement", { capacity = 6, refill = 3 }, function(player, raw)
		if raw == "None" then
			player:SetAttribute("DummyElement", nil)
		elseif typeof(raw) == "string" and table.find(Config.Dummy.Elements, raw) then
			player:SetAttribute("DummyElement", raw)
		end
	end)
	Remote.on("DummyStop", { capacity = 3, refill = 1 }, function(player)
		local b = battles[player]
		if b and SpawnService.isDummy(b.SpawnId) then
			stop(player, "Stopped", true)
		end
	end)
	TeamService.Changed:Connect(pushState)
	Players.PlayerRemoving:Connect(function(player)
		stop(player, "Silent", true)
		channels[player], cooldown[player] = nil, nil
		Magic.forget(player)
		lastDodge[player] = nil
	end)
	-- Loop central das lutas (ARCHITECTURE.md §19): um só, para todas as sessões.
	task.spawn(function()
		while true do
			task.wait(0.05)
			local roamingOk, roamingErr = pcall(Magic.tickRoaming)
			if not roamingOk then log:warn(`magia livre: {roamingErr}`) end
			for player, b in battles do
				local ok, err = pcall(tickBattle, player, b)
				if not ok then
					log:warn(`tick falhou: {err}`)
				end
			end
		end
	end)
end

return CombatService
