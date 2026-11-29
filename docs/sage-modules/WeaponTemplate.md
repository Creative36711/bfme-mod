# WeaponTemplate

`WeaponTemplate` : `BaseAsset`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Weapon/WeaponTemplate.cs`

| поле | тип | пояснение |
|---|---|---|
| `PrimaryDamage` | число |  |
| `PrimaryDamageRadius` | число |  |
| `SecondaryDamage` | число |  |
| `SecondaryDamageRadius` | число |  |
| `ShockWaveAmount` | число |  |
| `ShockWaveRadius` | число |  |
| `ShockWaveTaperOff` | число |  |
| `ScatterRadius` | число |  |
| `ScatterRadiusVsInfantry` | число |  |
| `ScatterTargetScalar` | число |  |
| `ScatterTarget` | ParseVector2 |  |
| `LeechRangeWeapon` | да/нет |  |
| `AttackRange` | число |  |
| `MinimumAttackRange` | число |  |
| `MinTargetPitch` | целое |  |
| `MaxTargetPitch` | целое |  |
| `WeaponSpeed` | ParseVelocityToLogicFrames |  |
| `MinWeaponSpeed` | ParseVelocityToLogicFrames |  |
| `MaxWeaponSpeed` | целое |  |
| `ScaleWeaponSpeed` | да/нет |  |
| `WeaponRecoil` | целое |  |
| `FireFX` | ParseFXListReference |  |
| `PlayFXWhenStealthed` | да/нет |  |
| `FireOCL` | ссылка на ассет |  |
| `VeterancyFireFX` |  |  |
| `ProjectileStreamName` | ссылка на ассет |  |
| `ProjectileDetonationFX` | ParseFXListReference |  |
| `ProjectileDetonationOCL` | ссылка на ассет |  |
| `ProjectileExhaust` | ссылка на ассет |  |
| `VeterancyProjectileExhaust` |  |  |
| `ProjectileFilterInContainer` |  |  |
| `ProjectileSelf` | да/нет |  |
| `ProjectileCollidesWith` | ParseEnumFlags |  |
| `FireSound` | ParseAudioEventReference |  |
| `FireSoundLoopTime` | целое |  |
| `SuspendFXDelay` | целое |  |
| `RadiusDamageAffects` |  |  |
| `DelayBetweenShots` |  |  |
| `ShotsPerBarrel` | целое |  |
| `ClipSize` | целое |  |
| `ClipReloadTime` |  |  |
| `AutoReloadWhenIdle` | время, мс |  |
| `AutoReloadsClip` | одно значение из списка |  |
| `ContinuousFireOne` | целое |  |
| `ContinuousFireTwo` | целое |  |
| `ContinuousFireCoast` | целое |  |
| `PreAttackDelay` | время, мс |  |
| `PreAttackType` | одно значение из списка |  |
| `ContinueAttackRange` | целое |  |
| `AcceptableAimDelta` | число |  |
| `HitPercentage` | процент |  |
| `PreAttackRandomAmount` | целое |  |
| `IsAimingWeapon` | да/нет |  |
| `FXTrigger` | ParseEnumFlags |  |
| `HitStoredTarget` | да/нет |  |
| `PreferredTargetBone` | ссылка на ассет |  |
| `MeleeWeapon` | да/нет |  |
| `IdleAfterFiringDelay` | время, мс |  |
| `HitPassengerPercentage` | процент |  |
| `CanBeDodged` | да/нет |  |
| `OverrideVoiceAttackSound` | ссылка на ассет |  |
| `NoVictimNeeded` | да/нет |  |
| `CanFireWhileMoving` | да/нет |  |
| `RequireFollowThru` | да/нет |  |
| `ScatterIndependently` | да/нет |  |
| `PreAttackFX` | ссылка на ассет |  |
| `AimDirection` | число |  |
| `HoldAfterFiringDelay` | целое |  |
| `FinishAttackOnceStarted` | да/нет |  |
| `ShareTimers` | да/нет |  |
| `DisableScatterForTargetsOnWall` | да/нет |  |
| `ShouldPlayUnderAttackEvaEvent` | да/нет |  |
| `CanSwoop` | да/нет |  |
| `PassengerProportionalAttack` | да/нет |  |
| `MaxAttackPassengers` | целое |  |
| `ChaseWeapon` | да/нет |  |
| `CanFireWhileCharging` | да/нет |  |
| `IgnoreLinearFirstTarget` | да/нет |  |
| `LinearTarget` |  |  |
| `ForceDisplayPercentReady` | да/нет |  |
| `RotatingTurret` | да/нет |  |
| `RangeBonusMinHeight` | целое |  |
| `RangeBonus` | целое |  |
| `RangeBonusPerFoot` | целое |  |
| `FireFlankFX` | ссылка на ассет |  |
| `InstantLoadClipOnActivate` | да/нет |  |
| `BombardType` | да/нет |  |
| `OverrideVoiceEnterStateAttackSound` | ссылка на ассет |  |
| `HoldDuringReload` | да/нет |  |
| `LockWhenUsing` | да/нет |  |
| `UseInnateAttributes` | да/нет |  |
| `AntiMask` | ParseEnumFlags |  |
| `ShowsAmmoPips` | да/нет |  |
| `LaserName` | ссылка на ассет |  |
| `LaserBoneName` | ParseBoneName |  |
| `DamageDealtAtSelfPosition` | да/нет |  |
| `RequestAssistRange` | целое |  |
| `AllowAttackGarrisonedBldgs` | да/нет |  |
| `CapableOfFollowingWaypoints` | да/нет |  |
| `WeaponBonus` |  |  |
| `HistoricBonusTime` | целое |  |
| `HistoricBonusCount` | целое |  |
| `HistoricBonusRadius` | целое |  |
| `HistoricBonusWeapon` | ссылка на ассет |  |
| `MissileCallsOnDie` | да/нет |  |
| `FiringDuration` | время, мс |  |
| `AntiSmallMissile` | да/нет |  |
| `AntiProjectile` | да/нет |  |
| `AntiAirborneVehicle` | да/нет |  |
| `AntiAirborneInfantry` | да/нет |  |
| `AntiGround` | да/нет |  |
| `AntiBallisticMissile` | да/нет |  |
| `AntiMine` | да/нет |  |
| `AntiStructure` | да/нет |  |
| `AntiAirborneMonster` | да/нет |  |
| `ProjectileNugget` |  |  |
| `DamageNugget` |  |  |
| `MetaImpactNugget` |  |  |
| `SpecialModelConditionNugget` |  |  |
| `ParalyzeNugget` |  |  |
| `HordeAttackNugget` |  |  |
| `SpawnAndFadeNugget` |  |  |
| `AttributeModifierNugget` |  |  |
| `DamageFieldNugget` |  |  |
| `GrabNugget` |  |  |
| `DOTNugget` |  |  |
| `SlaveAttackNugget` |  |  |
| `FireLogicNugget` |  |  |
| `EmotionWeaponNugget` |  |  |
| `OpenGateNugget` |  |  |
| `WeaponOCLNugget` |  |  |
| `LuaEventNugget` |  |  |
| `DamageContainedNugget` |  |  |
| `StealMoneyNugget` |  |  |
| `ClearNuggets` |  |  |

```ini
Behavior = WeaponTemplate ModuleTag_Example
    PrimaryDamage = 1.0
    PrimaryDamageRadius = 1.0
    SecondaryDamage = 1.0
    SecondaryDamageRadius = 1.0
    ShockWaveAmount = 1.0
    ShockWaveRadius = 1.0
End
```
