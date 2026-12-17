--!strict
-- SFX pela Audio API (AudioPlayer -> Wire -> AudioDeviceOutput/AudioEmitter).
-- Audio.play("CaptureHit", {pitch = 1.2}) toca 2D; Audio.playAt(nome, posição) toca 3D.
-- Variação de pitch automática (PitchJitter) para não cansar o ouvido.

local SoundService = game:GetService("SoundService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Audio = {}
Audio.enabled = true

local folder = Instance.new("Folder")
folder.Name = "SparkSfx"
folder.Parent = SoundService

local output = Instance.new("AudioDeviceOutput")
output.Name = "SfxOutput"
output.Parent = folder

local templates: { [string]: AudioPlayer } = {}
local rng = Random.new()

local function template(name: string): AudioPlayer?
	local def = Config.Sfx[name]
	if not def then
		return nil
	end
	local t = templates[name]
	if not t then
		t = Instance.new("AudioPlayer")
		t.Name = name
		t.Asset = `rbxassetid://{def.Id}`
		t.Parent = folder
		templates[name] = t
	end
	return t
end

-- Pré-carrega todos os SFX (evita atraso no primeiro uso).
function Audio.preload()
	for name in Config.Sfx do
		template(name)
	end
end

type Options = { pitch: number?, volume: number? }

local function spawnPlayer(name: string, opts: Options?): AudioPlayer?
	if not Audio.enabled then
		return nil
	end
	local base = template(name)
	local def = Config.Sfx[name]
	if not base or not def then
		return nil
	end
	local p = base:Clone()
	local jitter = def.PitchJitter or 0
	p.PlaybackSpeed = ((opts and opts.pitch) or 1) * (1 + rng:NextNumber(-jitter, jitter))
	p.Volume = def.Volume * ((opts and opts.volume) or 1)
	p.Parent = folder
	task.delay(8, function()
		p:Destroy()
	end)
	return p
end

local function wire(source: Instance, target: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = source
end

function Audio.play(name: string, opts: Options?)
	local p = spawnPlayer(name, opts)
	if not p then
		return
	end
	wire(p, output)
	p:Play()
end

function Audio.playAt(name: string, position: Vector3, opts: Options?)
	local p = spawnPlayer(name, opts)
	if not p then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	local emitter = Instance.new("AudioEmitter")
	emitter.Parent = attachment
	wire(p, emitter)
	p:Play()
	task.delay(8, function()
		attachment:Destroy()
	end)
end

return Audio
