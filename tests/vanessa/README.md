# Автоматическое снятие скриншотов через Vanessa Automation

Каталог содержит сценарии Vanessa Automation (VA) для автоматического прохода по UI инструментов подсистемы и сохранения скриншотов в разрешении **1280 × 720** для сайта документации (`website/`).

## Структура

- `features/metadata-navigator-screenshots.feature` — сценарий прохода по всему функционалу `УИ_НавигаторПоМетаданным`
- `scripts/capture-window.ps1` — PowerShell-утилита для Windows: автоматически подбирает размер окна `1cv8c` с запасом под панели/вкладки 1С (`1280 + CropLeft + CropRight` × `720 + CropTop + CropBottom`) и обрезает итоговый PNG ровно до **1280 × 720**
- `scripts/capture-config.example.json` — пример конфига разрешения (`width`, `height`) и отступов обрезки (`cropTop`, `cropLeft`, `cropRight`, `cropBottom`); для локальной настройки скопируйте в `capture-config.json` (в `.gitignore`)
- `vanessa-params.example.json` — пример параметров запуска Vanessa Automation (`VBParams.json`); для локальной настройки скопируйте в `vanessa-params.json` (в `.gitignore`)

## Калибровка обрезки панелей 1С под 1280 × 720

Чтобы на скриншотах осталась только рабочая область инструмента без заголовка окна, вкладок и боковых панелей 1С:

1. Откройте `УИ_НавигаторПоМетаданным` в тонком клиенте `1cv8c` (рекомендуется скрыть панель разделов в настройках интерфейса тестового пользователя, чтобы окно помещалось на экране `1920×1080`).
2. Запустите скрипт в режиме калибровки:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests/vanessa/scripts/capture-window.ps1 `
  -OutputPath "build/calibrate-preview.png" -Calibrate
```

3. Откройте два созданных файла:
   - `build/calibrate-preview-calibrate.png` — полное окно 1С с красной рамкой области обрезки и пиксельной линейкой по краям;
   - `build/calibrate-preview.png` — итоговый обрезанный кадр ровно `1280×720`.
4. Скопируйте `tests/vanessa/scripts/capture-config.example.json` в `tests/vanessa/scripts/capture-config.json` (файл в `.gitignore`), подправьте `cropTop`, `cropLeft`, `cropRight`, `cropBottom` по линейке и повторите шаг 2 до идеального попадания. Если `capture-config.json` не создан, скрипт использует значения по умолчанию из `capture-config.example.json`.

## Требования

1. Установленная платформа 1С:Предприятие 8.3 (`1cv8c.exe`).
2. Скачанная внешняя обработка [Vanessa Automation](https://github.com/Pr-Mex/vanessa-automation/releases) (например, `vanessa-automation-single.epf`).
3. Подготовленная информационная база с подключённой подсистемой `Универсальные инструменты` (желательно показательная база с расширениями, подсистемами, ролями, константами и регистрами накопления).

## Настройка перед запуском

1. Скопируйте `tests/vanessa/vanessa-params.example.json` в `tests/vanessa/vanessa-params.json` (файл в `.gitignore`):
   - в `КлиентыТестирования` укажите путь к вашей базе (`ПутьКИнфобазе`) и учётные данные (`ДопПараметры`);
   - в секции `GlobalVars` укажите корень документации инструментов (`КаталогДокументацииИнструментов`, по умолчанию `website/docs/tools`) и имена показательных объектов вашей конфигурации (`ИмяСправочника`, `ИмяДокумента`, `ИмяКонстанты`, `ИмяРегистраНакопления`, `ИмяРоли`, `ИмяПодсистемы`). Сам `.feature`-файл править не нужно — путь к папке конкретного инструмента (`development-tools/metadata-navigator/img/...`) задаётся внутри сценария.
2. Убедитесь, что в `conf.cfg` отключена защита от опасных действий для тестовой базы (`DisableUnsafeActionProtection=.*`), иначе модальный диалог остановит сценарий.

## Запуск на Windows (локально)

Из корня репозитория:

```powershell
& "C:\Program Files\1cv8\8.3.xx.xxxx\bin\1cv8c.exe" `
  /F"./build/demo-db" `
  /N"Администратор" `
  /TestManager `
  /Execute "./build/vanessa/vanessa-automation-single.epf" `
  /C"StartFeaturePlayer;VAParams=./tests/vanessa/vanessa-params.json" `
  /DisableStartupDialogs /DisableStartupMessages
```

Готовые скриншоты сохранятся в `website/docs/tools/development-tools/metadata-navigator/img/`.

## Запуск на Linux (CI / headless)

На Linux вместо `capture-window.ps1` запускайте клиент под виртуальным экраном нужного разрешения:

```bash
xvfb-run -a -s "-screen 0 1280x720x24" 1cv8c ...
```

и снимайте скриншот командой `import -window root <путь>.png` (из пакета `imagemagick`) или `scrot <путь>.png`.
