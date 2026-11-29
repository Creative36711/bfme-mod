# UpgradeTemplate

`UpgradeTemplate` : `BaseAsset`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/UpgradeTemplate.cs`

| поле | тип | пояснение |
|---|---|---|
| `Type` | одно значение из списка |  |
| `DisplayName` | ParseLocalizedStringKey |  |
| `Tooltip` | ParseLocalizedStringKey |  |
| `BuildTime` | ParseTimeSecondsToLogicFrames |  |
| `BuildCost` | число |  |
| `ButtonImage` | ParseMappedImageReference |  |
| `ResearchSound` | ParseAudioEventReference |  |
| `UnitSpecificSound` | ссылка на ассет |  |
| `AcademyClassify` | одно значение из списка |  |
| `Cursor` | ссылка на ассет |  |
| `PersistsInCampaign` | да/нет |  |
| `NoUpgradeDiscount` | да/нет |  |
| `UpgradeFX` | ссылка на ассет |  |
| `LocalPlayerGainsUpgradeEvaEvent` | ссылка на ассет |  |
| `AlliedPlayerGainsUpgradeEvaEvent` | ссылка на ассет |  |
| `EnemyPlayerGainsUpgradeEvaEvent` | ссылка на ассет |  |
| `LocalPlayerLosesUpgradeEvaEvent` | ссылка на ассет |  |
| `AlliedPlayerLosesUpgradeEvaEvent` | ссылка на ассет |  |
| `EnemyPlayerLosesUpgradeEvaEvent` | ссылка на ассет |  |
| `UseObjectTemplateForCostDiscount` | ссылка на ассет |  |
| `ResearchCompleteEvaEvent` | ссылка на ассет |  |
| `RequiredObjectFilter` |  |  |
| `StrategicIcon` | ссылка на ассет |  |
| `SkirmishAIHeuristic` | одно значение из списка |  |
| `SubUpgradeTemplateNames` | ParseAssetReferenceArray |  |
| `GroupName` | строка |  |
| `GroupOrder` | целое |  |

```ini
Behavior = UpgradeTemplate ModuleTag_Example
    Type = ...
    DisplayName = ...
    Tooltip = ...
    BuildTime = ...
    BuildCost = 1.0
    ButtonImage = ...
End
```
