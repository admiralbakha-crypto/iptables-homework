# Домашнее задание: фильтрация трафика iptables

**Стенд:** Ubuntu Server (ВМ в VirtualBox), проверка с хоста на Arch Linux.

## Задание
- открыть входящие TCP-порты 22, 80, 443;
- запретить все остальные внешние подключения;
- правила должны восстанавливаться после перезагрузки ОС.

## Файлы
| Файл | Назначение |
|---|---|
| `iptables/rules.v4` | конфигурация правил IPv4 (ставится в `/etc/iptables/rules.v4`) |
| `iptables/rules.v6` | то же для IPv6, чтобы не было обхода через IPv6 |
| `setup.sh` | установка `iptables-persistent`, применение правил, включение автозагрузки |

## Логика правил (цепочка INPUT)
1. Политика по умолчанию для `INPUT` и `FORWARD` — **DROP**, для `OUTPUT` — ACCEPT.
2. `lo` разрешён: локальные сервисы общаются через loopback.
3. `ESTABLISHED,RELATED` разрешены: иначе не придут ответы на исходящие
   запросы (apt, DNS) и оборвётся уже открытая SSH-сессия.
4. `INVALID` отбрасываются.
5. Новые соединения (`NEW`) разрешены только на TCP 22, 80, 443.
6. Всё остальное попадает под политику DROP.

## Применение
```bash
git clone <репозиторий> && cd <репозиторий>
sudo ./setup.sh
```

Вручную то же самое:
```bash
sudo apt install -y iptables-persistent        # на вопросы «сохранить правила?» — No
sudo ufw disable
sudo cp iptables/rules.v4 /etc/iptables/rules.v4
sudo cp iptables/rules.v6 /etc/iptables/rules.v6
sudo iptables-restore  < /etc/iptables/rules.v4
sudo ip6tables-restore < /etc/iptables/rules.v6
sudo systemctl enable netfilter-persistent
```

## Проверка

### 1. Правила загружены
```bash
sudo iptables -L INPUT -n -v --line-numbers
sudo iptables -S
```
Ожидается `Chain INPUT (policy DROP)` и ACCEPT для `dpt:22`, `dpt:80`, `dpt:443`.

### 2. Порты снаружи (с хоста)
Для теста 80/443 на ВМ нужен слушающий сервис, например:
```bash
sudo apt install -y nginx                       # слушает 80
sudo python3 -m http.server 443 &               # временно слушает 443
python3 -m http.server 8080 &                   # «запрещённый» порт для контроля
```
С хоста (Arch: `sudo pacman -S nmap`), `<IP_ВМ>` — адрес host-only/bridged адаптера:
```bash
nmap -Pn -p 22,80,443,8080,3306 <IP_ВМ>
```
Ожидаемо:
```
22/tcp   open
80/tcp   open
443/tcp  open
8080/tcp filtered    <- сервис запущен, но iptables его не пропускает
3306/tcp filtered
```
`filtered` = пакеты молча отброшены фильтром, а не «порт закрыт».

### 3. Восстановление после перезагрузки
```bash
sudo reboot
# после загрузки:
systemctl status netfilter-persistent           # active (exited)
sudo iptables -S                                # правила те же, policy DROP
```
и повторить `nmap` с хоста.
