# Mikagami — Кроссплатформенный блокнот (Windows + Android)

Офлайн-блокнот с открытым исходным кодом (**GNU GPL v3**) на **Flutter** для Windows и Android с поддержкой папок, нескольких файлов, системы аккаунтов, автопроверки обновлений и опциональной облачной синхронизации через собственный проект **Supabase**.

## Возможности
- **100% работа офлайн (по умолчанию)** — все папки и файлы мгновенно сохраняются в локальную базу SQLite (`sqflite` на Android и `sqflite_common_ffi` на Windows).
- **Папки и несколько файлов (как в «Заметках»)** — цветные папки со счётчиками, дублирование, перемещение, поиск, закрепление и отмена удаления (уведомление 5 сек).
- **Автопроверка обновлений (Windows и Android)** — при запуске и вручную в разделе *«Аккаунт»* проверяет новые релизы на GitHub Releases и предлагает скачать свежий `.exe` / `.apk` без магазинов приложений.
- **Своя облачная синхронизация (Self-Hosted Supabase)** — подключи собственный проект Supabase при сборке, чтобы синхронизировать аккаунты, папки и файлы между Windows и Android в реальном времени (Last-Write-Wins + Supabase Realtime).
- **Адаптивный интерфейс (Material 3, светлая и тёмная темы)** — трёхколоночный режим на Windows (`Папки | Файлы | Редактор`) и компактный интерфейс с `Drawer` на Android.
- **Горячие клавиши на Windows**: `Ctrl+N` (новый файл), `Ctrl+S` (синхронизировать), `Ctrl+F` (поиск).

---

## Проверка контрольной суммы (SHA-256)
В каждом релизе публикуется файл `SHA256SUMS.txt`. Перед установкой на Windows можно проверить подлинность скачанного файла:
```powershell
Get-FileHash .\Mikagami-Setup.exe -Algorithm SHA256
Get-FileHash .\Mikagami-Android.apk -Algorithm SHA256
```

---

## Сборка с собственным облаком Supabase (опционально)

1. Создай проект на [supabase.com](https://supabase.com) и выполни [supabase/schema.sql](supabase/schema.sql) в **SQL Editor**.
2. Для постоянной подписи Android APK создай `android/key.properties` и свой `.jks` keystore (оба уже добавлены в `.gitignore`).
3. Передай `SUPABASE_URL` и `SUPABASE_ANON_KEY` при сборке:

```powershell
# Windows (.exe)
flutter build windows --release `
  --dart-define=SUPABASE_URL=https://your-project.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=your_publishable_or_anon_key

# Android (.apk)
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://your-project.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=your_publishable_or_anon_key
```

---

## Лицензия и документы
- Лицензия: [GNU GPL v3.0](LICENSE)
- Политика конфиденциальности: [PRIVACY.md](PRIVACY.md)
- Пользовательское соглашение: [TERMS.md](TERMS.md)
