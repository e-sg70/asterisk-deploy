# TLS-сертификат для SIP-транспорта 5061

Вариант А — самоподписанный (быстро, для внутренних сетей / клиентов с ignore-verify):

```bash
mkdir -p /etc/asterisk/keys && cd /etc/asterisk/keys
openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
  -keyout asterisk.key -out asterisk.crt \
  -subj "/CN=$(hostname -f)" \
  -addext "subjectAltName=DNS:$(hostname -f),IP:$(hostname -I | awk '{print $1}')"
cat asterisk.crt asterisk.key > asterisk.pem
chmod 600 asterisk.key asterisk.pem
```

В `/etc/asterisk/pjsip.conf` в секцию `[transport-tls]` добавить:

```
cert_file=/etc/asterisk/keys/asterisk.pem
ca_list_file=/etc/asterisk/keys/asterisk.crt
```

Затем `asterisk -rx "pjsip reload"` и проверить `pjsip show transports` (tls 0.0.0.0:5061).

Вариант Б — Let's Encrypt (публичный домен):

```bash
apt-get install -y certbot
certbot certonly --standalone -d sip.example.com
cat /etc/letsencrypt/live/sip.example.com/{fullchain.pem,privkey.pem} > /etc/asterisk/keys/asterisk.pem
```

Продление: certbot renew-hook, пересобирающий asterisk.pem и делающий `pjsip reload`.
Клиентские телефоны настраивать на TLS-транспорт 5061 с проверкой по CA LE (ISRG Root X1).
