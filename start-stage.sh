#!/usr/bin/env bash
set -euo pipefail
umask 077
revision=${1:?Укажите полный SHA подготовленной редакции}
[[ $EUID == 0 && $revision =~ ^[0-9a-f]{40}$ ]] || { echo "Требуются root и полный SHA" >&2; exit 1; }
. /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 24.04 && $(uname -m) == x86_64 ]] || { echo "Требуется Ubuntu 24.04 amd64" >&2; exit 1; }
[[ ! -e /opt/webpraxis-installer/complete ]] || { echo "Установка уже завершена" >&2; exit 1; }
if ! command -v docker >/dev/null; then
    apt-get update -o APT::Update::Error-Mode=any
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-remove docker.io
fi
systemctl start docker
tmp=$(mktemp -d /run/webpraxis-kit.XXXXXXXX)
container=
cleanup() {
    if [[ -n $container ]]; then docker rm -v "$container" >/dev/null || true; fi
    rm -rf -- "$tmp"
}
trap cleanup EXIT
export DOCKER_CONFIG="$tmp/auth"
mkdir "$DOCKER_CONFIG"
echo "Для чтения комплекта введите токен read:packages в приглашении Docker."
docker login ghcr.io -u kobprog </dev/tty
image="ghcr.io/kobprog/webpraxis:installer-$revision"
docker pull "$image"
id=$(docker image inspect -f '{{.Id}}' "$image")
label=$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$id")
[[ $label == "$revision" ]] || { echo "Неверная ревизия мастера" >&2; exit 1; }
container=$(docker create "$id" /unused)
docker cp "$container:/webpraxis-install.pyz" "$tmp/kit.pyz"
docker rm -v "$container" >/dev/null
container=
rm -rf -- "$DOCKER_CONFIG"
unset DOCKER_CONFIG
python3 "$tmp/kit.pyz" test.webpraxis.ru booking-test.webpraxis.ru
