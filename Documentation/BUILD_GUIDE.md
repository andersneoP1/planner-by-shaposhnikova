# Открытие и сборка

## На Mac

Потребуются стабильный Xcode с iOS SDK 26 или новее и установленная среда iPhone Simulator. Исходный проект рассчитан на Swift 6 в режиме строгой проверки конкурентности. Для обычного запуска нет зависимостей Swift Package Manager из внешних репозиториев.

1. В каталоге проекта открыть `Luma.xcodeproj`. Выбрать общую схему Luma и iPhone c iOS 26+.
2. Запустить Run. Для тестов выбрать Product → Test. Конфигурация по умолчанию локальная. При запросе подписи выбрать симулятор.
3. Если менялся состав исходников, выполнить `brew install xcodegen` и `xcodegen generate` из корня. Генератор читает project.yml. Локально проверена генерация XcodeGen 2.49.1.

Полная последовательность для CI и локального запуска на Mac приведена в `Scripts/ci.sh`. Нужен Python 3.10+. Для обновления проекта после изменения состава файлов требуется XcodeGen.

```bash
bash Scripts/ci.sh
```

Сценарий выбирает установленный стабильный Xcode по доступной версии SDK через DEVELOPER_DIR, без глобального xcode-select. Запускает swift test, проверяет проект и ресурсы, подбирает доступный UDID, выполняет Debug-тесты и отдельную Release-сборку для симулятора. GitHub Actions запускает те же шаги по отдельности с аргументами verify, test и release. Обе сборки используют сохранённый в Git проект. Результат тестов размещается в Reports. На GitHub Actions симулятор по умолчанию работает на macos-26 с Apple Silicon. Для ручного запуска доступен также macos-26-intel. Для физического iPhone предусмотрен отдельный [сценарий сборки IPA](SIDELOADLY.md).

Для проверки маршрутов на запущенном симуляторе после установки можно выполнить следующие команды.

```bash
xcrun simctl openurl booted luma://calendar
xcrun simctl openurl booted luma://new
xcrun simctl openurl booted luma://focus
```

## Проверки на Windows или Linux

При наличии Swift 6.2.1 можно запускать `swift test` и `swift test -c release`. Пример для PowerShell и Docker Desktop с Linux containers приведён ниже.

```powershell
docker run --rm --mount "type=bind,source=$PWD,target=/project,readonly" -w /project swift:6.2.1 swift test --scratch-path /tmp/build
python -X utf8 Scripts/audit.py
```

Проверка синтаксиса не подменяет компиляцию с SDK. Подробности и фактические результаты приведены в [протоколе](TESTING.md).

## Физический iPhone

- Установить своё уникальное значение APP_ID и DEVELOPMENT_TEAM в игнорируемом Git файле `Config/Local.xcconfig`. Для локальной установки достаточно этих двух строк и доступного профиля подписи. Команда и идентификаторы в шаблоне иллюстративные.
- Проверить Signing & Capabilities у Luma и LumaWidgets, доверие к устройству и Developer Mode. Идентификатор расширения получает суффикс .widgets. Для сборки на устройстве не применять флаги отключения подписи из ci.sh.
- Для виджетов и iCloud выполнить [настройку контейнеров](ICLOUD_SETUP.md). Если доступ к ним отсутствует, сохранить обе опции выключенными.
- Имя на домашнем экране и в приложении задаётся APP_NAME. Техническое имя схемы и модуля Luma можно оставить неизменным. При смене URL-схемы обновить внешние ссылки и команды тестирования.

## Диагностика

Если не найден симулятор, установить совместимый runtime в Xcode Settings → Components и создать iPhone в Devices and Simulators. При ошибке поиска SDK проверить `xcodebuild -version` и `xcrun --sdk iphonesimulator --show-sdk-version`. При ошибке открытия базы не удалять установленное приложение с рабочими данными. Сначала сохранить копию контейнера и исследовать миграцию на дубликате.

Конфигурация проекта опирается на [спецификацию XcodeGen](https://github.com/yonaskolb/XcodeGen/blob/master/Docs/ProjectSpec.md). Для проверки состава runner доступен [каталог образов GitHub Actions](https://github.com/actions/runner-images).
