# StealthUpdate

`StealthUpdateModuleData` : `BehaviorModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/StealthUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `StealthDelay` | целое |  |
| `StealthForbiddenConditions` | набор флагов |  |
| `HintDetectableConditions` | набор флагов |  |
| `FriendlyOpacityMin` | процент |  |
| `FriendlyOpacityMax` | процент |  |
| `PulseFrequency` | целое |  |
| `MoveThresholdSpeed` | целое |  |
| `InnateStealth` | да/нет |  |
| `OrderIdleEnemiesToAttackMeUponReveal` | да/нет |  |
| `DisguisesAsTeam` | да/нет |  |
| `RevealDistanceFromTarget` | число |  |
| `DisguiseFX` | ссылка на ассет |  |
| `DisguiseRevealFX` | ссылка на ассет |  |
| `DisguiseTransitionTime` | целое |  |
| `DisguiseRevealTransitionTime` | целое |  |
| `GrantedBySpecialPower` | да/нет |  |
| `EnemyDetectionEvaEvent` | ссылка на ассет |  |
| `OwnDetectionEvaEvent` | ссылка на ассет |  |
| `UseRiderStealth` | да/нет |  |
| `DetectedByAnyoneRange` | число |  |
| `RemoveTerrainRestrictionOnUpgrade` | строка |  |
| `RevealWeaponSets` | ParseEnumFlags |  |
| `StartsActive` | да/нет |  |
| `DetectedByFriendliesOnly` | да/нет |  |
| `VoiceMoveToStealthyArea` | ссылка на ассет |  |
| `VoiceEnterStateMoveToStealthyArea` | ссылка на ассет |  |
| `OneRingDelayOn` | целое |  |
| `OneRingDelayOff` | целое |  |
| `RingAnimTimeOn` | целое |  |
| `RingAnimTimeOff` | целое |  |
| `RingDelayAfterRemoving` | целое |  |
| `BecomeStealthedFX` | ссылка на ассет |  |
| `ExitStealthFX` | ссылка на ассет |  |
| `BecomeStealthedOneRingFX` | ссылка на ассет |  |
| `ExitStealthOneRingFX` | ссылка на ассет |  |
| `RequiredUpgradeNames` | ParseAssetReferenceArray |  |

```ini
Behavior = StealthUpdate ModuleTag_Example
    StealthDelay = 1
    StealthForbiddenConditions = ...
    HintDetectableConditions = ...
    FriendlyOpacityMin = ...
    FriendlyOpacityMax = ...
    PulseFrequency = 1
End
```
