#!/bin/bash
# ============================================================================
# bootstrap-ubuntu.sh вЂ” РџРѕР»РЅРѕРµ СЂР°Р·РІРµСЂС‚С‹РІР°РЅРёРµ Asterisk Suite РЅР° РіРѕР»СѓСЋ Ubuntu
# ============================================================================
# РћРґРёРЅ СЃРєСЂРёРїС‚ СЂР°Р·РІРѕСЂР°С‡РёРІР°РµС‚ РіРѕС‚РѕРІСѓСЋ РђРўРЎ:
#   Asterisk 22 (PJSIP: UDP/TCP 5060, TLS 5061) + СЂСѓСЃСЃРєР°СЏ РѕР·РІСѓС‡РєР°,
#   MariaDB + ODBC CDR (asteriskcdrdb, С‚СЂРёРіРіРµСЂ РґР°С‚),
#   Fail2ban (jail asterisk-manager + РѕРІРµСЂСЂР°Р№Рґ-С„РёР»СЊС‚СЂ),
#   UFW, РїРѕР»СЊР·РѕРІР°С‚РµР»СЊ astadmin (ACL+sudo), Webmin,
#   Webmin-РјРѕРґСѓР»СЊ asterisk_manager v2.2 (РєРѕРЅС„РµСЂРµРЅС†РёРё, РіСЂСѓРїРїС‹, CDR, live),
#   РєРѕРЅС„РёРіРё pjsip/extensions/confbridge, РіСЂСѓРїРїС‹ Р°Р±РѕРЅРµРЅС‚РѕРІ, Р¶СѓСЂРЅР°Р» РєРѕРЅС„РµСЂРµРЅС†РёР№.
#
# РСЃРїРѕР»СЊР·РѕРІР°РЅРёРµ:
#   cp deploy.conf.example deploy.conf   # Р·Р°РґР°С‚СЊ РїР°СЂРѕР»Рё Рё СЃРІРѕР№ IP
#   sudo bash bootstrap-ubuntu.sh --config deploy.conf
#   sudo bash bootstrap-ubuntu.sh --config deploy.conf --step 03    # РѕРґРёРЅ С€Р°Рі
#   sudo bash bootstrap-ubuntu.sh --config deploy.conf --from 05    # СЃ С€Р°РіР°
#
# РўСЂРµР±РѕРІР°РЅРёСЏ: С‡РёСЃС‚Р°СЏ Ubuntu 24.04/26.04, root, РёРЅС‚РµСЂРЅРµС‚. SSH Рё SIP вЂ” СЃС‚Р°РЅРґР°СЂС‚РЅС‹Рµ
# РїРѕСЂС‚С‹; Webmin вЂ” СЃС‚Р°РЅРґР°СЂС‚ 10000 (РјРµРЅСЏРµС‚СЃСЏ РІ deploy.conf).
# Р’СЃРµ РїР°СЂРѕР»Рё/СЃРµРєСЂРµС‚С‹ вЂ” РІ deploy.conf (СЂСЏРґРѕРј СЃРѕ СЃРєСЂРёРїС‚РѕРј). РќР• РєРѕРјРјРёС‚РёС‚СЊ СЂРµР°Р»СЊРЅС‹Рµ
# РїР°СЂРѕР»Рё: РІ СЂРµРїРѕ Р»РµР¶РёС‚ deploy.conf.example.
# ============================================================================

set -euo pipefail

CD="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="$CD/deploy.conf"
ONLY_STEP=""
FROM_STEP=""

# ---------------------------------------------------------------- parse args
while [[ $# -gt 0 ]]; do
  case "$1" in
    --config) CONFIG="$2"; shift 2;;
    --step)   ONLY_STEP="$2"; shift 2;;
    --from)   FROM_STEP="$2"; shift 2;;
    *) echo "РќРµРёР·РІРµСЃС‚РЅС‹Р№ Р°СЂРіСѓРјРµРЅС‚: $1"; exit 1;;
  esac
done

[[ -f "$CONFIG" ]] || { echo "РќРµС‚ РєРѕРЅС„РёРіР° $CONFIG (СЃРєРѕРїРёСЂСѓР№С‚Рµ deploy.conf.example)"; exit 1; }
# shellcheck source=deploy.conf.example
source "$CONFIG"

LOG="$CD/deploy-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

say()  { echo -e "\n\033[1;34m==> $*\033[0m"; }
ok()   { echo -e "\033[1;32m  OK: $*\033[0m"; }
warn() { echo -e "\033[1;33m  !! $*\033[0m"; }
die()  { echo -e "\033[1;31m  FAIL: $*\033[0m"; exit 1; }

step_no=0
run_step() {
  step_no=$((step_no+1))
  local name="$1"
  # --step 03 РёР»Рё --from 05: СЃСЂР°РІРЅРёРІР°РµРј С‡РёСЃР»РµРЅРЅРѕ (10# вЂ” РёРЅР°С‡Рµ 09 СЃС‡РёС‚Р°РµС‚СЃСЏ РІРѕСЃСЊРјРµСЂРёС‡РЅС‹Рј)
  local cur; cur=$(printf "%02d" "$step_no")
  if [[ -n "$ONLY_STEP" && "$((10#$cur))" != "$((10#$ONLY_STEP))" ]]; then return 0; fi
  if [[ -n "$FROM_STEP" && "$((10#$cur))" -lt "$((10#$FROM_STEP))" ]]; then return 0; fi
  say "РЁР°Рі $cur: $name"
}

[[ $EUID -eq 0 ]] || die "Р—Р°РїСѓСЃРєР°Р№С‚Рµ РѕС‚ root"

# РћСЃС‚Р°РЅРѕРІРёС‚СЊ unattended-upgrades вЂ” РґРµСЂР¶РёС‚ dpkg-Р»РѕРє Рё СЃСЂС‹РІР°РµС‚ apt РЅР° СЃРІРµР¶РµР№ СЃРёСЃС‚РµРјРµ
systemctl stop unattended-upgrades 2>/dev/null || true
systemctl kill -s KILL unattended-upgrades 2>/dev/null || true
while fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1; do sleep 3; done

# ============================================================================
# 01. Р‘Р°Р·РѕРІС‹Рµ РїР°РєРµС‚С‹ Рё РІСЂРµРјСЏ
# ============================================================================
run_step "Р‘Р°Р·РѕРІС‹Рµ РїР°РєРµС‚С‹, timezone, NTP"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq curl wget gnupg lsb-release ca-certificates \
  unzip rsync acl fail2ban ufw software-properties-common \
  ffmpeg sox sqlite3 libsqlite3-dev
timedatectl set-timezone "${TIMEZONE:-Europe/Moscow}"
# Swap (VPS СЃ РјР°Р»РѕР№ RAM: MariaDB+Asterisk РЅРµ РІР»РµР·Р°СЋС‚ РІ 1G Р±РµР· РЅРµРіРѕ)
if ! swapon --show | grep -q /swapfile; then
  fallocate -l 1024M /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
  grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi
# NTP: chrony РїСЂРµРґРїРѕС‡С‚РёС‚РµР»РµРЅ РЅР° РЅРѕРІС‹С… Ubuntu (systemd-timesyncd РјРѕР¶РµС‚ РѕС‚СЃСѓС‚СЃС‚РІРѕРІР°С‚СЊ)
systemctl enable --now systemd-timesyncd 2>/dev/null || \
  { apt-get install -y -qq chrony >/dev/null 2>&1; systemctl enable --now chrony 2>/dev/null || true; }
ok "Р±Р°Р·Р° РіРѕС‚РѕРІР°, TZ=$(timedatectl show -p Timezone --value)"

# ============================================================================
# 02. Asterisk 22 + Р·РІСѓРєРё (en + ru) + MOH
# ============================================================================
run_step "Asterisk 22 + СЂСѓСЃСЃРєРёРµ Р·РІСѓРєРё + MOH"
apt-get install -y -qq asterisk asterisk-modules \
  asterisk-core-sounds-en asterisk-core-sounds-en-gsm asterisk-core-sounds-en-wav \
  asterisk-core-sounds-ru asterisk-core-sounds-ru-gsm asterisk-core-sounds-ru-wav asterisk-core-sounds-ru-g722 \
  asterisk-moh-opsound-gsm asterisk-moh-opsound-wav || {
  # РќР° Ubuntu Р±РµР· РїР°РєРµС‚Р° asterisk-modules вЂ” asterisk С‚СЏРЅРµС‚ РІСЃС‘ РЅСѓР¶РЅРѕРµ СЃР°Рј
  apt-get install -y -qq asterisk \
    asterisk-core-sounds-ru asterisk-core-sounds-ru-gsm asterisk-core-sounds-ru-wav asterisk-core-sounds-ru-g722 \
    asterisk-moh-opsound-gsm asterisk-moh-opsound-wav
}
systemctl enable asterisk
AST_VER=$(asterisk -V 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
ok "Asterisk $AST_VER СѓСЃС‚Р°РЅРѕРІР»РµРЅ"
# Р СѓСЃСЃРєРёРµ Р·РІСѓРєРё РјРѕРіСѓС‚ Р»РµС‡СЊ РІ ru_RU/ вЂ” РґРµР»Р°РµРј СЃРёРјР»РёРЅРє ru (Asterisk РёС‰РµС‚ language=ru)
if [[ ! -d /usr/share/asterisk/sounds/ru && -d /usr/share/asterisk/sounds/ru_RU ]]; then
  ln -s ru_RU /usr/share/asterisk/sounds/ru
fi

# ============================================================================
# 03. MariaDB + ODBC + CDR-Р±Р°Р·Р°
# ============================================================================
run_step "MariaDB + unixODBC + Р±Р°Р·Р° asteriskcdrdb"
apt-get install -y -qq mariadb-server mariadb-client unixodbc odbc-mariadb
systemctl enable --now mariadb
sleep 2

mysql -e "CREATE DATABASE IF NOT EXISTS asteriskcdrdb CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
mysql -e "CREATE USER IF NOT EXISTS 'astcdr'@'localhost' IDENTIFIED BY '$ASTCDR_PASS'"
mysql -e "ALTER USER 'astcdr'@'localhost' IDENTIFIED BY '$ASTCDR_PASS'"
mysql -e "CREATE USER IF NOT EXISTS 'webmincdr'@'localhost' IDENTIFIED BY '$WEBMINCDR_PASS'"
mysql -e "ALTER USER 'webmincdr'@'localhost' IDENTIFIED BY '$WEBMINCDR_PASS'"
mysql -e "GRANT SELECT,INSERT,UPDATE,DELETE,CREATE,DROP,ALTER,INDEX ON asteriskcdrdb.* TO 'astcdr'@'localhost'; FLUSH PRIVILEGES"

mysql asteriskcdrdb <<'SCHEMA'
CREATE TABLE IF NOT EXISTS cdr (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  calldate DATETIME NOT NULL DEFAULT '1970-01-01 00:00:00',
  start DATETIME NOT NULL DEFAULT '1970-01-01 00:00:00',
  answer DATETIME NOT NULL DEFAULT '1970-01-01 00:00:00',
  end DATETIME NOT NULL DEFAULT '1970-01-01 00:00:00',
  clid VARCHAR(80) NOT NULL DEFAULT '',
  src VARCHAR(80) NOT NULL DEFAULT '',
  dst VARCHAR(80) NOT NULL DEFAULT '',
  dcontext VARCHAR(80) NOT NULL DEFAULT '',
  channel VARCHAR(80) NOT NULL DEFAULT '',
  dstchannel VARCHAR(80) NOT NULL DEFAULT '',
  lastapp VARCHAR(80) NOT NULL DEFAULT '',
  lastdata VARCHAR(80) NOT NULL DEFAULT '',
  duration INT NOT NULL DEFAULT 0,
  billsec INT NOT NULL DEFAULT 0,
  disposition VARCHAR(45) NOT NULL DEFAULT '',
  amaflags INT NOT NULL DEFAULT 0,
  accountcode VARCHAR(20) NOT NULL DEFAULT '',
  uniqueid VARCHAR(150) NOT NULL DEFAULT '',
  userfield VARCHAR(255) NOT NULL DEFAULT '',
  did VARCHAR(50) NOT NULL DEFAULT '',
  recordingfile VARCHAR(255) NOT NULL DEFAULT '',
  PRIMARY KEY (id),
  KEY calldate (calldate), KEY dst (dst), KEY uniqueid (uniqueid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
SCHEMA

mysql asteriskcdrdb <<'TRIGGER' 2>/dev/null || true
DELIMITER //
DROP TRIGGER IF EXISTS cdr_fill_dates//
CREATE TRIGGER cdr_fill_dates BEFORE INSERT ON cdr
FOR EACH ROW
BEGIN
  IF NEW.start = '1970-01-01 00:00:00' THEN SET NEW.start = NEW.calldate; END IF;
  IF NEW.answer = '1970-01-01 00:00:00' THEN SET NEW.answer = NEW.calldate; END IF;
  IF NEW.end = '1970-01-01 00:00:00' THEN SET NEW.end = NEW.calldate; END IF;
END
//
DELIMITER ;
TRIGGER

cat > /etc/odbcinst.ini <<EOF
[MariaDB]
Driver = /usr/lib/x86_64-linux-gnu/odbc/libmaodbc.so
UsageCount = 1
EOF
cat > /etc/odbc.ini <<EOF
[asteriskcdrdb]
Driver = MariaDB
Server = localhost
Database = asteriskcdrdb
Socket = /var/run/mysqld/mysqld.sock
Option = 3
EOF
ok "CDR-Р±Р°Р·Р° + ODBC РіРѕС‚РѕРІС‹"

# ============================================================================
# 04. РљРѕРЅС„РёРіРё Asterisk РёР· С€Р°Р±Р»РѕРЅРѕРІ (pjsip/extensions/confbridge/odbc/logger)
# ============================================================================
run_step "РљРѕРЅС„РёРіРё Asterisk (С€Р°Р±Р»РѕРЅС‹ РёР· templates/ + РіРµРЅРµСЂР°С†РёСЏ endpoints)"
TS="$CD/templates"
[[ -d "$TS" ]] || die "РќРµС‚ РєР°С‚Р°Р»РѕРіР° templates/ СЂСЏРґРѕРј СЃРѕ СЃРєСЂРёРїС‚РѕРј"

# Р±СЌРєР°Рї РїР°РєРµС‚РЅС‹С… РєРѕРЅС„РёРіРѕРІ
for f in pjsip extensions confbridge logger; do
  [[ -f /etc/asterisk/$f.conf ]] && cp -a /etc/asterisk/$f.conf /etc/asterisk/$f.conf.pkg.bak
done

# 4.1 transports + global
cat > /etc/asterisk/pjsip.conf <<EOF
[transport-udp]
type=transport
protocol=udp
bind=0.0.0.0:5060

[transport-tcp]
type=transport
protocol=tcp
bind=0.0.0.0:5060

[transport-tls]
type=transport
protocol=tls
bind=0.0.0.0:5061
; TODO: cert_file=/etc/asterisk/keys/asterisk.pem ca_list_file=... (СЃРј. docs/TLS.md)

[global]
type=global
unidentified_request_count=100
unidentified_request_period=300

#include pjsip_manager.conf
EOF

# 4.2 endpoints: 100, 201-223 РїРѕ С€Р°Р±Р»РѕРЅСѓ (СЏР·С‹Рє ru, TCP, remove_existing)
gen_endpoint() {  # $1=РЅРѕРјРµСЂ  $2=РїР°СЂРѕР»СЊ
  cat >> /etc/asterisk/pjsip_manager.conf <<EOF

[$1]
type=endpoint
language=ru
aors=$1
auth=$1-auth
context=from-internal
callerid=$1
dtmf_mode=rfc4733
ice_support=no
rtp_symmetric=yes
force_rport=yes
rewrite_contact=yes
direct_media=no
transport=transport-tcp
allow=ulaw
allow=alaw
allow=opus

[$1]
type=aor
remove_existing=yes
max_contacts=1
qualify_frequency=45
qualify_timeout=5

[$1-auth]
type=auth
auth_type=userpass
username=$1
password=$2
EOF
}
: > /etc/asterisk/pjsip_manager.conf
for N in 100 $(seq 201 223); do
  PW=$(awk -v n="$N" '$1==n{print $2; exit}' "$CD/endpoints.pass" 2>/dev/null || true)
  [[ -z "$PW" ]] && PW=$(head -c 12 /dev/urandom | base64 | tr -d '/+=' | head -c 12)
  echo "$N $PW" >> "$CD/endpoints.pass"
  gen_endpoint "$N" "$PW"
done
chmod 600 "$CD/endpoints.pass"
GEN_COUNT=$(grep -c '^\[' /etc/asterisk/pjsip_manager.conf)
[[ "$GEN_COUNT" -eq 72 ]] && ok "endpoints 100,201-223 СЃРіРµРЅРµСЂРёСЂРѕРІР°РЅС‹, 72 СЃРµРєС†РёРё (РїР°СЂРѕР»Рё РІ endpoints.pass)" \
  || warn "РѕР¶РёРґР°Р»РѕСЃСЊ 72 СЃРµРєС†РёРё, РїРѕР»СѓС‡РµРЅРѕ $GEN_COUNT"

# 4.3 extensions.conf: РІРЅСѓС‚СЂРµРЅРЅРёРµ + РєРѕРЅС„РµСЂРµРЅС†РёРё + manager include
cat > /etc/asterisk/extensions.conf <<'EOF'
[general]
static=yes
writeprotect=yes

; --- Р’РЅСѓС‚СЂРµРЅРЅСЏСЏ СЃРІСЏР·СЊ ---
[from-internal]
exten => _20[1-9],1,Dial(PJSIP/${EXTEN},30)
 same => n,Hangup()
exten => _21X,1,Dial(PJSIP/${EXTEN},30)
 same => n,Hangup()
exten => _22[0-3],1,Dial(PJSIP/${EXTEN},30)
 same => n,Hangup()
exten => 100,1,Dial(PJSIP/100,30)
 same => n,Hangup()
; РёСЃС…РѕРґСЏС‰РёРµ С‡РµСЂРµР· С‚СЂР°РЅРє (9 + РЅРѕРјРµСЂ): РїРѕРґСЃС‚Р°РІСЊС‚Рµ СЃРІРѕРµРіРѕ РїСЂРѕРІР°Р№РґРµСЂР°
exten => _9X.,1,Dial(PJSIP/${EXTEN:1}@trunk-provider,60)
 same => n,Hangup()

; --- РљРѕРЅС„РµСЂРµРЅС†РёРё ---
[conferences]
exten => 1111,1,Answer()
 same => n,ConfBridge(port_1,port_1,port_1_user,port_1_menu)
 same => n,Hangup()
exten => 1111a,1,Answer()
 same => n,ConfBridge(port_1,port_1,port_1_admin,port_1_menu)
 same => n,Hangup()

; --- РџСЂРёРіР»Р°С€РµРЅРёРµ РІ РєРѕРЅС„РµСЂРµРЅС†РёСЋ РёР· РјРѕРґСѓР»СЏ/РґРµСЃРєС‚РѕРїР° ---
[asterisk_manager-conf-invite]
exten => _X!,1,Dial(PJSIP/${EXTEN},30)
 same => n,ConfBridge()

#include extensions_manager.conf
EOF

# 4.4 confbridge.conf: С€Р°РїРєР° + РїСЂРѕС„РёР»Рё РїРѕСЂС‚-1 (СЂСѓСЃСЃРєРёРµ Р·РІСѓРєРё С‡РµСЂРµР· language=ru)
cat > /etc/asterisk/confbridge.conf <<'EOF'
[general]

[default_user]
type=user
music_on_hold_when_empty=yes

[default_bridge]
type=bridge
language=ru

[default_menu]
type=menu

;asterisk_manager:conference=port_1 number=1111
[port_1]
type=bridge
language=ru
max_members=20
record_conference=yes
internal_sample_rate=8000

[port_1_user]
type=user
announce_join_leave=no
music_on_hold_when_empty=yes

[port_1_admin]
type=user
admin=yes
announce_user_count=yes

[port_1_menu]
type=menu
*1=toggle_mute
*4=decrease_volume
*6=increase_volume
*9=leave

;asterisk_manager:end
EOF

# 4.5 CDR С‡РµСЂРµР· ODBC
cat > /etc/asterisk/res_odbc.conf <<EOF
[asteriskcdrdb]
enabled => yes
dsn => asteriskcdrdb
username => astcdr
password => $ASTCDR_PASS
pre-connect => yes
idlecheck => 300
EOF
cat > /etc/asterisk/cdr_odbc.conf <<'EOF'
[global]
dsn => asteriskcdrdb
loguniqueid => yes
dispositionstring => yes
table => cdr
hrtime => yes
EOF
# Р»РѕРі security РІ messages (РґР»СЏ fail2ban) + full
cat > /etc/asterisk/logger.conf <<'EOF'
[general]
dateformat=%F %T

[logfiles]
messages => notice,warning,error,security
full => notice,warning,error,verbose(3)
EOF

# 4.6 РіСЂСѓРїРїС‹ + Р¶СѓСЂРЅР°Р» РєРѕРЅС„РµСЂРµРЅС†РёР№ (state-С„Р°Р№Р»С‹ РјРѕРґСѓР»СЏ)
echo '{"groups":[]}' > /etc/asterisk/asterisk_manager_groups.json
echo '{"conferences":[]}' > /etc/asterisk/conference_journal.json
chown asterisk:asterisk /etc/asterisk/asterisk_manager_groups.json /etc/asterisk/conference_journal.json
chown asterisk:asterisk /etc/asterisk/pjsip_manager.conf /etc/asterisk/extensions_manager.conf 2>/dev/null || true
touch /etc/asterisk/extensions_manager.conf
chown asterisk:asterisk /etc/asterisk/extensions_manager.conf
ok "РєРѕРЅС„РёРіРё Asterisk СЂР°Р·РІРµСЂРЅСѓС‚С‹"

# ============================================================================
# 05. РџСЂР°РІР° /etc/asterisk (webmin-РєР°С‚Р°Р»РѕРі РєР°Рє РЅР° СЌС‚Р°Р»РѕРЅРµ)
# ============================================================================
run_step "РџСЂР°РІР° /etc/asterisk"
chown -R root:asterisk /etc/asterisk
chmod 775 /etc/asterisk
chmod 660 /etc/asterisk/*.conf 2>/dev/null || true
mkdir -p /etc/asterisk/webmin
echo "; webmin managed dialplan objects" > /etc/asterisk/webmin/extensions_webmin.conf
echo "; webmin managed pjsip objects"   > /etc/asterisk/webmin/pjsip_webmin.conf
chown -R root:asterisk /etc/asterisk/webmin
chmod 750 /etc/asterisk/webmin
chmod 640 /etc/asterisk/webmin/*
ok "РїСЂР°РІР° РІС‹СЃС‚Р°РІР»РµРЅС‹"

# ============================================================================
# 06. Р—Р°РїСѓСЃРє Asterisk + СЃР°РјРѕРїСЂРѕРІРµСЂРєР°
# ============================================================================
run_step "Р—Р°РїСѓСЃРє Asterisk Рё РїСЂРѕРІРµСЂРєРё"
systemctl restart asterisk
sleep 5
systemctl is-active asterisk >/dev/null || { journalctl -u asterisk -n 30; die "Asterisk РЅРµ Р·Р°РїСѓСЃС‚РёР»СЃСЏ"; }
asterisk -rx "core show version"
TRANS=$(asterisk -rx "pjsip show transports" | grep -cE "udp|tcp")
[[ "$TRANS" -ge 3 ]] || warn "С‚СЂР°РЅСЃРїРѕСЂС‚РѕРІ РјРµРЅСЊС€Рµ 3 вЂ” РїСЂРѕРІРµСЂСЊС‚Рµ pjsip.conf"
asterisk -rx "odbc show" | grep -q Connected && ok "ODBC connected" || warn "ODBC РЅРµ РїРѕРґРєР»СЋС‡РµРЅ"
ok "Asterisk СЂР°Р±РѕС‚Р°РµС‚"

# ============================================================================
# 07. Fail2ban: jail + РѕРІРµСЂСЂР°Р№Рґ-С„РёР»СЊС‚СЂ
# ============================================================================
run_step "Fail2ban (jail asterisk-manager + С„РёР»СЊС‚СЂ)"
systemctl enable --now fail2ban

cat > /etc/fail2ban/filter.d/asterisk-manager.conf <<'EOF'
# OVERRIDE asterisk_manager: excludes registrar max-contacts ACL errors
[INCLUDES]
before = common.conf

[Definition]
_daemon = asterisk
__pid_re = (?:\s*\[\d+\])
iso8601 = \d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d+[+-]\d{4}
log_prefix= (?:NOTICE|SECURITY|WARNING)%(__pid_re)s:?(?:\[C-[\da-f]*\])?:? [^:]+:\d*(?:(?: in)? [^:]+:)?
prefregex = ^%(__prefix_line)s%(log_prefix)s <F-CONTENT>.+</F-CONTENT>$
failregex = ^Registration from '[^']*' failed for '<HOST>(:\d+)?' - (?:Wrong password|Username/auth name mismatch|No matching peer found|Not a local domain|Device does not match ACL|Peer is not supposed to register|ACL error \(permit/deny\)|Not a local domain)$
            ^Call from '[^']*' \((?:(?:TCP|UDP):)?<HOST>:\d+\) to extension '[^']*' rejected because extension not found in context
            ^(?:Host )?<HOST> (?:failed (?:to authenticate\b|MD5 authentication\b)|tried to authenticate with nonexistent user\b)
            ^No registration for peer '[^']*' \(from <HOST>\)$
            ^hacking attempt detected '<HOST>'$
            ^SecurityEvent="(?!.*registrar_attempt_exceeds_maximum_configured_contacts)(?:FailedACL|InvalidAccountID|ChallengeResponseFailed|InvalidPassword)"(?:(?:,(?!RemoteAddress=)\w+="[^"]*")*|.*?),RemoteAddress="IPV[46]/[^/"]+/<HOST>/\d+"(?:,(?!RemoteAddress=)\w+="[^"]*")*$
            ^"Rejecting unknown SIP connection from <HOST>(?::\d+)?"$
            ^Request (?:'[^']*' )?from '(?:[^']*|.*?)' failed for '<HOST>(?::\d+)?'\s\(callid: [^\)]*\) - (?:No matching endpoint found|Not match Endpoint(?: Contact)? ACL|(?:Failed|Error) to authenticate)\s*$
ignoreregex =
datepattern = {^LN-BEG}
EOF

cat > /etc/fail2ban/jail.d/asterisk-manager.local <<EOF
# Managed by asterisk_suite deploy
[asterisk]
enabled = true
filter = asterisk-manager
logpath = /var/log/asterisk/messages
bantime = ${F2B_BANTIME:-86400}
findtime = ${F2B_FINDTIME:-600}
maxretry = ${F2B_MAXRETRY:-5}
ignoreip = 127.0.0.1/8 ::1 ${ADMIN_IP:-}
EOF

cat > /etc/fail2ban/jail.d/asterisk-manager-ignoreip.local <<EOF
# Managed by asterisk_suite deploy
[DEFAULT]
ignoreip = ${ADMIN_IP:-}
EOF

systemctl restart fail2ban
sleep 2
fail2ban-client status asterisk >/dev/null 2>&1 && ok "jail asterisk Р°РєС‚РёРІРµРЅ" || die "jail РЅРµ РїРѕРґРЅСЏР»СЃСЏ"
[[ -n "${ADMIN_IP:-}" ]] && fail2ban-client set asterisk addignoreip "${ADMIN_IP}" >/dev/null 2>&1 || true
ok "fail2ban РЅР°СЃС‚СЂРѕРµРЅ (whitelist: ${ADMIN_IP:-РЅРµС‚})"

# ============================================================================
# 08. UFW
# ============================================================================
run_step "UFW (SSH, SIP, RTP, Webmin, AMI)"
ufw --force reset >/dev/null
ufw default deny incoming
ufw default allow outgoing
ufw allow "${SSH_PORT:-22}/tcp" comment 'SSH'
ufw allow 10000/tcp comment 'Webmin'
ufw allow 5060/udp comment 'SIP UDP'
ufw allow 5060/tcp comment 'SIP TCP'
ufw allow 5061/tcp comment 'SIP TLS'
ufw allow 10000:20000/udp comment 'RTP'
ufw allow 4569/udp comment 'IAX2'
ufw allow 8088/tcp comment 'ARI HTTP'
ufw allow 8089/tcp comment 'ARI HTTPS'
ufw --force enable
ufw status numbered
ok "UFW РІРєР»СЋС‡РµРЅ"

# ============================================================================
# 09. РџРѕР»СЊР·РѕРІР°С‚РµР»СЊ astadmin (РЅРµ-root Р°РґРјРёРЅРёСЃС‚СЂР°С‚РѕСЂ)
# ============================================================================
run_step "РџРѕР»СЊР·РѕРІР°С‚РµР»СЊ astadmin (ACL + sudo)"
id astadmin &>/dev/null || useradd -m -s /bin/bash -c "Asterisk admin (desktop app)" astadmin
usermod -aG asterisk astadmin
echo "astadmin:${ASTADMIN_PASS:?Р·Р°РґР°Р№С‚Рµ ASTADMIN_PASS РІ deploy.conf}" | chpasswd
setfacl -m u:astadmin:rwx /etc/asterisk
setfacl -m u:astadmin:rw /etc/asterisk/*.conf
setfacl -R -m u:astadmin:rX /var/log/asterisk
setfacl -R -m u:astadmin:rwX /var/spool/asterisk/monitor
setfacl -R -m u:astadmin:rX /var/lib/asterisk
cat > /etc/sudoers.d/asterisk-manager <<'EOF'
# asterisk_manager desktop/webmin: minimal rights for astadmin
astadmin ALL=(root) NOPASSWD: /usr/sbin/asterisk
astadmin ALL=(root) NOPASSWD: /bin/systemctl start asterisk
astadmin ALL=(root) NOPASSWD: /bin/systemctl stop asterisk
astadmin ALL=(root) NOPASSWD: /bin/systemctl restart asterisk
astadmin ALL=(root) NOPASSWD: /bin/systemctl status asterisk
astadmin ALL=(root) NOPASSWD: /usr/bin/setfacl -m u\:astadmin\:rw /var/run/asterisk/asterisk.ctl
EOF
chmod 440 /etc/sudoers.d/asterisk-manager
visudo -c >/dev/null || die "sudoers СЃР»РѕРјР°РЅ!"
ok "astadmin РіРѕС‚РѕРІ"

# ============================================================================
# 10. Webmin
# ============================================================================
run_step "Webmin 2.x"
# dpkg-Р»РѕРє РјРѕРіР»Р° Р·Р°РЅСЏС‚СЊ С‡С‚Рѕ-С‚Рѕ РїРѕСЃР»Рµ РїРµСЂРµР·Р°РіСЂСѓР·РєРё apt
while fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1; do sleep 3; done
# apt-СЂРµРїРѕР·РёС‚РѕСЂРёР№ webmin РЅРµ РёРјРµРµС‚ Release РґР»СЏ РЅРѕРІС‹С… Ubuntu вЂ” СЃС‚Р°РІРёРј РѕС„РёС†РёР°Р»СЊРЅС‹Р№ DEB СЃ GitHub
rm -f /etc/apt/sources.list.d/webmin.list
if ! command -v webmin >/dev/null 2>&1; then
  WM_VER=$(curl -sL https://api.github.com/repos/webmin/webmin/releases/latest \
    | grep -oE '"tag_name": *"[^"]+"' | cut -d'"' -f4 | sed 's/^v//')
  [[ -z "$WM_VER" ]] && WM_VER=2.691
  curl -sL "https://github.com/webmin/webmin/releases/download/${WM_VER}/webmin_${WM_VER}_all.deb" -o /tmp/webmin.deb
  apt-get install -y -qq /tmp/webmin.deb || { dpkg -i /tmp/webmin.deb || apt-get -f install -y -qq; }
fi
systemctl enable --now webmin
# РїРѕСЂС‚
sed -i "s/^port=.*$/port=${WEBMIN_PORT:-10000}/" /etc/webmin/miniserv.conf || true
systemctl restart webmin
ok "Webmin РЅР° РїРѕСЂС‚Сѓ ${WEBMIN_PORT:-10000}"

# ============================================================================
# 11. РњРѕРґСѓР»СЊ asterisk_manager v2.2
# ============================================================================
run_step "Webmin-РјРѕРґСѓР»СЊ asterisk_manager"
MODULE_TGZ=$(ls -t "$CD"/asterisk_manager*.wbm.gz 2>/dev/null | head -1 || true)
if [[ -n "$MODULE_TGZ" ]]; then
  /usr/share/webmin/install-module.pl "$MODULE_TGZ" >/dev/null || die "СѓСЃС‚Р°РЅРѕРІРєР° РјРѕРґСѓР»СЏ РЅРµ СѓРґР°Р»Р°СЃСЊ"
elif [[ -d "$CD/module-asterisk-manager" ]]; then
  rsync -a "$CD/module-asterisk-manager/" /usr/share/webmin/asterisk_manager/
  chown -R root:root /usr/share/webmin/asterisk_manager
  find /usr/share/webmin/asterisk_manager -name '*.cgi' -exec chmod 755 {} \;
else
  die "РќРµС‚ module-asterisk-manager/ РёР»Рё asterisk_manager*.wbm.gz СЂСЏРґРѕРј СЃРѕ СЃРєСЂРёРїС‚РѕРј"
fi
# РєРѕРЅС„РёРі РјРѕРґСѓР»СЏ (РїР°СЂРѕР»СЊ webmincdr РІРїРёСЃС‹РІР°РµС‚СЃСЏ РёР· deploy.conf)
cat > /usr/share/webmin/asterisk_manager/config <<EOF
config_file=/etc/asterisk/pjsip.conf
extensions_file=/etc/asterisk/extensions.conf
asterisk_cmd=asterisk
init_script=asterisk
log_dir=/var/log/asterisk
log_lines=200
log_files=full messages security event
syslog_files=/var/log/syslog /var/log/messages
console_history=20
dialplan_contexts=
fail2ban_dir=/etc/fail2ban
fail2ban_jail=asterisk
recordings_dir=/var/spool/asterisk/monitor
recordings_days=90
cdr_csv_file=/var/log/asterisk/cdr-csv/Master.csv
cdr_source=mysql
cdr_mysql_cmd=mysql
cdr_mysql_db=asteriskcdrdb
cdr_mysql_user=webmincdr
cdr_mysql_pass=$WEBMINCDR_PASS
EOF
chmod 600 /usr/share/webmin/asterisk_manager/config
cd /usr/share/webmin
SYNTAX_FAIL=0
for f in asterisk_manager/*.cgi asterisk_manager/*.pl; do
  [[ -e "$f" ]] || continue
  perl -c "$f" >/dev/null 2>&1 || { echo "SYNTAX FAIL: $f"; SYNTAX_FAIL=1; }
done
[[ $SYNTAX_FAIL -eq 0 ]] && ok "perl-СЃРёРЅС‚Р°РєСЃРёСЃ РІСЃРµС… cgi OK"
systemctl restart webmin
ok "РјРѕРґСѓР»СЊ СЂР°Р·РІРµСЂРЅСѓС‚: Webmin -> Servers -> Asterisk Manager"

# ============================================================================
# 12. Р СѓСЃСЃРєРёРµ TTS-С„СЂР°Р·С‹ (custom-*) РёР· СЂРµРїРѕ
# ============================================================================
run_step "Р СѓСЃСЃРєРёРµ РєР°СЃС‚РѕРјРЅС‹Рµ С„СЂР°Р·С‹ (custom-*.wav/gsm)"
PROMPTS_SRC="$CD/voice-prompts-built"
if [[ -d "$PROMPTS_SRC" ]]; then
  mkdir -p /var/lib/asterisk/sounds/ru/custom
  cp -a "$PROMPTS_SRC"/* /var/lib/asterisk/sounds/ru/custom/
  chown -R asterisk:asterisk /var/lib/asterisk/sounds/ru/custom
  chmod 644 /var/lib/asterisk/sounds/ru/custom/*
  ok "$(ls /var/lib/asterisk/sounds/ru/custom | wc -l) С„Р°Р№Р»РѕРІ"
else
  warn "РЅРµС‚ $PROMPTS_SRC вЂ” С„СЂР°Р·С‹ РјРѕР¶РЅРѕ РґРѕР±Р°РІРёС‚СЊ РїРѕР·Р¶Рµ (scripts/gen-voice-prompts.py --upload)"
fi
asterisk -rx "dialplan reload" >/dev/null
asterisk -rx "module reload app_confbridge" >/dev/null 2>&1 || true

# ============================================================================
# 13. Р¤РёРЅР°Р»СЊРЅР°СЏ РїСЂРѕРІРµСЂРєР°
# ============================================================================
run_step "Р¤РёРЅР°Р»СЊРЅР°СЏ РїСЂРѕРІРµСЂРєР°"
FAIL=0
systemctl is-active --quiet asterisk  || { warn "asterisk РЅРµ Р°РєС‚РёРІРµРЅ"; FAIL=1; }
systemctl is-active --quiet mariadb   || { warn "mariadb РЅРµ Р°РєС‚РёРІРµРЅ"; FAIL=1; }
systemctl is-active --quiet fail2ban  || { warn "fail2ban РЅРµ Р°РєС‚РёРІРµРЅ"; FAIL=1; }
systemctl is-active --quiet webmin    || { warn "webmin РЅРµ Р°РєС‚РёРІРµРЅ"; FAIL=1; }
timeout 10 mysql -N -e "SELECT COUNT(*) FROM asteriskcdrdb.cdr" >/dev/null 2>&1 || { warn "cdr С‚Р°Р±Р»РёС†Р° РЅРµРґРѕСЃС‚СѓРїРЅР°"; FAIL=1; }
asterisk -rx "pjsip show endpoints" | grep -q "Endpoint:" || { warn "РЅРµС‚ endpoints"; FAIL=1; }
fail2ban-client status asterisk | grep -q "Bot jail" 2>/dev/null || true

echo
echo "============================================================================"
if [[ $FAIL -eq 0 ]]; then
  ok "Р РђР—Р’Р•Р РўР«Р’РђРќРР• Р—РђР’Р•Р РЁР•РќРћ РЈРЎРџР•РЁРќРћ"
else
  warn "Р Р°Р·РІРµСЂС‚С‹РІР°РЅРёРµ Р·Р°РІРµСЂС€РµРЅРѕ СЃ РїСЂРµРґСѓРїСЂРµР¶РґРµРЅРёСЏРјРё вЂ” СЃРј. РІС‹С€Рµ"
fi
echo "  Webmin:        https://$(hostname -I | awk '{print $1}'):${WEBMIN_PORT:-10000}"
echo "  SIP:           UDP/TCP 5060, TLS 5061 (СЃРµСЂС‚РёС„РёРєР°С‚ РЅР°СЃС‚СЂРѕРёС‚СЊ РѕС‚РґРµР»СЊРЅРѕ)"
echo "  РљРѕРЅС„РµСЂРµРЅС†РёСЏ:   1111 (Р°РґРјРёРЅ: 1111a)"
echo "  РџР°СЂРѕР»Рё:        $CD/endpoints.pass (600), MariaDB/astadmin вЂ” РІ deploy.conf"
echo "  Р›РѕРі РґРµРїР»РѕСЏ:    $LOG"
echo "============================================================================"
echo
echo "РћР‘РЇР—РђРўР•Р›Р¬РќРћ РїРѕСЃР»Рµ РґРµРїР»РѕСЏ:"
echo "  1. РЎРјРµРЅРёС‚Рµ РїР°СЂРѕР»Рё РёР· deploy.conf (РёР»Рё Р·Р°РґР°Р№С‚Рµ СЃРІРѕРё РґРѕ Р·Р°РїСѓСЃРєР°)."
echo "  2. РџР°СЂРѕР»СЊ Webmin root РїРѕ СѓРјРѕР»С‡Р°РЅРёСЋ = РїР°СЂРѕР»СЊ root РћРЎ; СЃРјРµРЅРёС‚Рµ: passwd root,"
echo "     Р·Р°С‚РµРј 'cd /usr/share/webmin && ./changepass.pl /etc/webmin root NEWPASS'."
echo "  3. РќР°СЃС‚СЂРѕР№С‚Рµ TLS-СЃРµСЂС‚РёС„РёРєР°С‚ РґР»СЏ С‚СЂР°РЅСЃРїРѕСЂС‚Р° 5061."
echo "  4. РџСЂРѕРїРёС€РёС‚Рµ СЃРІРѕРµРіРѕ SIP-РїСЂРѕРІР°Р№РґРµСЂР° РІ pjsip.conf РІРјРµСЃС‚Рѕ trunk-provider."
