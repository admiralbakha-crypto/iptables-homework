#!/usr/bin/env bash
# Установка правил iptables и их автовосстановления после перезагрузки.
# Запуск: sudo ./setup.sh   (из папки, где лежит каталог iptables/)
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Запусти через sudo" >&2
    exit 1
fi

DIR="$(cd "$(dirname "$0")" && pwd)"

# 1. ufw тоже управляет iptables — отключаем, чтобы не было конфликтов
if command -v ufw >/dev/null 2>&1; then
    ufw disable || true
    systemctl disable --now ufw || true
fi

# 2. Пакет для автозагрузки правил (без интерактивных вопросов)
export DEBIAN_FRONTEND=noninteractive
echo "iptables-persistent iptables-persistent/autosave_v4 boolean false" | debconf-set-selections
echo "iptables-persistent iptables-persistent/autosave_v6 boolean false" | debconf-set-selections
apt-get update
apt-get install -y iptables iptables-persistent

# 3. Проверяем синтаксис файлов, прежде чем что-то применять
iptables-restore  --test < "$DIR/iptables/rules.v4"
ip6tables-restore --test < "$DIR/iptables/rules.v6"

# 4. Кладём файлы конфигурации туда, откуда их читает netfilter-persistent
install -d -m 755 /etc/iptables
install -m 640 "$DIR/iptables/rules.v4" /etc/iptables/rules.v4
install -m 640 "$DIR/iptables/rules.v6" /etc/iptables/rules.v6

# 5. Применяем атомарно (текущая SSH-сессия не оборвётся)
iptables-restore  < /etc/iptables/rules.v4
ip6tables-restore < /etc/iptables/rules.v6

# 6. Включаем восстановление при старте ОС
systemctl enable netfilter-persistent
systemctl restart netfilter-persistent

echo
echo "=== Текущие правила IPv4 ==="
iptables -L INPUT -n -v --line-numbers
echo
systemctl --no-pager status netfilter-persistent | head -n 5
