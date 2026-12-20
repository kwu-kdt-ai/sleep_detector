#!/usr/bin/env bash
# 웹 시연판 빌드 → build/web   (sleep_detector_app 폴더에서: bash tool/build_web_demo.sh [올릴 경로])
#   윈도우에서 "symlink support" 오류가 나면 개발자 모드를 켜거나 GitHub Actions 의 [웹 시연판 빌드] 결과를 쓴다.
set -euo pipefail
cd "$(dirname "$0")/.."
base="${1:-/sleep_detector/app/}"
export MSYS2_ARG_CONV_EXCL="--base-href="   # Git Bash 가 /경로/ 를 C:/... 로 바꾸지 않게
"${FLUTTER:-flutter}" build web --release --no-wasm-dry-run --no-web-resources-cdn \
  -t lib/demo/demo_main.dart "--base-href=$base" --dart-define=KAKAO_JS_KEY=demo

cd build/web
# 쓰지 않는 렌더러 · 디버그 기호 빼기
rm -rf canvaskit/experimental_webparagraph canvaskit/skwasm* canvaskit/wimp*
find canvaskit -name '*.symbols' -delete
# 앱이 쓰지 않는 Pretendard 를 빼고, 글꼴을 정하지 않은 글자(웹 기본 Roboto)도 앱 글꼴로 그린다 (처음에 □ 로 깨져 보이지 않게)
python=python3
"$python" -c '' 2>/dev/null || python=python   # 윈도우의 python3 은 스토어 안내 파일일 수 있다
"$python" - <<'PY'
import json, pathlib
path = pathlib.Path('assets/FontManifest.json')
fonts = [f for f in json.loads(path.read_text(encoding='utf-8')) if f['family'] != 'Pretendard']
spoqa = next(f for f in fonts if f['family'] == 'SpoqaHanSansNeo')
fonts.append({'family': 'Roboto', 'fonts': spoqa['fonts']})
path.write_text(json.dumps(fonts), encoding='utf-8')
for f in pathlib.Path('assets/assets/fonts').glob('Pretendard-*'):
    f.unlink()
PY
du -sh .
