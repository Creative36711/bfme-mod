# fixtures

`playertemplate.big` — синтетический архив (не файл игры!), собранный для тестов:
внутри один `data\ini\playertemplate.ini` с блоком `PlayerTemplate FactionIsengard`
(`StartMoney`, `BuildableHeroesMP`). Нужен, чтобы проверять чтение INI из `.big`
и генерацию патч-архива без доступа к установке игры.
