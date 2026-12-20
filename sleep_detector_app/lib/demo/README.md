# 웹 시연판

시연 폰이 없을 때 브라우저에서 앱 화면과 단계별 경고 흐름을 보여 주는 용도입니다. **실제 졸음을 감지하지 않습니다.**

앱 화면과 판정 규칙(`screens/`, `services/eye_monitor.dart`)은 실제 앱 코드를 그대로 쓰고, 휴대폰 기능과 서버만 바꿔 끼웁니다.

| 실제 앱 | 웹 시연판 |
| --- | --- |
| 카메라 · ML Kit | 그림으로 된 가상 기사. 조작판의 [눈 감기] · [고개 숙이기]로 움직임 |
| 서버 · CNN · AI 보고서 | `demo_server.dart`의 정해진 답 (10분 안 1 · 2 · 3번째 졸음 = 1 · 2 · 3단계) |
| 마이크 | [문장 말하기]를 누르면 문장을 맞게 말한 것으로 처리 |
| 카카오맵 | 쉼터 방향과 거리 비율만 맞춘 약도 |
| 구글 로그인 · 회원가입 | 쓸 수 없음. 가상 기사로 로그인한 상태에서 시작 |
| 휴식 15분 | 10초 |

서버 주소, Firebase 설정, 카카오 키가 필요 없고 실제 서버에 요청하지 않으므로 배포 서버가 꺼진 뒤에도 동작합니다.

## 빌드

```bash
cd sleep_detector_app
bash tool/build_web_demo.sh            # 결과: build/web (주소 /sleep_detector/app/ 용)
bash tool/build_web_demo.sh /다른/경로/  # 올릴 주소가 다를 때
```

PR을 올리면 GitHub Actions의 **웹 시연판 빌드**가 같은 결과를 만들어 줍니다 (Artifacts → `sleep-guard-web-demo`).

## 파일

- `demo_main.dart` 시작점
- `demo_shell.dart` 휴대폰 틀과 조작판
- `demo_driver.dart` 가상 기사의 상태와 그림
- `demo_device.dart` 카메라 · 얼굴 분석 · 위치 · 마이크 · 음성 · 지도 대체
- `demo_server.dart` 서버 대체
