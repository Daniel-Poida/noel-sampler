# Noel Sampler — новогодний кросс-платформенный семплер

**Noel Sampler** (EP-1320 Noel) — самостоятельная новогодняя/рождественская
версия семплера для macOS, Windows, iOS, iPadOS и Android. Собственный бренд
**Noel** (`festive sampler`), праздничное оформление в стиле Xmas (Санта, ёлка,
олень, игрушки, гирлянды, снежинки, хвоя, ягоды и золото) и оригинальный банк
из **225** рождественских сэмплов.

**EP-1320 Noel** продолжает идею тематических версий семплера: как EP-1320 и
EP-133 K.O. II задают разный характер, Noel — отдельная новогодняя версия с
собственным звуком, дизайном и набором сэмплов.

> Статус: **v0.2.0 — новогодняя редакция + iPadOS/iOS + VST3.** Готовы Rust-ядро, CLI, FFI,
> MIDI-сервис, `content/factory_pack` (225 сэмплов), Flutter-панель в оформлении
> Noel, Studio с банком проектов/сцен, 9 демо-песен, захват входа, bounce-экспорт,
> сборка macOS `dist/Noel Sampler.app`, сборка/установка на iPad по
> `tools/install_ipad.sh` и VST3-инструмент для macOS-DAW `dist/Noel Sampler.vst3`
> (`tools/build_vst3.sh`). Материалы на согласование — в
> [docs/NOEL_EDITION.md](docs/NOEL_EDITION.md).

## Ссылки и загрузка

- Репозиторий: <https://github.com/Daniel-Poida/noel-sampler>
- Готовые сборки (GitHub Releases): <https://github.com/Daniel-Poida/noel-sampler/releases/latest>
- Материалы на согласование: [docs/NOEL_EDITION.md](docs/NOEL_EDITION.md)

Сборка macOS `Noel Sampler.app` (arm64, macOS 12+) подписана ad-hoc, без
нотаризации Apple. Если Gatekeeper блокирует первый запуск: правый клик по
приложению → **Open**, либо `xattr -dr com.apple.quarantine "Noel Sampler.app"`.

## Скриншоты

<p align="center">
  <img src="docs/assets/noel-icon.png" width="130" alt="Иконка Noel Sampler" />
</p>

<p align="center">
  <img src="docs/assets/sampler-desktop.png" width="340" alt="Noel Sampler — панель" />
  <img src="docs/assets/sampler-docked.png" width="560" alt="Noel Sampler и Studio" />
</p>

<p align="center">
  <img src="docs/assets/studio-scenes.png" width="340" alt="Studio — трекер сцен" />
  <img src="docs/assets/sampler-phone.png" width="190" alt="Компактная телефонная колода" />
</p>

## Особенности Noel Sampler

| Область | Решение |
|---|---|
| Бренд | **Noel**, подпись `festive sampler` |
| Корпус | Тёмно-хвойный «flocked» корпус: снежная крошка, снежинки, гирлянды, леденцовая окантовка |
| Акценты | Ягодно-красный, снежный айвори, хвойный зелёный, тёплое золото |
| Дисплей | Векторная рождественская миниатюра: **Санта в санях с оленем**, ёлка с огнями, деревня, снеговик, подарки и три светящиеся игрушки; **золотые** цифры BPM, леденец и подарок с золотым бантом; блок индикаторов 3×4 в Noel-стиле (свеча, колокольчик, конфетные клавиши, ёлки, шары A–D) |
| Групповые клавиши A–D | Снежно-кремовые клавиши, ягодная литера, хвойный орнамент с ягодами |
| Рукоятки и фейдер | `VOLUME` — снежная, `KNOB X` — ягодная, `KNOB Y` — хвойная; фейдер с ягодным ползунком |
| Решётка динамика | Клюквенная лакированная |
| Шрифты | **Barlow Condensed SemiBold** для всех названий, подписей, заголовков и листов; **Mountains of Christmas** — логотип/загрузка `Noel`; `UnifrakturCook` — только золотые цифры BPM |
| Звуковой банк | **220 Noel + 5 NOEL KITS** (Санта, Ho-Ho-Ho, колокольчики, бубенцы, кракеры, олень, церковные колокола, хор, celesta, music box, снег, огонь, подарки) |
| Проекты и сцены | 9 проектов (заводские `First Snow`, `Yule Log`, `Workshop Waltz`, `Midnight Bells`, `North Pole Run`; 6–9 пустые), 4×99 паттернов, 99 сцен, `COMMIT` сцены, автосохранение `projects.json` в `NoelSampler` |
| Демо-песни | 9 временных демо (`First Snowfall`, `Candlelit Eve`, `Mistletoe Market`, `Silent Stable`, `Fireside Waltz`, `Northern Lights`, `Starlight Rush`, `Midnight Choir`, `New Year Dawn`); выбор пэдами 1–9, выход возвращает пользовательский проект |
| Сэмплирование | Режим `SAMPLE`: запись с входа/микрофона удержанием пэда в свободные слоты 221–720, выбор источника LR/L/R/C, `CHOP 8`, `LIVE CHOP`, beat-chop, waveform-редактор (peaks, normalize, reverse, rename), пользовательский банк `user_bank` |
| Bounce | `Bounce · Export` в Studio: экспорт микса и stems (WAV) выбранной длины в папку экспорта |
| Systema | Размеры `4/4 · 3/4 · 6/8 · 5/4 · 7/8 · 9/8 · 12/8`, арпеджио 1–3 октавы, MIDI clock out (internal/external + transport/24 PPQN clock), длина захвата Necto loop 2–8 с |
| Приложение | `Noel Sampler.app` (`app.noel.sampler`), иконка 1024×1024 в новогоднем стиле; шрифты иконки приведены к типографике приложения (`Barlow Condensed` для вкладок и подписей, `Mountains of Christmas` для `Noel`, `UnifrakturCook` для золотых `120`) |

## Документы

| Документ | Что внутри |
|---|---|
| [NOEL_EDITION.md](docs/NOEL_EDITION.md) | Концепция новогодней версии, палитра, звуки, чек-лист правок и вопросы на согласование |
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | Главное решение, компоненты, потоки данных, хранение, этапы, риски |
| [FEATURE_PARITY.md](docs/FEATURE_PARITY.md) | Матрица функций эталонного инструмента и их реализация в приложении |
| [AUDIO_ENGINE.md](docs/AUDIO_ENGINE.md) | Аудиодвижок, секвенсор, DSP, realtime-контракт, запись и рендер |
| [UX_DESIGN_SYSTEM.md](docs/UX_DESIGN_SYSTEM.md) | Дизайн-система, два визуальных слоя, адаптивные раскладки, доступность |
| [PLATFORM_MATRIX.md](docs/PLATFORM_MATRIX.md) | Особенности ОС, аудио- и MIDI-хосты, сборка, permissions, тестовый парк |
| [PUNCH_FX_COPY.md](docs/tasks/PUNCH_FX_COPY.md) · [PUNCH_FX_MAP.md](docs/spec/PUNCH_FX_MAP.md) | 12 punch-in эффектов: спецификация, карта и DSP-реализация |
| [DEMO_PACK.md](docs/tasks/DEMO_PACK.md) | Отдельная задача: 9 новых оригинальных демо-песен и заводские проекты |
| [PHASE0_STATUS.md](docs/PHASE0_STATUS.md) | Что уже реализовано в Phase 0, результаты тестов и следующие шаги |
| [ADR 0001](docs/adr/0001-flutter-rust.md) | Выбор Flutter + Rust и отвергнутые альтернативы |

## Новогодний набор звуков

Исходники лежат в `Noel sounds/`, готовый пак — в `content/factory_pack/`.
Все 225 сэмплов синтезированы с нуля специально для Noel Sampler
(`tools/generate_noel_sounds.py`, NumPy/SciPy + системный `say` для голосовых
реплик Санты и эльфов), поэтому банк оригинальный и не несёт лицензионных
ограничений. При необходимости банк можно дополнить CC0-записями из открытых
библиотек, не меняя формат пака.

- **220 нумерованных WAV** `001…220`: PCM 16 бит, 48 кГц, моно; суммарно
  **375,3 с** звука; **5 лупов** `KITS/noel-kit-001…005.wav` (около 40 с).
  Итог пака — 225 сэмплов, 72,1 МБ decoded f32.
- Категории повторяют раскладку эталона: **001–069** ударные (69),
  **070–114** фразы (45), **115–127** инструменты (13), **128–155** ваншоты (28),
  **156–220** SFX/фоли (65), плюс **5 KITS** (id 1001–1005).
- **Ударные:** `HOLLY KIK`, `SLEIGH KIK`, `CRACKER SNARE`, `GIFT SNARE`,
  `JINGLE SNARE`, `SNOW CLAP`, `SLEIGH BELL`, `JINGLE BELLS`, `JINGLE HAT`,
  `BELL TOM`, бубенцы, шейкеры, chime-деревья.
- **Фразы (45):** `SLEIGH PHR`, `JINGLE PHR`, `SILENT PHR`, `NOEL PHR`,
  `FROST PHR`, `STAR PHR`, `BELL PHR`, `DELL PHR`, `CHOIR PHR`, `HOLLY PHR`,
  `CANDY PHR`, `GIFT PHR`, `SNOW PHR`, `ELF PHR`, `NORTH PHR` (по 3 варианта).
- **Инструменты (13):** `CELESTA`, `MUSIC BOX`, `TUBULAR BELL`, `SLEIGH BELLS`,
  `GLOCKENSPIEL`, `HAND BELLS`, `CAROL CHOIR`, `CHURCH BELL`, `TOY PIANO`,
  `ACCORDION`, `HARP`, `CHOIR PAD`, `BASS BELL`.
- **Ваншоты (28):** `HO HO HO`, `MERRY XMAS`, `HA HA HA`, `SANTA LAUGH`,
  `SANTA HO HO`, `ELF HELLO`, `NOEL VOICE`, `CHEERS`, `CRACKER POP`,
  `JINGLE HIT`, `WISH STAB`, `FROST STAB`, `STAR DING`, `COCOA CLINK`,
  `MULLED WINE` и др.
- **SFX/фоли (65):** `SNOW STEP`, `SNOW CRUNCH`, `ICE CRACK`, `WINTER WIND`,
  `BLIZZARD`, `SLEIGH BELLS RUN`, `SLEIGH PASS`, `REINDEER`, `SLEIGH HORN`,
  `CHIMNEY FIRE`, `KETTLE WHISTLE`, `COCOA POUR`, `CUP CLINK`, `FEAST TABLE`,
  `CAROL CROWD`, `PARTY CROWD`, `KIDS CHEER`, `CHURCH BELLS`, `CLOCK CHIME`,
  `DOOR BELL`, `GIFT WRAP`, `GIFT TEAR`, `RIBBON CUT`, `BOX OPEN`, `BOW POP`,
  `CRACKER A/B`, `TOY SQUEAK`, `TOY WINDUP`, `TOY DRUM`, `NUTCRACKER`,
  `ELF GIGGLE`, `REINDEER SNORT`, `SLEIGH RUMBLE`, `STAR TWINKLE`,
  `MAGIC SPARKLE`, `WAND CHIME`, `FROST WHOOSH`, `WINTER THUNDER`,
  `BELL SWELL`, `GLASS SPARKLE`, `ICE TINGLE`, `SNOWMAN PLOP`, `FINAL BELL`.
- **KITS (5):** `NOEL KIT 001` (Sleigh Groove, 120 BPM), `002` (Jingle Break,
  126 BPM), `003` (Music Box Sleigh, 116 BPM), `004` (Bell Tower, 112 BPM),
  `005` (Toy March, 132 BPM) — зацикленные 4-тактовые грувы.
- Стартовый кит (48 пэдов) переназначен на Noel-сэмплы: A — ударные и бубенцы,
  B — `BASS BELL`, `ACCORDION`, `CHOIR PAD`, колокольные тома и стабы, включая
  `HO HO HO` и `JINGLE HIT`; C — `CELESTA`, `MUSIC BOX`, `TUBULAR BELL`,
  `GLOCKENSPIEL`, `HAND BELLS`, `CAROL CHOIR`, `TOY PIANO`, `CHURCH BELL`,
  `SLEIGH BELLS`, `NORTH PHR A`, `HARP`, `STAR PHR A`; D — 5 NOEL KITS и
  фоли (`SLEIGH BELLS RUN`, `FEAST TABLE`, `PARTY CROWD`, `CRACKER A`,
  `SANTA LAUGH`, `STAR TWINKLE`, `FINAL BELL`).
- `Noel sounds/Sample-names.txt` содержит 220 канонических имён; имена в
  `manifest.json` совпадают с файлами. Пересборка банка:

```bash
uv run --python 3.12 --with numpy --with scipy python tools/generate_noel_sounds.py
cargo run --release --manifest-path native/Cargo.toml -p sampler-cli -- pack --raw "Noel sounds" --out content/factory_pack --force
```

## Оформление Noel

- **Палитра:** хвойный корпус `#2A6B52 / #3E8467 / #174535`, снежный айвори
  `#F7EFDD / #F6EDDD`, ягодно-красный `#D64238 / #EA5948`, тёплое золото
  `#FFC857 / #D79B2E`, клюквенная решётка `#8A2D2C…`, ледяной голубой `#7FD4F0`.
- **Корпус панели:** хвойная «flocked» текстура с белой снежной крошкой,
  крупными полупрозрачными снежинками, леденцовой окантовкой верхней кромки,
  подписями снежно-кремовым цветом.
- **Бренд-блок:** слово **Noel** шрифтом Mountains of Christmas (ягодная `N`,
  снежное `oel`), падубовый спрей с красными ягодами, подпись `festive sampler`,
  гирлянда разноцветных лампочек по верхней кромке и снежный сугроб по нижней.
- **Дисплей:** тёмное «ночное» стекло, гирлянда по верхнему краю, золотые
  готические цифры BPM (`GothicDisplay`), золотая лента режима, рождественский
  щит-подарок. Справа — векторная сцена 250×270: Санта в санях с мешком
  подарков, красноносый олень, ёлка с игрушками и звездой, снеговик, домик,
  подарки и три светящихся индикатора слева (шар, колокольчик, звезда).
  Их ореолы анимированно вспыхивают от LED-масок пэдов kick / snare / hat
  (быстрый вход 45 мс, плавное затухание 280 мс).
- **Типографика (как в K.O. II):** все названия элементов, подписи клавиш,
  ручек, напечатанные параметры, заголовки Studio, листы и снекбары набраны
  **Barlow Condensed SemiBold** (кириллица — RuslanDisplay). **Mountains of
  Christmas** оставлен только для логотипа/загрузочного экрана **Noel**,
  **UnifrakturCook** — только для крупных золотых цифр BPM на дисплее.
  Клавиши групп A–D — ягодные литеры Barlow Condensed поверх хвойного
  орнамента с ягодами.
- **Органы управления:** клавиши A–D — снежно-кремовые; пэды — тёмно-хвойные
  с золотой подсветкой; `SHIFT` — золотая; `PLAY` — хвойная (при игре с
  золотой окантовкой); `REC` — ягодная; ручки `KNOB X` (ягодная),
  `KNOB Y` (хвойная), `VOLUME` (снежная); фейдер — ягодный ползунок.
- **Studio:** фон midnight-pine `#0B1B17`, карточки `#122922 / #1C3A31`,
  хвойные линии `#3D6253`, золотистые заголовки Barlow Condensed со снежинкой,
  леденцовая полоса вверху, ноты — ягодные/золотые/кремовые.
- **Компактная колода (телефоны):** та же палитра, лента-окантовка, бренд
  `Noel`, хвойные пэды и снежно-кремовые клавиши групп.
- **Мастер-эффекты:** `JINGLE ECHO`, `NORTH POLE REVERB`, `FROST DRIVE`,
  `CAROL ENSEMBLE`, `FROST FILTER`, `SNOW COMPRESSOR`, `WINTER WIDTH`.
- **Punch-in эффекты (нормальные имена):** `TREMOLO`, `BASS DROP`, `BIT CRUSH`,
  `LOW PASS`, `HIGH PASS`, `ECHO`, `BEAT REPEAT`, `TAPE STOP`, `FILTER LFO`,
  `PITCH RAND`, `RING MOD`, `STUTTER`.
- **Приложение и иконка:** `Noel Sampler`, bundle id `app.noel.sampler`, новая
  иконка 1024×1024 (хвойный корпус, леденцовая кромка, `Noel`, клюквенная
  решётка, золотые `120`, ёлка с гирляндой и Санта-сани, клавиши A–D и пэды).

## Нормальные названия элементов (как в EP-133 K.O. II)

Внутренние идентификаторы (`PanelMode`, `ValueKey`, строки команд) сохранены
для совместимости ядра и тестов; на экране, в листах, подсказках и README —
только нормальные английские названия:

| Было (EP-1320) | Стало (Noel / K.O.-стиль) | Что делает |
|---|---|---|
| `summa` (верхняя вкладка) | **FX** | лист мастер-эффектов и компрессора |
| `intus` | **INPUT** | выбор источника входа LR/L/R/C |
| `sync · midi` | **SYNC · MIDI** | MIDI-шит |
| `data` | **STUDIO** | Studio-трекер |
| `ignito` | **POWER** | standby (стоп + mute) |
| `fabula` | **PLAY** | play / pause |
| `codex` | **REC** | record arm / запись |
| `manus` | **MAIN** | главный режим / выход из Studio |
| `committo` | **COMMIT** | снимок сцены |
| `sonus` | **SOUND** | выбор сэмпла |
| `edito` | **EDIT** | Sound Edit (SND/TRIM/ENV/MUTE/RAND/TIME) |
| `tempus` | **TEMPO** | темп / tap tempo |
| `necto` | **LOOP** | кольцевой луп |
| `demus` | **DEMO** | демо-грув |
| `exemp` | **SAMPLE** | режим сэмплирования |
| `quantum` | **TIMING** | интервал / swing |
| `correctus` | **CORRECT** | квантайз нот пэда |
| `pocus` | **PUNCH FX** | 12 momentary punch-in эффектов |
| `summa` (нижняя половина) | **MASTER FX** | мастер-выход |
| `erado` | **ERASE** | стёрка нот пэда |
| `systema` | **SYSTEM** | настройки |
| `claves` | **KEYS** | хроматический/ладовый режим |
| `faedr` | **FADER** | режим назначения фейдера |
| `altero` | **SHIFT** | модификатор-защёлка |
| `magnitudo` | **VOLUME** | мастер-громкость |
| `pulsus` / `metrum` | **KNOB X** / **KNOB Y** | контекстные ручки |
| `intra` | **ENTER** | нижний правый пэд |
| `livel / mobi / tractus / ater / clarus / pocus / initii / finis / panem / tonus / velix / modus` | **LEVEL / MOD / TIME / LPF / HPF / FX SEND / ATTACK / RELEASE / PAN / PITCH / VELOCITY / MOD RATE** | 12 назначений фейдера |

## Референсы

Изучены 2026-12-30/31:

- EP-1320 — рабочая модель и раскладка органов управления:
  <https://teenage.engineering/products/ep-1320>, <https://teenage.engineering/guides/ep-1320>;
- EP-133 K.O. II — пример другой тематической версии семплера:
  <https://teenage.engineering/store/ep-133>;
- Best Friend для EP-1320 (референс студийного UX): <https://epbf.app/ep-1320>.

## Реализовано в Phase 0

- **Rust-ядро:** `sampler-model`, `sampler-dsp` (SampleBuffer, Hermite,
  attack/release, pan-law, soft limiter, 12 punch-in эффектов, 7 мастер-эффектов
  + мастер-компрессор), `sampler-assets`, `sampler-engine` (48 пэдов, 12 голосов,
  steal, режимы oneshot/key/legato, mute groups, секвенсор 96 PPQN, паттерны
  1–99 тактов, OLA time-stretch, KEYS-режим, swing, note repeat, LOOP,
  автоматизация фейдера, метроном, count-in), `sampler-midi`, `sampler-host`,
  `sampler-ffi` (C ABI, импорт/чоп/экспорт WAV, LIVE CHOP, stretch), `sampler-cli`.
- **FFI и хранилище:** `sampler_engine_import_wav`, `sampler_engine_chop_wav`
  (детекция энергетических транзиентов → до 8 слайсов), `sampler_engine_chop_wav_at`
  (LIVE CHOP в позиции 0…1 на два пэда), `sampler_engine_export_wav`,
  `sampler_engine_set_pad_stretch`; пользовательские слоты 221–720 (500 слотов,
  лимит 32 МБ), `factory_pack` 225 сэмплов.
- **Flutter-приложение:** аппаратная панель 1200×1659, адаптивные режимы
  macOS/Windows/iPad/Android-планшет (full-bleed в портрете) и компактная
  телефонная колода; Studio-трекер (16 шагов × 12 дорожек, 4 группы, LEN/BAR,
  NUDGE/VEL/DUR, случайный паттерн выбранной группы), Samples (`ASSIGNED · 48`,
  `LIBRARY · 225`, банки, TARGET PAD, RANDOM), Library, Scenes, Chords-заглушка;
  MIDI-шит, мастер-шит `FX · Master Out`, `SYSTEM`, `EDIT` (SND/TRIM/ENV/MUTE/RAND/TIME),
  `SAMPLE`-шит с CHOP 8 / LIVE CHOP, клавиатура 1–0 / Space / ±, полноэкранный
  режим, докнутая справа Studio (канал `noel/window`), банк проектов и сцен
  (9 проектов, 4×99 паттернов, 99 сцен, автосохранение `projects.json`),
  9 временных демо-песен, запись с входа в слоты 221–720, waveform-редактор и
  `user_bank`, bounce-экспорт микса и stems, Systema с расширенными размерами,
  арпеджио и MIDI clock out.
- **Тесты:** Rust — 48 тестов (model, dsp, assets, engine, midi, ffi), Flutter —
  **51 тест** (widget/unit, golden-экраны и офлайн-FFI тест без запуска аудио).

## Сборка под macOS

Готовая сборка (arm64, ad-hoc подпись, без запуска): `dist/Noel Sampler.app`.

```bash
./tools/build_macos_app.sh
```

Скрипт не требует полного Xcode: собирает Rust-библиотеку и `factory_pack`,
выполняет `flutter assemble` для release AOT, компилирует Swift-раннер через
Command Line Tools, встраивает `FlutterMacOS.framework`, `libsampler_ffi.dylib`,
`content/factory_pack` и `AppIcon.icns`, затем подписывает бандл ad-hoc и
проверяет подпись. Приложение не запускается скриптом и не запускалось при сборке.

## Сборка под iPad / iOS

Требования: Xcode с добавленным Apple ID (Xcode → Settings → Accounts), iPad
подключён кабелем и доверен, на iPad включён режим разработчика (iPadOS 16+).

```bash
./tools/install_ipad.sh               # собрать, подписать и установить на подключённый iPad
./tools/install_ipad.sh --no-install  # только собрать подписанную сборку
```

Скрипт собирает Rust-движок под `aarch64-apple-ios` и подключает его к iOS-раннеру
(статическая `libsampler_ffi.a` + флаги в `ios/Flutter/{Debug,Release}.xcconfig`),
собирает Flutter-приложение с `factory_pack` (225 сэмплов) и иконками
`AppIcon.appiconset`, подписывает автоматическим профилем Apple ID и ставит
`Runner.app` на iPad через `devicectl`. `DEVELOPMENT_TEAM` хранится в локальном
`ios/Flutter/Local.xcconfig` и в git не попадает. При простое дольше 7 дней профиль
Personal Team истекает — перезапустите скрипт для продления.

## VST3-плагин для DAW (macOS)

```bash
./tools/build_vst3.sh               # собрать, подписать (-) и установить в ~/Library/Audio/Plug-Ins/VST3
./tools/build_vst3.sh --no-install  # только собрать dist/Noel Sampler.vst3
```

Инструмент (без аудиовхода, стерео-выход, MIDI-вход) с редактором в палитре Noel:
- MIDI-ноты **36–83** играют 48 пэдов: `36–47` — группа A, `48–59` — B, `60–71` — C,
  `72–83` — D (внутри группы — пэды 0…11 в порядке `7,8,9,4,5,6,1,2,3,.,0,intra`).
- Транспорт хоста (Play/Stop) запускает и останавливает секвенсор с демо-грувом;
  темп хоста синхронизируется автоматически (можно отключить параметром `Sync to Host Tempo`).
- Параметры: `Volume`, `Group A–D Gain`, `Swing`, `Tempo`, `Sync to Host Tempo`,
  `Sequencer follows Host Transport` — автоматизируются и сохраняются хостом.
- 225 сэмплов `factory_pack` вшиты в бандл (`Contents/Resources/factory_pack`).
- Проверено `pluginval` (strictness 5) — `SUCCESS`.

> Logic Pro загружает только Audio Unit (AU), а не VST3; плагин предназначен для
> DAW/хостов с поддержкой VST3 (Ableton Live, Bitwig, Reaper, Cubase, Studio One, FL Studio и т.п.).

## Следующие шаги

1. Согласовать концепцию Noel (см. [docs/NOEL_EDITION.md](docs/NOEL_EDITION.md)):
   название, палитру, список сэмплов и объём банка.
2. Проверка latency и live-запуск — только с разрешения заказчика.
3. MIDI-хосты iOS/Android и нативные мобильные аудиохосты — после проверки
   сборки под Mac.
