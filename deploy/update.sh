#!/usr/bin/env bash
# 최신 main 으로 이미지를 다시 만들고 서버를 교체한다.
# VM 에서 직접 실행하거나, GitHub Actions(deploy-oracle.yml)가 SSH 로 실행한다.
set -euo pipefail
cd "$(dirname "$0")/.."

# usermod 직후처럼 docker 그룹이 아직 적용되지 않은 접속에서는 sudo 로 실행한다.
DOCKER="docker"
$DOCKER info >/dev/null 2>&1 || DOCKER="sudo docker"

if [ ! -f deploy/.env ]; then
  echo "deploy/.env 가 없습니다. deploy/.env.example 을 복사해 값을 채워 주세요." >&2
  exit 1
fi

if [ -z "${UPDATE_REEXEC:-}" ]; then
  git fetch origin main
  git reset --hard origin/main   # 배포용 폴더라 직접 고친 코드는 두지 않는다 (.env 는 그대로 남음)
  # 방금 받은 새 update.sh 로 다시 실행한다 (옛 버전이 끝까지 도는 것을 막음)
  UPDATE_REEXEC=1 exec bash deploy/update.sh
fi

env_value() { grep -E "^$1=" deploy/.env | tail -1 | cut -d= -f2- | tr -d '\r' || true; }

COMPOSE="$DOCKER compose -f deploy/docker-compose.yml"
proxy_network=$(env_value PROXY_NETWORK)
[ -z "$proxy_network" ] || COMPOSE="$COMPOSE -f deploy/docker-compose.shared.yml"

# 새 이미지를 다 만든 뒤에 교체하므로, 빌드가 실패하면 쓰던 서버가 그대로 남는다.
$COMPOSE build api
$COMPOSE up -d --wait --wait-timeout 300

# 함께 쓰는 Caddy 에 졸음 가드 주소를 알려 준다 (설정이 잘못됐으면 Caddy 는 쓰던 설정을 그대로 유지한다)
if [ -n "$proxy_network" ]; then
  domain=$(env_value SITE_DOMAIN); sites_dir=$(env_value PROXY_SITES_DIR); proxy=$(env_value PROXY_CONTAINER)
  mkdir -p "$sites_dir"
  sed "s/__SITE_DOMAIN__/$domain/" deploy/sleep-detector.caddy > "$sites_dir/sleep-detector.caddy"
  $DOCKER exec "$proxy" caddy reload --config /etc/caddy/Caddyfile
fi
$DOCKER image prune -f >/dev/null

echo "배포 완료 (CNN 로드 확인됨). 로그: $COMPOSE logs -f api"
