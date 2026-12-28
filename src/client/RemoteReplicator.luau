--!strict

local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GyroidField = require(ReplicatedStorage.Shared.GyroidField)
local ParallelFrame = require(ReplicatedStorage.Shared.ParallelFrame)
local Types = require(ReplicatedStorage.Shared.Types)
local Vec3 = require(ReplicatedStorage.Shared.Vec3)

local AvatarRig = require(script.Parent.AvatarRig)

type Vec3 = Types.Vec3
type Role = Types.Role
type FieldParams = Types.FieldParams
type TangentFrame = Types.TangentFrame

export type ReplicatedParticipantPacket = {
	id: string,
	name: string,
	isBot: boolean,
	role: Role,
	score: number,
	streak: number,
	mult: number,
	jackpot: number,
	immune: boolean,
	grounded: boolean,
	pos: Vector3,
	vel: Vector3,
	up: Vector3,
	fwd: Vector3,
}

type RemoteEntry = {
	rig: AvatarRig.AvatarRigHandle,
	pos: Vec3,
	targetPos: Vec3,
	vel: Vec3,
	frame: TangentFrame,
	targetFrame: TangentFrame,
	grounded: boolean,
	role: Role,
	displayName: string,
	multiplier: number,
	immune: boolean,
	lastSeenClock: number,
}

export type RemoteReplicatorHandle = {
	applySnapshot: (
		self: RemoteReplicatorHandle,
		packets: { ReplicatedParticipantPacket },
		localId: string
	) -> (),
	stepVisuals: (
		self: RemoteReplicatorHandle,
		localFocusPos: Vec3,
		params: FieldParams,
		dt: number
	) -> (),
	getNearestOpponentDistance: (
		self: RemoteReplicatorHandle,
		localPos: Vec3,
		targetRole: Role,
		torusSize: number
	) -> (number?, string?),
	destroy: (self: RemoteReplicatorHandle) -> (),
}

local RemoteReplicator = {}

local function fromVector3(v: Vector3): Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

function RemoteReplicator.new(): RemoteReplicatorHandle
	local folder = Instance.new("Folder")
	folder.Name = "GyroidRemoteRunners"
	folder.Parent = Workspace

	local entries: { [string]: RemoteEntry } = {}

	local handle = {} :: RemoteReplicatorHandle

	function handle:applySnapshot(packets: { ReplicatedParticipantPacket }, localId: string)
		local now = os.clock()
		local seen: { [string]: boolean } = {}

		for _, pkt in packets do
			if pkt.id ~= localId then
				seen[pkt.id] = true
				local pktPos = fromVector3(pkt.pos)
				local pktVel = fromVector3(pkt.vel)
				local pktFrame =
					ParallelFrame.fromUpAndHint(fromVector3(pkt.up), fromVector3(pkt.fwd))

				local entry = entries[pkt.id]
				if entry == nil then
					local rig = AvatarRig.new(folder, pkt.name, false)
					rig:setLabel(pkt.name, pkt.role, pkt.mult)
					entries[pkt.id] = {
						rig = rig,
						pos = pktPos,
						targetPos = pktPos,
						vel = pktVel,
						frame = pktFrame,
						targetFrame = pktFrame,
						grounded = pkt.grounded,
						role = pkt.role,
						displayName = pkt.name,
						multiplier = pkt.mult,
						immune = pkt.immune,
						lastSeenClock = now,
					}
				else
					entry.targetPos = pktPos
					entry.vel = pktVel
					entry.targetFrame = pktFrame
					entry.grounded = pkt.grounded
					entry.role = pkt.role
					entry.displayName = pkt.name
					entry.multiplier = pkt.mult
					entry.immune = pkt.immune
					entry.lastSeenClock = now
					entry.rig:setLabel(pkt.name, pkt.role, pkt.mult)
				end
			end
		end

		for id, entry in entries do
			if not seen[id] and (now - entry.lastSeenClock) > 1.5 then
				entry.rig:destroy()
				entries[id] = nil
			end
		end
	end

	function handle:stepVisuals(localFocusPos: Vec3, params: FieldParams, dt: number)
		local torusSize = params.torusSize
		local blend = 1 - math.exp(-15 * dt)

		for _, entry in entries do
			-- Dead-reckon along tangent velocity and blend toward authoritative torus target
			local predicted = Vec3.addScaled(entry.pos, entry.vel, dt)
			local targetNear = GyroidField.unwrapNear(entry.targetPos, predicted, torusSize)
			local blended = Vec3.lerp(predicted, targetNear, blend)

			if entry.grounded then
				local snapped, snappedUp =
					GyroidField.projectToSurface(blended, params, entry.frame.up, 2)
				entry.pos = snapped
				entry.frame = ParallelFrame.slerp(
					ParallelFrame.transport(entry.frame, snappedUp),
					entry.targetFrame,
					blend
				)
			else
				entry.pos = GyroidField.wrapPoint(blended, torusSize)
				entry.frame = ParallelFrame.slerp(entry.frame, entry.targetFrame, blend)
			end

			-- Unwrap remote runner to the periodic image closest to the local camera/player!
			local prevRenderPart = entry.rig.model.PrimaryPart
			local renderPos = GyroidField.unwrapNear(entry.pos, localFocusPos, torusSize)
			local teleported = false
			if prevRenderPart ~= nil then
				local jumpDist = (prevRenderPart.Position - Vector3.new(
					renderPos.x,
					renderPos.y,
					renderPos.z
				)).Magnitude
				if jumpDist > torusSize * 0.4 then
					teleported = true
				end
			end

			entry.rig:update(
				renderPos,
				entry.frame,
				entry.vel,
				entry.grounded,
				entry.role,
				entry.multiplier,
				entry.immune,
				dt,
				teleported
			)
		end
	end

	function handle:getNearestOpponentDistance(
		localPos: Vec3,
		targetRole: Role,
		torusSize: number
	): (number?, string?)
		local bestDist: number? = nil
		local bestName: string? = nil

		for _, entry in entries do
			if entry.role == targetRole then
				local d = GyroidField.torusDistance(localPos, entry.pos, torusSize)
				if bestDist == nil or d < bestDist then
					bestDist = d
					bestName = entry.displayName
				end
			end
		end

		return bestDist, bestName
	end

	function handle:destroy()
		for _, entry in entries do
			entry.rig:destroy()
		end
		table.clear(entries)
		folder:Destroy()
	end

	return handle
end

return RemoteReplicator
