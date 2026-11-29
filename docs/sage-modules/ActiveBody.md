# ActiveBody

`ActiveBodyModuleData` : `BodyModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Body/ActiveBody.cs`

| поле | тип | пояснение |
|---|---|---|
| `MaxHealth` | число |  |
| `InitialHealth` | число |  |
| `MaxHealthDamaged` | число |  |
| `MaxHealthReallyDamaged` | число |  |
| `RecoveryTime` | число |  |
| `SubdualDamageCap` | число |  |
| `SubdualDamageHealRate` | время, мс |  |
| `SubdualDamageHealAmount` | число |  |
| `GrabObject` | ссылка на ассет |  |
| `GrabOffset` | ParsePoint |  |
| `DamageCreationList` |  |  |
| `GrabFX` | ссылка на ассет |  |
| `GrabDamage` | целое |  |
| `CheerRadius` | целое |  |
| `DodgePercent` | процент |  |
| `UseDefaultDamageSettings` | да/нет |  |
| `EnteringDamagedTransitionTime` | целое |  |
| `HealingBuffFx` | ссылка на ассет |  |
| `BurningDeathBehavior` | да/нет |  |
| `BurningDeathFX` | ссылка на ассет |  |
| `DamagedAttributeModifier` | ссылка на ассет |  |
| `ReallyDamagedAttributeModifier` | ссылка на ассет |  |

```ini
Behavior = ActiveBody ModuleTag_Example
    MaxHealth = 1.0
    InitialHealth = 1.0
    MaxHealthDamaged = 1.0
    MaxHealthReallyDamaged = 1.0
    RecoveryTime = 1.0
    SubdualDamageCap = 1.0
End
```
