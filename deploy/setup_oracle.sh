#!/usr/bin/env bash
# Oracle Cloud VM(Ubuntu)에서 처음 한 번만 실행한다: Docker 설치 → 80 · 443 열기 → 코드 받기
# 사용법: bash setup_oracle.sh
set -euo pipefail

REPO_URL="https://github.com/kwu-kdt-ai/sleep_detector.git"
APP_DIR="$HOME/sleep_detector"

mem_mb=$(free -m | awk '/^Mem:/{print $2}')
if [ "$mem_mb" -lt 3500 ]; then
  echo "메모리가 ${mem_mb}MB 입니다. CNN 서버와 MySQL 을 함께 돌리려면 4GB 이상인 VM 을 써 주세요." >&2
  exit 1
fi

sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y docker.io docker-compose-v2 docker-buildx git iptables-persistent
sudo usermod -aG docker "$USER"

# Oracle Ubuntu 는 VM 안의 방화벽이 22번 외 포트를 막아 둔다 → '나머지 거부' 규칙보다 앞에 80 · 443 허용을 넣는다.
# (Oracle 콘솔의 VCN 보안 목록에도 80 · 443 수신 규칙이 있어야 한다)
for port in 80 443; do
  if ! sudo iptables -C INPUT -m state --state NEW -p tcp --dport "$port" -j ACCEPT 2>/dev/null; then
    reject_line=$(sudo iptables -L INPUT --line-numbers -n | awk '/REJECT/{print $1; exit}')
    sudo iptables -I INPUT "${reject_line:-1}" -m state --state NEW -p tcp --dport "$port" -j ACCEPT
  fi
done
sudo netfilter-persistent save

[ -d "$APP_DIR/.git" ] || git clone -b main "$REPO_URL" "$APP_DIR"

if [ ! -f "$APP_DIR/deploy/.env" ]; then
  install -m 600 "$APP_DIR/deploy/.env.example" "$APP_DIR/deploy/.env"
  echo
  echo "설치가 끝났습니다. 이제 값을 채우고 서버를 띄워 주세요:"
  echo "  nano $APP_DIR/deploy/.env"
  echo "  bash $APP_DIR/deploy/update.sh"
  exit 0
fi

bash "$APP_DIR/deploy/update.sh"
