# SpecialAbilityUpdate

`SpecialAbilityUpdateModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/SpecialAbilityUpdate/SpecialAbilityUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `SpecialPowerTemplate` | ссылка на ассет |  |
| `StartAbilityRange` | число |  |
| `AbilityAbortRange` | число |  |
| `PreparationTime` | целое |  |
| `PersistentPrepTime` | целое |  |
| `EffectDuration` | целое |  |
| `EffectValue` | целое |  |
| `DisableFXParticleSystem` | ссылка на ассет |  |
| `SpecialObject` | ссылка на ассет |  |
| `SpecialObjectAttachToBone` | ParseBoneName |  |
| `MaxSpecialObjects` | целое |  |
| `SpecialObjectsPersistWhenOwnerDies` | да/нет |  |
| `AlwaysValidateSpecialObjects` | да/нет |  |
| `SpecialObjectsPersistent` | да/нет |  |
| `UniqueSpecialObjectTargets` | да/нет |  |
| `UnpackTime` | целое |  |
| `PackTime` | целое |  |
| `DoCaptureFX` | да/нет |  |
| `AwardXPForTriggering` | целое |  |
| `SkipPackingWithNoTarget` | да/нет |  |
| `FlipOwnerAfterUnpacking` | да/нет |  |
| `FleeRangeAfterCompletion` | число |  |
| `PackSound` | ссылка на ассет |  |
| `UnpackSound` | ссылка на ассет |  |
| `TriggerSound` | ссылка на ассет |  |
| `PrepSoundLoop` | ссылка на ассет |  |
| `LoseStealthOnTrigger` | да/нет |  |
| `PreTriggerUnstealthTime` | целое |  |
| `ApproachRequiresLOS` | да/нет |  |
| `NeedToFaceTarget` | да/нет |  |
| `PersistenceRequiresRecharge` | да/нет |  |
| `ChargeAttackSpeedBoost` | да/нет |  |
| `Instant` | да/нет |  |
| `CustomAnimAndDuration` |  |  |
| `ContactPointOverride` | одно значение из списка |  |
| `UnpackingVariation` | целое |  |
| `TriggerAttributeModifier` | ParseIdentifier |  |
| `AttributeModifierDuration` | целое |  |
| `KillAttributeModifierOnExit` | да/нет |  |
| `IgnoreFacingCheck` | да/нет |  |
| `EffectRange` | целое |  |
| `GrabPassengerAnimAndDuration` |  |  |
| `GrabPassengerHealGainPercent` | число |  |
| `PersistentCount` | целое |  |
| `RejectedConditions` | набор флагов |  |
| `RequiredConditions` | набор флагов |  |
| `KillAttributeModifierOnRejected` | да/нет |  |
| `TriggerModelCondition` | ParseAttributeEnum |  |
| `TriggerModelConditionDuration` | целое |  |
| `FreezeAfterTriggerDuration` | целое |  |

```ini
Behavior = SpecialAbilityUpdate ModuleTag_Example
    SpecialPowerTemplate = FX_Foo
    StartAbilityRange = 1.0
    AbilityAbortRange = 1.0
    PreparationTime = 1
    PersistentPrepTime = 1
    EffectDuration = 1
End
```
