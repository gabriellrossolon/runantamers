--!strict
local Tween=game:GetService("TweenService")
local Build=require(script.Parent.Build)
local Theme=require(script.Parent.Theme)
local Icon=require(script.Parent.SpellIcon)
local Juice=require(script.Parent.Parent.Lib.Juice)
local Spells=require(game.ReplicatedStorage.Shared.Config.Spells)
local View={}
local u=UDim2.fromScale
local mid=Vector2.one*.5
local function image(parent:Instance,id:string,color:Color3,size:number,alpha:number)
	return Build.new("ImageLabel",{BackgroundTransparency=1,Image=id,ImageColor3=color,ImageTransparency=alpha,
		Size=u(size,size),AnchorPoint=mid,Position=u(.5,.5),Parent=parent})
end

-- Each window displays one slice of the same sigil. The original icon is never resized by the mask.
function View.rune(parent:Instance,id:string,x:number,y:number,w:number,h:number,have:number,need:number,assemble:boolean?):Frame
	local color=Spells.Defs[id].Color
	local full=have>=need
	local holder=Build.new("Frame",{Name="Rune",BackgroundTransparency=1,AnchorPoint=mid,
		Position=u(x,y),Size=u(w,h),Parent=parent},{Build.new("UIAspectRatioConstraint",{AspectRatio=1})})
	image(holder,Juice.PFX.glow,color,1.65,if full then .31 else .69)
	local ring=image(holder,Juice.PFX.ritual,if full then Theme.Gold else color,1,.3)
	if assemble then
		ring.Rotation=-135
		Tween:Create(ring,TweenInfo.new(.8,Enum.EasingStyle.Quint),{Rotation=0}):Play()
	end
	local glyph=Build.new("Frame",{Name="Sigil",BackgroundTransparency=1,Size=u(.69,.69),Position=u(.155,.155),Parent=holder})
	local total=math.max(need,1)
	if need==0 or (full and not assemble) then
		Icon.make(glyph,id,1,.5,.5)
	else
		for i=1,total do
			local lit=i<=have
			local offset=i-(total+1)/2
			local dest=u((i-1)/total,0)
			local piece=Build.new("Frame",{Name="Shard"..i,BackgroundTransparency=1,ClipsDescendants=true,
				Position=dest+u(offset*(if assemble then .51 else .041),(if i%2==1 then 1 else -1)*(if assemble then .63 else .047)),
				Size=u(1/total,1),Parent=glyph})
			local canvas=Build.new("Frame",{Size=u(total,1),Position=u(1-i,0),BackgroundTransparency=1,Parent=piece})
			local icon=Icon.make(canvas,id,1,.5,.5)
			if not lit then
				for _,p in icon:GetDescendants() do
					if p:IsA("ImageLabel") then p.ImageColor3=Theme.TextDim p.ImageTransparency=.68
					elseif p:IsA("Frame") and p.Name=="Stroke" then
						p.BackgroundColor3=Theme.TextDim
						p.BackgroundTransparency=.76
					end
				end
			elseif assemble then
				Tween:Create(piece,TweenInfo.new(.48,Enum.EasingStyle.Quint,Enum.EasingDirection.Out,0,false,i*.044),{Position=dest}):Play()
			end
		end
	end
	return holder
end

function View.bar(parent:Instance,x:number,y:number,w:number,h:number,color:Color3,ratio:number,from:number?)
	local rail=Build.new("Frame",{Name="Progress",Position=u(x,y),Size=u(w,h),BackgroundColor3=Theme.BgLight,
		Parent=parent},{Build.corner(UDim.new(1,0))})
	local fill=Build.new("Frame",{BackgroundColor3=Color3.new(1,1,1),Size=u(from or 0,1),Parent=rail},
		{Build.corner(UDim.new(1,0)),Build.gradient(color,color:Lerp(Theme.Text,.52),0)})
	Tween:Create(fill,TweenInfo.new(.5,Enum.EasingStyle.Quart),{Size=u(math.clamp(ratio,0,1),1)}):Play()
end

function View.pips(parent:Instance,level:number,x:number,y:number,w:number,h:number)
	for i=1,Spells.Mastery.Max do
		local big=i==3 or i==5
		local pip=Build.new("Frame",{AnchorPoint=mid,Position=u(x+(i-.5)*w/Spells.Mastery.Max,y),Rotation=45,
			Size=u(w/Spells.Mastery.Max,h*(if big then 1 else .68)),BackgroundColor3=if i<=level then Theme.Gold else Theme.BgLight,
			Parent=parent},{Build.new("UIAspectRatioConstraint",{AspectRatio=1}),Build.stroke(if big then Theme.Gold else Theme.StrokeSoft,1,.22)})
		if i<=level then image(pip,Juice.PFX.glow,Theme.Gold,2,.5) end
	end
end
return View
