# asterisk-deploy

**Одна команда — готовая офисная АТС.** Скрипт разворачивает на чистой Ubuntu 24.04/26.04 полный стек телефонии: Asterisk 22 с русским голосовым интерфейсом, веб-панель управления, CDR-базу, защиту от подбора паролей и firewall.

- **Внутренняя связь**: 25 абонентов (100, 201–223) из коробки
- **Конференции**: номер 1111 (администратор: 1111a), живое управление из веб-панели
- **Русский голос**: все анонсы Asterisk (вход/выход/сброс/PIN) + 13 кастомных TTS-фраз
- **Запись звонков**: MariaDB + ODBC, триггер синхронизации дат, read-only доступ для панели
- **Безопасность по умолчанию**: fail2ban с умным фильтром, UFW, не-root администратор с узким sudo

> Автор: **Григорий Русановский** (e-sg70) · Лицензия: [MIT](LICENSE)

---

## Состав

| Компонент | Что даёт |
|---|---|
| Asterisk 22 | PJSIP: UDP/TCP 5060, TLS 5061; русские звуки gsm/wav/g722; MOH |
| Webmin + модуль `asterisk_manager` | веб-панель: endpoints, транки, конференции (live-управление, mute/invite), CDR, логи, fail2ban-панель |
| MariaDB 11 + unixODBC | база `asteriskcdrdb`: таблица cdr + триггер `cdr_fill_dates` |
| Fail2ban | jail `asterisk-manager` + оверрайд-фильтр (не банит легальную перерегистрацию) |
| UFW | только нужные порты наружу |
| astadmin | не-root администратор: ACL + sudo только на `asterisk`/`systemctl` |

## Быстрый старт

### 1. Требования

- Чистая **Ubuntu 24.04 или 26.04** (физический сервер или VPS)
- Доступ root по SSH
- Минимум: **1 vCPU / 1 ГБ RAM / 15 ГБ диска** (скрипт сам добавит swap 1 ГБ)
- Открытый статический IP (для whitelist fail2ban — необязательно, но рекомендуется)

### 2. Скачать и настроить

```bash
git clone https://github.com/e-sg70/asterisk-deploy.git
cd asterisk-deploy
cp deploy.conf.example deploy.conf
nano deploy.conf          # пароли + ваш IP
chmod 600 deploy.conf
```

`deploy.conf` (все поля с пояснениями в самом файле):

```ini
ASTCDR_PASS="..."          # ODBC-пользователь для записи CDR
WEBMINCDR_PASS="..."       # read-only пользователь для панели
ASTADMIN_PASS="..."        # не-root администратор (SSH + десктоп-приложение)
ADMIN_IP="203.0.113.10"    # ваш IP — попадёт в whitelist fail2ban
SSH_PORT="22"
WEBMIN_PORT="10000"        # стандартный порт Webmin
TIMEZONE="Europe/Moscow"
```

### 3. Запустить

```bash
sudo bash bootstrap-ubuntu.sh --config deploy.conf
```

Время выполнения — 5–15 минут в зависимости от канала. Скрипт можно останавливать и продолжать:

```bash
sudo bash bootstrap-ubuntu.sh --config deploy.conf --from 10   # с 10-го шага
sudo bash bootstrap-ubuntu.sh --config deploy.conf --step 07   # только шаг 07
```

### 4. Что получится

| Сервис | Где |
|---|---|
| Веб-панель | `https://<IP>:10000` → Servers → **Asterisk Manager** |
| SIP-абоненты | 100, 201–223 (TCP 5060; пароли — в `/root/asterisk-deploy/endpoints.pass`) |
| Конференция | номер **1111** (участник) / **1111a** (админ), меню: `*1` mute, `*9` выйти |
| Исходящие | `9 <номер>` — через транк (настроить провайдера, см. ниже) |

## Настройка SIP-транка (провайдер)

В `templates/pjsip.conf` — готовая секция-заглушка `trunk-provider`. Порядок подключения:

1. Откройте `/etc/asterisk/pjsip.conf`, найдите блок `trunk-provider` (после деплоя секции уже в файле-шаблоне).
2. Замените `sip.example.com`, `TRUNK_SIP_LOGIN`, `TRUNK_SIP_PASSWORD` на данные провайдера.
3. В `/etc/asterisk/extensions.conf` поправьте контекст `[from-trunk]` (куда направлять входящие) и правило `_9X.` в `[from-internal]` (через какой транк исходящие).
4. `asterisk -rx "pjsip reload"` и проверка: `asterisk -rx "pjsip show registrations"`.

## Русская озвучка

Входит в деплой:

- **Официальный языковой пакет** `asterisk-core-sounds-ru` (голос IvrvoiceRU): все системные анонсы — вход/выход в конференцию, «вы отключены», PIN, «конференция закрыта» и т.д. Включается автоматически (`language=ru` на всех endpoints и в профилях confbridge).
- **Кастомные TTS-фразы** (13 шт., файлы `custom-*.wav/.gsm` в `/var/lib/asterisk/sounds/ru/custom/`) для dialplan: приветствие, «вас приглашают», «конференция записывается» и др. Использование в диалплане: `Playback(custom/conf-invite)`.

Перегенерация фраз со своим голосом/текстом — на машине администратора (Windows/Linux):

```bash
pip install edge-tts imageio-ffmpeg
python scripts/gen-voice-prompts.py --voice ru-RU-DmitryNeural --out prompts
# загрузка на сервер:
python scripts/gen-voice-prompts.py --voice ru-RU-DmitryNeural --upload <host> <port> <user> <pass>
```

## Безопасность

**Что делает скрипт:**

- **fail2ban**: бан за неверные SIP-пароли (24 ч, 5 попыток за 10 мин); оверрайд-фильтр исключает ложные баны при `403 max_contacts` (легальная перерегистрация). Ваш IP из `ADMIN_IP` — в whitelist.
- **UFW**: наружу открыто только SSH, SIP (5060/udp+tcp, 5061/tcp), RTP 10000–20000, IAX2, ARI 8088/8089 и Webmin.
- **Не-root администратор**: `astadmin` работает по SSH с паролем из deploy.conf; права на конфиги через ACL, sudo — только `asterisk` и `systemctl (start/stop/restart/status) asterisk`. Подходит для десктоп-приложения [AsteriskAdmin](https://github.com/e-sg70/asterisk-suite) (логин этим пользователем — sudo-режим включается автоматически).
- **Пароли не хранятся в репо**: `deploy.conf` и `endpoints.pass` в `.gitignore`; конфиг модуля с CDR-паролем — chmod 600.
- Все конфиги бэкапятся перед изменениями (`*.bak.<timestamp>`).

**Что сделать руками после деплоя:**

1. Пароль Webmin root: `cd /usr/share/webmin && ./changepass.pl /etc/webmin root 'НОВЫЙ'`
2. TLS для 5061 — см. [docs/TLS.md](docs/TLS.md) (самоподписанный за 2 минуты или Let's Encrypt).
3. Данные SIP-провайдера — см. раздел выше.
4. (Опционально) запрет root-логина по SSH: в `/etc/ssh/sshd_config` `PermitRootLogin no` после проверки входа под `astadmin`.

## Архитектура и файлы

```
asterisk-deploy/
├── bootstrap-ubuntu.sh       # главный скрипт, 13 шагов, идемпотентен
├── deploy.conf.example       # шаблон параметров → deploy.conf (не коммитится)
├── module-asterisk-manager/  # исходники Webmin-модуля v2.2 (perl/cgi)
├── voice-prompts-built/      # готовые русские фразы custom-*.wav/gsm
├── templates/                # эталонные конфиги pjsip/extensions/confbridge
└── docs/TLS.md               # инструкция TLS-сертификата
```

Ключевые пути на сервере: `/etc/asterisk/` (конфиги), `/usr/share/webmin/asterisk_manager/` (модуль), `/var/lib/asterisk/sounds/ru/custom/` (фразы), `/var/spool/asterisk/monitor/` (записи), `/root/asterisk-deploy/` (endpoints.pass, deploy.conf, логи деплоя).

### Шаги bootstrap-ubuntu.sh

| № | Шаг | Содержание |
|---|---|---|
| 01 | База | пакеты, timezone, swap 1G (для малых VPS), NTP (timesyncd→chrony) |
| 02 | Asterisk | пакеты + русские звуки + MOH, симлинк ru→ru_RU при необходимости |
| 03 | CDR | MariaDB, база/таблица/триггер, пользователи astcdr (RW) и webmincdr (RO), odbcinst/odbc.ini |
| 04 | Конфиги | transports, 72 секции endpoints (генерация), extensions, confbridge, res_odbc/cdr_odbc, logger (security→messages), state-файлы модуля |
| 05 | Права | root:asterisk на /etc/asterisk, webmin-include 750 |
| 06 | Старт | restart + проверки транспортов/ODBC |
| 07 | fail2ban | фильтр-оверрайд + jail + whitelist |
| 08 | UFW | правила + enable |
| 09 | astadmin | useradd, ACL, sudoers drop-in, visudo-проверка |
| 10 | Webmin | DEB с GitHub releases (версия auto), порт из конфига |
| 11 | Модуль | из каталога или wbm.gz, config с CDR-паролем, perl-проверка всех cgi |
| 12 | Голос | 26 файлов custom-* в ru/custom, reload |
| 13 | Проверка | все сервисы + сводка + чек-лист ручных действий |

## Отладка

```bash
# SIP-транспорты (должно быть 3: tcp 5060, tls 5061, udp 5060)
asterisk -rx "pjsip show transports"

# Регистрации абонентов (Avail = телефон на связи)
asterisk -rx "pjsip show contacts"

# ODBC/CDR
asterisk -rx "odbc show"
mariadb asteriskcdrdb -e "SELECT * FROM cdr ORDER BY id DESC LIMIT 5"

# fail2ban
fail2ban-client status asterisk

# Логи
tail -f /var/log/asterisk/messages
```

Типовые проблемы:

- **Телефон не регистрируется** — проверьте пароль в `endpoints.pass`, транспорт (TCP), и не забанен ли IP: `fail2ban-client status asterisk`; разбан: `fail2ban-client set asterisk unbanip <IP>`.
- **Звонок «номер не найден»** — абонент не в контексте `from-internal` или не зарегистрирован (`pjsip show contacts` → Unavail).
- **ODBC not connected** — `asterisk -rx "odbc show"`, проверьте `res_odbc.conf` и пароль `astcdr` в MariaDB.
- **TLS 5061 не поднялся** — нет сертификата: `docs/TLS.md`.

## Связанный проект

- [asterisk-suite](https://github.com/e-sg70/asterisk-suite) — десктоп-приложение **AsteriskAdmin** (Windows) для управления этой АТС: CRUD, live-конференции, CDR, SSH-консоль. Работает под пользователем `astadmin`.

## Автор

**Григорий Русановский** (e-sg70)
Репозитории: [github.com/e-sg70](https://github.com/e-sg70)

## Лицензия

[MIT](LICENSE) — свободное использование, включая коммерческое, с сохранением уведомления об авторстве. ПО поставляется «как есть», без гарантий.
