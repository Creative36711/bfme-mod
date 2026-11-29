# SpecialPower

`SpecialPowerModuleData` : `BehaviorModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/SpecialPower/SpecialPower.cs`

| поле | тип | пояснение |
|---|---|---|
| `SpecialPowerTemplate` | ParseSpecialPowerReference |  |
| `StartsPaused` | да/нет |  |
| `UpdateModuleStartsAttack` | да/нет |  |
| `InitiateSound` | ссылка на ассет |  |
| `InitiateSound2` | ссылка на ассет |  |
| `AttributeModifier` | ссылка на ассет |  |
| `AttributeModifierAffectsSelf` | да/нет |  |
| `InitiateFX` | ссылка на ассет |  |
| `AntiCategory` | одно значение из списка |  |
| `AttributeModifierRange` | число |  |
| `AttributeModifierFX` | ссылка на ассет |  |
| `TriggerFX` | ссылка на ассет |  |
| `SetModelCondition` | ParseAttributeEnum |  |
| `SetModelConditionTime` | число |  |
| `AttributeModifierAffects` |  |  |
| `AvailableAtStart` | да/нет |  |
| `TargetAllSides` | да/нет |  |
| `AffectAllies` | да/нет |  |
| `AttributeModifierWeatherBased` | да/нет |  |
| `TargetEnemy` | да/нет |  |
| `OnTriggerRechargeSpecialPower` | ссылка на ассет |  |
| `DisableDuringAnimDuration` | да/нет |  |
| `RequirementsFilterMPSkirmish` |  |  |
| `RequirementsFilterStrategic` |  |  |

```ini
Behavior = SpecialPower ModuleTag_Example
    SpecialPowerTemplate = ...
    StartsPaused = No
    UpdateModuleStartsAttack = No
    InitiateSound = FX_Foo
    InitiateSound2 = FX_Foo
    AttributeModifier = FX_Foo
End
```
