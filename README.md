# Luma

![Основная иконка](Resources/Assets.xcassets/AppIconPreview.imageset/Art.png)

Нативный ежедневник для iPhone с iOS 26+. План дня, календарь, задачи, привычки, цели, заметки, защищаемый дневник, Pomodoro и графики активности. Локальная работа без регистрации. Интерфейс на русском и английском языках.

**Версия 1.0.0 для личного тестирования.** [Сборка № 13 для iPhone](https://github.com/andersneoP1/planner-by-shaposhnikova/actions/runs/51955944806) прошла проверку упаковки и контрольной суммы. [Пройдены все 38 тестов, включая проверку интерфейса на iPhone Air с iOS 26.5 в симуляторе](https://github.com/andersneoP1/planner-by-shaposhnikova/actions/runs/51955938742). Подробности и границы проверки приведены в [протоколе](Documentation/TESTING.md).

В оформлении сочетаются тёплый оттенок бумаги, сиреневые акварельные пятна и заголовки Noto Serif Display. Для 20 мест в приложении подобраны [отдельные иллюстрации](Documentation/DESIGN_SYSTEM.md). При открытии экрана «Сегодня» справа от приветствия раскрывается пион.

## Экраны приложения

<p>
  <img src="Documentation/Preview/Today.png" alt="Экран «Сегодня» после раскрытия пиона" width="208">
  <img src="Documentation/Preview/Calendar.png" alt="Месяц в календаре" width="208">
  <img src="Documentation/Preview/Task.png" alt="Редактор задачи с датой, повторами и приоритетом" width="208">
  <img src="Documentation/Preview/Dark.png" alt="Экран «Сегодня» в тёмной теме" width="208">
</p>

Снимки из автоматических тестов на симуляторе iPhone Air. На них показаны русский и английский интерфейсы с тестовыми данными.

## Установка на iPhone с Windows

Открыть [сборки iPhone IPA](https://github.com/andersneoP1/planner-by-shaposhnikova/actions/workflows/iphone.yml), выбрать успешный запуск и скачать артефакт **Luma-Sideloadly**. Распаковать ZIP и подписать файл `Luma.ipa` в Sideloadly локально. Нужен iPhone с iOS 26+. Сборка для личного тестирования использует локальные данные без iCloud, виджетов и Live Activities.

[Пошаговая инструкция для Sideloadly](Documentation/SIDELOADLY.md) включает проверку файла, первую установку и продление подписи.

## Первый запуск

На Mac открыть [Luma.xcodeproj](Luma.xcodeproj), выбрать схему Luma и симулятор iPhone с iOS 26 или новее. Использовать Run и затем Product → Test. При изменении структуры проекта обновить [project.yml](project.yml) и выполнить `xcodegen generate`.

Для повторения сценария CI на Mac выполнить `bash Scripts/ci.sh`. Локальные команды без iOS SDK приведены в [руководстве по сборке](Documentation/BUILD_GUIDE.md).

## Карта проекта

- [Текущий статус и ближайшие действия](IMPLEMENTATION_STATUS.md) · [план](ROADMAP.md) · [изменения](CHANGELOG.md)
- [Спецификация](Documentation/PRODUCT_SPECIFICATION.md) · [дизайн](Documentation/DESIGN_SYSTEM.md)
- [Архитектура](Documentation/ARCHITECTURE.md) · [схема данных](Documentation/DATABASE_SCHEMA.md) · [UML](Documentation/UML_DIAGRAMS.md)
- [Сценарии для демонстрации](Documentation/USER_FLOWS.md) · [формулы](Documentation/ANALYTICS_FORMULAS.md) · [проверки](Documentation/TESTING.md)
- [Настройка iCloud и виджетов](Documentation/ICLOUD_SETUP.md) · [безопасность](Documentation/SECURITY.md) · [приватность](Documentation/PRIVACY_POLICY.md)
- [Ограничения](Documentation/KNOWN_LIMITATIONS.md) · [подготовка App Store на двух языках](Documentation/APP_STORE_CHECKLIST.md)

Имя продукта меняется через APP_NAME в [Config/Product.xcconfig](Config/Product.xcconfig). Базовая конфигурация не использует облачную базу и общую группу. Для подключения выделенных контейнеров понадобится собственная подпись. Перед восстановлением JSON сохранить отдельную резервную копию. Восстановление заменяет записи после подтверждения.
