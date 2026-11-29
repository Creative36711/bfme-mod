# CommandSetUpgrade

`CommandSetUpgradeModuleData` : `UpgradeModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Upgrade/CommandSetUpgrade.cs`

| поле | тип | пояснение |
|---|---|---|
| `RemovesUpgrades` | ParseUpgradeReferenceArray |  |
| `CommandSet` | ParseCommandSetReference |  |
| `CommandSetAlt` | ParseCommandSetReference |  |
| `TriggerAlt` | ссылка на ассет |  |

```ini
Behavior = CommandSetUpgrade ModuleTag_Example
    RemovesUpgrades = ...
    CommandSet = ...
    CommandSetAlt = ...
    TriggerAlt = FX_Foo
End
```
