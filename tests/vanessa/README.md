# Автоматическое снятие скриншотов через Vanessa Automation

Каталог содержит кроссплатформенные сценарии **Vanessa Automation** (Windows и Linux) для автоматического прохода по UI инструментов подсистемы и сохранения скриншотов в разрешении **1280 × 720** для сайта документации (`website/`).

Управление размером окна `TestClient` и снятие обрезанных скриншотов выполняется через встроенную в Vanessa Automation внешнюю компоненту **`VanessaExt`** (`WindowsControl`) без PowerShell, `xdotool` и других внешних утилит.

## Структура

- `features/metadata-navigator-screenshots.feature` — сценарий прохода по всему функционалу `УИ_НавигаторПоМетаданным`
- `libs/screenshots.feature` — библиотека экспортных шагов (`@ExportScenarios`) для изменения размера окна и сохранения скриншотов через `VanessaExt`:
  - `И я выставляю размер окна клиента тестирования для скриншотов`
  - `И я сохраняю скриншот окна в файл "<путь>"`
  - `И я сохраняю скриншот диалога в файл "<путь>"`
- `scripts/capture-config.example.json` — пример конфига разрешения (`width`, `height`) и отступов обрезки панелей 1С (`cropTop`, `cropLeft`, `cropRight`, `cropBottom`); для локальной настройки скопируйте в `capture-config.json` (в `.gitignore`)
- `vanessa-params.example.json` — пример параметров запуска Vanessa Automation (`VAParams.json`); для локальной настройки скопируйте в `vanessa-params.json` (в `.gitignore`)

## Требования

1. Установленная платформа 1С:Предприятие 8.3+ (`1cv8c`).
2. Скачанная внешняя обработка [Vanessa Automation](https://github.com/Pr-Mex/vanessa-automation/releases) (`vanessa-automation-single.epf`).
3. Информационная база с подключённой подсистемой `Универсальные инструменты` и выделенный «чистый» пользователь (например, `ТестСкриншотов` с полными правами), чтобы пользовательские настройки форм не влияли на кадры.

## Настройка перед запуском

1. Скопируйте `tests/vanessa/vanessa-params.example.json` в `tests/vanessa/vanessa-params.json` (в `.gitignore`):
   - в `КлиентыТестирования` укажите путь к вашей базе (`ПутьКИнфобазе`) и учётные данные (`ДопПараметры`);
   - в секции `GlobalVars` укажите корень документации инструментов (`КаталогДокументацииИнструментов`, по умолчанию `website/docs/tools`), путь к конфигу обрезки (`ПутьККонфигуСкриншотов`) и имена показательных объектов вашей конфигурации. Сам `.feature`-файл править не нужно.
2. При необходимости скопируйте `tests/vanessa/scripts/capture-config.example.json` в `tests/vanessa/scripts/capture-config.json` (в `.gitignore`) и задайте отступы обрезки панелей Такси (`cropTop`, `cropLeft`, `cropRight`, `cropBottom`). По умолчанию используются `0` (окно без обрезки).
3. Убедитесь, что в `conf.cfg` отключена защита от опасных действий для тестовой базы (`DisableUnsafeActionProtection=.*`).

## Запуск

Рекомендуется запускать `TestManager` на пустой служебной файловой базе (например, `build/va-manager-db`), чтобы избежать стартовых окон прикладной конфигурации.

### Windows

```powershell
& "C:\Program Files\1cv8\8.5.x.xxxx\bin\1cv8c.exe" `
  /F"./build/va-manager-db" `
  /TestManager `
  /Execute "./build/vanessa/vanessa-automation-single.epf" `
  /C"StartFeaturePlayer;VAParams=./tests/vanessa/vanessa-params.json" `
  /DisableStartupDialogs /DisableStartupMessages
```

### Linux (X11 / Xvfb)

```bash
xvfb-run -a -s "-screen 0 1600x1000x24" 1cv8c \
  /F"./build/va-manager-db" \
  /TestManager \
  /Execute "./build/vanessa/vanessa-automation-single.epf" \
  /C"StartFeaturePlayer;VAParams=./tests/vanessa/vanessa-params.json" \
  /DisableStartupDialogs /DisableStartupMessages
```

Готовые скриншоты сохранятся в `<КаталогДокументацииИнструментов>/development-tools/metadata-navigator/img/`.
