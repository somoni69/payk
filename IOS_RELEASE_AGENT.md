# Инструкция для iOS-агента: релиз Payk `1.0.15 (17)` и ASO «Пайк» в App Store Connect

Документ подготовлен для выполнения на **macOS** (с Xcode и доступом в App Store Connect).

---

## 1. Паспорт приложения

| Параметр | Значение |
|---|---|
| Репозиторий | `https://github.com/somoni69/payk.git` (ветка `main`) |
| Целевая версия | `1.0.15` (Build `17`) из `pubspec.yaml` |
| Bundle Identifier | `tj.payk.loyalty.app` |
| App Store ID | `6831621113` (`https://apps.apple.com/us/app/payk/id6831621113`) |
| Min iOS | `15.0` |
| API (по умолчанию) | `https://payk-ecosystem-production.up.railway.app/api` |
| Веб-сайт / Deep Links | `https://payk-loyalty.vercel.app` (`applinks:payk-loyalty.vercel.app`) |
| Контактный телефон | `+992555518822` |
| Контактный email | `farzod.1034@gmail.com` |

> **Критично (фидбек заказчика):** домен `payk.tj` принадлежит чужой компании (мессенджер `tj.nexus.payk`). В App Store Connect **ни в одном поле** (Support URL, Marketing URL, Privacy Policy URL, описание) **не должно быть `payk.tj`**. Везде используем `https://payk-loyalty.vercel.app`.

---

## 2. Подготовка и сборка `.ipa` на macOS

1. Подтянуть актуальный `main`:
   ```bash
   git checkout main
   git pull origin main
   ```
2. Убедиться, что в `pubspec.yaml` версия `1.0.15+17` (если в App Store Connect build `17` уже занят — поднять build number на `+1`).
3. Установить зависимости и проверить сборку iOS (проект использует **Swift Package Manager**, без `Podfile`; недавно добавлены пакеты `camera` и `image`):
   ```bash
   flutter clean
   flutter pub get
   ```
4. **Проверка `ios/Runner/Info.plist` для App Store Review:**
   - В `NSCameraUsageDescription` сейчас:
     `Камера используется для создания фото профиля, видео-визитки и сканирования QR-кодов.`
     Рекомендуется обновить формулировку (чтобы ревьюер Apple видел объяснение камеры паспорта):
     `Камера используется для фото профиля, подтверждения даты рождения по паспорту, видео-визитки и сканирования QR-кодов.`
   - Проверить `NSPhotoLibraryUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `NSMicrophoneUsageDescription`, `ITSAppUsesNonExemptEncryption = false` — все уже прописаны.
   - `CFBundleDisplayName` оставить `Payk` (короткое имя под иконкой на экране iPhone).
5. Открыть `ios/Runner.xcworkspace` (или `Runner.xcodeproj`) в Xcode:
   - Проверить Signing & Capabilities (`Automatically manage signing`, верный Team, `Associated Domains`: `applinks:payk-loyalty.vercel.app`, `Push Notifications`).
   - При архивации убедиться, что `aps-environment` в подписанном архиве становится `production` (в `Runner.entitlements` по умолчанию `development`, Xcode подменяет его по Distribution Profile).
6. Собрать релизный IPA:
   ```bash
   flutter build ipa --release
   ```
   (или `Product → Archive` в Xcode → `Distribute App → App Store Connect → Upload`).

---

## 3. Настройка ASO в App Store Connect (чтобы находили по «Пайк» на русском)

В App Store Connect открыть приложение **Payk (`6831621113`)** → создать новую версию **`1.0.15`** (если ещё не создана) → выбрать локаль **`Russian` (`ru-RU`)**.

> Если у приложения основная локаль `English (U.S.)`, а `Russian` не добавлена — **обязательно добавить локаль `Russian`** и заполнить её ниже. В `English (U.S.)` также рекомендуется в `Keywords` добавить `пайк,payk,кэшбэк,бонусы,almosi,tajikistan`, чтобы русскоязычные пользователи с английским интерфейсом iOS тоже находили приложение по запросу «Пайк».

### 3.1. App Information (Информационная страница приложения)

- **Name** *(до 30 символов — в текущем тексте 28)*:
  ```text
  Payk — Пайк: кэшбэк и бонусы
  ```
- **Subtitle** *(до 30 символов — в текущем тексте 26)*:
  ```text
  Карта лояльности и подарки
  ```

### 3.2. Version Information (`1.0.15`, локаль `Russian`)

- **Keywords** *(до 100 символов, через запятую без пробелов после запятых — в текущем тексте 93)*:
  ```text
  пайк,payk,кэшбэк,бонусы,скидки,карта лояльности,чеки,подарки,алмоси,таджикистан,день рождения
  ```
  *(В App Store поле `Keywords` скрыто от пользователей, но напрямую влияет на выдачу по запросу «Пайк».)*

- **Promotional Text** *(до 170 символов — можно обновлять без новой сборки)*:
  ```text
  Пайк (Payk) — кэшбэк, электронные чеки, чат с магазином и подарки ко дню рождения в одном приложении.
  ```

- **Description (Полное описание — синхронизировано с Google Play)**:
  ```text
  Пайк (Payk) — это единая цифровая карта лояльности для выгодных ежедневных покупок.

  Забудьте о десятках пластиковых карт! С приложением Пайк (ПАЙК) кэшбэк, бонусы и скидки всегда под рукой:
  • Быстрый доступ к персональному QR-коду и коду покупателя на кассе
  • Кэшбэк, скидки и начисление бонусов при каждой оплате
  • Просмотр истории покупок и электронных чеков в реальном времени
  • Поиск любимых магазинов, кафе, заведений и актуальных акций
  • Подарки на день рождения и персональные предложения от партнёров
  • Реферальная программа: приглашайте друзей в Пайк (Payk) и получайте дополнительные баллы

  Экономьте с удовольствием и копите бонусы каждый день вместе с Пайк (Payk)!
  ```

- **What's New in This Version (`1.0.15`)**:
  ```text
  • Чат с магазином прямо в приложении (сообщения, фото, файлы и карточки ответов)
  • Раздел «Мои подарки»: сертификат ко дню рождения с QR-кодом, замена на бонусы и личные подарки от магазина
  • Подтверждение даты рождения по фото паспорта и исправление даты
  • Ускорена работа экранов и обновлено оформление карточек
  ```

---

## 4. Обязательная проверка URL и App Privacy в App Store Connect

1. **Support URL**: поставить `https://payk-loyalty.vercel.app` (убедиться, что нет `payk.tj`).
2. **Marketing URL**: поставить `https://payk-loyalty.vercel.app` (или оставить пустым, но **не** `payk.tj`).
3. **Privacy Policy URL** *(в App Information)*: проверить, что URL открывается с кодом `200` и **не** ведёт на `payk.tj`.
4. **App Privacy**:
   - Если используется подтверждение даты рождения по фото паспорта: фото отправляется только после явного согласия пользователя (чекбокс + экран `/legal/passport`), шифруется на сервере и автоматически удаляется через 30 дней; данные не используются для трекинга (`Tracking = No`).
5. **App Review Information**:
   - Убедиться, что указан рабочий демо-аккаунт (номер телефона + тестовый код или инструкции входа) и контактный телефон `+992555518822` / email `farzod.1034@gmail.com`.

---

## 5. Финальный чеклист перед Submit for Review

- [ ] `git pull origin main` выполнен, билд собран из актуального `main` (`1.0.15+17` или выше).
- [ ] `flutter build ipa --release` прошёл без ошибок, билд загружен и появился в App Store Connect.
- [ ] В `Russian` локали заполнены `Name` (`Payk — Пайк: кэшбэк и бонусы`), `Subtitle`, `Keywords` (с `пайк,payk,...`), `Description`, `What's New`.
- [ ] Ни в одном URL в App Store Connect нет чужого домена `payk.tj` (везде `https://payk-loyalty.vercel.app`).
- [ ] Если менялся `ios/Runner/Info.plist` — изменения закоммичены и запушены в `origin/main`.
- [ ] Нажата кнопка **Add for Review → Submit to App Review**.
