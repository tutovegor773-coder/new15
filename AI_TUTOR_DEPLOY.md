# Подключение ИИ-репетитора SchoolPlanner

## Схема

SchoolPlanner использует совместимый с OpenAI формат Chat Completions. Cloudflare Worker выступает защищённым сервером-посредником: приложение передаёт отдельный токен Worker, а настоящий ключ ИИ-провайдера добавляется только на сервере и никогда не попадает в IPA или Git.

## Требования

- Аккаунт Cloudflare с Workers.
- API-ключ ИИ-провайдера и модель, поддерживающая Chat Completions. Для анализа снимка экрана нужна модель с поддержкой изображений.
- Node.js и Wrangler.

Платный API может расходовать средства. Проверь тарифы и лимиты провайдера заранее; несовершеннолетнему пользователю аккаунт и оплату должен контролировать родитель или другой ответственный взрослый.

## Развёртывание

Открой папку `worker` из репозитория и выполни:

```bash
npm install --global wrangler
wrangler login
wrangler deploy
```

Сгенерируй отдельный длинный токен доступа приложения и установи секреты:

```bash
wrangler secret put APP_ACCESS_TOKEN
wrangler secret put PROVIDER_API_KEY
```

Не помещай секреты в `wrangler.toml`, исходники, GitHub Actions или скриншоты.

В `worker/wrangler.toml` проверь:
- `UPSTREAM_URL` — полный HTTPS endpoint провайдера, например `https://api.openai.com/v1/chat/completions`;
- `UPSTREAM_MODEL` — точное имя модели, доступной твоему ключу.

Если менял настройки, повтори `wrangler deploy`.

Проверка доступности:
`https://<worker>.<account>.workers.dev/health`
Должен вернуться JSON с `"ok":true`. Это не проверяет ключ провайдера.

## Настройка приложения

Открой браузер внутри SchoolPlanner → ИИ-репетитор → шестерёнка:

- **HTTPS endpoint:** `https://<worker>.<account>.workers.dev/v1/chat/completions`
- **Название модели:** значение `UPSTREAM_MODEL` из wrangler.toml
- **Токен доступа Worker:** значение `APP_ACCESS_TOKEN`, введённое при настройке секрета

Нажми «Проверить подключение», затем «Сохранить подключение». Не вводи сюда `PROVIDER_API_KEY`: он остаётся только на сервере.

## Безопасность

- При утечке токена замени его через `wrangler secret put APP_ACCESS_TOKEN` и обнови в приложении.
- Не отправляй в репетитор пароли и персональные данные.
- Репетитор передаёт текст страницы, вопрос и при включённой опции снимок видимой области внешнему ИИ-провайдеру. Учитывай его правила обработки данных.
- Worker ограничивает размер тела запроса, количество сообщений и длину контекста; содержимое диалогов не записывается в логи.
- Для публичного использования настрой Cloudflare Rate Limiting и лимиты расходов у провайдера. Общий токен приложения — базовая защита, а не полноценная пользовательская авторизация.

## Локальная разработка и тесты

```bash
cd worker
npm run check
npm test
npx wrangler dev
```

## Развёртывание через GitHub Actions (без установки Wrangler на компьютер)

1. В GitHub открой репозиторий → **Settings → Secrets and variables → Actions**.
2. Создай repository secrets:
   - `CLOUDFLARE_API_TOKEN` — API Token Cloudflare с разрешением Workers Scripts: Edit для нужного аккаунта.
   - `CLOUDFLARE_ACCOUNT_ID` — Account ID из панели Cloudflare.
   - `APP_ACCESS_TOKEN` — длинный случайный токен приложения.
   - `PROVIDER_API_KEY` — ключ провайдера ИИ.
3. Проверь `worker/wrangler.toml`: `UPSTREAM_URL` и `UPSTREAM_MODEL` должны соответствовать провайдеру и модели.
4. Открой вкладку **Actions → Deploy SchoolPlanner AI Proxy → Run workflow**.
5. После успешного запуска открой Cloudflare Workers и скопируй адрес Worker. В приложении укажи его endpoint с окончанием `/v1/chat/completions`, название модели и `APP_ACCESS_TOKEN`.

Workflow автоматически устанавливает секреты Worker и публикует код. Он не выводит значения секретов в лог. Никогда не добавляй реальные ключи в файлы репозитория.

Для создания Cloudflare API Token используй шаблон разрешений Workers Scripts: Edit и ограничь его нужным аккаунтом. API Token — отдельный секрет; он не является ключом ИИ-провайдера.
