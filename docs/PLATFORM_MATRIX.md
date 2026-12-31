# Платформенная матрица

Документ фиксирует различия ОС, контракт нативных аудиохостов, упаковку, сборку,
тестовый парк и комплаенс.

## 1. Поддерживаемые платформы

| Платформа | Минимум | Архитектуры | UI | Аудио-хост | MIDI | Поставка |
|---|---|---|---|---|---|---|
| macOS | 13 Ventura | arm64 + x86_64 (universal) | Flutter macOS | Swift: AVAudioSession/AVAudioEngine или AudioUnit HAL + CoreAudio | CoreMIDI | notarized DMG / Mac App Store |
| Windows | 10 22H2 / 11 | x64 (arm64 — после релиза) | Flutter Windows | Rust: WASAPI shared (IAudioClient3), exclusive — опция | WinMM / UWP MIDI | MSIX + подписанный установщик |
| iOS | 16 | arm64 | Flutter iOS | Swift: AVAudioSession + AVAudioEngine/AudioUnit, CoreMIDI | CoreMIDI (USB/BLE/сетевой) | App Store / TestFlight |
| iPadOS | 16 | arm64 | тот же бинарник, адаптивный UI | то же | CoreMIDI | App Store / TestFlight |
| Android | 10 (API 29) | arm64-v8a (x86_64 — эмулятор/тесты) | Flutter Android | C++/NDK + Oboe (AAudio → OpenSL ES) | Android MIDI API (USB/BLE) | AAB Google Play + APK для сайдлоада |

Решение о более старых версиях (например, iOS 15, macOS 12, Android 9)
принимается по данным магазинов после Phase 0; архитектурно они не требуются.

## 2. Контракт нативного аудиохоста

Хост — тонкая обёртка устройства. Он **не** содержит секвенсора, DSP и модели
проекта. Обязанности:

1. Открыть устройство вывода/ввода с запрошенными `sample_rate`, каналами и
   буфером; сообщить фактические значения и оценку задержки.
2. В аудиопотоке реального времени вызывать
   `sampler_engine_render(engine, out_ptr, frames, in_ptr, frames, host_time_ns)`.
3. Уметь работать full-duplex (если ОС позволяет) либо принимать вход через
   отдельный поток и lock-free кольцо.
4. Сообщать о смене маршрута/устройства, прерываниях, перегрузке (xrun),
   изменении буфера/частоты и передавать это в UI и движок.
5. Предоставлять список устройств, выбор входа/выхода, тест-тон и latency.

Транспорт RT-событий: `engine_post_event`, параметры — через `dart:ffi`
(атомики). Хост не вызывает Session и SQLite.

### 2.1. Платформенный плагин для Flutter

`MethodChannel`/`EventChannel` (или federated plugin) с методами:

```text
listAudioDevices() -> [{id, name, kind, sampleRates, channels, isDefault}]
configureAudio({inputId?, outputId?, sampleRate?, bufferFrames?, allowBluetooth?})
startAudio() / stopAudio()
getAudioStatus() -> {sampleRate, bufferFrames, outputLatencyMs, inputLatencyMs, route, xrunCount}
setMonitoring(bool)
requestMicPermission() -> granted | denied | permanentlyDenied
audioEvents stream: routeChanged | interruptionBegan | interruptionEnded | deviceChanged | xrun | mediaServicesReset
```

Аналогичный минимальный интерфейс — для MIDI: список портов, открытие/закрытие,
входящие сообщения (поток), отправка, виртуальные порты (где поддерживаются).

## 3. Apple: macOS, iOS, iPadOS

### 3.1. Аудио

- **iOS/iPadOS**: `AVAudioSession` в режиме `.playAndRecord` (или `.playback` до
  первого сэмплирования), категория и опции выбираются по сценарию:
  `.defaultToSpeaker` для игры без наушников; `.allowBluetoothA2DP` — с
  предупреждением о повышенной задержке; `.measurement` — для записи с
  минимальной обработкой. Запрашиваем предпочитаемую частоту 48 кГц и
  `preferredIOBufferDuration` 5–10 мс. `UIBackgroundModes: audio` — фоновое
  воспроизведение; запись/мониторинг в фоне не гарантируются.
- **macOS**: CoreAudio HAL/AudioUnit output+input или AVAudioEngine; выбор
  устройства, поддержка aggregate devices, синхронизация input/output при
  наличии. Приложение в песочнице: `com.apple.security.device.audio-input`,
  `NSMicrophoneUsageDescription`; при необходимости — Hardened Runtime.
- **Обработка событий**: `AVAudioSession.interruptionNotification`,
  `routeChangeNotification`, `mediaServicesWereResetNotification`,
  `silenceSecondaryAudioHint`. После прерывания не запускать звук самовольно,
  если ОС требует явного возобновления. При `mediaServicesReset` пересоздать
  аудиограф хоста и переподключить `engine` без потери проекта.
- **Задержка**: сообщать `outputLatency + ioBufferDuration` (с поправкой на
  фактический sample rate), использовать для компенсации записи.

### 3.2. MIDI и файлы

- CoreMIDI: USB, Bluetooth MIDI, сетевой MIDI (опция), виртуальные порты
  (macOS и iOS). Обработка `MIDIPacketList` с временными метками; перенос в
  движок через lock-free очередь.
- Файлы: `UIDocumentPickerViewController` / SwiftUI `.fileImporter`,
  Share Sheet, drag & drop (iPad/Mac), внешние папки через security-scoped
  bookmarks для пользовательского sample-pack. iCloud Drive — как обычное
  файловое хранилище; CloudKit-синхронизация проектов — Extension (Phase 3+).
- macOS: песочница, доступ только к выбранным пользователем файлам, открытие
  `.msmp` двойным кликом (Document Type), меню и горячие клавиши.

### 3.3. Упаковка

- Xcode project/workspace, Swift Package для `AppleAudioHost`, Rust static
  libraries в xcframework (arm64-apple-ios, arm64-apple-ios-simulator,
  x86_64-apple-ios-simulator, arm64-apple-darwin, x86_64-apple-darwin).
- iOS: App Store Connect, TestFlight, Privacy Manifest (`NSPrivacyAccessedAPITypes`,
  `NSPrivacyCollectedDataTypes`), `NSMicrophoneUsageDescription` на понятном
  языке. iPad: поддержка всех ориентаций и Stage Manager (resizable window).
- macOS: Developer ID + notarization + stapled DMG, либо Mac App Store (sandbox).
  Universal binary; проверка запуска на Intel и Apple Silicon.

## 4. Android

### 4.1. Аудио

- **Oboe** (C++/NDK) в `AndroidAudioHost`: `AudioStreamBuilder` с
  `PerformanceMode::LowLatency`, `SharingMode::Shared`, `Format::Float`,
  запрос 48 кГц и минимального буфера; при `AudioStream::openStream()` —
  `setBufferSizeInFrames` в разумных пределах. Full-duplex `FullDuplexStream`
  или отдельные input/output потоки; callback вызывает
  `sampler_engine_render`.
- Учитывать `AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE` и
  `PROPERTY_OUTPUT_FRAMES_PER_BUFFER`; при несовпадении частоты движок работает
  на частоте устройства, сэмплы ресемплируются в кэше.
- `AudioManager` режим `MODE_NORMAL`, обработка `ACTION_HEADSET_PLUG`,
  `ACTION_AUDIO_BECOMING_NOISY` (пауза или приглушение), `AudioDeviceCallback`.
- `FOREGROUND_SERVICE_MEDIA_PLAYBACK` (и `mediaPlayback` тип) + MediaSession —
  фоновое воспроизведение; foreground service для записи с микрофона —
  `microphone` тип (Android 14+), уведомление и явное действие пользователя.
- `RECORD_AUDIO` запрашивается только в момент первого сэмплирования.
- Низкая латентность не гарантируется на всех устройствах: показывать фактический
  buffer/latency и предупреждать, если устройство выбрало большой буфер.

### 4.2. MIDI и файлы

- Android MIDI API (`android.media.midi`): USB и BLE (через `BluetoothGatt` /
  системный MIDI), открытие портов, `MidiReceiver` → JNI-очередь движка.
  Виртуальные MIDI-порты на Android недоступны без сторонних решений.
- Storage Access Framework (`ACTION_OPEN_DOCUMENT`, `ACTION_OPEN_DOCUMENT_TREE`)
  для импорта папок/паков; Share Intent для экспорта бандлов и WAV; drag&drop
  не является обязательным на телефонах.

### 4.3. Упаковка и сборка

- Gradle + Kotlin + CMake/NDK; Rust `.so` собирается `cargo-ndk` для
  `arm64-v8a` (и `x86_64` для эмулятора), пакуется в AAR/`jniLibs`.
- AAB для Google Play (Play App Signing), отдельный подписанный APK для
  сайдлоада/беты. `minSdk 29`, `targetSdk` — актуальный на момент релиза.
- `android:hardware.audio.low_latency` и `android.hardware.audio.pro` — не
  обязательные `uses-feature`; не отсекать устройства без pro-флага.
- R8/ProGuard: сохранять JNI-классы и методы Oboe-хоста; тесты на release-сборке.
- Ориентации: portrait + landscape + resizeable; учёт cutout и gesture bar.

## 5. Windows

### 5.1. Аудио

- Rust-хост `WindowsAudioHost` (crate в нативном плагине Flutter Windows):
  COM инициализируется в каждом потоке; `IMMDeviceEnumerator` + `IAudioClient3`
  (WASAPI shared, low-latency period при поддержке) или `IAudioClient` classic;
  exclusive mode — опция для продвинутых пользователей (частота/битность
  устройства, формат float32/int24/int16).
- Event-driven режим; аудиопоток поднимает приоритет через MMCSS
  (`AvSetMmThreadCharacteristics("Pro Audio")`); буфер 128–256 кадров.
- `IAudioSessionManager2`/`IAudioSessionEvents` для уведомлений о смене
  устройства и отключении; `IMMNotificationClient` для default device.
- Захват входа — `IAudioCaptureClient` в отдельном потоке или общий event-loop;
  при отсутствии full-duplex синхронизация через кольцо и компенсацию задержки.
- ASIO — не в v1: требует ASIO SDK и отдельной лицензионной проработки.
  Добавляется как опция в v1.1+, если будет запрос от пользователей.

### 5.2. MIDI, файлы, упаковка

- MIDI: WinMM (`midiInOpen`/`midiOutOpen`) или WinRT MIDI для BLE; вызовы из
  выделенного потока, события в очередь движка. Виртуальные порты без драйвера
  недоступны — документировать (пользователь может использовать loopMIDI).
- Файлы: drag&drop в окно, `IFileDialog`, ассоциация `.msmp`, недавние файлы.
- Упаковка: MSIX (Store и sideload) + альтернативный Inno Setup EXE с
  подписью EV/OV-сертификатом; x64. Проверка на Windows 10 22H2 и Windows 11,
  масштабирование 100–200%, multi-monitor, смена DPI.
- WebView2 не требуется; приложение полностью нативное Flutter + Rust.
- Установка per-user по умолчанию; обновления через Store или собственный
  подписанный механизм (Phase 4).

## 6. Жизненный цикл и фон

| Событие | macOS | Windows | iOS/iPadOS | Android |
|---|---|---|---|---|
| Свернуть/уйти в фон | звук играет | звук играет (окно может быть свёрнуто) | звук играет при `audio` background mode | звук играет через foreground service + MediaSession |
| Блокировка экрана | играет | играет | играет | играет (foreground service) |
| Входящий звонок / прерывание | пауза/обработка события | смена устройства/сессии | `interruptionBegan/Ended`, пауза | `audioFocus` loss / becoming noisy |
| Смена аудиоустройства | перестройка графа | перестройка/смена default device | route change, перестройка | device callback, перестройка |
| Запись с микрофона в фоне | ограниченно | ограниченно | не гарантируется | foreground service с типом microphone |
| Автосохранение | при потере фокуса/фоне | при сворачивании/закрытии | при `willResignActive`/фоне | при `onStop`/фоне |

Во всех случаях аудиопоток не должен останавливаться из-за записи в SQLite или
перерисовки UI; пауза по прерыванию сохраняет позицию транспорта.

## 7. Сборка, CI и релиз

### 7.1. Rust-таргеты

```text
aarch64-apple-darwin            macOS Apple Silicon
x86_64-apple-darwin             macOS Intel
aarch64-apple-ios               iOS/iPadOS device
aarch64-apple-ios-sim           симулятор Apple Silicon
x86_64-apple-ios                симулятор Intel
aarch64-linux-android           Android arm64
x86_64-linux-android            Android emulator
x86_64-pc-windows-msvc          Windows x64
```

Инструменты: `cargo-ndk`, `cargo-xwin`/нативная Windows-сборка, `cbindgen` для
C-заголовков, `flutter_rust_bridge_codegen` для control plane. Артефакты FFI
версионируются вместе с приложением; несовпадение версий — ошибка старта.

### 7.2. CI-пайплайн (GitHub Actions или аналог)

| Джоба | Где | Что проверяет |
|---|---|---|
| `rust-test` | Ubuntu/macOS | unit, DSP golden, property-based, fuzz smoke, clippy, fmt |
| `rust-realtime` | macOS/self-hosted | тестовый аллокатор, stress очередей, offline render |
| `macos-app` | macOS | сборка Rust xcframework + Flutter macOS + widget/golden тесты |
| `ios-app` | macOS | сборка для симулятора, `xcodebuild test`, архивация (nightly) |
| `android-app` | Ubuntu | `cargo-ndk`, Gradle assembleDebug/Release, unit + instrumented smoke |
| `windows-app` | Windows | Rust MSVC + Flutter Windows build + widget-тесты |
| `pack-verify` | Linux/macOS | проверка манифеста `factory_pack`, размеров, хэшей |
| `nightly-device` | self-hosted/device farm | latency, 30-минутный stress, реальные аудио- и MIDI-устройства |

Кэшировать Cargo, Gradle, pub, DerivedData; артефакты хранить 30–90 дней.
Подпись/нотаризация — только в защищённых ветках с секретами.

### 7.3. Версионирование

- SemVer приложения; `schemaVersion` бандлов и SQLite — отдельно.
- Rust ABI: монотонный `ffi_version`, проверяется при инициализации.
- Совместимость: приложение читает бандлы текущей и предыдущих версий схемы;
  более новые — отклоняет с понятным сообщением, не пытаясь «починить».

## 8. Тестовый парк и измерение задержки

### 8.1. Минимальный парк

| Класс | Примеры |
|---|---|
| iPhone | одно устройство с Face ID (референс), одно старое поддерживаемое (например, iPhone 11/SE) |
| iPad | iPad Air/Pro (Apple Silicon) + обычный iPad; Stage Manager |
| Android | Pixel (референс low-latency), Samsung Galaxy S-серии, бюджетное устройство среднего класса |
| macOS | Apple Silicon (референс) + Intel Mac, внешний USB-интерфейс |
| Windows | ноутбук/десктоп Windows 11, ПК с Windows 10 22H2, USB-интерфейс/Bluetooth-гарнитура |
| Периферия | USB MIDI-клавиатура, BLE MIDI, USB-C аудиоинтерфейс, наушники с микрофоном |

### 8.2. Протокол замера latency

1. Приложение играет клик/короткий импульс по нажатию экранной кнопки с
   фиксацией времени `t0` и одновременно выдаёт импульс в выход.
2. Внешнее устройство (интерфейс + ноутбук с записью) пишет выход приложения и
   акустический/электрический отклик; для «касание → звук» дополнительно
   измеряется задержка touch-ввода (высокоскоростная камера или
   инструментирование).
3. Для каждого буфера 64/128/256/512 кадров: 100 замеров; считаем медиану, p95,
   максимум, xrun.
4. Бюджеты: «касание → звук» ≤ 15 мс desktop, ≤ 25 мс mobile (референсные
   устройства), ≤ 35 мс на остальных; при превышении — предупреждение в UI.
5. Bluetooth-аудио не тестируется на low-latency (показываем предупреждение о
   задержке и рекомендуем проводной/USB-интерфейс).

## 9. Permissions, приватность, комплаенс

| Платформа | Разрешения/декларации |
|---|---|
| iOS/iPadOS | `NSMicrophoneUsageDescription`; background audio mode; Bluetooth (если BLE MIDI — `NSBluetoothAlwaysUsageDescription`); Privacy Manifest; App Privacy «Data Not Collected» при отсутствии аналитики |
| macOS | `com.apple.security.device.audio-input` (sandbox), `NSMicrophoneUsageDescription`, Hardened Runtime; доступ к файлам только через диалоги/закладки |
| Android | `RECORD_AUDIO` (runtime), `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `FOREGROUND_SERVICE_MICROPHONE` (при записи в фоне), `POST_NOTIFICATIONS` (API 33+), Bluetooth-разрешения для BLE MIDI; Data Safety: аудио не покидает устройство |
| Windows | Доступ к микрофону Windows 10/11 (настройка конфиденциальности), брандмауэр не требуется (сеть только для опциональной телеметрии/облака) |

Общие правила:

- Local-first: аккаунт не нужен; проекты и сэмплы не загружаются в облако без
  явного действия пользователя.
- Микрофон активируется только в режиме записи/мониторинга; индикатор записи
  виден в UI и в системной строке.
- Аналитика/краш-репорты — opt-in, без имён сэмплов и путей; в Privacy Manifest
  указать честно.
- Экспорт шифрования: стандартные API ОС; проверить экспортный комплаенс Apple
  при использовании криптографии (хэши SHA-256 не требуют экспортной лицензии,
  но декларация всё равно заполняется).

## 10. Платформенные риски

| Риск | Где | Смягчение |
|---|---|---|
| Фрагментация аудио на Android, высокие буферы | Android | Oboe low-latency, тест на реальных устройствах, показ фактической латентности, деградация без сбоев |
| AudioSession/маршруты/прерывания | iOS/iPadOS | Ранний Swift-хост, автотесты на прерывания, ручной чек-лист на CarPlay/наушниках/Bluetooth |
| WASAPI exclusive конфликтует с другими приложениями | Windows | Shared по умолчанию, exclusive — явная опция с предупреждением |
| Размер поставки из-за ROM-пака | все | PCM без ID3 (~40 МБ), ленивая загрузка, опциональный пак/Asset Delivery |
| Подпись и нотаризация | macOS/Windows | Автоматизировать в CI, проверить на «чистой» машине |
| Различия жестов/навигации | iOS/Android | Свои adaptive-раскладки, тесты на обеих ОС, не полагаться на auto-back |
| Store review и метаданные | все | Чек-лист App Store/Google Play/Microsoft Store; референсный брендинг и сэмплы используются по подтверждённым заказчиком правам; корректные privacy disclosures и скриншоты |
