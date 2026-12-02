# Mikagami — Кроссплатформенный блокнот (Windows + Android)

Офлайн-блокнот с открытым исходным кодом на **Flutter** для Windows и Android с поддержкой папок, нескольких файлов, системы аккаунтов и опциональной облачной синхронизации через собственный проект **Supabase**.

## Возможности
- **100% работа офлайн (по умолчанию)** — все папки и файлы мгновенно сохраняются в локальную базу SQLite (`sqflite` на Android и `sqflite_common_ffi` на Windows) и никуда не отправляются.
- **Папки и несколько файлов (как в «Заметках»)** — цветные папки со счётчиками, дублирование, перемещение, поиск, закрепление и отмена удаления (уведомление 5 сек).
- **Своя облачная синхронизация (Self-Hosted Supabase)** — подключи собственный проект Supabase при сборке, чтобы синхронизировать аккаунты, папки и файлы между Windows и Android в реальном времени (Last-Write-Wins + Supabase Realtime).
- **Адаптивный интерфейс (Material 3, светлая и тёмная темы)** — трёхколоночный режим на Windows (`Папки | Файлы | Редактор`) и компактный интерфейс с `Drawer` на Android.
- **Горячие клавиши на Windows**: `Ctrl+N` (новый файл), `Ctrl+S` (синхронизировать), `Ctrl+F` (поиск).

---

## Сборка с собственным облаком Supabase (опционально)

1. Создай бесплатный проект на [supabase.com](https://supabase.com).
2. Открой **SQL Editor → New Query**, выполни [supabase/schema.sql](supabase/schema.sql) (создаст таблицы `profiles`, `folders`, `notes`, строгие политики RLS и Realtime).
3. Возьми `Project URL` и `Publishable / Anon Key` из **Project Settings → API** и передай их при сборке:

### Windows (`.exe`)
```powershell
flutter build windows --release `
  --dart-define=SUPABASE_URL=https://your-project.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=your_publishable_or_anon_key
```

### Android (`.apk`)
```powershell
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://your-project.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=your_publishable_or_anon_key
```

### Проверка и тесты
```powershell
flutter pub get
flutter analyze
flutter test
```

---

## Лицензия и документы
- Лицензия: [MIT License](LICENSE)
- Политика конфиденциальности: [PRIVACY.md](PRIVACY.md)
- Пользовательское соглашение: [TERMS.md](TERMS.md)
