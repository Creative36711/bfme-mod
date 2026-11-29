# OCLSpecialPower

`OCLSpecialPowerModuleData` : `SpecialPowerModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/SpecialPower/OCLSpecialPower.cs`

| поле | тип | пояснение |
|---|---|---|
| `OCL` | ParseObjectCreationListReference |  |
| `UpgradeOCL` |  |  |
| `CreateLocation` | одно значение из списка |  |
| `ScriptedSpecialPowerOnly` | да/нет |  |
| `OCLAdjustPositionToPassable` | да/нет |  |
| `ReferenceObject` | ссылка на ассет |  |
| `UpgradeName` | ParseIdentifier |  |
| `NearestSecondaryObjectFilter` |  |  |
| `ReEnableAntiCategory` | да/нет |  |
| `WeatherDuration` | целое |  |
| `ChangeWeather` | одно значение из списка |  |

```ini
Behavior = OCLSpecialPower ModuleTag_Example
    OCL = ...
    UpgradeOCL = ...
    CreateLocation = ...
    ScriptedSpecialPowerOnly = No
    OCLAdjustPositionToPassable = No
    ReferenceObject = FX_Foo
End
```
