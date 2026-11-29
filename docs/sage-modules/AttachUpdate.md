# AttachUpdate

`AttachUpdateModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/AttachUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `ObjectFilter` |  |  |
| `ScanRange` | целое |  |
| `ParentStatus` | одно значение из списка |  |
| `ParentOwnerAttachmentEvaEvent` | ссылка на ассет |  |
| `ParentEnemyAttachmentEvaEvent` | ссылка на ассет |  |
| `ParentOwnerDiedEvaEvent` | ссылка на ассет |  |
| `AlwaysTeleport` | да/нет |  |
| `AnchorToTopOfGeometry` | да/нет |  |

```ini
Behavior = AttachUpdate ModuleTag_Example
    ObjectFilter = ...
    ScanRange = 1
    ParentStatus = ...
    ParentOwnerAttachmentEvaEvent = FX_Foo
    ParentEnemyAttachmentEvaEvent = FX_Foo
    ParentOwnerDiedEvaEvent = FX_Foo
End
```
