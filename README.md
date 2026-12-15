# Навчальні завдання

Лабораторна робота № 11. Flutter Web, Firebase Authentication, Cloud Firestore і Firebase Storage.

## Запуск з Firebase Local Emulator Suite

1. Встановіть Flutter, Chromium, Firebase CLI та сумісну Java, рекомендовану для вашої версії Firebase CLI.
2. Запустіть `firebase emulators:start --only auth,firestore,storage --project demo-course-lab11`.
3. У другому терміналі виконайте `flutter pub get` і `flutter run -d chrome`.
4. Створіть два навчальні облікові записи без персональних даних. У кожному додайте завдання та переконайтеся, що список містить лише власні записи. У формі додавання можна прикріпити PNG або JPEG до 5 МБ.
5. Переглядайте колекцію `tasks` і Storage через Emulator UI на http://127.0.0.1:4000.

Запустіть `flutter analyze` і `flutter test` для локальних перевірок.
Для збереження даних між запусками емулятора можна додати `--import ./emulator-data --export-on-exit ./emulator-data`.

## Підключення хмарного проєкту

Після реєстрації вебзастосунку за допомогою `flutterfire configure` увімкніть Email/Password у Firebase Authentication, створіть базу Firestore і бакет Cloud Storage. Розгорніть правила `firebase deploy --only firestore:rules,storage --project YOUR_PROJECT_ID`.
Запустіть Flutter із прапорцем `--dart-define=FIREBASE_CLOUD=true` та значеннями `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_PROJECT_ID`, `FIREBASE_AUTH_DOMAIN`, `FIREBASE_STORAGE_BUCKET` із конфігурації зареєстрованого вебзастосунку. Значення можна передати через `--dart-define-from-file`.
