# Модули Sage — локальный справочник

Сгенерировано из исходников [OpenSAGE](https://github.com/OpenSAGE/OpenSAGE) скриптом `tools/sage-docs/build.py`.
Имена полей и типы — из `FieldParseTable` (то, что движок реально читает), пояснения — из XML-доков.

Модулей: 67. Обновить список: `python tools/sage-docs/build.py --all`.

## [AISpecialPowerUpdate](AISpecialPowerUpdate.md) (6)

`CommandButtonName` `SpecialPowerAIType` `SpecialPowerRadius` `SpecialPowerRange` `SpellMakesAStructure` `RandomizeTargetLocation`

## [AIUpdate](AIUpdate.md) (19)

`TurretsLinked` `AutoAcquireEnemiesWhenIdle` `MoodAttackCheckRate` `ForbidPlayerCommands` `AILuaEventsList` `HoldGroundCloseRangeDistance` `MinCowerTime` `MaxCowerTime` `CanAttackWhileContained` `RampageTime` `TimeToEjectPassengersOnRampage` `AttackPriority` `SpecialContactPoints` `FadeOnPortals` `StopChaseDistance` `RampageRequiresAflame` `MoveForNoOne` `StandGround` `BurningDeathTime`

## [ActiveBody](ActiveBody.md) (21)

`MaxHealth` `InitialHealth` `MaxHealthDamaged` `MaxHealthReallyDamaged` `RecoveryTime` `SubdualDamageCap` `SubdualDamageHealRate` `SubdualDamageHealAmount` `GrabObject` `GrabOffset` `GrabFX` `GrabDamage` `CheerRadius` `DodgePercent` `UseDefaultDamageSettings` `EnteringDamagedTransitionTime` `HealingBuffFx` `BurningDeathBehavior` `BurningDeathFX` `DamagedAttributeModifier` `ReallyDamagedAttributeModifier`

## [ArmorTemplate](ArmorTemplate.md) (2)

`DamageScalar` `FlankedPenalty`

## [AttachUpdate](AttachUpdate.md) (7)

`ScanRange` `ParentStatus` `ParentOwnerAttachmentEvaEvent` `ParentEnemyAttachmentEvaEvent` `ParentOwnerDiedEvaEvent` `AlwaysTeleport` `AnchorToTopOfGeometry`

## [AutoDepositUpdate](AutoDepositUpdate.md) (8)

`DepositTiming` `DepositAmount` `InitialCaptureBonus` `ActualMoney` `Upgrade` `UpgradeBonusPercent` `GiveNoXP` `OnlyWhenGarrisoned`

## [AutoHealBehavior](AutoHealBehavior.md) (19)

`HealingAmount` `HealingDelay` `AffectsWholePlayer` `KindOf` `ForbiddenKindOf` `StartHealingDelay` `Radius` `SingleBurst` `SkipSelfForHealing` `HealOnlyIfNotInCombat` `ButtonTriggered` `HealOnlyOthers` `UnitHealPulseFX` `AffectsContained` `NonStackable` `RespawnNearbyHordeMembers` `RespawnFXList` `RespawnMinimumDelay` `HealOnlyIfNotUnderAttack`

## [CastleBehavior](CastleBehavior.md) (15)

`UseTheNewCastleSystemInsteadOfTheClunkyBuildList` `UseSecondaryBuildList` `MaxCastleRadius` `FadeTime` `ScanDistance` `PreBuiltPlyr` `CrewReleaseFX` `CrewPrepareFX` `CrewPrepareInterval` `DisableStructureRotation` `InstantUnpack` `KeepDeathKillsEverything` `EvaEnemyCastleSightedEvent` `UnpackDelayTime` `Summoned`

## [CommandSetUpgrade](CommandSetUpgrade.md) (4)

`RemovesUpgrades` `CommandSet` `CommandSetAlt` `TriggerAlt`

## [CreateObjectDie](CreateObjectDie.md) (4)

`CreationList` `TransferPreviousHealth` `DebrisPortionOfSelf` `UpgradeRequired`

## [DamageFX](DamageFX.md) (6)

`ThrottleTime` `AmountForMajorFX` `MajorFX` `MinorFX` `VeterancyMajorFX` `VeterancyMinorFX`

## [DelayedDeathBody](DelayedDeathBody.md) (6)

`DelayedDeathTime` `CanRespawn` `DoHealthCheck` `ImmortalUntilDeathTime` `DelayedDeathPrerequisiteUpgrade` `InvulnerableFX`

## [DeletionUpdate](DeletionUpdate.md) (2)

`MinLifetime` `MaxLifetime`

## [DetachableRiderBody](DetachableRiderBody.md) (3)

`HealthPercentageWhenRiderDies` `StartsActive` `TriggeredBy`

## [DozerAIUpdate](DozerAIUpdate.md) (3)

`RepairHealthPercentPerSecond` `BoredTime` `BoredRange`

## [EmotionTrackerUpdate](EmotionTrackerUpdate.md) (10)

`TauntAndPointDistance` `TauntAndPointUpdateDelay` `FearScanDistance` `HeroScanDistance` `QuarrelProbability` `IgnoreVeterancy` `ImmuneToFearLevel` `AttributeModifier` `Duration` `AILockDuration`

## [ExperienceLevelCreate](ExperienceLevelCreate.md) (2)

`LevelToGrant` `MPOnly`

## [ExperienceUpdate](ExperienceUpdate.md) (0)



## [FireWeaponPower](FireWeaponPower.md) (1)

`MaxShotsToFire`

## [GarrisonContain](GarrisonContain.md) (4)

`MobileGarrison` `ImmuneToClearBuildingAttacks` `IsEnclosingContainer` `ObjectStatusOfContained`

## [HighlanderBody](HighlanderBody.md) (0)



## [HordeAIUpdate](HordeAIUpdate.md) (2)

`ComboLocomotorSet` `ComboLocoAttackDistance`

## [HordeContain](HordeContain.md) (49)

`ObjectStatusOfContained` `Slots` `ShowPips` `ThisFormationIsTheMainFormation` `BannerCarriersAllowed` `RanksToReleaseWhenAttacking` `UseSlowHordeMovement` `MeleeAttackLeashDistance` `MachineAllowed` `MachineType` `AlternateFormation` `BackUpMinDelayTime` `BackUpMaxDelayTime` `BackUpMinDistance` `BackUpMaxDistance` `BackupPercentage` `AttributeModifiers` `RanksThatStopAdvance` `RanksToJustFreeWhenAttacking` `NotComboFormation` `UsePorcupineBody` `UseMarchingAnims` `ForcedLocomotorSet` `UpdateWeaponSetFlagsOnHordeToo` `RankSplit` `SplitHordeNumber` `FrontAngle` `FlankedDelay` `IsPorcupineFormation` `MinimumHordeSize` `VisionRearOverride` `VisionSideOverride` `BannerCarrierMinLevel` `BannerCarrierDestroyHordeOnDeath` `BannerCarrierHordeDeathType` `LivingWorldOverloadTemplate` `RankNumber` `UnitType` `Position` `RevokedWeaponCondition` `GrantedWeaponCondition` `Target` `Result` `InitiateVoice` `FacingBonus` `AngleLimitCos` `InnerRange` `OuterRange` `OuterRangeBuildings`

## [ImmortalBody](ImmortalBody.md) (0)



## [LifetimeUpdate](LifetimeUpdate.md) (4)

`MinLifetime` `MaxLifetime` `WaitForWakeUp` `DeathType`

## [Locomotor](Locomotor.md) (0)



## [LocomotorSet](LocomotorSet.md) (0)



## [LocomotorTemplate](LocomotorTemplate.md) (98)

`Surfaces` `Speed` `SpeedDamaged` `MinSpeed` `TurnRate` `TurnRateDamaged` `Acceleration` `AccelerationDamaged` `Lift` `LiftDamaged` `Braking` `MinTurnSpeed` `TurnPivotOffset` `AllowAirborneMotiveForce` `PreferredHeight` `PreferredHeightDamping` `SpeedLimitZ` `ZAxisBehavior` `Appearance` `StickToGround` `GroupMovementPriority` `DownhillOnly` `MaxThrustAngle` `ThrustRoll` `ThrustWobbleRate` `ThrustMinWobble` `ThrustMaxWobble` `CloseEnoughDist` `CloseEnoughDist3D` `WanderWidthFactor` `WanderLengthFactor` `WanderAboutPointRadius` `AccelerationPitchLimit` `DecelerationPitchLimit` `BounceAmount` `PitchInDirectionOfZVelFactor` `PitchStiffness` `RollStiffness` `PitchDamping` `RollDamping` `UniformAxialDamping` `ForwardAccelerationPitchFactor` `LateralAccelerationRollFactor` `ForwardVelocityPitchFactor` `LateralVelocityRollFactor` `Apply2DFrictionWhenAirborne` `Extra2DFriction` `AirborneTargetingHeight` `LocomotorWorksWhenDead` `CirclingRadius` `HasSuspension` `CanMoveBackwards` `MaximumWheelExtension` `MaximumWheelCompression` `FrontWheelTurnAngle` `SlideIntoPlaceTime` `RudderCorrectionDegree` `RudderCorrectionRate` `ElevatorCorrectionDegree` `ElevatorCorrectionRate` `TurnTime` `TurnTimeDamaged` `SlowTurnRadius` `FastTurnRadius` `NonDirtyTransform` `PreferredAttackHeight` `AeleronCorrectionDegree` `AeleronCorrectionRate` `SwoopStandoffRadius` `SwoopStandoffHeight` `SwoopTerminalVelocity` `SwoopAccelerationRate` `SwoopSpeedTuningFactor` `FormationPriority` `BackingUpSpeed` `ChargeAvailable` `ChargeSpeed` `TurnThreshold` `TurnThresholdHS` `EnableHighSpeedTurnModelconditions` `UseTerrainSmoothing` `WaitForFormation` `MaxTurnWithoutReform` `AccDecTrigger` `WalkDistance` `MaxOverlappedHeight` `CrewPowered` `BackingUpStopWhenTurning` `BackingUpDistanceMin` `BackingUpDistanceMax` `BackingUpAngle` `LookAheadMult` `ScalesWalls` `ChargeIgnoresCondition` `BurningDeathRadius` `BurningDeathIsCavalry` `TurnWhileMoving` `RiverModifier`

## [MaxHealthUpgrade](MaxHealthUpgrade.md) (2)

`AddMaxHealth` `ChangeType`

## [OCLSpecialPower](OCLSpecialPower.md) (9)

`OCL` `CreateLocation` `ScriptedSpecialPowerOnly` `OCLAdjustPositionToPassable` `ReferenceObject` `UpgradeName` `ReEnableAntiCategory` `WeatherDuration` `ChangeWeather`

## [PhysicsBehavior](PhysicsBehavior.md) (22)

`Mass` `ShockResistance` `ShockMaxYaw` `ShockMaxPitch` `ShockMaxRoll` `ForwardFriction` `LateralFriction` `ZFriction` `AerodynamicFriction` `CenterOfMassOffset` `AllowBouncing` `KillWhenRestingOnGround` `AllowCollideForce` `FallHeightDamageFactor` `PitchRollYawFactor` `GravityMult` `ShockStandingTime` `ShockStunnedTimeLow` `ShockStunnedTimeHigh` `OrientToFlightPath` `FirstHeight` `SecondHeight`

## [ProductionSpeedBonus](ProductionSpeedBonus.md) (3)

`NumberOfFrames` `SpeedMulitplier` `Type`

## [ProductionUpdate](ProductionUpdate.md) (20)

`NumDoorAnimations` `DoorOpeningTime` `DoorWaitOpenTime` `DoorCloseTime` `ConstructionCompleteDuration` `MaxQueueEntries` `QuantityModifier` `DisabledTypesToProcess` `VeteranUnitsFromVeteranFactory` `SetBonusModelConditionOnSpeedBonus` `BonusForType` `SpeedBonusAudioLoop` `UnitInvulnerableTime` `GiveNoXP` `SpecialPrepModelconditionTime` `RequiredUpgrade` `CostMultiplier` `TimeMultiplier` `HeroPurchase` `HeroRevive`

## [RespawnBody](RespawnBody.md) (1)

`CanRespawn`

## [SiegeEngineContain](SiegeEngineContain.md) (16)

`ObjectStatusOfCrew` `Slots` `DamagePercentToUnits` `KillPassengersOnDeath` `AllowAlliesInside` `AllowEnemiesInside` `AllowNeutralInside` `CrewMax` `ExitDelay` `NumberOfExitPaths` `GoAggressiveOnExit` `TypeOneForWeaponSet` `EjectPassengersOnDeath` `ObjectStatusOfContained` `ShowPips` `SpeedPercentPerCrew`

## [SlowDeathBehavior](SlowDeathBehavior.md) (21)

`DeathFlags` `ProbabilityModifier` `ModifierBonusPerOverkillPercent` `SinkRate` `SinkDelay` `SinkDelayVariance` `DestructionDelay` `DestructionDelayVariance` `FlingForce` `FlingForceVariance` `FlingPitch` `FlingPitchVariance` `OCL` `FX` `Weapon` `FadeDelay` `FadeTime` `Sound` `DecayBeginTime` `ShadowWhenDead` `DoNotRandomizeMidpoint`

## [SpawnBehavior](SpawnBehavior.md) (15)

`SpawnNumber` `SpawnReplaceDelay` `SpawnTemplateName` `OneShot` `CanReclaimOrphans` `SpawnedRequireSpawner` `ExitByBudding` `InitialBurst` `AggregateHealth` `SlavesHaveFreeWill` `RespectCommandLimit` `KillSpawnsBasedOnModelConditionState` `ShareUpgrades` `FadeInTime` `SpawnInsideBuilding`

## [SpawnUnitBehavior](SpawnUnitBehavior.md) (3)

`UnitName` `UnitCommand` `SpawnOnce`

## [SpecialAbilityUpdate](SpecialAbilityUpdate.md) (48)

`SpecialPowerTemplate` `StartAbilityRange` `AbilityAbortRange` `PreparationTime` `PersistentPrepTime` `EffectDuration` `EffectValue` `DisableFXParticleSystem` `SpecialObject` `SpecialObjectAttachToBone` `MaxSpecialObjects` `SpecialObjectsPersistWhenOwnerDies` `AlwaysValidateSpecialObjects` `SpecialObjectsPersistent` `UniqueSpecialObjectTargets` `UnpackTime` `PackTime` `DoCaptureFX` `AwardXPForTriggering` `SkipPackingWithNoTarget` `FlipOwnerAfterUnpacking` `FleeRangeAfterCompletion` `PackSound` `UnpackSound` `TriggerSound` `PrepSoundLoop` `LoseStealthOnTrigger` `PreTriggerUnstealthTime` `ApproachRequiresLOS` `NeedToFaceTarget` `PersistenceRequiresRecharge` `ChargeAttackSpeedBoost` `Instant` `ContactPointOverride` `UnpackingVariation` `TriggerAttributeModifier` `AttributeModifierDuration` `KillAttributeModifierOnExit` `IgnoreFacingCheck` `EffectRange` `GrabPassengerHealGainPercent` `PersistentCount` `RejectedConditions` `RequiredConditions` `KillAttributeModifierOnRejected` `TriggerModelCondition` `TriggerModelConditionDuration` `FreezeAfterTriggerDuration`

## [SpecialPower](SpecialPower.md) (21)

`SpecialPowerTemplate` `StartsPaused` `UpdateModuleStartsAttack` `InitiateSound` `InitiateSound2` `AttributeModifier` `AttributeModifierAffectsSelf` `InitiateFX` `AntiCategory` `AttributeModifierRange` `AttributeModifierFX` `TriggerFX` `SetModelCondition` `SetModelConditionTime` `AvailableAtStart` `TargetAllSides` `AffectAllies` `AttributeModifierWeatherBased` `TargetEnemy` `OnTriggerRechargeSpecialPower` `DisableDuringAnimDuration`

## [StealthDetectorUpdate](StealthDetectorUpdate.md) (15)

`DetectionRate` `InitiallyDisabled` `DetectionRange` `CanDetectWhileGarrisoned` `CanDetectWhileContained` `ExtraRequiredKindOf` `PingSound` `LoudPingSound` `IRParticleSysName` `IRBrightParticleSysName` `IRGridParticleSysName` `IRBeaconParticleSysName` `IRParticleSysBone` `CancelOneRingEffect` `RequiredUpgrade`

## [StealthUpdate](StealthUpdate.md) (36)

`StealthDelay` `StealthForbiddenConditions` `HintDetectableConditions` `FriendlyOpacityMin` `FriendlyOpacityMax` `PulseFrequency` `MoveThresholdSpeed` `InnateStealth` `OrderIdleEnemiesToAttackMeUponReveal` `DisguisesAsTeam` `RevealDistanceFromTarget` `DisguiseFX` `DisguiseRevealFX` `DisguiseTransitionTime` `DisguiseRevealTransitionTime` `GrantedBySpecialPower` `EnemyDetectionEvaEvent` `OwnDetectionEvaEvent` `UseRiderStealth` `DetectedByAnyoneRange` `RemoveTerrainRestrictionOnUpgrade` `RevealWeaponSets` `StartsActive` `DetectedByFriendliesOnly` `VoiceMoveToStealthyArea` `VoiceEnterStateMoveToStealthyArea` `OneRingDelayOn` `OneRingDelayOff` `RingAnimTimeOn` `RingAnimTimeOff` `RingDelayAfterRemoving` `BecomeStealthedFX` `ExitStealthFX` `BecomeStealthedOneRingFX` `ExitStealthOneRingFX` `RequiredUpgradeNames`

## [StructureBody](StructureBody.md) (0)



## [SupplyCenterDockUpdate](SupplyCenterDockUpdate.md) (4)

`GrantTemporaryStealth` `BonusScience` `BonusScienceMultiplier` `ValueMultiplier`

## [SupplyTruckAIUpdate](SupplyTruckAIUpdate.md) (0)



## [SupplyWarehouseDockUpdate](SupplyWarehouseDockUpdate.md) (2)

`StartingBoxes` `DeleteWhenEmpty`

## [ToggleDeploySpecialAbilityUpdate](ToggleDeploySpecialAbilityUpdate.md) (4)

`SpecialPowerTemplate` `IgnoreFacingCheck` `SoundDeploy` `SoundUndeploy`

## [TransportAIUpdate](TransportAIUpdate.md) (0)



## [TransportContain](TransportContain.md) (37)

`PassengersAllowedToFire` `Slots` `HealthRegen%PerSec` `BurnedDeathToUnits` `ExitDelay` `GoAggressiveOnExit` `DoorOpenTime` `ScatterNearbyOnExit` `OrientLikeContainerOnExit` `KeepContainerVelocityOnExit` `ExitPitchRate` `ExitBone` `DestroyRidersWhoAreNotFreeToExit` `NumberOfExitPaths` `ArmedRidersUpgradeMyWeaponSet` `WeaponBonusPassedToPassengers` `DelayExitInAir` `ObjectStatusOfContained` `ShowPips` `TypeOneForWeaponSet` `TypeTwoForWeaponSet` `TypeOneForWeaponState` `TypeTwoForWeaponState` `KillPassengersOnDeath` `EjectPassengersOnDeath` `CanGrabStructure` `GrabWeapon` `FireGrabWeaponOnVictim` `ReleaseSnappyness` `ForceOrientationContainer` `CollidePickup` `AllowOwnPlayerInsideOverride` `FadePassengerOnEnter` `EnterFadeTime` `FadePassengerOnExit` `ExitFadeTime` `ConditionForEntry`

## [TunnelContain](TunnelContain.md) (9)

`TimeForFullHeal` `EntryPosition` `EntryOffset` `ExitOffset` `KillPassengersOnDeath` `ShowPips` `ExitDelay` `NumberOfExitPaths` `AllowOwnPlayerInsideOverride`

## [Upgrade](Upgrade.md) (0)



## [UpgradeDie](UpgradeDie.md) (0)



## [UpgradeTemplate](UpgradeTemplate.md) (26)

`Type` `DisplayName` `Tooltip` `BuildTime` `BuildCost` `ButtonImage` `ResearchSound` `UnitSpecificSound` `AcademyClassify` `Cursor` `PersistsInCampaign` `NoUpgradeDiscount` `UpgradeFX` `LocalPlayerGainsUpgradeEvaEvent` `AlliedPlayerGainsUpgradeEvaEvent` `EnemyPlayerGainsUpgradeEvaEvent` `LocalPlayerLosesUpgradeEvaEvent` `AlliedPlayerLosesUpgradeEvaEvent` `EnemyPlayerLosesUpgradeEvaEvent` `UseObjectTemplateForCostDiscount` `ResearchCompleteEvaEvent` `StrategicIcon` `SkirmishAIHeuristic` `SubUpgradeTemplateNames` `GroupName` `GroupOrder`

## [W3dDebrisDraw](W3dDebrisDraw.md) (0)



## [W3dDefaultDraw](W3dDefaultDraw.md) (0)



## [W3dHordeModelDraw](W3dHordeModelDraw.md) (4)

`AllowMultipleModels` `MaxRandomTextures` `MaxRandomAnimations` `MaxAnimFrameDelta`

## [W3dModelDraw](W3dModelDraw.md) (15)

`IgnoreConditionStates` `OkToChangeModelColor` `ReceivesDynamicLights` `ProjectileBoneFeedbackEnabledSlots` `AnimationsRequirePower` `ParticlesAttachedToAnimatedBones` `MinLODRequired` `ExtraPublicBone` `AttachToBoneInAnotherModule` `TrackMarks` `TrackMarksLeftBone` `TrackMarksRightBone` `InitialRecoilSpeed` `MaxRecoilDistance` `RecoilSettleSpeed`

## [W3dTankDraw](W3dTankDraw.md) (5)

`TreadDebrisLeft` `TreadDebrisRight` `TreadAnimationRate` `TreadDriveSpeedFraction` `TreadPivotSpeedFraction`

## [W3dTreeDraw](W3dTreeDraw.md) (19)

`ModelName` `TextureName` `DoTopple` `DoShadow` `ToppleFX` `BounceFX` `KillWhenFinishedToppling` `SinkDistance` `SinkTime` `MoveOutwardTime` `MoveInwardTime` `MoveOutwardDistanceFactor` `DarkeningFactor` `MorphTime` `TaintedTree` `FadeDistance` `FadeTarget` `MorphFX` `MorphTree`

## [WanderAIUpdate](WanderAIUpdate.md) (0)



## [Weapon](Weapon.md) (0)



## [WeaponBonusUpdate](WeaponBonusUpdate.md) (6)

`RequiredAffectKindOf` `ForbiddenAffectKindOf` `BonusDuration` `BonusDelay` `BonusRange` `BonusConditionType`

## [WeaponFireSpecialAbilityUpdate](WeaponFireSpecialAbilityUpdate.md) (9)

`WhichSpecialWeapon` `SkipContinue` `MustFinishAbility` `SpecialWeapon` `BusyForDuration` `PlayWeaponPreFireFX` `ApproachUntilMembersInRange` `ChainedButton` `NeedLivingTargets`

## [WeaponSet](WeaponSet.md) (0)



## [WeaponSetUpgrade](WeaponSetUpgrade.md) (1)

`WeaponCondition`

## [WeaponTemplate](WeaponTemplate.md) (107)

`PrimaryDamage` `PrimaryDamageRadius` `SecondaryDamage` `SecondaryDamageRadius` `ShockWaveAmount` `ShockWaveRadius` `ShockWaveTaperOff` `ScatterRadius` `ScatterRadiusVsInfantry` `ScatterTargetScalar` `ScatterTarget` `LeechRangeWeapon` `AttackRange` `MinimumAttackRange` `MinTargetPitch` `MaxTargetPitch` `WeaponSpeed` `MinWeaponSpeed` `MaxWeaponSpeed` `ScaleWeaponSpeed` `WeaponRecoil` `FireFX` `PlayFXWhenStealthed` `FireOCL` `ProjectileStreamName` `ProjectileDetonationFX` `ProjectileDetonationOCL` `ProjectileExhaust` `ProjectileSelf` `ProjectileCollidesWith` `FireSound` `FireSoundLoopTime` `SuspendFXDelay` `ShotsPerBarrel` `ClipSize` `AutoReloadWhenIdle` `AutoReloadsClip` `ContinuousFireOne` `ContinuousFireTwo` `ContinuousFireCoast` `PreAttackDelay` `PreAttackType` `ContinueAttackRange` `AcceptableAimDelta` `HitPercentage` `PreAttackRandomAmount` `IsAimingWeapon` `FXTrigger` `HitStoredTarget` `PreferredTargetBone` `MeleeWeapon` `IdleAfterFiringDelay` `HitPassengerPercentage` `CanBeDodged` `OverrideVoiceAttackSound` `NoVictimNeeded` `CanFireWhileMoving` `RequireFollowThru` `ScatterIndependently` `PreAttackFX` `AimDirection` `HoldAfterFiringDelay` `FinishAttackOnceStarted` `ShareTimers` `DisableScatterForTargetsOnWall` `ShouldPlayUnderAttackEvaEvent` `CanSwoop` `PassengerProportionalAttack` `MaxAttackPassengers` `ChaseWeapon` `CanFireWhileCharging` `IgnoreLinearFirstTarget` `ForceDisplayPercentReady` `RotatingTurret` `RangeBonusMinHeight` `RangeBonus` `RangeBonusPerFoot` `FireFlankFX` `InstantLoadClipOnActivate` `BombardType` `OverrideVoiceEnterStateAttackSound` `HoldDuringReload` `LockWhenUsing` `UseInnateAttributes` `AntiMask` `ShowsAmmoPips` `LaserName` `LaserBoneName` `DamageDealtAtSelfPosition` `RequestAssistRange` `AllowAttackGarrisonedBldgs` `CapableOfFollowingWaypoints` `HistoricBonusTime` `HistoricBonusCount` `HistoricBonusRadius` `HistoricBonusWeapon` `MissileCallsOnDie` `FiringDuration` `AntiSmallMissile` `AntiProjectile` `AntiAirborneVehicle` `AntiAirborneInfantry` `AntiGround` `AntiBallisticMissile` `AntiMine` `AntiStructure` `AntiAirborneMonster`

## [WorkerAIUpdate](WorkerAIUpdate.md) (8)

`RepairHealthPercentPerSecond` `BoredTime` `BoredRange` `UpgradedSupplyBoost` `HarvestTrees` `HarvestActivationRange` `HarvestPreparationTime` `HarvestActionTime`

