# EP-1320 Noel — новогодняя версия: материалы на согласование

Дата: 2027-01-01. Репозиторий: <https://github.com/Daniel-Poida/noel-sampler>.
Релиз: <https://github.com/Daniel-Poida/noel-sampler/releases/tag/v0.2.0>.
Статус: **готово к согласованию** (приложение и аудиовыход не запускались).

## 1. Идея

**Noel Sampler (EP-1320 Noel)** — новогодняя/рождественская версия семплера
в логике тематических инструментов Teenage Engineering (рядом с EP-1320 и
EP-133 K.O. II). Собственный бренд, оформление, звуковой банк, иконка и
название приложения.

- Бренд: **Noel**, подпись **festive sampler**.
- Приложение: **Noel Sampler**, bundle id `app.noel.sampler`, `dist/Noel Sampler.app`.
- Пак: **EP-1320 Noel Factory Pack** (225 сэмплов).

## 2. Оформление

| Элемент | Решение |
|---|---|
| Палитра | хвойный `#2A6B52 / #3E8467 / #174535`, снежный айвори `#F7EFDD / #F6EDDD`, ягодный `#D64238 / #EA5948`, золото `#FFC857 / #D79B2E`, клюквенная решётка `#8A2D2C…`, лёд `#7FD4F0` |
| Корпус | «flocked» хвойная текстура, белая снежная крошка, крупные полупрозрачные снежинки, леденцовая окантовка сверху; верхняя полоса — 5 равных вкладок `FX / INPUT / SYNC·MIDI / STUDIO / POWER` (по 176 px, шаг 24 px), в компактной колоде — 4 равные вкладки |
| Бренд-блок | **Noel** (Mountains of Christmas), падуб с ягодами, `festive sampler`, гирлянда лампочек, снежный сугроб |
| Дисплей | ночное стекло, гирлянда, золотые цифры BPM, леденец и подарок с золотым бантом; векторная сцена 250×270: **Санта в санях с подарками, красноносый олень, ёлка с огнями, снеговик, домик, подарки** и три светящихся индикатора (шар, колокольчик, звезда), реагирующие на LED-маски kick/snare/hat; блок индикаторов 3×4 перерисован в Noel-стиле: свеча с падубом (питание), колокольчик с красной лентой (mute), конфетные трости-клавиши (KEYS), золотая звезда с искрами (автоматизация), ёлки в сетке по уровню фейдера (4 уровня), ёлочные шары с буквами A–D и золотыми колпачками |
| Типографика | **Barlow Condensed SemiBold** — все названия, подписи клавиш/ручек, параметры, заголовки Studio, листы и снекбары; **Mountains of Christmas** — только логотип/загрузочный экран **Noel**; **UnifrakturCook** — только золотые цифры `GothicDisplay` |
| Клавиши A–D | снежно-кремовые, ягодная литера Barlow Condensed поверх хвойного орнамента с ягодами |
| Органы | `SHIFT` золотая, `PLAY` хвойная, `REC` ягодная, `KNOB X` ягодная, `KNOB Y` хвойная, `VOLUME` снежная, фейдер с ягодным ползунком |
| Studio | **точно та же** хвойная «flocked» текстура, зерно, снежная крошка и снежинки, что и на основном экране (без затемнения), карточки `#122922 / #1C3A31`, хвойные линии, золотые заголовки; леденцовая полоса 7 px / шаг 11 — как на панели |
| Иконка | 1024×1024: хвойный корпус, леденцовая кромка, `Noel` (Mountains of Christmas) + падуб, подпись `festive sampler`, вкладки и подписи Barlow Condensed, клюквенная решётка, золотые `120` (UnifrakturCook), ёлка с огнями и Санта-сани, клавиши A–D и пэды |

Превью:

![Панель Noel Sampler](assets/sampler-desktop.png)
![Noel Sampler и Studio](assets/sampler-docked.png)
![Studio — трекер](assets/studio-scenes.png)
![Компактная колода](assets/sampler-phone.png)

## 3. Нормальные названия элементов (как в K.O. II)

Внутренние идентификаторы ядра/тестов (`PanelMode`, `ValueKey`, строки команд)
не менялись. На экране — нормальные английские названия:

| Было | Стало | Назначение |
|---|---|---|
| `summa` (вкладка) | **FX** | мастер-эффекты и компрессор |
| `intus` | **INPUT** | источник входа LR/L/R/C |
| `sync · midi` | **SYNC · MIDI** | MIDI-шит |
| `data` | **STUDIO** | Studio-трекер |
| `ignito` | **POWER** | standby (стоп + mute) |
| `fabula` | **PLAY** | play / pause |
| `codex` | **REC** | record arm / запись |
| `manus` | **MAIN** | главный режим / выход из Studio |
| `committo` | **COMMIT** | снимок сцены |
| `sonus` | **SOUND** | выбор сэмпла |
| `edito` | **EDIT** | Sound Edit: SND / TRIM / ENV / MUTE / RAND / TIME |
| `tempus` | **TEMPO** | темп / tap tempo |
| `necto` | **LOOP** | кольцевой луп |
| `demus` | **DEMO** | демо-грув |
| `exemp` | **SAMPLE** | режим сэмплирования |
| `quantum` | **TIMING** | интервал / swing |
| `correctus` | **CORRECT** | квантайз нот пэда |
| `pocus` | **PUNCH FX** | 12 momentary эффектов |
| `summa` (нижняя половина) | **MASTER FX** | мастер-выход |
| `erado` | **ERASE** | стирание нот пэда |
| `systema` | **SYSTEM** | настройки |
| `claves` | **KEYS** | хроматический/ладовый режим |
| `faedr` | **FADER** | режим назначения фейдера |
| `altero` | **SHIFT** | модификатор-защёлка |
| `magnitudo` | **VOLUME** | мастер-громкость |
| `pulsus` / `metrum` | **KNOB X** / **KNOB Y** | контекстные ручки |
| `intra` | **ENTER** | нижний правый пэд |
| `livel / mobi / tractus / ater / clarus / pocus / initii / finis / panem / tonus / velix / modus` | **LEVEL / MOD / TIME / LPF / HPF / FX SEND / ATTACK / RELEASE / PAN / PITCH / VELOCITY / MOD RATE** | 12 назначений фейдера |
| `TREMOLUS … GRANUM` | **TREMOLO / BASS DROP / BIT CRUSH / LOW PASS / HIGH PASS / ECHO / BEAT REPEAT / TAPE STOP / FILTER LFO / PITCH RAND / RING MOD / STUTTER** | 12 punch-in эффектов |
| `Dungeon Echo, Torture Chamber Reverb, Distortion, Bardic Ensemble, Filter, Compressor, Dimension Expander` | **Jingle Echo, North Pole Reverb, Frost Drive, Carol Ensemble, Frost Filter, Snow Compressor, Winter Width** | 7 мастер-эффектов |

- **Кнопки Studio:** все кнопки (`Scene 01`, `Bounce`, кубик, dock, чипы групп A–D, степперы LEN/BAR, стрелки NUDGE и нижнее меню Pads/Samples/Scenes/Library/Chords`) используют один компонент `_StudioKey` с геометрией клавиш основного экрана: тёмное гнездо radius 10, отступ 4 px, колпачок radius 7, рамка 1.2 px, градиент, тень и анимация утапливания при нажатии.
- **Нижнее меню Studio:** Pads / Samples / Scenes / Library / Chords — отдельные скруглённые кнопки с небольшими зазорами прямо на текстуре, без общего тёмного контейнера. Трекер (сетка, линейка долей и кнопки пэдов 7…ENTER) оставлен с тёмной подложкой, как было.

## 4. Новогодний набор звуков

- **225 сэмплов:** 220 нумерованных + 5 лупов; 48 кГц / 16 бит моно; 375,3 с;
  `content/factory_pack` — 72,1 МБ decoded f32; `sampler-cli verify` — OK.
- **Категории:** drums 69, phrases 45, instruments 13, one-shots 28, sfx/foley 65,
  kits 5 (id 1001–1005). Стартовый кит 48 пэдов переназначен на Noel-сэмплы.
- **Санта и Рождество:** `HO HO HO`, `MERRY XMAS`, `HA HA HA`, `SANTA LAUGH`,
  `SANTA HO HO`, `HO HO HA`, `ELF HELLO`, `ELF GIGGLE`, `NOEL VOICE`, `CHEERS`,
  `KIDS CHEER`, `CAROL CROWD`, `PARTY CROWD`, `CAROL CHOIR`, `NOEL PHR A–C`,
  `SLEIGH PHR A–C`, `JINGLE PHR A–C`, `SILENT PHR A–C`, `NORTH PHR A–C`.
- **Колокола и бубенцы:** `SLEIGH BELL(S)`, `JINGLE BELL(S)`, `BELL HAT/TOM`,
  `HAND BELLS`, `TUBULAR BELL`, `CHURCH BELL(S)`, `CLOCK CHIME`, `DOOR BELL`,
  `STAR CHIME`, `BELL TREE`, `FINAL BELL`.
- **Инструменты:** `CELESTA`, `MUSIC BOX`, `GLOCKENSPIEL`, `TOY PIANO`,
  `ACCORDION`, `HARP`, `CHOIR PAD`, `BASS BELL`.
- **Фоли:** `SNOW STEP/CRUNCH/PACK`, `ICE CRACK/SLIDE`, `SNOWFALL`,
  `WINTER WIND`, `BLIZZARD`, `REINDEER`, `SLEIGH HORN`, `CHIMNEY FIRE`,
  `KETTLE WHISTLE`, `COCOA POUR`, `CUP CLINK`, `FEAST TABLE`, `GIFT WRAP`,
  `GIFT TEAR`, `RIBBON CUT`, `BOX OPEN`, `BOW POP`, `CRACKER A/B`,
  `TOY SQUEAK/WINDUP/DRUM`, `NUTCRACKER`, `SLEIGH RUMBLE/CRASH`,
  `STAR TWINKLE`, `MAGIC SPARKLE`, `WAND CHIME`, `FROST/SNOW WHOOSH`,
  `WINTER THUNDER`, `BELL SWELL`, `GLASS SPARKLE`, `ICE TINGLE`, `SNOWMAN PLOP`.
- **Kits:** `NOEL KIT 001` Sleigh Groove 120 BPM, `002` Jingle Break 126,
  `003` Music Box Sleigh 116, `004` Bell Tower 112, `005` Toy March 132.
- **Происхождение:** все сэмплы оригинальные — синтез с нуля
  (`tools/generate_noel_sounds.py`, NumPy/SciPy + системный `say` для голосов).
  Лицензионных ограничений нет. Открытые CC0-библиотеки не использовались;
  банк можно дополнить ими без смены формата, если заказчик захочет больше
  «живых» записей.

## 4а. Что нового в v0.1.1

- **Банк проектов и сцен:** 9 проектов (1–5 заводские: `First Snow` 108 BPM,
  `Yule Log`, `Workshop Waltz`, `Midnight Bells`, `North Pole Run`; 6–9 пустые),
  4 группы × 99 паттернов, 99 сцен, `COMMIT` сохраняет снимок сцены, изменения
  автоматически пишутся в `projects.json` (macOS:
  `~/Library/Application Support/NoelSampler/`).
- **9 демо-песен:** `First Snowfall`, `Candlelit Eve`, `Mistletoe Market`,
  `Silent Stable`, `Fireside Waltz`, `Northern Lights`, `Starlight Rush`,
  `Midnight Choir`, `New Year Dawn`; демо временное, выбор пэдами 1–9, выход
  возвращает пользовательский проект.
- **Захват входа и сэмплирование:** в режиме `SAMPLE` удержание пэда пишет вход
  (LR/L/R/C) в свободный пользовательский слот 221–720; диалог импорта
  поддерживает число слайсов, `LIVE CHOP`, beat-chop; waveform-редактор —
  peaks, normalize, reverse, rename; пользовательский банк сохраняется и
  загружается при старте.
- **Bounce:** `Bounce · Export` рендерит микс и stems (WAV) в папку экспорта.
- **Systema:** размеры `7/8`, `9/8`, `12/8` дополнительно к `4/4`, `3/4`, `6/8`,
  `5/4`; арпеджио на 1–3 октавы; MIDI clock out (internal/external, transport
  start/stop/continue и 24 PPQN clock); длина Necto loop 2–8 с.
- **MIDI out:** отправка clock/transport, pitch bend и program change.
- **Иконка:** исправлена типографика — `Noel` набрано Mountains of Christmas
  (раньше срабатывал системный fallback), вкладки и подписи — Barlow Condensed
  SemiBold, подпись `festive sampler`, золотые `120` — UnifrakturCook.

## 4б. Что нового в v0.1.2

- **iPadOS/iOS:** сборка и установка на физический iPad — `tools/install_ipad.sh`
  (Rust-движок под `aarch64-apple-ios` + статическая `libsampler_ffi.a`,
  `factory_pack` из 225 сэмплов и иконки в бандле, автоматическая подпись
  Personal Team, установка через `devicectl`). `DEVELOPMENT_TEAM` хранится в
  локальном `ios/Flutter/Local.xcconfig` и не попадает в репозиторий.
- **Иконки приложений:** для iPad сгенерированы собственные иконки всех размеров
  `AppIcon.appiconset` (без альфа-канала): Noel — зелёная рождественская панель,
  ёлка и золотое «120»; Medieval — оливковая панель, логотип Medieval и красное
  «120» (в парном приложении `1320 Medieval`).
- **Звук после переключения приложений:** `AVAudioSession` в режиме `.playback`
  с `.mixWithOthers` повторно активируется при возврате в приложение и после
  аудиопрерываний; Flutter получает уведомление по каналу `noel/audio`.
  В Rust добавлены `sampler_engine_pause_audio` / `sampler_engine_resume_audio`
  (перезапуск существующего потока cpal без пересоздания движка — паттерны,
  пэды, темп и эффекты сохраняются), в Dart — `WidgetsBindingObserver`
  (пауза в фоне, возобновление при возврате). Звук больше не пропадает при
  переходе между приложениями и не требует перезапуска.
- **Сборка macOS:** хост-сборка Rust линкуется через Command Line Tools, если они
  установлены — linker Xcode 27 для Rust cdylib давал dylib, отклоняемый dyld
  («mis-aligned LINKEDIT string pool»).

## 4в. Что нового в v0.2.0

- **VST3-инструмент для macOS (arm64):** `dist/Noel Sampler.vst3` собирается
  `tools/build_vst3.sh` и устанавливается в `~/Library/Audio/Plug-Ins/VST3`.
  Внутри — тот же Rust-движок (`sampler-engine`), набор из 225 сэмплов
  `factory_pack` в `Contents/Resources/factory_pack`, стартовый кит и демо-грув.
  Плагин загружает пак при активации, отдаёт стерео-выход (без аудиовхода) и
  принимает MIDI: ноты **36–83** — это 48 пэдов четырёх групп
  (36–47 = A, 48–59 = B, 60–71 = C, 72–83 = D). Транспорт хоста запускает/останавливает
  секвенсор, темп хоста синхронизируется автоматически. Параметры VST3: Volume,
  Group A–D Gain, Swing, Tempo, Sync to Host Tempo, Sequencer follows Host Transport
  (сохраняются в состоянии плагина хостом).
- **Редактор VST3 (egui):** окно 680×510 в палитре Noel — заголовок `Noel · festive
  sampler`, статус `PLAYING/STOPPED · BPM · voices` из телеметрии движка, слайдеры
  миксера и перформанса, сетка 4×12 пэдов (клик отправляет `PadDown` через
  lock-free очередь, подсветка по LED-маскам движка).
- **Проверка VST3:** `pluginval 1.0.4 --validate --strictness-level 5` — `SUCCESS`
  (открытие, редактор, открытие редактора во время обработки, аудио на 44.1/48/96 кГц
  с блоками 64–1024, состояние, автоматизация, параметры, шины). Unit-тесты
  плагина: MIDI-карта 48 пэдов, рендер звука по MIDI-ноте и демо-грува — OK.

## 5. Что проверено

- Rust: **48 тестов** (model, dsp, assets, engine, midi, ffi) — OK.
- Flutter: `flutter analyze` — без замечаний; **51 тест** (widget/unit, 5 golden,
  2 офлайн-FFI) — OK; golden-экраны обновлены под Noel и новую типографику.
- `sampler-cli verify`: 225 сэмплов, 72,1 МБ decoded, 375,3 с — OK.
- macOS-сборка: `dist/Noel Sampler.app` (~60 МБ, arm64), ad-hoc подпись
  `codesign --verify --deep --strict` — valid; `Info.plist`: Noel Sampler /
  `app.noel.sampler` / `NoelSampler`; в `Resources/factory_pack` — 225 WAV;
  `libsampler_ffi.dylib` экспортирует `sampler_engine_chop_wav_at`;
  в `App.framework` — `MountainsOfChristmas-Bold.ttf`, `display_miniature.png`
  больше не используется. Приложение **не запускалось**.
- **Docked-режим:** панель и Studio стыкуются без зазора и всегда имеют одинаковую высоту (общая сцена; при нехватке ширины уменьшается высота обеих панелей); верхняя красно-белая полоска масштабируется одинаково (7 px × масштаб панели), радиус скругления у обоих краёв одинаковый (14 px × масштаб). Текстура Studio рисуется в том же логическом масштабе, что и холст панели (зерно, снежная крошка, снежинки и пятна совпадают по размеру и плотности), а градиент продолжает тон правого края панели — на стыке цвета совпадают (проверено по пикселям golden `sampler_docked.png`).
- **Поздние правки оригинала включены:** OLA time-stretch, детекция транзиентов
  в `CHOP 8`, `LIVE CHOP`, проекты/сцены/паттерны, демо-пак, захват входа,
  bounce-экспорт, расширенный Systema, MIDI clock/pitch bend/program change и
  соответствующие FFI-биндинги/бэкенды; брендинг и оформление — Noel.

## 6. Вопросы на согласование

1. **Название:** Noel / Noel Sampler / EP-1320 Noel — подтверждено.
2. **Палитра и оформление:** хвоя + снег + ягоды + золото, Санта/ёлка/олень на
   дисплее и иконке — принять или скорректировать?
3. **Названия элементов:** таблица из раздела 3 — утвердить формулировки
   (например, `MASTER FX` vs `FX`, `KNOB X/Y` vs `TEMPO/SWING`).
4. **Звуковой банк:** 225 оригинальных сэмплов — достаточно или добавить
   CC0-записи из открытых библиотек (тогда нужен список источников/атрибуция)?
5. **Демо-контент:** 9 демо-песен и заводские проекты 1–5 (DEMO_PACK) — готово
   в v0.1.1 в Noel-редакции; ждёт прослушивания заказчиком.

## 7. Артефакты

- `README.md` — обновлённое описание продукта.
- `dist/Noel Sampler.app` — готовая сборка macOS.
- `content/factory_pack/` — пак 225 сэмплов, `Noel sounds/` — исходники.
- `tools/generate_noel_sounds.py` — генератор банка.
- `apps/sampler/test/goldens/` — скриншоты-эталоны Noel.
