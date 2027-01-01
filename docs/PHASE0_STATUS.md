# Phase 0 — статус вертикального среза

> **Noel edition v0.1.1:** актуальное описание новогодней версии — в [README.md](../README.md)
> и [NOEL_EDITION.md](NOEL_EDITION.md). В форке 225 Noel-сэмплов, рождественское
> оформление, нормальные названия элементов (FX/INPUT/PLAY/REC/SOUND/EDIT/…)
> и шрифт Barlow Condensed для всех названий; технические детали ниже унаследованы
> от базовой версии и включают поздние правки (OLA time-stretch, CHOP 8 по
> транзиентам, LIVE CHOP, банк проектов/сцен, 9 демо-песен, захват входа,
> bounce-экспорт, расширенный Systema, MIDI clock out).

Обновлено: 2026-12-30. Приложение и аудиовыход **не запускались** после указания
заказчика «не включай приложение без разрешения». Все проверки ниже — сборка,
unit/widget/golden-тесты и офлайн-рендер без открытия аудиоустройств.

## Что уже работает в коде

### Rust-ядро (`native/`)

| Крейт | Содержимое |
|---|---|
| `sampler-model` | Лимиты и типы (9 проектов, 4×12 пэдов, 96 PPQN, 12 моно / 6 стерео, заметки, паттерны, манифест пака) |
| `sampler-dsp` | `SampleBuffer` с cubic Hermite интерполяцией, attack/release-огибающая, pan-law, soft limiter, `PunchFx`-трейт и 12-слотовый `PunchBank` с заглушками |
| `sampler-assets` | WAV decode/encode, сборка `factory_pack` со снятием ID3, SHA-256, канонические имена, загрузка и проверка пака |
| `sampler-engine` | 48 пэдов, голосовой пул 12 единиц (стерео занимает 2), кража голосов, `oneshot`/`key`/`legato`, mute groups, секвенсор 96 PPQN с sample-accurate планированием, горячая замена паттерна (`Command::ReplacePattern`) без сброса позиции, длина паттерна 1–99 тактов, `oneshot` в секвенсоре играет сэмпл целиком, телеметрия bar/beat/step локальна активному паттерну; назначение сэмпла на пэд на лету (`AssignPad`), параметры пэда (`SetPadParam`: amp/pitch/pan/play mode/trim/attack/release/mute group/MIDI channel/root), громкость группы (`SetGroupGain`), claves-транспонирование (`SetClaves`), swing (`SetSwing`) |
| `sampler-midi` | Разбор MIDI-сообщений, маршрутизация нот на 12 пэдов (любая октава), clock/start/continue/stop, канальный фильтр, `MidiService` на `midir` (CoreMIDI/WinMM/ALSA): список портов, подключение/отключение input/output, отправка нот |
| `sampler-host` | Desktop-хост вывода на `cpal` (CoreAudio/WASAPI/ALSA), форматы f32/i16/u16, без аллокаций в callback |
| `sampler-ffi` | C ABI: управление engine, загрузка пака, демо-сетап, транспорт, темп, пэды, замена паттерна (`sampler_engine_set_pattern`), телеметрия (struct 88 байт), MIDI-функции; заголовок `native/include/sampler_ffi.h` |
| `sampler-cli` | `pack`, `verify`, `render` (офлайн), `midi-list`, `play` (live, не запускать без разрешения) |

### Проверенные артефакты

- `content/factory_pack/`: **225 сэмплов** (220 ROM + 5 KITS), **42 МБ** вместо
  170 МБ сырья (ID3 снят), длительность 453,5 с; `manifest.json`.
- `artifacts/phase0-demo.wav`: офлайн-рендер оригинальной демо-грув-петли на
  8 секунд (48 кГц, stereo, 72 события за 4 такта, peak 0.772, RMS 0.1493).
- Rust-тесты: **46** тестов (model 2, dsp 11, assets 3, engine 21, midi 5, ffi 4).
- Flutter: `flutter analyze` — без замечаний; **43** теста (37 widget/unit +
  4 golden + 2 офлайн-FFI), включая точные подписи, клавиатуру 1–0, кликабельный
  Studio-трекер, выбор длины паттерна 1–99 тактов и навигацию по тактам,
  живой блок 3×4 на дисплее (батарея/MUTO/CLAVES/FAEDR, 4 уровня FAEDR VALUE,
  группы A–D), рандом паттерна кубиком только выбранной группы, уведомления
  в пределах своего блока в докнутом Studio, экранную кнопку/Esc выхода из
  fullscreen, видимое нажатие клавиш панели, анимацию подсветки барабанов, отсутствие растягивания панели в широком окне,
  full-bleed iPad 834×1194, боковую data-панель справа от семплера, режимы и
  команды кнопок панели (sonus/edito, claves, tempus/quantum, codex-запись,
  minus/plus, erado, systema, demus, ignito, altero, fader/magnitudo, X/Y-ручки),
  рандомное распределение сэмплов, библиотеку 225 сэмплов с назначением на пэд,
  секцию D (12 уникальных сэмплов: 5 KITS + 7 SFX/Foley), наличие всех 225
  сэмплов (220 ROM + 5 KITS) в каталоге и экранную справку по кнопкам.)

### Flutter-приложение (`apps/sampler/`)

- **Аппаратная панель 1:1** (`HardwarePanel`, холст 1200×1659):
  - **macOS / Windows** — панель целиком, вписанная по центру тёмного фона
    (`BoxFit.contain`, максимум 720×996 логических px, без растяжения на весь
    экран); **iPadOS / Android-планшеты, портрет** — та же панель
    **full-bleed ровно по размеру экрана** (`BoxFit.fill`, без SafeArea-полей,
    immersive-режим); **iPad landscape** — 1:1 по высоте с полями;
  - верхние вкладки `summa / intus / sync·midi / data / ignito`, бренд-блок
    `Noel` + `festive sampler`, решётка динамика, чёрный дисплей,
    оливковая панель управления;
  - точные подписи: `magnitudo`, `pulsus`, `metrum`, `augeo`, `swingus`,
    `sonus/edito`, `manus/committo`, `tempus/necto`, `demus/exemp`,
    `quantum/correctus`, `pocus/summa`, `erado/systema`, `claves`, `faedr`,
    `altero`, `codex`, `fabula`, `intra`, `livel`, `mobi`, `tractus`, `ater`,
    `clarus`, `pocus`, `initii`, `finis`, `panem`, `tonus`, `velix`, `modus`;
    пэды **7, 8, 9 / 4, 5, 6 / 1, 2, 3 / ., 0, intra**; группы **A–D**;
  - готический шрифт **UnifrakturCook** (OFL) для названий кнопок, крутилок,
    печатных подписей, цифр дисплея и красных литер групп A–D; **Pirata One** для
    знака Noel; **RuslanDisplay** для кириллицы; **Barlow Condensed** для
    служебных overlay-элементов и имён сэмплов; размеры подписей увеличены для
    читаемости (печатные подписи, split-клавиши, имена пэдов, трекер);
  - клавиши групп A–D — красная литера UnifrakturCook + симметричный оливковый
    орнамент-росчерк (`group_key_face.dart`), полностью обрезанный внутри рамки
    клавиши (как в оригинале, без выхода за границы);
  - **GothicDisplay**: цифры BPM в стиле референса — чёрно-буквенный готический
    шрифт с красным градиентом, 3D-экструзией, стенсил-вырезами, ромбами-
    разделителями и тусклыми призрачными цифрами позади;
  - **центральная зона дисплея как в оригинале**: `bar`/`tic`, крупные готические
    цифры BPM, красная точка записи (загорается при `codex`), треугольник play
    (загорается при воспроизведении), лента режима (`manus`/`sonus`/`tempus`),
    чашечные весы и четверочастный щит с синими знаками; убраны неоригинальные
    текстовые колонки AUDIO/MIDI/VOICES, контекстная строка режима вынесена
    мелким шрифтом к нижнему краю стекла;
  - **крутилки и фейдер**: ручки `magnitudo`/`pulsus`/`metrum` — двухъярусные
    объёмные (широкий диск + приподнятая центральная шляпка, блики и тени);
    блики/фаски/градиент поворачиваются вместе с углом ручки, поэтому вращение
    видно на самой ручке; фейдер — широкий чёрный паз, тёмно-зелёный
    куполообразный ползунок, а неподвижная перекладина с «крыльями» закреплена
    на корпусе в центре и не пересекает чёрный вырез (рисуется под пазом);
    между `claves` и `faedr` — оригинальный печатный знак (квадрефолий +
    падуб с ягодами, как после логотипа Noel;
  - **текстура корпуса**: плотная пескоструйная «кожа» — парные светлые и
    тёмные крупинки рельефа + тёмные поры по всей оливковой панели;
  - **иллюстрация дисплея 1:1**: `assets/images/display_miniature.png` — точный
    фрагмент 250×270 px из референса (координаты (930, 450) исходника
    1200×1659), вставлен в те же координаты; края аккуратно скруглены альфой,
    фон поддерживается тёмным градиентом; три барабана подсвечиваются
    анимированным тёплым свечением по LED-маскам пэдов (kick/snare/hat) с быстрым
    входом (45 мс) и плавным затуханием (280 мс);
  - функциональные элементы Phase 0: пэды активной группы, выбор группы A–D,
    `fabula` (play/stop), `codex` (stop/rewind), X (`pulsus`) — темп
    вертикальным drag, фейдер — мастер-громкость, вкладка `sync·midi` — MIDI-шит,
    `data` — статус пака/движка; остальные клавиши показывают подсказку Phase 1.
- **Окно macOS, Studio и fullscreen**: Swift-раннер открывает контент в пропорции 1200:1659 высотой 82% экрана (520–820 pt), минимум 360×498, максимум 720×996; при закрытой Studio aspect ratio заблокирован. Вкладка `data` по умолчанию открывает Studio **как основное окно** (заменяет семплер). Боковая панель справа открывается только кнопкой `studio-dock-toggle` в шапке Studio: Flutter вызывает `noel/window.setSidebar` → native-окно расширяется на 600 pt (aspect снимается), панель остаётся слева; повторное нажатие возвращает трек в основное окно, `Pads` закрывает Studio. Снекбары Studio обёрнуты в собственный `ScaffoldMessenger`, а тосты панели в докнутом режиме получают правый отступ на ширину сайдбара — уведомления остаются в своём блоке, не на всё окно. Полноэкранный режим (зелёная кнопка / `Cmd+Ctrl+F`) — собственное полноэкранное окно: `SamplerWindow` игнорирует constrainFrameRect, `contentAspectRatio` на время fullscreen выставляется в пропорцию экрана (нулевой aspect с ограничениями давал NaN-фрейм и падение), `setFrame(screen.frame)` разворачивает окно и Flutter-view ровно на весь экран; панель по центру на тёмной радиальной подложке; в fullscreen dock делит экран между семплером и Studio; выход — `Esc`, `Cmd+Ctrl+F` (локальный key monitor + меню), пункт Exit Full Screen или кнопка `ESC` (`exit-fullscreen`) поверх экрана; состояние fullscreen приходит из native через `fullscreenChanged`, из Flutter — метод `setFullscreen`.
- **Studio-трекер** (`studio_screen.dart`): открывается по вкладке `data`; палитра Studio в гамме семплера (тёмно-зелёный фон/карточки `#121914/#1C2820/#2A372B`, оливковые линии `#4E5A3A`, костяной текст `#EDE5CF`, красные акценты `#C7371D/#E1482B`; ноты — `padActive`/`shellHighlight`/`bone`); оливковая текстурная подложка пока отложена; трекер 16 шагов в баре × 12 дорожек с группами A–D, блоками нот, плейхедом по телеметрии, компактной однострочной строкой статуса под шапкой (`PLAYING/STOPPED · бар.доля · BPM · 4/4 · такты · GRP`) и нижней навигацией Pads / Samples / Scenes / Library / Chords; **ячейки кликабельны мышью/пальцем** — клик по пустой ячейке добавляет ноту (с предпрослушиванием пэда), по ноте — удаляет; изменения сразу отправляются в движок через `sampler_engine_set_pattern` → `Command::ReplacePattern` (работает и во время playback). **Длина паттерна 1–99 тактов** (по умолчанию 1 такт, как в оригинале): селектор `LEN −/+` и постраничная навигация `BAR ‹/›`; при сокращении ноты за пределами новой длины удаляются, при удлинении длина паттерна и сетка обновляются на лету. `oneshot`-сэмплы в секвенсоре звучат целиком и не обрезаются шагом/первым тактом. Samples — 48 назначенных сэмплов с превью, Library — карточки контента, Chords — заглушка Phase 2. Данные трекера Phase 0 — оригинальная демо-петля (2 паттерна).
- **Клавиатура**: `HardwareKeyboard`-обработчик в `SamplerHomePage`; клавиши 1–0, `.`, Enter и numpad играют пэды в активной группе (key down/up); `Space` — play/pause (`fabula`); `-`/`+` (и numpad) — контекстные `minus`/`plus`; работают при открытом Studio (main и docked). В шапке Studio — кнопка с наклонённым игральным кубиком `studio-dice-button`: и тап, и долгое нажатие пересобирают музыкальный паттерн **только активной группы** A–D (шаблоны по типу группы: drums / low-stabs / instruments / kits-foley) и сразу отправляют его в движок; остальные группы не меняются.
- **Шрифты и графика**: UnifrakturCook (готические заголовки/подписи/навигация/снэкбары/литеры A–D; кириллица — RuslanDisplay), орнамент-росчерк A–D рисуется программно внутри рамки клавиши (`group_key_face.dart`), Barlow Condensed для имён сэмплов, списков и служебных статусов; размеры подписей панели и трекера увеличены; оливковая панель — мелкозернистая текстура; в дисплее разведены зоны цифр/весов/статуса/щита; три барабана на иллюстрации анимированно подсвечиваются; иконка обновлена. **Блок 3×4 слева на дисплее** (`display_status_grid.dart`) повторяет оригинальную карту 60 иконок: фиксированные слоты-индикаторы — свеча-батарея, MUTO (2+ пэда в одной mute-группе), CLAVES MODE, FAEDR-автоматизация (погашен, пока нет автоматизации); столбец FAEDR VALUE из 4 иконок (highest/high/low/lowest), где по значению фейдера группы горит ровно одна (порог 75/50/25 %); столбец GROUP A–D с подсветкой активной группы. В центральной зоне `bar` при quantize и `tic` при free time.
- **Сэмплы, библиотека и рандом**: в `factory_pack` и каталоге **225** сэмплов (220 ROM id 1–220 + 5 KITS id 1001–1005), все файлы на месте и вшиты в `.app/Contents/Resources/factory_pack`. **Секция D** — набор из 12 уникальных сэмплов (5 KITS + 7 SFX/Foley). Studio → Samples: вкладки `ASSIGNED · 48` и `LIBRARY · 225` (все категории с назначением на выбранный пэд). Sonus листает весь каталог (`N/225`, altero+± = шаг 10). Рандомное распределение: Studio → Samples → `RANDOM` (все 48 пэдов) и `RANDOM` у группы; панель `edito` → страница `RAND` (X — группа/ALL, Y — CAT/ANY, тап по пэду — перемешивание и назначение в движок). BPM-дисплей показывает одну десятичную точку без лишних разделителей.
- **`minus` / `plus` как в оригинале**: шаги/такты в `manus`, длина/дублирование паттерна в `codex`, выбор сэмпла ±1/±10 в `sonus`, страницы `edito`, quantize/free в `quantum`, слоты `pocus`, октава `claves`, источник входа LR/L/R/C в `exemp`, BPM в `tempus`.
- **Мастер-эффекты (pocus) и Summa**: 7 мастер-эффектов на шине send — `DUNGEON ECHO` (X длина, Y feedback), `TORTURE CHAMBER REVERB` (X размер, Y тембр), `DISTORTION` (X drive, Y tone), `BARDIC ENSEMBLE` (X скорость LFO, Y глубина), `FILTER` (X биполярный LP/HP, Y резонанс), `COMPRESSOR` (X drive, Y speed), `DIMENSION EXPANDER` (X скорость, Y задержка) + мастер-компрессор Summa (X drive, Y speed) — `sampler-dsp/src/master_fx.rs`, шина групп `group → send → master pocus → сумма → Summa → punch-in → master gain/limiter`. В UI шит `Summa · Master Out` (кнопка `summa`/ручка magnitudo или `altero + pocus`): выбор эффекта (OFF + 7), слайдеры POCUS X/Y, SEND A–D, DRIVE/SPEED; FFI `sampler_engine_set_group_send`, `sampler_engine_set_master_fx`, `sampler_engine_set_master_compressor`. Основной эффект по умолчанию OFF, Summa при drive=0 прозрачен (звук по умолчанию не меняется).
- **Claves-гаммы, note repeat, live count-in, correctus на ходу, метроном, pocus solo**: в `Systema` — выбор лада/гаммы `claves` (12T/MAJ/MIN/DOR/PHR/LYD/MIX/LOC/MA.P/MI.P; движок `SetClavesScale`, FFI `sampler_engine_set_claves_scale`, октава суммируется) и метроном (OFF / REC / ALL + громкость; движок генерирует клик на каждом ударе при игре, в режиме REC — только при `setRecording(true)`, FFI `sampler_engine_set_metronome`, `sampler_engine_set_recording`); в `quantum` удержание пэда запускает note repeat с интервалом выбранного квантайза и BPM; `quantum correctus` работает и во время воспроизведения; `codex` + `fabula` из остановки запускает 4-ударный count-in (`COUNT-IN 4…1`) и затем запись; в режиме `pocus` клавиши групп A–D включают/снимают solo групп (битовая маска в движке `SetSoloMask`, FFI `sampler_engine_set_solo_mask`), а ручки X/Y регулируют параметры выбранного мастер-эффекта pocus (FFI `sampler_engine_set_master_fx`).
- **Studio-редактор нот, размер такта, Necto loop**: в Scenes под LEN/BAR добавлена строка `NUDGE / VEL / DUR`: кнопки `NUDGE ‹ ›` сдвигают ноты выбранного пэда на шаг (24 тика; выбранный пэд — последняя нажатая ячейка, долгое нажатие по ноте выбирает её), для выбранной ноты доступны `VEL −/+` (±8, 1–127) и `DUR −/+` (шаг 24 тика, длительность уходит в движок через `durationTicks`); в `Systema` добавлен выбор размера такта `4/4 · 3/4 · 6/8 · 5/4` (движок `SetTimeSignature`: `beat_ticks`/`bar_ticks`, метроном и телеметрия bar/beat учитывают размер; FFI `sampler_engine_set_time_signature`); кнопка/режим `necto` включает захват 2 с перформанса в кольцевой буфер и зацикливание (повторное нажатие/выход из режима возвращает live; движок `SetNectoLoop`, FFI `sampler_engine_set_necto_loop`).
- **12 назначений фейдера и автоматизация**: в режиме `faedr` выбор пэда назначает фейдеру группы одно из 12 назначений (`LIVEL` уровень, `MOBI` глубина модуляции, `TRACTUS` скорость/varispeed, `ATER` LPF, `CLARUS` HPF, `POCUS` send, `INITII` attack, `FINIS` release, `PANEM` pan, `TONUS` pitch ±12, `VELIX` amp, `MODUS` скорость модуляции); движение фейдера применяется в движке (`SetFader`/FFI `sampler_engine_set_fader`), при записи (`setRecording(true)`) точки автоматизации пишутся в движок и при воспроизведении линейно интерполируются по тикам паттерна; `altero + faedr` сбрасывает назначение/значение и очищает автоматизацию (`ClearFaderAutomation`/FFI `sampler_engine_clear_fader_automation`).
- **Punch-in pocus (12 эффектов)**: `sampler-dsp/src/punch/` — `TREMOLUS` (tremolo/мьют-слайсер), `BASSUS` (октава вниз), `PUTRIDUS` (бит/сэмпл-крушер), `GRAVIS` (LPF), `ACUTUS` (HPF), `MISSIO` (echo throw), `REPETITIO` (beat repeat), `TARDUS` (tape stop), `FLUCTUS` (filter LFO), `FATUUS` (pitch randomiser), `CAMPANA` (ring mod — замена sample swap), `GRANUM` (stutter/гранулятор); карта `docs/spec/PUNCH_FX_MAP.md` + `content/punch_fx/punch_fx_map.json`, уверенность по слотам зафиксирована (устройства для сверки нет). В движке — команды `PunchDown/PunchMove/PunchUp/PunchAllUp` и слой в `finish_block` (мастер-микс до master gain/лимитера), до 4 одновременно по приоритету глубины, wet/dry 15 мс, без аллокаций в `process`; FFI `sampler_engine_punch_down/move/up/all_up`; в UI режим `pocus`: пэды показывают имена эффектов, удержание включает эффект с глубиной от давления (мышь/тач 0.8), `minus/plus`/X-ручка листают слот `POCUS N/12 NAME`, повторный `pocus` выключает режим и сбрасывает удержания.
- **Кнопки панели**: `fabula` play/pause; `codex` record arm/запись (шаг/плейхед); `magnitudo` — мастер-громкость, фейдер — уровень активной группы; X/Y-ручки контекстные (темп/swing, sonus amp/pitch, edito play mode/pan/trim/attack/release/mute group, quantum interval/swing); `sonus` — просмотр 225 сэмплов с превью и переназначением пэда; `edito` — страницы SND/TR/EN/MUTO; `claves` — реальное хроматическое транспонирование выбранного сэмпла по 12 пэдам + октава; `manus/committo` — главный режим/снимок сцены (undo); `tempus/necto` — темп с tap tempo / индикатор Necto; `demus/exemp` — демо-грув / режим сэмплирования; `quantum/correctus` — интервал/swing/free time и квантайз пэда; `pocus/summa` — 12 punch-in эффектов / мастер-выход; `erado/systema` — стирание нот пэда / настройки MIDI-канала; `minus/plus` контекстные; `altero` — защёлка-модификатор (в т.ч. точная настройка ручек ×0.35). Нижние половины split-клавиш кликаются отдельно. Часть глубоких функций остаётся отдельными задачами: захват входа (`exemp`), 9 демо-песен и проекты (`demus`, DEMO_PACK), Necto loop, time-stretch/MIDI-страницы sonus edito.
- **Компактная колода для телефонов** (iPhone/Android, окна < 640 dp) —
  максимально приближена к референсу: те же вкладки, тёмно-зелёный бренд-блок с
  мини-решёткой, чёрный дисплей с `GothicDisplay`, костяные клавиши A–D с
  готическими литерами, 3×4 пэда с аппаратными угловыми метками, нижний ряд
  `X-ручка · fabula · codex · рокер +/−`.
- **MIDI**: `MidiService` (`midir`) + C ABI + `MidiSheet` — список input/output
  портов, подключение/отключение, refresh, фильтр канала (ALL / CH 1–16); ноты
  любого диапазона по модулю 12 играют 12 пэдов активной группы; Start/Stop/
  Continue управляют транспортом; нажатия пэдов из UI уходят в MIDI OUT (канал
  10). В тестах — fake-бэкенд; реальный MIDI-порт здесь недоступен (устройства не
  подключены), проверка с «железом» — следующий шаг.
- **Офлайн-слой**: `NativeSamplerBackend` (dart:ffi) и `FakeSamplerBackend`;
  офлайн-FFI-тест подтверждает загрузку пака, размер C-структуры телеметрии (88
  байт), `setTempo` и MIDI JSON **без запуска аудио**.
- **Шрифты и лицензии**: Pirata One, UnifrakturCook, Barlow Condensed — OFL;
  файлы лицензий лежат в `assets/fonts/`.

## Первая сборка под macOS

- Артефакт: `dist/Noel Sampler.app` (~60 МБ, arm64, ad-hoc подпись).
- Сборка без полного Xcode: `tools/build_macos_app.sh` → `flutter assemble`
  (release AOT `App.framework`, `FlutterMacOS.framework`, шрифты/ассеты) →
  компиляция Swift-раннера `tools/macos_app/main.swift` через CLT `swiftc` →
  сборка бандла (`FlutterMacOS.framework`, `App.framework`,
  `libsampler_ffi.dylib`, `Resources/factory_pack` 225 сэмплов, `AppIcon.icns`,
  `Info.plist`) → ad-hoc `codesign`.
- Проверено статически: `codesign --verify --deep --strict` — valid; `plutil -lint`
  — OK; архитектуры arm64; rpath `@executable_path/../Frameworks`; 225 WAV в
  `Resources/factory_pack`; ассет `display_miniature.png` в
  `App.framework/.../flutter_assets`. Приложение **не запускалось** — запуск и
  проверка только с разрешения заказчика.
- MIDI-хосты для iOS/Android (CoreMIDI/Android MIDI) отложены до первой сборки
  под Mac и её проверки (решение заказчика).

## Что пока не сделано (следующие инкременты)

1. **Упаковка dylib в macOS/iOS/Windows/Android-приложение.** Сейчас
   `tools/build_native.sh` собирает release и кладёт `libsampler_ffi.dylib` в
   `apps/sampler/macos/Frameworks/`; подключение в Xcode/CMake/Gradle и подпись
   требуют Xcode/Android SDK (на этой машине установлен только Command Line
   Tools, без Xcode и Android SDK).
2. **Нативные мобильные аудиохосты.** Apple AVAudioEngine/CoreAudio-хост и
   Android Oboe-хост, iOS AVAudioSession, background audio, permissions
   микрофона. Сейчас desktop-хост работает через `cpal`.
3. **Мобильные MIDI-адаптеры (после проверки сборки под Mac).** На desktop MIDI уже работает через `midir`;
   для iOS/iPadOS нужен CoreMIDI-адаптер (включая BLE), для Android — Android
   MIDI API / BLE. Интерфейс `MidiService` и маршрутизация уже выделены.
4. **Полный домен и секвенсор:** 9 проектов, 4×99 паттернов, 99 сцен, commit,
   запись live/step, undo, персистентность SQLite, автоматизация фейдера,
   Necto loop, арпеджиатор, claves, квантайз-корректус, 7 send-эффектов,
   мастер-компрессор, сэмплирование с микрофона/входа, chop, time-stretch.
   Сейчас реализован вертикальный срез: один демо-проект, 2 демо-паттерна
   (16 шагов в баре, длина 1–99 тактов настраивается в Studio), базовые голоса и
   мастер-лимитер.
5. **Punch-in FX:** 12 эффектов реализованы (`native/crates/sampler-dsp/src/punch/`),
   карта — `docs/spec/PUNCH_FX_MAP.md` и `content/punch_fx/punch_fx_map.json`,
   тесты DSP/движка/FFI/UI; сверка с физическим устройством не проводилась
   (уверенность по слотам указана в карте).
6. **9 демо-песен и 5 заводских проектов** — по `docs/tasks/DEMO_PACK.md`.
7. **Проверка latency и live-запуск** — только с разрешения заказчика.

## Как собрать и проверить без запуска приложения

```bash
# 1. Нативная библиотека + CLI + пак + staging dylib для macOS
./tools/build_native.sh

# 2. Rust-тесты
cargo test --manifest-path native/Cargo.toml --workspace

# 3. Flutter статический анализ и тесты (без запуска приложения/аудио)
cd apps/sampler
flutter analyze
flutter test
```

Чтобы запустить приложение позже (после разрешения), нужно собрать/встроить
`libsampler_ffi` и указать пути:

```bash
flutter run -d macos \
  --dart-define=SAMPLER_FFI_LIB="$PWD/../../native/target/release/libsampler_ffi.dylib" \
  --dart-define=SAMPLER_PACK_DIR="$PWD/../../content/factory_pack"
```

(Для полноценной сборки macOS нужен установленный Xcode.)
