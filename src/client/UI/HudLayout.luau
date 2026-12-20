--!strict
-- Medidas da área segura compartilhadas pelas ScreenGuis da exploração e da luta.
local Layout = {}

function Layout.top(size: Vector2)
	local stacked = size.X < 610
	local scale = math.clamp((size.X - (if stacked then 24 else 270))/612, .44, 1)
	local menuY = if stacked then math.ceil(72*scale)+11 else 4
	return scale, menuY, math.max(8+72*scale,menuY+58)
end

function Layout.trainingScale(size: Vector2)
	if size.X < 540 then
		return math.min(.86,(size.X-28)/468)
	end
	return math.clamp(math.min(size.X/1060,size.Y/650),.62,1)
end

function Layout.actions(size: Vector2, touch: boolean)
	local w,h = size.X,size.Y
	local stacked = w < 540 and h >= 510
	local compact = touch or w < 1080
	local bottom = if h < 480 then 14 else 36
	local scale = math.clamp(math.min(w/1160,h/660),.87,1)
	if stacked then
		scale = math.min((w-32)/278,.94)
		bottom = if touch then 124 else 28
	elseif compact then
		-- No celular, reserva as pontas da tela para direcional e pulo.
		local reserve = if touch then math.min(228,w*.34) else 28
		scale = math.min((w-reserve)/568,if h<460 then .89 else 1)
	end
	local playerWidth = (if compact then 278 else 382)*scale
	local playerX = if stacked then w/2 elseif compact and touch then w/2+144*scale
		else w-16-playerWidth/2
	local petX = if stacked then w/2 else math.min(w/2,playerX-playerWidth/2-12-(if compact then 139 else 202)*scale)
	return {
		Scale=scale, Bottom=bottom, Compact=compact, Stacked=stacked,
		PlayerX=playerX, PlayerLeft=playerX-playerWidth/2, PetX=petX,
	}
end

return Layout
