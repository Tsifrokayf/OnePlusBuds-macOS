# OnePlus Buds for macOS

Нативное приложение для macOS (SwiftUI) для управления наушниками **OnePlus Buds Pro 4 / Buds 4 / Buds Pro 3 / Nord Buds / OPPO Enco / realme Buds** напрямую по Bluetooth RFCOMM, без телефона.

Порт и расширение оригинальной Windows-версии **[Thomaspatrick14/Oneplus-buds-Win-Companion](https://github.com/Thomaspatrick14/Oneplus-buds-Win-Companion)** (MIT) — спасибо автору за протокол, реверс-инжиниринг и базу проекта! Если вам нужна официальная версия под Windows от автора, она находится по ссылке выше.

A native SwiftUI macOS companion for OnePlus Buds (Pro 4 / 4 / Pro 3 / Nord Buds), OPPO Enco, and realme Buds. Talks to the earbuds directly over Bluetooth RFCOMM — no phone needed.

Ported from and built on top of **[Thomaspatrick14/Oneplus-buds-Win-Companion](https://github.com/Thomaspatrick14/Oneplus-buds-Win-Companion)** (MIT) — huge thanks to Thomaspatrick14 for the original Windows companion and protocol work! For the upstream Windows app, see his repository above.

<p align="center">
  <img src="docs/app-main.png" width="360" alt="Главное окно">
  &nbsp;&nbsp;
  <img src="docs/app-themes.png" width="360" alt="Темы окна подключения">
</p>

<p align="center"><img src="docs/popup-aurora.png" width="620" alt="Окно при подключении"></p>
<p align="center"><img width="348" height="173" alt="image" src="https://github.com/user-attachments/assets/55cc204b-82bd-4753-bfbe-6b8520fe3d25" /></p>

## Возможности / Features

- **Шумоподавление**: ANC (уровни High / Moderate / Low / Auto), Адаптивный (Buds 4), Прозрачность, Выкл
- **Эквалайзер** Sound Master, **BassWave**, **свой эквалайзер** (6 полос, чтение и запись слотов с наушников)
- **Жесты**: настройка касаний, двойного/тройного касания, свайпа и удержания, жесты во время звонка
- **Заряд** левого / правого наушника и кейса, статус «в ушах»
- **Окно при подключении** появляется сразу при подключении наушников; темы: Стекло, Аврора, Неон, Остров, Минимал, Своя (картинка или видео с размытием), карусель тем (каждое подключение / день / неделя)
- **Магазин тем**: скачивание официальных анимаций окна подключения (день + ночь) для любой из 85 моделей прямо из приложения, с проверкой SHA-256 и автозагрузкой стандартной темы
- **Встроенные обновления**: автоматическая и ручная проверка релизов на GitHub (`AppUpdater`), загрузка и установка `.zip`-сборки в один клик
- **Сворачиваемые карточки**: все секции настроек сворачиваются по клику на заголовок с сохранением состояния
- **Калибровка и функции Pro 4**: тест прилегания (Fit Test), калибровка Golden Sound с DSP-радаром, персональный ANC, адаптивный диапазон Pro 4, 10-полосный Custom EQ, управление движениями головы, голосовые команды, распознавание речи, Zen Mode Air, двойное подключение с приоритетным устройством, поиск наушников и запоминание последнего устройства
- **Индикаторы действий**: громкость, пауза/пуск, смена трека, режим шума — когда управляете наушниками касанием
- **Liquid Glass** на macOS 26 (на более старых — материал-фолбэк)
- Виджет рабочего стола (WidgetKit): малый / средний / большой, заряд, режим шума, кнопки режимов
- Иконка в меню-баре, автозапуск при входе, интерфейс на русском и английском
- Уведомления о подключении и отключении

## Требования / Requirements

- macOS 14 Sonoma или новее, Apple Silicon
- Xcode или Command Line Tools: `xcode-select --install`
- Наушники, сопряжённые в Системных настройках → Bluetooth

## Сборка / Build

```bash
./build.sh
```

Скрипт собирает `OnePlusBuds.app` (Swift Package + расширение виджета через `swiftc`), подписывает ad-hoc и копирует в `~/Applications`. Либо дважды щёлкните `build.command`.

Первый запуск: разрешите доступ к Bluetooth. Виджет: правый клик по рабочему столу → «Изменить виджеты» → OnePlus Buds. Если виджета нет в списке, перезайдите в учётную запись.

## Структура

| Путь | Что внутри |
|------|-----------|
| `Sources/OnePlusBuds/Protocol.swift` | кадры протокола, кодеки команд и ответов |
| `Sources/OnePlusBuds/AppModel.swift` | соединение RFCOMM, состояние, логика |
| `Sources/OnePlusBuds/Popups.swift` | окно подключения, HUD, темы |
| `Sources/OnePlusBuds/HeyMelodyAPI.swift` | подписанный клиент закрытого API HeyMelody (HMAC-SHA1) |
| `Sources/OnePlusBuds/ThemeInstaller.swift` | скачивание, SHA-256, распаковка и установка пакетов тем |
| `Sources/OnePlusBuds/ThemeStore.swift` | окно «Магазин тем» |
| `Sources/OnePlusBuds/AppUpdater.swift` | проверка обновлений через GitHub Releases и автоустановка `.zip` |
| `Sources/OnePlusBuds/ModelCatalog.swift` | каталог из 85+ моделей OnePlus / OPPO / realme |
| `Sources/OnePlusBuds/DiagnosticsViews.swift` | тест прилегания, Golden Sound, персональный ANC |
| `Sources/OnePlusBuds/BLEBatteryMonitor.swift` | BLE-мониторинг кейса и заряда |
| `Sources/OnePlusBuds/StoreSmoke.swift` | headless-проверка API и установки (`--store-test`) |
| `Sources/OnePlusBuds/Activity.swift` | громкость / пауза / жесты |
| `Sources/OnePlusBuds/ContentView.swift`, `Theme.swift` | интерфейс |
| `Sources/OnePlusBuds/Strings.swift` | локализация (ru / en) |
| `Widget/` | расширение WidgetKit |

## Магазин тем / Theme store

Окно **Магазин тем** (кнопка в карточке «Окно при подключении» или пункт в меню иконки в меню-баре)
тянет официальные анимации PersonalDress с закрытого API HeyMelody — те самые `boot.mp4`,
которые HeyMelody показывает при открытии кейса.

1. Выберите модель (все 85 из каталога), цвет (или «Все») и регион API — **Load**.
2. Список тем: превью, ID, размеры, значок `night` если есть тёмная версия.
3. **Download** ставит одну тему, **Download all** — все темы модели подряд.
4. **Use** делает скачанный набор активным для окна подключения (тема «Как на телефоне»).

Файлы лежат в `~/Library/Application Support/OnePlusBuds/Themes/<pid>_<цвет>_<тема>_<название>/`:

```
config.json
res/video/boot.mp4         ← дневная анимация
res/video-night/boot.mp4   ← ночная (из darkAnim-архива)
res/image/*.png  res/raw/*.json
```

Каждый архив проверяется по `sha256` из ответа API; при несовпадении установка отменяется.

### Как подписан запрос

Из `HeyMelody_17.6.5` (`com.heytap.headmod`):

```
sign = hex_lower(HMAC-SHA1(body_utf8, secret))
headers: Content-Type: application/json, appid: earphone, ts, nonce, sv: v1, sign
body    : {"platform":"android","channel":"2","versionCode":"117006005", ...параметры...}
```

Секреты в `RegionConfig` лежат в AES-256-GCM (ключ — статические 32 байта из `T.b()`),
расшифровка на этапе реверса:

| регион | host | secret |
|---|---|---|
| CN | iot-earbuds-cn.heytapmobi.com | `&*%earphone-OP7u3423**%$` |
| IN / SG | iot-earbuds-{in,sg}.allawnos.com | `&*%earphone-OP9U3544**%$` |
| EU | iot-earbuds-eu.allawnos.com | `&*%earphone-OP6r888s**%$` |
| US | iot-earbuds-us.allawnos.com | `&*%earbuds-OP6rus-easts*%` |

Эндпоинты: `v1/earphone/personalize/list_theme`, `list_series`, `list_series_theme`,
`get_default_theme` (POST, `productId` + `color` 0…16 + `language`).
Список моделей — `v1/earphone/new/latestWhiteList` → ссылка на `.headset` (обычный JSON).

### Headless-проверка

```bash
swift build
.build/debug/OnePlusBuds --store-test 066810 2     # productId [color]
```

Печатает подпись, грузит список тем, качает первый пакет, сверяет SHA-256,
распаковывает, мержит ночное видео и проверяет `HeyMelodyThemePack.resolve()`.

## Ограничения и благодарности / Notes & Credits

- Оригинальный проект для Windows и базовый протокол: **[Thomaspatrick14/Oneplus-buds-Win-Companion](https://github.com/Thomaspatrick14/Oneplus-buds-Win-Companion)** (MIT).
- Интеграция Hi-Res кодеков на Windows (в папке `windows/`): **[SeiyaFunaokaJP/BlueCaster](https://github.com/SeiyaFunaokaJP/BlueCaster)**.
- Кодек Bluetooth на macOS выбирает система (AAC / SBC), приложение его не меняет.
- Неофициальный проект, не связан с OnePlus / OPPO.
