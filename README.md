# asterisk-deploy

Автономное развертывание **Asterisk Suite** (Asterisk 22 + Webmin-модуль `asterisk_manager` + CDR) на голую Ubuntu 24.04/26.04 — один скрипт воспроизводит эталонный сервер до текущего состояния функционала и безопасности.

## Что развертывается

| Шаг | Что делает |
|-----|-----------|
| 01 | Базовые пакеты, timezone, NTP |
| 02 | Asterisk + звуки en/ru (все форматы gsm/wav/g722) + MOH |
| 03 | MariaDB + unixODBC + база `asteriskcdrdb` (таблица cdr + триггер дат) + пользователи `astcdr`/`webmincdr` |
| 04 | Конфиги: pjsip (3 транспорта: UDP/TCP 5060, TLS 5061; endpoints 100+201-223, `language=ru`, `remove_existing`), extensions (внутренние 2XX+100, конференции 1111/1111a, invite), confbridge (порт-1, русские анонсы), res_odbc/cdr_odbc, logger (security в messages) |
| 05 | Права `/etc/asterisk` (root:asterisk, webmin-include 750) |
| 06 | Запуск Asterisk, самопроверка транспортов/ODBC |
| 07 | Fail2ban: jail `asterisk-manager` + оверрайд-фильтр (исключает `registrar_attempt_exceeds_maximum_configured_contacts`), whitelist администратора |
| 08 | UFW: SSH, Webmin 12321, SIP 5060 udp+tcp / 5061 tcp, RTP 10000-20000, IAX2, ARI 8088/8089 |
| 09 | Пользователь `astadmin` (не-root): группа asterisk + ACL на конфиги/логи/записи + узкий sudoers (asterisk, systemctl) |
| 10 | Webmin (порт 12321) |
| 11 | Модуль `asterisk_manager` v2.2 (из `module-asterisk-manager/` или `*.wbm.gz`) + config с CDR-доступом; perl-синтаксис всех cgi |
| 12 | Русские TTS-фразы `custom-*` в `/var/lib/asterisk/sounds/ru/custom/` |
| 13 | Финальная проверка всех сервисов |

## Структура репозитория

```
asterisk-deploy/
├── bootstrap-ubuntu.sh      # главный скрипт (запускать от root)
├── deploy.conf.example      # шаблон параметров (пароли/сеть) → deploy.conf
├── templates/               # эталонные конфиги с рабочего сервера
│   ├── pjsip.conf           # (справочно; endpoints генерируются)
│   ├── confbridge.conf
│   └── extensions.conf
├── module-asterisk-manager/ # исходники Webmin-модуля v2.2 (опционально)
├── voice-prompts-built/     # готовые русские фразы custom-*.wav/gsm
└── docs/TLS.md              # как подключить сертификат на 5061
```

## Быстрый старт

```bash
# 1. Скопировать каталог на сервер и подготовить конфиг
cp deploy.conf.example deploy.conf
nano deploy.conf                 # пароли + ваш ADMIN_IP
chmod 600 deploy.conf

# 2. Положить рядом (если есть):
#    - каталог module-asterisk-manager/ (или asterisk_manager.wbm.gz)
#    - каталог voice-prompts-built/

sudo bash bootstrap-ubuntu.sh --config deploy.conf
```

Частичный запуск:

```bash
sudo bash bootstrap-ubuntu.sh --config deploy.conf --step 07   # только один шаг
sudo bash bootstrap-ubuntu.sh --config deploy.conf --from 11   # с 11-го и далее
```

## После развертывания (обязательно)

1. Пароль Webmin: `cd /usr/share/webmin && ./changepass.pl /etc/webmin root 'НОВЫЙ'`
2. TLS для 5061 — см. `docs/TLS.md` (самоподписанный или Let's Encrypt), затем допишите `cert_file`/`ca_list_file` в `[transport-tls]`.
3. SIP-провайдер: секция транка в `pjsip.conf` (пример заглушки `trunk-provider` уже в extensions).
4. Пароли абонентов: `endpoints.pass` (создается с правами 600), в конфиге пароль application-пароли видны рядом.

## Безопасность (что уже включено)

- Fail2ban с кастомным фильтром: банит неверные пароли/сканеров, НЕ банит легальную перерегистрацию (max-contacts 403 отфильтрован).
- Whitelist IP администратора (`ADMIN_IP` в deploy.conf).
- UFW: наружу открыто только необходимое.
- Непривилегированный администратор `astadmin`: ACL вместо root, sudo только на `asterisk`/`systemctl asterisk`.
- Пароли в `deploy.conf` (не коммитится) и `endpoints.pass` (600); конфиг модуля с CDR-паролем — 600.
- Все конфиги Asterisk до записи бэкапятся; `pjsip_manager.conf` — под asterisk.

## Связанные репозитории

- `e-sg70/asterisk-suite` — исходники модуля и десктоп-приложения.
