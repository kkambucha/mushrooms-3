```bash
sudo apt update && sudo apt install -y git ca-certificates curl && \
  (test -d /opt/mushrooms-src/.git || sudo git clone https://github.com/kkambucha/mushrooms-3.git /opt/mushrooms-src) && \
  cd /opt/mushrooms-src && sudo bash install.sh
```

```text
domain [country] [path] [uuid] [subId] [password] [certs]
```

```bash
cat /opt/mushrooms/DEPLOY.txt
cd /opt/mushrooms && docker compose ps
```

Трафик туннеля на имена `.ru` / `.su` / `.рф`, список `geosite:category-ru` и адреса `geoip:ru` обрывается (`blackhole`). Остальной трафик выходит с этого же сервера. Правила действуют только на клиентов туннеля.

После ручного сохранения маршрутизации в панели правила обрыва нужно вернуть:

```bash
cd /opt/mushrooms-src && sudo REAPPLY_BLOCK=1 bash install.sh
```

Списки geoip и geosite обновляет крон `/etc/cron.d/mushrooms-geoip` (пн/ср/вс 04:00 Europe/Moscow). Вручную: `sudo /opt/mushrooms/bin/update-geoip.sh`.
