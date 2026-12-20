# 서버 직접 배포 (CNN 포함 · Oracle 무료 VM)

API(FastAPI + MediaPipe + CNN), MySQL, HTTPS(Caddy)를 VM 한 대에 Docker로 띄웁니다.
지금 운영 중인 Railway 배포와는 별개이며, 이 폴더가 저장소에 있어도 Railway 빌드는 바뀌지 않습니다.

## 필요한 것

| 항목 | 내용 |
| --- | --- |
| VM | Ubuntu · 메모리 4GB 이상. Oracle 무료 ARM VM(`VM.Standard.A1.Flex`)은 계정 전체 합계 2 OCPU · 12GB까지 무료 ([공식 문서](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm)) |
| 도메인 | VM의 공인 IP를 가리키는 주소 (무료 DuckDNS 가능). HTTPS 인증서에 필요 |
| 포트 | Oracle 콘솔의 VCN 보안 목록에서 80 · 443 수신 허용 |
| 환경 변수 | 지금 Railway Variables에 있는 값 (`SECRET_KEY` · Gemini · 카카오 · Firebase · SMTP) |

- 1GB짜리 무료 AMD VM(`E2.1.Micro`)에는 올리지 않습니다 (메모리 부족).
- Oracle은 7일 동안 거의 쓰지 않은 무료 VM을 회수할 수 있습니다 (CPU · 네트워크 · 메모리가 모두 20% 미만일 때).

## 처음 설치

VM에 SSH로 접속해서 실행합니다.

```bash
curl -fsSLO https://raw.githubusercontent.com/kwu-kdt-ai/sleep_detector/main/deploy/setup_oracle.sh
bash setup_oracle.sh
nano ~/sleep_detector/deploy/.env          # 값 채우기 (이 파일은 VM 안에만 둡니다)
bash ~/sleep_detector/deploy/update.sh
```

`https://<도메인>/health`에서 `eye.loaded`가 `true`면 CNN까지 정상입니다.
`update.sh`는 CNN이 올라오지 않으면 실패로 끝납니다.

## 배포 뒤 할 일

1. **구글 로그인**: Firebase 콘솔 → Authentication → 승인된 도메인에 새 주소 추가
2. **카카오 지도**: 카카오 개발자 콘솔 → 플랫폼 → Web에 새 주소 추가
3. **앱**: APK에는 서버 주소가 들어 있으므로 새 주소로 다시 빌드
   `flutter build apk --release --split-per-abi --dart-define=API_BASE_URL=https://<도메인> --dart-define=KAKAO_JS_KEY=<키>`
4. **README**의 배포 주소 변경

## 자동 배포 (선택)

저장소 Settings → Secrets and variables → Actions에 넣으면 `main` 병합 때 자동으로 배포됩니다. 넣기 전에는 건너뜁니다.

| 종류 | 이름 | 값 |
| --- | --- | --- |
| Variable | `DEPLOY_HOST` | VM 공인 IP |
| Variable | `DEPLOY_KNOWN_HOSTS` | `ssh-keyscan <VM IP>` 결과 |
| Secret | `DEPLOY_SSH_KEY` | VM 접속용 SSH 개인 키 |

## Railway 데이터 옮기기 (선택)

새 DB는 빈 상태로 시작하고 표는 서버가 만듭니다. 기존 계정 · 경고 기록이 필요하면 Railway가 멈추기 전에 백업합니다.
백업 파일에는 개인정보가 있으니 저장소에 올리지 않습니다.

```bash
mysqldump -h <Railway 호스트> -P <포트> -u <사용자> -p --single-transaction --no-tablespaces <DB 이름> > backup.sql
cd ~/sleep_detector/deploy
docker compose exec -T db sh -c 'mysql -u sleep -p"$MYSQL_PASSWORD" sleep_detector' < backup.sql
docker compose restart api
```

경고 사진은 DB가 아니라 서버의 `uploads/` 폴더에 있어서 이 백업에는 들어가지 않습니다.

## 다른 서비스와 VM을 함께 쓸 때

다른 서비스의 Caddy 컨테이너가 80 · 443을 쓰고 있으면 `deploy/.env`를 이렇게 채웁니다. 지금 운영 VM은 따릉이(`seoul_bike`)와 함께 씁니다.

```env
SITE_DOMAIN=sleep-detector.168-110-15-196.sslip.io
COMPOSE_PROFILES=
PROXY_NETWORK=seoul-bike-net
PROXY_CONTAINER=seoul-bike-caddy
PROXY_SITES_DIR=/home/ubuntu/caddy-sites
```

`update.sh`가 같은 Docker 네트워크에 연결하고, 접속 설정(`sleep-detector.caddy`)을 `PROXY_SITES_DIR`에 넣은 뒤 Caddy를 다시 읽힙니다. 상대 Caddy는 이 폴더를 `/etc/caddy/sites`로 연결하고 `Caddyfile`에서 `import /etc/caddy/sites/*.caddy`로 읽어야 합니다.

이 VM에서는 `setup_oracle.sh`를 실행하지 않습니다. Docker는 이미 있으므로 `docker-compose-v2`와 `docker-buildx`만 설치합니다.

## 문제 확인

```bash
cd ~/sleep_detector/deploy
docker compose ps
docker compose logs -f api
```
