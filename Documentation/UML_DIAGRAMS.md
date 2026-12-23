# UML и взаимодействие модулей

## Структура

```mermaid
classDiagram
    class Planner {
        +Book book
        +Page page
        +change()
        +save()
        +refresh()
    }
    class Repository {
        <<interface>>
        +load() Book
        +save(book, since, replacing)
    }
    class Scheduling {
        <<interface>>
        +replace(plans, tasks)
    }
    class Database {
        <<actor>>
        -ModelContainer container
    }
    class Book {
        +setDone()
        +delete()
        +recordProgress()
        +settle()
    }
    class Item {
        +UUID id
        +String title
        +Date date
        +Details details
    }
    Planner --> Repository
    Planner --> Scheduling
    Database ..|> Repository
    NotificationService ..|> Scheduling
    Planner *-- Book
    Book *-- UserPreferences
    Book *-- FocusClock
    Book "1" *-- "*" Item
    Book "1" *-- "*" FocusSession
    Item *-- Details
    Item "1" *-- "*" Reminder
    Item "1" *-- "*" AttachmentMetadata
    Item ..> Category
    Item ..> Tag
    Details --> PlannerTask
    Details --> Habit
    Details --> Goal
    Details --> Note
    Details --> JournalEntry
    PlannerTask *-- RecurrenceRule
    PlannerTask "1" *-- "*" Subtask
    PlannerTask "1" *-- "0..1" TaskCompletion
    Habit "1" *-- "*" HabitCompletion
    Goal "1" *-- "*" GoalMilestone
```

Details содержит только один из вариантов. Событие не требует дополнительного вложенного объекта.

## Выполнение и сохранение

```mermaid
sequenceDiagram
    actor Person as Пользователь
    participant UI as TaskRow
    participant VM as Planner
    participant B as Book
    participant DB as Database
    participant OS as Сервисы iOS
    Person->>UI: Отметить выполнение
    UI->>VM: complete(item)
    VM->>B: setDone(id, true)
    opt Есть следующая дата
        B->>B: Создать один экземпляр
    end
    B->>B: Пересчитать цель
    VM->>DB: save(snapshot, since, replacing)
    DB->>DB: Сверить изменённые строки
    alt Запись успешна
        DB-->>VM: Новая базовая версия
        VM->>OS: Обновить напоминания и виджеты
    else Конфликт или ошибка
        DB-->>VM: Ошибка
        VM-->>UI: Предложить восстановление
    end
```

## Состояния Pomodoro

```mermaid
stateDiagram-v2
    [*] --> Ready
    Ready --> Running: начать
    Running --> Paused: сохранить остаток
    Paused --> Running: новый момент окончания
    Running --> Logged: время истекло
    Running --> Ready: остановка с записью факта
    Paused --> Ready: остановка с записью факта
    Logged --> BreakReady: работа завершена
    BreakReady --> Running: начать перерыв
    BreakReady --> Ready: пропустить
    Logged --> Ready: перерыв завершён
```
