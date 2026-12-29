# Автоматическое снятие скриншотов через Vanessa Automation

Каталог содержит сценарии Vanessa Automation (VA) для автоматического прохода по UI инструментов подсистемы и сохранения скриншотов в разрешении **1280 × 720** для сайта документации (`website/`).

## Структура

- `features/metadata-navigator-screenshots.feature` — сценарий прохода по всему функционалу `УИ_НавигаторПоМетаданным`
- `scripts/capture-window.ps1` — PowerShell-утилита для Windows: выставляет окну `1cv8c` точный размер `1280×720` (с учётом DPI и рамок DWM) и сохраняет PNG
- `vanessa-params.json` — шаблон параметров запуска Vanessa Automation (`VBParams.json`)

## Требования

1. Установленная платформа 1С:Предприятие 8.3 (`1cv8c.exe`).
2. Скачанная внешняя обработка [Vanessa Automation](https://github.com/Pr-Mex/vanessa-automation/releases) (например, `vanessa-automation-single.epf`).
3. Подготовленная информационная база с подключённой подсистемой `Универсальные инструменты` (желательно показательная база с расширениями, подсистемами, ролями, константами и регистрами накопления).

## Настройка перед запуском

1. В `vanessa-params.json` укажите путь к вашей базе (`ПутьКИнфобазе`) и учётные данные (`ДопПараметры`).
2. В секции `Контекст` файла `features/metadata-navigator-screenshots.feature` подставьте имена показательных объектов из вашей базы:
   - `ИмяСправочника`
   - `ИмяДокумента`
   - `ИмяКонстанты`
   - `ИмяРегистраНакопления`
   - `ИмяРоли`
   - `ИмяПодсистемы`
3. Убедитесь, что в `conf.cfg` отключена защита от опасных действий для тестовой базы (`DisableUnsafeActionProtection=.*`), иначе модальный диалог остановит сценарий.

## Запуск на Windows (локально)

Из корня репозитория:

```powershell
& "C:\Program Files\1cv8\8.3.xx.xxxx\bin\1cv8c.exe" `
  /F"./build/demo-db" `
  /N"Администратор" `
  /TestManager `
  /Execute "C:\tools\vanessa-automation\vanessa-automation-single.epf" `
  /C"StartFeaturePlayer;VBParams=./tests/vanessa/vanessa-params.json" `
  /DisableStartupDialogs /DisableStartupMessages
```

Готовые скриншоты сохранятся в `website/docs/tools/development-tools/metadata-navigator/img/`.

## Запуск на Linux (CI / headless)

На Linux вместо `capture-window.ps1` запускайте клиент под виртуальным экраном нужного разрешения:

```bash
xvfb-run -a -s "-screen 0 1280x720x24" 1cv8c ...
```

и снимайте скриншот командой `import -window root <путь>.png` (из пакета `imagemagick`) или `scrot <путь>.png`.
