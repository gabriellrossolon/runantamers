--!strict
-- Preferências do jogador (idioma e acessibilidade), persistidas no perfil.

local Remote = require(script.Parent.Parent.Lib.Remote)
local Guard = require(script.Parent.Parent.Lib.Guard)
local DataService = require(script.Parent.DataService)

local SettingsService = {}

-- TipTeam: já viu (ou recusou) o tutorial opcional de montar o time.
local BOOL_KEYS = { Shake = true, Flash = true, Sfx = true, Music = true, MouseLook = true, TipTeam = true }

function SettingsService.Start()
	Remote.on("SetSetting", { capacity = 6, refill = 2 }, function(player, rawKey, rawValue)
		local data = DataService.get(player)
		local key = Guard.oneOf(rawKey, { "Language", "Shake", "Flash", "Sfx", "Music", "MouseLook", "TipTeam" })
		if not data or not key then
			return
		end
		if key == "Language" then
			local lang = Guard.oneOf(rawValue, { "pt", "en" })
			if lang then
				data.Settings.Language = lang
			end
		elseif BOOL_KEYS[key] and type(rawValue) == "boolean" then
			data.Settings[key] = rawValue
		end
	end)
end

return SettingsService
