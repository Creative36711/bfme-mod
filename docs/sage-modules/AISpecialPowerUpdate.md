# AISpecialPowerUpdate

`AISpecialPowerUpdateModuleData` : `AIUpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/AIUpdate/AISpecialPowerUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `CommandButtonName` | ParseIdentifier |  |
| `SpecialPowerAIType` | одно значение из списка |  |
| `SpecialPowerRadius` | число |  |
| `SpecialPowerRange` | целое |  |
| `SpellMakesAStructure` | да/нет |  |
| `RandomizeTargetLocation` | да/нет |  |

```ini
Behavior = AISpecialPowerUpdate ModuleTag_Example
    CommandButtonName = ...
    SpecialPowerAIType = ...
    SpecialPowerRadius = 1.0
    SpecialPowerRange = 1
    SpellMakesAStructure = No
    RandomizeTargetLocation = No
End
```
