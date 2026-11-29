# HordeContain

`HordeContainModuleData` : `BehaviorModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Contain/HordeContain.cs`

| поле | тип | пояснение |
|---|---|---|
| `ObjectStatusOfContained` | набор флагов |  |
| `InitialPayload` |  |  |
| `Slots` | целое |  |
| `PassengerFilter` |  |  |
| `ShowPips` | да/нет |  |
| `ThisFormationIsTheMainFormation` | да/нет |  |
| `BannerCarriersAllowed` | ParseAssetReferenceArray |  |
| `BannerCarrierPosition` |  |  |
| `RankInfo` |  |  |
| `RanksToReleaseWhenAttacking` | ParseIntegerArray |  |
| `ComboHordes` |  |  |
| `ComboHorde` |  |  |
| `UseSlowHordeMovement` | да/нет |  |
| `MeleeAttackLeashDistance` | целое |  |
| `MachineAllowed` | да/нет |  |
| `MachineType` | ссылка на ассет |  |
| `AlternateFormation` | ссылка на ассет |  |
| `BackUpMinDelayTime` | целое |  |
| `BackUpMaxDelayTime` | целое |  |
| `BackUpMinDistance` | целое |  |
| `BackUpMaxDistance` | целое |  |
| `BackupPercentage` | число |  |
| `AttributeModifiers` | ParseAssetReferenceArray |  |
| `RanksThatStopAdvance` | целое |  |
| `RanksToJustFreeWhenAttacking` | целое |  |
| `NotComboFormation` | да/нет |  |
| `UsePorcupineBody` | да/нет |  |
| `SplitHorde` |  |  |
| `UseMarchingAnims` | да/нет |  |
| `ForcedLocomotorSet` | одно значение из списка |  |
| `UpdateWeaponSetFlagsOnHordeToo` | да/нет |  |
| `RankSplit` | да/нет |  |
| `SplitHordeNumber` | целое |  |
| `FrontAngle` | число |  |
| `FlankedDelay` | целое |  |
| `MeleeBehavior` |  |  |
| `IsPorcupineFormation` | да/нет |  |
| `MinimumHordeSize` | целое |  |
| `VisionRearOverride` | процент |  |
| `VisionSideOverride` | процент |  |
| `BannerCarrierMinLevel` | целое |  |
| `BannerCarrierDestroyHordeOnDeath` | да/нет |  |
| `BannerCarrierHordeDeathType` | набор флагов |  |
| `LivingWorldOverloadTemplate` | ссылка на ассет |  |
| `RankNumber` | целое |  |
| `UnitType` | ParseObjectReference |  |
| `Position` | ParseVector2 |  |
| `RevokedWeaponCondition` | одно значение из списка |  |
| `GrantedWeaponCondition` | одно значение из списка |  |
| `Leader` |  |  |
| `Target` | ParseIdentifier |  |
| `Result` | ParseIdentifier |  |
| `InitiateVoice` | ссылка на ассет |  |
| `FacingBonus` | число |  |
| `AngleLimitCos` | число |  |
| `InnerRange` | целое |  |
| `OuterRange` | целое |  |
| `OuterRangeBuildings` | целое |  |

```ini
Behavior = HordeContain ModuleTag_Example
    ObjectStatusOfContained = ...
    InitialPayload = ...
    Slots = 1
    PassengerFilter = ...
    ShowPips = No
    ThisFormationIsTheMainFormation = No
End
```
