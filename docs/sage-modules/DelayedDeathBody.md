# DelayedDeathBody

`DelayedDeathBodyModuleData` : `ActiveBodyModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Body/DelayedDeathBody.cs`

| поле | тип | пояснение |
|---|---|---|
| `DelayedDeathTime` | целое |  |
| `CanRespawn` | да/нет |  |
| `DoHealthCheck` | да/нет |  |
| `ImmortalUntilDeathTime` | да/нет |  |
| `DelayedDeathPrerequisiteUpgrade` | ссылка на ассет |  |
| `InvulnerableFX` | ссылка на ассет |  |
| `PermanentlyKilledByFilter` |  |  |

```ini
Behavior = DelayedDeathBody ModuleTag_Example
    DelayedDeathTime = 1
    CanRespawn = No
    DoHealthCheck = No
    ImmortalUntilDeathTime = No
    DelayedDeathPrerequisiteUpgrade = FX_Foo
    InvulnerableFX = FX_Foo
End
```
