--!strict
-- Perfis persistentes (DataStoreService), sem bibliotecas externas.
-- Garantias:
--  * Chave "User_<UserId>" e userIds no UpdateAsync (RTBF).
--  * Trava de sessão dentro do próprio valor: outro servidor não sobrescreve progresso.
--  * Falha ao carregar = jogador é removido; nunca joga com perfil vazio que sobrescreveria dados.
--  * Autosave periódico, save ao sair e em BindToClose; retries com backoff.
--  * Studio sem acesso à API: cai para store em memória (avisando). Em servidor real, nunca.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Signal = require(Shared.Util.Signal)
local Log = require(Shared.Util.Log)

local log = Log.new("DataService")
local DataCfg = Config.Data

export type Data = {
	Version: number,
	Gold: number,
	Starter: string, -- "Gift" = ainda não ganhou o ovo do Ancião | "Egg" = ovo na bolsa, a chocar | "Hatched"
	Food: { [string]: number }, -- Config.Food item id -> quantidade
	Materials: { [string]: number }, -- materiais (Config.Lab.Core = Núcleo Rúnico) -> quantidade
	Fusions: { [string]: number }, -- gacha do Laboratório: espécie -> vezes que saiu de fusão
	Creatures: { [string]: any },
	Equipped: { string },
	TeamPresets: { { string } }?,
	Bestiary: { [string]: { Count: number, Variants: { [string]: boolean }, Tastes: { [string]: string }?, Stages: { [string]: boolean }? } },
	Stats: { [string]: number },
	Settings: { [string]: any },
	Tamer: { Level: number, Xp: number }, -- nível do Domador (Config.Levels.Tamer)
	Grimoire: { Known: {[string]: boolean}, Slots: {string}, Shards: {[string]: number}, Mastery: {[string]: number}, Stars: {[string]: number} },
	Talents: { [string]: number }, -- nó da árvore (Config.Talents) -> posto
	Eggs: any, -- Config.Eggs.restore: bolsa, incubadoras, ninhos, tipos já chocados
	LastOnline: number,
	ProcessedReceipts: { [string]: boolean },
	Session: any,
}

type Profile = {
	Player: Player,
	UserId: number,
	Data: Data,
	Leaving: boolean,
}

local DataService = {}
DataService.Loaded = Signal.new() :: Signal.Signal<Player, Data>

local profiles: { [Player]: Profile } = {}
local store: any = nil
local usingMemory = false
local pendingSaves = 0

-- Store em memória com a mesma API usada (UpdateAsync). Serializa via JSON para pegar dados inválidos.
local function memoryStore()
	local values: { [string]: string } = {}
	return {
		UpdateAsync = function(_, key: string, transform: (any) -> any)
			local old = if values[key] then HttpService:JSONDecode(values[key]) else nil
			local new = transform(old)
			if new ~= nil then
				values[key] = HttpService:JSONEncode(new)
				return HttpService:JSONDecode(values[key])
			end
			return nil
		end,
	}
end

local function defaults(): Data
	return {
		Version = DataCfg.SchemaVersion,
		Gold = Config.Economy.StartingGold,
		Starter = "Gift",
		Food = table.clone(Config.Food.Starter),
		Materials = {},
		Fusions = {},
		Creatures = {},
		Equipped = {},
		Bestiary = {},
		Stats = { Captures = 0, Defeats = 0, TotalGold = 0, Fed = 0, Sold = 0, Bought = 0, Fusions = 0 },
		Settings = { Language = "", Shake = true, Flash = true, Sfx = true, Music = true, MouseLock = false, TipTeam = false },
		Tamer = { Level = 1, Xp = 0 },
		Talents = {},
		Grimoire = Config.Spells.restore(nil),
		Eggs = Config.Eggs.restore(nil),
		LastOnline = 0,
		ProcessedReceipts = {},
		Session = nil,
	}
end

local function amount(v: any): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge or v < 0 then
		return 0
	end
	return v
end

-- Repara e migra dados carregados. Nunca lança erro: dados antigos/corrompidos viram válidos.
local function migrate(raw: any): Data
	local data: any = if type(raw) == "table" then raw else defaults()
	local base = defaults()

	-- v1 -> v2: energia (saldo + guardado no cristal) vira ouro; cristal e melhorias saem.
	if type(data.Version) ~= "number" or data.Version < 2 then
		if data.Gold == nil then
			data.Gold = math.floor(amount(data.Energy) + amount(data.Stored))
		end
		data.Energy, data.Stored, data.CrystalLevel, data.Upgrades = nil, nil, nil, nil
		if type(data.Stats) == "table" then
			data.Stats.TotalGold = math.floor(amount(data.Stats.TotalEnergy))
			data.Stats.TotalEnergy, data.Stats.Collects, data.Stats.Upgrades = nil, nil, nil
		end
	end

	-- v2 -> v3: quatro tamanhos viram três (Mini = Pequeno, Gigante = Colosso); fusão sai.
	if (tonumber(data.Version) or 0) < 3 then
		local renamed = { Mini = "Small", Giant = "Colossal" }
		if type(data.Creatures) == "table" then
			for _, rec in data.Creatures do
				if type(rec) == "table" then
					rec.Size = renamed[rec.Size] or rec.Size
					rec.Fusion = nil
				end
			end
		end
		if type(data.Bestiary) == "table" then
			for _, entry in data.Bestiary do
				if type(entry) == "table" and type(entry.Variants) == "table" then
					local variants = {}
					for key in entry.Variants do
						local mutation, size = string.match(tostring(key), "^(.-)|(.+)$")
						variants[if mutation and size then `{mutation}|{renamed[size] or size}` else key] = true
					end
					entry.Variants = variants
				end
			end
		end
	end

	-- v4 -> v5: mutações (Golden, Crystal...) saem; entram variantes elementais (rec.Element).
	-- Criaturas mutadas voltam ao normal; no bestiário, a chave "mutação|tamanho" vira "elemento|tamanho".
	if (tonumber(data.Version) or 0) < 5 then
		if type(data.Creatures) == "table" then
			for _, rec in data.Creatures do
				if type(rec) == "table" then
					rec.Mutation = nil
				end
			end
		end
		if type(data.Bestiary) == "table" then
			for speciesId, entry in data.Bestiary do
				local sp = Config.Species.ById[speciesId]
				if sp and type(entry) == "table" and type(entry.Variants) == "table" then
					local variants = {}
					for key in entry.Variants do
						local size = string.match(tostring(key), "|(.+)$")
						if size then
							variants[`{sp.Element}|{size}`] = true
						end
					end
					entry.Variants = variants
				end
			end
		end
	end

	-- v3 -> v4: ovo inicial. Quem já tem criatura já passou do começo do jogo.
	-- Tutorial novo (19/12/2026): o ovo vem do Ancião ("Gift") antes de ir para a bolsa ("Egg").
	if data.Starter ~= "Gift" and data.Starter ~= "Egg" and data.Starter ~= "Hatched" then
		data.Starter = if type(data.Creatures) == "table" and next(data.Creatures) ~= nil then "Hatched" else "Gift"
	end

	for key, value in base do
		if data[key] == nil then
			data[key] = value
		end
	end
	for _, sub in { "Stats", "Settings" } do
		if type(data[sub]) ~= "table" then
			data[sub] = base[sub]
		end
		for key, value in (base :: any)[sub] do
			if data[sub][key] == nil then
				data[sub][key] = value
			end
		end
	end
	-- 22/12/2026: "MouseLook" (ligado por padrão) virou "MouseLock" (desligado por padrão: câmera do Roblox).
	data.Settings.MouseLook = nil

	data.Gold = math.floor(amount(data.Gold))
	if type(data.Food) ~= "table" then
		data.Food = table.clone(Config.Food.Starter)
	end
	for id, n in data.Food do
		if not Config.Food.ById[id] then
			data.Food[id] = nil
		else
			n = math.clamp(math.floor(amount(n)), 0, Config.Food.StackLimit)
			data.Food[id] = if n > 0 then n else nil
		end
	end

	-- Laboratório (Config.Lab): materiais e espécies já tiradas no gacha de fusão.
	if type(data.Materials) ~= "table" then
		data.Materials = {}
	end
	for id, n in data.Materials do
		local v = if id == Config.Lab.Core then math.clamp(math.floor(amount(n)), 0, Config.Lab.CoreMax) else 0
		data.Materials[id] = if v > 0 then v else nil
	end
	if type(data.Fusions) ~= "table" then
		data.Fusions = {}
	end
	for species, n in data.Fusions do
		local v = math.floor(amount(n))
		data.Fusions[species] = if Config.Species.ById[species] and v > 0 then v else nil
	end

	if type(data.Creatures) ~= "table" then
		data.Creatures = {}
	end
	for id, rec in data.Creatures do
		local valid = type(id) == "string"
			and type(rec) == "table"
			and Config.Species.ById[rec.Species] ~= nil
			and Config.Variants.SizeById[rec.Size] ~= nil
		if not valid then
			log:warn("criatura inválida removida na migração:", id)
			data.Creatures[id] = nil
		else
			if rec.Element ~= nil and not Config.Variants.find(rec.Species, rec.Element) then
				rec.Element = nil -- variante que deixou de existir: volta ao elemento da espécie
			end
			-- v6: nível e XP (quem não tinha começa no 1).
			local level = tonumber(rec.Level)
			rec.Level = math.clamp(math.floor(if level and level == level then level else 1), 1, Config.Levels.Max)
			local xp = tonumber(rec.Xp)
			rec.Xp = if xp and xp == xp then math.clamp(math.floor(xp), 0, Config.Levels.xpToNext(rec.Level) - 1) else 0
			-- v9: estrelas (quem não tinha começa com 1★).
			rec.Stars = Config.Stars.clamp(rec.Stars)
			-- v11: estágio de evolução (Filhote = 1).
			rec.Stage = Config.Evolution.clamp(rec.Stage)
			rec.Favorite = if rec.Favorite == true then true else nil
			-- Vida salva (fração 0..1; nil = cheia; 0 = desmaiada até o Hospital).
			local hpFrac = tonumber(rec.Hp)
			rec.Hp = if hpFrac and hpFrac == hpFrac and hpFrac < 1 then math.clamp(hpFrac, 0, 1) else nil
			-- v10: Potencial Natural (quem não tinha ganha um sorteio agora, imutável dali em diante).
			local pot = rec.Potential
			local okPot = type(pot) == "table"
			if okPot then
				for _, k in Config.Attributes.Keys do
					local v = tonumber(pot[k])
					if not v or v ~= v then
						okPot = false
						break
					end
					pot[k] = math.clamp(v, 0, 1)
				end
			end
			if not okPot then
				rec.Potential = Config.Attributes.roll(Random.new())
			end
		end
	end

	local equipped, seen = {}, {}
	if type(data.Equipped) == "table" then
		for _, id in data.Equipped do
			if type(id) == "string" and data.Creatures[id] and not seen[id] then
				seen[id] = true
				table.insert(equipped, id)
			end
		end
	end
	local maxSlots = Config.Combat.TeamSize
	while #equipped > maxSlots do
		table.remove(equipped)
	end
	data.Equipped = equipped

	-- Presets de time (Estábulo): 3 listas de ids. Ids de Runans vendidos somem ao carregar.
	local presets = {}
	for i = 1, Config.Combat.TeamPresets do
		local raw = type(data.TeamPresets) == "table" and data.TeamPresets[i]
		local ids, used = {}, {}
		if type(raw) == "table" then
			for _, id in raw do
				if type(id) == "string" and data.Creatures[id] and not used[id] and #ids < maxSlots then
					used[id] = true
					table.insert(ids, id)
				end
			end
		end
		presets[i] = ids
	end
	data.TeamPresets = presets

	if type(data.Bestiary) ~= "table" then
		data.Bestiary = {}
	end

	-- v7: nível do Domador e árvore. Postos inválidos saem; se gastou mais do que tem, devolve tudo.
	local tamer = if type(data.Tamer) == "table" then data.Tamer else {}
	local tLevel = tonumber(tamer.Level)
	tLevel = math.clamp(math.floor(if tLevel and tLevel == tLevel then tLevel else 1), 1, Config.Levels.Tamer.Max)
	local tXp = tonumber(tamer.Xp)
	tXp = if tXp and tXp == tXp then math.clamp(math.floor(tXp), 0, Config.Levels.tamerXpToNext(tLevel) - 1) else 0
	data.Tamer = { Level = tLevel, Xp = if tLevel >= Config.Levels.Tamer.Max then 0 else tXp }
	local talents = {}
	if type(data.Talents) == "table" then
		for id, rank in data.Talents do
			local node = type(id) == "string" and Config.Talents.ById[id]
			local n = tonumber(rank)
			if node and n and n == n and n >= 1 then
				talents[id] = math.min(math.floor(n), node.Max)
			end
		end
	end
	-- v12 (21/12/2026): árvore refeita (caminhos elementais, ramo Magia novo). Todos os pontos voltam.
	if (tonumber(data.Version) or 0) < 12 then
		talents = {}
	end
	-- Ao mudar de ramo, um posto não pode pagar o próprio requisito.
	-- Pontos removidos ficam livres, pois o total vem do nível do Domador.
	local valid = {} :: { [string]: number }
	for tier = 1, 3 do
		for _, node in Config.Talents.Nodes do
			if node.Tier == tier and talents[node.Id] and Config.Talents.spent(valid, node.Branch) >= Config.Talents.tierNeed(node.Branch, tier) then
				valid[node.Id] = talents[node.Id]
			end
		end
	end
	talents = valid
	if Config.Talents.spent(talents) > Config.Levels.tamerPoints(tLevel) then
		talents = {}
	end
	data.Talents = talents
	data.Grimoire = Config.Spells.restore(data.Grimoire)
	-- v13 (22/12/2026): Rework dos Ovos. O ovo do Ancião que estava "na bolsa" vira um Ovo do Domador na
	-- bolsa nova (a menos que já esteja numa incubadora).
	data.Eggs = Config.Eggs.restore(data.Eggs)
	if data.Starter == "Egg" and not data.Eggs.Bag.Starter then
		local incubating = false
		for _, slot in data.Eggs.Slots do
			if slot.Type == "Starter" then
				incubating = true
			end
		end
		if not incubating then
			data.Eggs.Bag.Starter = 1
		end
	end
	data.Version = DataCfg.SchemaVersion
	return data :: Data
end

local function keyFor(userId: number): string
	return DataCfg.KeyPrefix .. tostring(userId)
end

local function loadAsync(player: Player): Data?
	local userId = player.UserId
	local key = keyFor(userId)
	for attempt = 1, DataCfg.LoadAttempts do
		local locked = false
		local result: any = nil
		local ok, err = pcall(function()
			result = store:UpdateAsync(key, function(old: any)
				locked = false
				if type(old) == "table" and type(old.Session) == "table" then
					local s = old.Session
					local fresh = type(s.Time) == "number" and os.time() - s.Time < DataCfg.SessionLockTimeout
					if s.JobId ~= game.JobId and fresh then
						locked = true
						return nil -- cancela: outro servidor ainda é dono
					end
				end
				local data = migrate(old)
				data.Session = { JobId = game.JobId, Time = os.time() }
				return data, { userId }
			end)
		end)
		if ok and not locked and type(result) == "table" then
			return migrate(result)
		end
		if player.Parent == nil then
			return nil
		end
		if ok and locked then
			log:warn(`perfil {userId} travado por outro servidor (tentativa {attempt})`)
			task.wait(math.min(3 + attempt * 2, 12))
		else
			log:warn(`falha ao carregar {userId} (tentativa {attempt}):`, err)
			task.wait(math.min(2 ^ attempt * 0.5, 8) + math.random())
		end
	end
	return nil
end

local function saveAsync(profile: Profile, release: boolean): boolean
	local key = keyFor(profile.UserId)
	local userId = profile.UserId
	profile.Data.LastOnline = os.time()
	for attempt = 1, DataCfg.SaveAttempts do
		local lost = false
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(old: any)
				if type(old) == "table" and type(old.Session) == "table" and old.Session.JobId ~= game.JobId then
					lost = true
					return nil -- outro servidor tomou a sessão; não sobrescrever
				end
				local copy = table.clone(profile.Data)
				copy.Session = if release then nil else { JobId = game.JobId, Time = os.time() }
				return copy, { userId }
			end)
		end)
		if ok then
			if lost then
				log:warn(`sessão de {userId} pertence a outro servidor; save ignorado`)
				return false
			end
			return true
		end
		log:warn(`falha ao salvar {userId} (tentativa {attempt}):`, err)
		if attempt < DataCfg.SaveAttempts then
			task.wait(2 ^ attempt + math.random())
		end
	end
	return false
end

local function trackedSave(profile: Profile, release: boolean)
	pendingSaves += 1
	local ok, err = pcall(saveAsync, profile, release)
	if not ok then
		log:error("save lançou erro:", err)
	end
	pendingSaves -= 1
end

local function onPlayerAdded(player: Player)
	local data = loadAsync(player)
	if player.Parent == nil then
		-- Saiu durante o carregamento: libera a trava que acabamos de pegar.
		if data then
			trackedSave({ Player = player, UserId = player.UserId, Data = data, Leaving = true }, true)
		end
		return
	end
	if not data then
		player:Kick("Runan Tamers: não foi possível carregar seus dados / could not load your data. Tente de novo / please rejoin.")
		return
	end
	profiles[player] = { Player = player, UserId = player.UserId, Data = data, Leaving = false }
	player:SetAttribute("DataLoaded", true)
	DataService.Loaded:Fire(player, data)
	log:info(`perfil carregado: {player.UserId}{if usingMemory then " (memória)" else ""}`)
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.Leaving = true
	trackedSave(profile, true)
	profiles[player] = nil
end

function DataService.get(player: Player): Data?
	local profile = profiles[player]
	if profile and not profile.Leaving then
		return profile.Data
	end
	return nil
end

-- Chama fn para perfis já carregados e para os próximos.
function DataService.onLoaded(fn: (Player, Data) -> ())
	DataService.Loaded:Connect(fn)
	for player, profile in profiles do
		if not profile.Leaving then
			task.spawn(fn, player, profile.Data)
		end
	end
end

-- Studio, ou Config.Data.DevResetLive (o DevService confere quem pode): zera o perfil no lugar (mantém trava de sessão e idioma). Quem chama atualiza o mundo.
function DataService.resetForDev(player: Player): Data?
	if not RunService:IsStudio() and DataCfg.DevResetLive ~= true then
		return nil
	end
	local profile = profiles[player]
	if not profile or profile.Leaving then
		return nil
	end
	local data: any = profile.Data
	local keep = { Session = data.Session, Language = data.Settings.Language }
	local fresh: any = defaults()
	for k in data do
		data[k] = nil
	end
	for k, v in fresh do
		data[k] = v
	end
	data.Session = keep.Session
	data.Settings.Language = keep.Language
	log:warn(`perfil resetado (dev): {player.UserId}`)
	return data
end

function DataService.isMemoryOnly(): boolean
	return usingMemory
end

function DataService.Init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DataCfg.StoreName)
	end)
	if ok then
		store = result
		if RunService:IsStudio() then
			local probeOk, probeErr = pcall(function()
				return store:GetAsync("__probe")
			end)
			if not probeOk then
				log:warn("Studio sem acesso a DataStores; usando memória (nada será salvo).", probeErr)
				store = memoryStore()
				usingMemory = true
			end
		end
	elseif RunService:IsStudio() then
		log:warn("DataStoreService indisponível no Studio; usando memória.", result)
		store = memoryStore()
		usingMemory = true
	else
		error(`DataStoreService indisponível: {result}`)
	end
end

function DataService.Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	-- Autosave escalonado, respeitando orçamento de requisições.
	task.spawn(function()
		while true do
			task.wait(DataCfg.AutosaveInterval)
			local list = {}
			for _, profile in profiles do
				if not profile.Leaving then
					table.insert(list, profile)
				end
			end
			local gap = DataCfg.AutosaveInterval / math.max(#list, 1) * 0.5
			for _, profile in list do
				if not usingMemory then
					local budget = DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
					if budget < 5 then
						log:warn("orçamento de DataStore baixo; adiando autosave")
						break
					end
				end
				if not profile.Leaving then
					task.spawn(trackedSave, profile, false)
				end
				task.wait(gap)
			end
		end
	end)

	game:BindToClose(function()
		for _, profile in profiles do
			if not profile.Leaving then
				profile.Leaving = true
				task.spawn(trackedSave, profile, true)
			end
		end
		local deadline = os.clock() + 25
		while pendingSaves > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

-- Só para testes (SelfTest): migra um perfil cru sem tocar em DataStore.
DataService.migrate = migrate

return DataService
