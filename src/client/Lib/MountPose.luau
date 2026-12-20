--!strict
-- Pose local de surfe. O Animator continua rodando para a transição de volta a pé.
local MountPose = {}
local rad = math.rad
local angles = CFrame.Angles

type Joint = Motor6D | AnimationConstraint
type Binding = { joint: Joint, axis: CFrame, original: CFrame? }
export type Rig = {
	joints: { [string]: Binding },
	animator: Animator?,
	connection: RBXScriptConnection,
}

function MountPose.bind(character: Model, humanoid: Humanoid): Rig
	local joints: { [string]: Binding } = {}
	local function bind(item: Instance)
		if not (item:IsA("Motor6D") or item:IsA("AnimationConstraint")) then return end
		local axis
		if item:IsA("Motor6D") then
			axis = item.C0.Rotation
		elseif item.Attachment0 then
			axis = item.Attachment0.CFrame.Rotation
		else
			return
		end
		joints[item.Name] = { joint = item, axis = axis }
	end
	for _, item in character:GetDescendants() do bind(item) end
	return {
		joints = joints,
		animator = humanoid:FindFirstChildOfClass("Animator"),
		connection = character.DescendantAdded:Connect(bind),
	}
end

-- Desfaz antes da próxima avaliação, inclusive quando o Animator pula um quadro.
function MountPose.restore(rig: Rig)
	for _, b in rig.joints do
		if b.original and b.joint.Parent then
			b.joint.Transform = b.original
		end
		b.original = nil
	end
end

function MountPose.apply(rig: Rig, weight: number, pitch: number, roll: number,
	speed: number, boost: number, drive: number, air: number, impact: number, time: number)
	if weight <= 0 or (rig.animator and rig.animator.EvaluationThrottled) then return end
	local function pose(name: string, target: CFrame)
		local b = rig.joints[name]
		if not b or not b.joint.Parent then return end
		local original = b.joint.Transform
		b.original = original
		b.joint.Transform = original:Lerp(b.axis:Inverse() * target * b.axis, weight)
	end

	local breath = math.sin(time * 2.7)
	local sway = math.sin(time * 2.1 + 0.7)
	local turn = roll / rad(14)
	local bend = rad(11 + 10 * speed + 7 * boost + 8 * air + 15 * impact + 2 * breath)
	local twist = rad(29 + 9 * speed + 3 * sway)
	local lean = rad(6 + 13 * speed + 12 * boost + 10 * drive + 12 * impact + 2 * breath)
	local bank = angles(pitch, 0, roll)
	local hips = bank * angles(0, twist, 0)
	local chest = angles(-lean, twist * 0.42, roll * 0.55 + rad(3 * sway))
	local drop = 1.7 * (1 - math.cos(bend)) + 0.05
	local base = CFrame.new(0, -drop, 0)
	if rig.joints.Waist then
		pose("Root", base * hips)
		pose("Waist", angles(0, -twist, 0) * chest)
	else
		pose("RootJoint", CFrame.new(0, -0.08 * impact, 0) * bank * chest)
	end
	pose("Neck", chest:Inverse() * angles(-pitch * 0.75 - lean * 0.24, turn * 0.32 + sway * 0.06, -roll * 0.4))
	for _, side in { -1, 1 } do
		local prefix = if side < 0 then "Left" else "Right"
		-- Joelhos flexionam em sentidos opostos às coxas, solas paralelas ao disco.
		local spread = angles(0, side * -0.13, side * 0.17)
		pose(prefix .. "Hip", spread * angles(bend, 0, 0))
		pose(prefix .. "Knee", angles(-2 * bend, 0, 0))
		pose(prefix .. "Ankle", angles(bend, 0, 0) * spread:Inverse())
		local reach = rad(29 + 21 * speed - 24 * boost + 21 * air + 6 * breath)
		local arm = angles(rad(-12 - 24 * boost + side * (22 + 6 * sway)), 0, side * reach - turn * 0.45)
		pose(prefix .. "Shoulder", arm)
		pose(prefix .. "Elbow", angles(rad(19 + 12 * boost + side * 7), 0, 0))
		pose(prefix .. "Wrist", angles(0, 0, -side * 0.17))
		pose(prefix .. " Shoulder", arm)
		pose(prefix .. " Hip", chest:Inverse() * angles(0, twist, side * 0.16))
	end
end

return MountPose
