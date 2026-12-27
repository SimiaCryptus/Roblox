--!strict

export type LimbSlot = "RightHand" | "LeftHand" | "RightFoot" | "LeftFoot" | "Tail" | "Mouth"

export type AttackDirection = "Left" | "Right" | "Vertical"

export type CombatActionKind =
	"Light"
	| "Heavy"
	| "Parry"
	| "Guard"
	| "Feint"
	| "Dodge"
	| "Throw"
	| "Signature"

export type StanceId =
	"UnarmedPrimate"
	| "SingleBladeAcrobat"
	| "DualWielder"
	| "TailbladeDuelist"
	| "TriBladeHybrid"
	| "QuadWielder"
	| "HexWielder"

export type LocomotionState =
	"GroundedBipedal"
	| "QuadrupedGallop"
	| "HandstandWalk"
	| "CartwheelBlitz"
	| "AirborneLeap"
	| "SurfaceCling"
	| "WallRun"
	| "BladeAnchorClimb"
	| "BrachiationSwing"
	| "TailHang"
	| "Staggered"

export type LiteracyTier = number

export type AspectLineage = "Martial" | "Acrobatics" | "Philosophy" | "Royalty"

export type KingdomId =
	"NorthernIronCrown"
	| "SouthernSpearCollective"
	| "EasternWhisperingDucts"
	| "WesternTollSyndicate"
	| "OrderOfTheConveyor"
	| "PulleyAndSiegeGuild"
	| "FreeReadingEnclave"

export type WorldEpoch = "StandardHarvest" | "PeaceCrisis" | "GrandAllianceSiege" | "BananaWars"

export type WeaponCategory =
	"Scavenged"
	| "Standard"
	| "Premium"
	| "Contraband"
	| "Mythic"
	| "BananaEra"

export type WeaponDef = {
	id: string,
	displayName: string,
	pictogramLabel: string,
	category: WeaponCategory,
	priceMonkeys: number,
	priceBananas: number,
	allowedSlots: { LimbSlot },
	reachStuds: number,
	baseDamage: number,
	poiseDamage: number,
	staminaCostMultiplier: number,
	parryWindowBonusSec: number,
	riposteDamageMultiplier: number,
	poiseBreakMultiplier: number,
	blockConeDegrees: number,
	isHookCapable: boolean,
	isManufacturedSteel: boolean,
	serverUnique: boolean,
	description: string,
}

export type GearDef = {
	id: string,
	displayName: string,
	pictogramLabel: string,
	slot: "Torso" | "Head" | "Deployable",
	priceMonkeys: number,
	priceBananas: number,
	bonusPoise: number,
	slashDamageReduction: number,
	climbSpeedPenalty: number,
	enablesRoyalClaim: boolean,
	description: string,
}

export type LimbLoadout = {
	RightHand: string?,
	LeftHand: string?,
	RightFoot: string?,
	LeftFoot: string?,
	Tail: string?,
	Mouth: string?,
}

export type LimbBudgetSummary = {
	armedHands: number,
	armedFeet: number,
	armedLimbs: number,
	freeHands: number,
	freeFeet: number,
	freeLimbs: number,
	tailArmed: boolean,
	mouthArmed: boolean,
	totalWeapons: number,
	hasHookCapableWeapon: boolean,
	stanceId: StanceId,
	signatureMoveId: string,
	groundSprintSpeed: number,
	freeClimbSpeed: number,
	bladeAnchorClimbSpeed: number,
	canFreeClimb: boolean,
	canBladeAnchorClimb: boolean,
	canBrachiate: boolean,
	canTailHang: boolean,
	forcesCartwheel: boolean,
	canCarrySingleCorpse: boolean,
	canCarryCorpseLitter: boolean,
	tailDragCorpseOnly: boolean,
}

export type EssenceTierInfo = {
	tier: number,
	title: string,
	scaleMultiplier: number,
	maxHp: number,
	basePoise: number,
	chargedLeapStuds: number,
	coordinationChannels: number,
}

export type AspectMap = {
	Martial: number,
	Acrobatics: number,
	Philosophy: number,
	Royalty: number,
}

export type PlayerProfile = {
	schemaVersion: number,
	totalEssence: number,
	corpseCredits: number,
	bananaCredits: number,
	lifetimeMonkeysSupplied: number,
	lifetimeMonkeysConsumed: number,
	literacyTier: LiteracyTier,
	aspectPoints: AspectMap,
	unlockedTechniques: { [string]: boolean },
	ownedWeapons: { [string]: number },
	ownedGear: { [string]: boolean },
	equippedLoadout: LimbLoadout,
	equippedArmor: string?,
	equippedCrown: string?,
	claimedKingdoms: { [string]: boolean },
}

export type ChannelState = {
	slot: LimbSlot,
	weaponId: string?,
	busyUntil: number,
	activeAction: CombatActionKind?,
	direction: AttackDirection?,
	parryWindowStart: number,
	parryWindowEnd: number,
	feintableUntil: number,
	riposteReadyUntil: number,
	chipIntegrity: number,
}

export type FighterSnapshot = {
	id: string,
	hp: number,
	maxHp: number,
	poise: number,
	maxPoise: number,
	stamina: number,
	maxStamina: number,
	locomotionState: LocomotionState,
	coordinationChannels: number,
	hasUnreasonableSwords: boolean,
	slashReduction: number,
	guardDirection: AttackDirection?,
	guardActive: boolean,
	staggeredUntil: number,
	staminaLockedUntil: number,
	dodgeInvulnUntil: number,
	channels: { [LimbSlot]: ChannelState },
}

export type HitResolution = {
	outcome: "Hit" | "Guarded" | "PerfectParry" | "Dodged" | "Invulnerable" | "Invalid",
	hpDamageToDefender: number,
	poiseDamageToDefender: number,
	poiseDamageToAttacker: number,
	chipDamageToDefenderWeapon: number,
	defenderPoiseBroken: boolean,
	attackerPoiseBroken: boolean,
	defenderFellFromVertical: boolean,
	riposteGrantedToDefender: boolean,
}

export type OfferingKind =
	"MonkeyCarcass"
	| "EliteCarcass"
	| "RoyalCarcass"
	| "BananaBunch"
	| "Fruit"
	| "PolishedStone"
	| "WoodenSculpture"

export type TerminalReceipt = {
	accepted: boolean,
	code: string,
	creditsAwarded: number,
	bananasAwarded: number,
	terminalMessage: string,
	triggersCultPanic: boolean,
}

export type NPCArchetype = {
	id: string,
	displayName: string,
	kingdom: KingdomId?,
	isBoss: boolean,
	essence: number,
	primaryAspect: AspectLineage,
	aspectYield: number,
	corpseCreditValue: number,
	loadout: LimbLoadout,
	armorId: string?,
	crownId: string?,
	techniques: { string },
}

return {}
