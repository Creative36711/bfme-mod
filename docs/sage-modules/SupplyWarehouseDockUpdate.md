# SupplyWarehouseDockUpdate

`SupplyWarehouseDockUpdateModuleData` : `DockUpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/SupplyWarehouseDockUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `StartingBoxes` | целое | Used to determine the visual representation of a full warehouse. |
| `DeleteWhenEmpty` | да/нет | True if warehouse should be deleted when depleted. |

```ini
Behavior = SupplyWarehouseDockUpdate ModuleTag_Example
    StartingBoxes = 1
    DeleteWhenEmpty = No
End
```
