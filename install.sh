#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

fail() { printf 'Ошибка: %s\n' "$*" >&2; exit 1; }

command -v docker >/dev/null || fail 'Установите Docker Engine и Docker Compose.'
docker info >/dev/null 2>&1 || fail 'Docker не запущен или у пользователя нет доступа к Docker.'
if docker compose version >/dev/null 2>&1; then
  compose=(docker compose)
elif command -v docker-compose >/dev/null; then
  compose=(docker-compose)
else
  fail 'Не найден Docker Compose.'
fi
[[ -c /dev/kvm ]] || fail 'Нет /dev/kvm. Нужна поддержка KVM (аппаратной виртуализации).'
[[ -c /dev/net/tun ]] || fail 'Нет /dev/net/tun.'

INSTALL_DIR="${INSTALL_DIR:-$PWD/pc-free-runtime}"
mkdir -p "$INSTALL_DIR"
cd "$INSTALL_DIR"
mkdir -p windows
available=$(df -Pk windows | awk 'END {print $4}')
if (( available < 32 * 1024 * 1024 )); then
  printf 'Предупреждение: свободно %s ГиБ из рекомендованных 32 ГиБ.\n' "$((available / 1024 / 1024))" >&2
  printf 'Продолжаем: Dockur самостоятельно проверит необходимое место. При ошибке освободите место или выберите другой INSTALL_DIR.\n' >&2
fi

if [[ ! -e .env ]]; then
  password=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
  printf 'WINDOWS_USERNAME=User\nWINDOWS_PASSWORD=%s\nWINDOWS_RAM=4G\nWINDOWS_CPU=2\nWINDOWS_DISK=64G\n' "$password" > .env
fi
chmod 600 .env
if [[ ! -e windows10.yml ]]; then
  cat > windows10.yml <<'YAML'
services:
  windows:
    image: dockurr/windows
    container_name: pc-free-windows
    environment:
      VERSION: "10"
      USERNAME: ${WINDOWS_USERNAME}
      PASSWORD: ${WINDOWS_PASSWORD}
      RAM_SIZE: ${WINDOWS_RAM:-4G}
      CPU_CORES: ${WINDOWS_CPU:-2}
      DISK_SIZE: ${WINDOWS_DISK:-64G}
    devices:
      - /dev/kvm
      - /dev/net/tun
    cap_add:
      - NET_ADMIN
    ports:
      - "127.0.0.1:8006:8006"
      - "127.0.0.1:3389:3389/tcp"
    volumes:
      - ./windows:/storage
    restart: unless-stopped
    stop_grace_period: 2m
YAML
fi
for entry in .env windows/; do
  grep -Fxq "$entry" .gitignore 2>/dev/null || printf '%s\n' "$entry" >> .gitignore
done
"${compose[@]}" --env-file .env -f windows10.yml up -d
printf '\nWindows 10: http://localhost:8006\n'
printf 'В Codespaces откройте вкладку PORTS, добавьте порт 8006 и оставьте его Private.\n'
printf 'Данные входа: %s/.env\n' "$PWD"
printf 'Логи: docker logs -f pc-free-windows\n'
printf 'Остановка: docker stop pc-free-windows\n'
