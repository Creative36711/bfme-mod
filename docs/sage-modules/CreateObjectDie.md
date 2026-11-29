# CreateObjectDie

`CreateObjectDieModuleData` : `DieModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Die/CreateObjectDie.cs`

| поле | тип | пояснение |
|---|---|---|
| `CreationList` | ParseObjectCreationListReference |  |
| `TransferPreviousHealth` | да/нет |  |
| `DebrisPortionOfSelf` | ссылка на ассет |  |
| `UpgradeRequired` | ParseAssetReferenceArray |  |

```ini
Behavior = CreateObjectDie ModuleTag_Example
    CreationList = ...
    TransferPreviousHealth = No
    DebrisPortionOfSelf = FX_Foo
    UpgradeRequired = ...
End
```
