# OnePlus Buds for Windows (WPF)

Windows companion for **OnePlus Buds Pro 4 / Buds 4 / Buds Pro 3 / Nord Buds / OPPO Enco / realme Buds** (протокол HeyMelody), с поддержкой **Hi-Res аудиокодеков (LHDC V5, LDAC, aptX Adaptive/HD)** через [BlueCaster](https://github.com/SeiyaFunaokaJP/BlueCaster). Основано на [Thomaspatrick14/Oneplus-buds-Win-Companion](https://github.com/Thomaspatrick14/Oneplus-buds-Win-Companion) (MIT).

## Возможности / Features

- **Нативное управление BlueCaster (IPC v1)** — тихий фоновый запуск `bluecaster-core.exe --background`, подключение в 1 клик, живое качество связи и битрейт, мгновенный выбор только поддерживаемых кодеков (`LHDC V5`, `LDAC`, `aptX`, `AAC`, `SBC XQ`, `SBC`, `LC3`), ползунок громкости (AVRCP), быстрый микрофон, Audio Resync, спойлер тонких настроек, быстрое меню в системном трее и RFCOMM-туннель поверх WinUSB.
- **Магазин тем и сворачиваемые секции** — скачивание официальных 3D-анимаций HeyMelody с проверкой SHA-256, автозагрузка дефолтной темы, сворачиваемые карточки настроек с сохранением состояния, запоминание последнего подключённого устройства (`last_device.txt`) и заготовка проверки обновлений (`UpdateChecker.cs`).
- **Активный кодек в шапке и попапе** — реальный кодек из BlueCaster (`LHDC V5 · 96 kHz` / `LDAC`) или прошивки наушников (`0x0114` / `0x0123`); золотой бейдж Hi-Res показывается только при действительно активном Hi-Res кодеке.
- **Современная шапка** — компактные индикаторы `L` / `R` с подсветкой при нажатиях на наушники (`0x0204 F1`), 3 плитки заряда (Левый / Правый / Кейс) с индикатором зарядки, пилюля статуса ношения и оборачиваемые чипы `PID` / `FW` / кодек / `Цвет` / `BlueCaster`.
- **Попап при подключении и открытии кейса** — адаптируется под один наушник или пару, показывает плитки заряда и живой бейдж кодека, не перехватывает фокус.
- **Полный протокол наушников** — 28 мс paced-очередь RFCOMM (с мгновенным ответом на запросы наушников `0x0500/0C/1C/1D`), push-подписки (`0x0200`→`0x0205`), ANC + адаптивный диапазон Pro 4 + цикл долгого удержания, 6- и 10-полосный Custom EQ, BassWave™ / 3-полосный Dynamic Sound (realme), Spatial Audio, жесты (tap и pinch), тест прилегания (Fit Test), калибровка Golden Sound с 6-осевым DSP-радаром, персональный ANC (для поддерживаемых моделей), игровые звуковые эффекты, чувствительность касаний, двойное подключение с приоритетным устройством, поиск наушников и живой лог пакетов.
- **Русский и English** — автоопределение языка системы и переключение на лету из трея.

## Сборка на Windows / Build on Windows

Требуется [.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0) на Windows:

```powershell
# Сборка компактного .exe (требует .NET 8 Desktop Runtime):
.\windows\build.ps1

# Или полностью автономный single-file .exe:
.\windows\build.ps1 -SelfContained
```

Либо напрямую через CLI:

```powershell
dotnet build windows\OnePlusBuds4\OnePlusBuds4.csproj -c Release
```

Готовый файл появится в `windows\dist\OnePlusBuds.exe`.
