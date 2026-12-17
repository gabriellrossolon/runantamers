--!strict
-- Localização PT-BR/EN. Locale.t("n.collected", {n = 10})
-- Nomes de espécies não são traduzidos (são nomes próprios).

local Signal = require(script.Parent.Util.Signal)
local Strings = require(script.Strings)

local Locale = {}

Locale.Languages = { "pt", "en" }
Locale.language = "pt"
Locale.Changed = Signal.new()

-- Idioma automático a partir do locale do Roblox (só cliente).
function Locale.detect(): string
	local ok, id = pcall(function()
		return game:GetService("LocalizationService").RobloxLocaleId
	end)
	if ok and type(id) == "string" and string.sub(string.lower(id), 1, 2) == "pt" then
		return "pt"
	end
	return "en"
end

function Locale.set(lang: string)
	if Strings[lang] == nil or lang == Locale.language then
		return
	end
	Locale.language = lang
	Locale.Changed:Fire(lang)
end

function Locale.t(key: string, args: { [string]: any }?): string
	local text = Strings[Locale.language][key] or Strings.en[key] or Strings.pt[key] or key
	if args then
		text = string.gsub(text, "{(%w+)}", function(name)
			local v = args[name]
			return if v ~= nil then tostring(v) else `\{{name}\}`
		end)
	end
	return text
end

return Locale
