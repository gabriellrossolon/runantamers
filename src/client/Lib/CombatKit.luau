--!strict
-- A afinidade escolhe timbre e partículas. A entrega dá o ataque do som e o slot dá o peso.
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Audio = require(script.Parent.Audio)
local Juice = require(script.Parent.Juice)
local Kit = {}

local elements: {[string]: {string}} = {
	Abyssal={"specs","DodgeWhoosh"}, Igneous={"spark","EggCrack"},
	Sylvan={"shards","Foliage"}, Titanic={"rocks","DodgeLand"},
	Arcane={"energy","Sparkle"}, Void={"smoke","EggRise"}, Astral={"star","EggShimmer"},
}
local delivery: {[string]: string} = {
	Melee="Hit", Shot="CaptureHit", Projectile="CaptureHit", Dash="DodgeWhoosh",
	Beam="Sparkle", Area="DodgeLand", Erupt="EggCrack", Rain="CaptureHit",
	Zone="Foliage", Hex="EggShimmer", Summon="Roar", Heal="Collect", Regen="Collect", Shield="Equip",
}

function Kit.weight(slot: number): number
	if slot == Config.Skills.AwakeningSlot then return 1.42 end
	return if slot == 1 then .76 elseif slot == 2 then 1 else 1.2
end

function Kit.contact(model: Model?, at: Vector3, tint: Color3, kind: string, weight: number, mine: boolean, accent: boolean)
	local id = if model then (model:GetAttribute("Variant") or model:GetAttribute("Element")) :: string? else nil
	if not id and model then
		local species = Config.Species.ById[(model:GetAttribute("Species") :: string?) or ""]
		id = species and species.Element
	end
	local element = Config.Elements.ById[id or ""]
	local palette = elements[id or ""] or elements.Arcane
	local color = if element then tint:Lerp(element.Color,.35) else tint
	local k = weight*(if mine then 1 else .55)
	Juice.impact(at,tint,k*.78)
	Audio.playAt(delivery[kind] or "Hit",at,{volume=.47*k,pitch=1.46-.43*weight})
	if mine and accent then
		Juice.burst(at,color,math.ceil(4*k),palette[1],k*.78)
		if weight >= 1 and palette[2] ~= delivery[kind] then
			Audio.playAt(palette[2],at,{volume=.23*k,pitch=1.3-.25*k})
		end
	end
end
return Kit
