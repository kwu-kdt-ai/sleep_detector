# 🤝 상용차 운전자 졸음 감지 서비스 팀 협업을 위한 기여 가이드

> **`sleep_detector` 팀 프로젝트(5명)의 브랜치 · 커밋 · 병합 · 배포 · 보안 규칙 · 작업 전에 한 번 읽기**

* **배포 브랜치**: `main` — 병합되면 Railway 자동 빌드 · 배포
* **담당 브랜치**: `a-face` · `b-llm` · `c-app` · `d-admin`
* **관련 문서**: [README](README.md) · [서버 README](sleep_detector_api/README.md) · [앱 README](sleep_detector_app/README.md) · [노트북 README](notebooks/README.md)

---
# 브랜치 전략

## 1️⃣ 브랜치 구조

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'lineColor': '#94a3b8'
  },
  'flowchart': { 'wrappingWidth': 500 }
}}%%
flowchart LR
    A["<b>a-face</b><br/><small>김세호</small>"]
    B["<b>b-llm</b><br/><small>장수연</small>"]
    C["<b>c-app</b><br/><small>전지혜</small>"]
    D["<b>d-admin</b><br/><small>권덕윤</small>"]
    M["<b>main</b><br/><small>박은비 병합</small>"]
    RW["<b>Railway</b><br/><small>자동 빌드 · 배포</small>"]
    A & B & C & D --> M --> RW
    classDef mint fill:#e7f4ec,stroke:#529e6c,stroke-width:1.5px,color:#1e293b
    classDef sky fill:#e6f0fa,stroke:#5786b8,stroke-width:1.5px,color:#1e293b
    classDef lavender fill:#efeaf7,stroke:#7f66a8,stroke-width:1.5px,color:#1e293b
    classDef sand fill:#faf3dc,stroke:#d9b85c,stroke-width:1.5px,color:#1e293b
    classDef pink fill:#f9e8ef,stroke:#c4668c,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    class A mint
    class B sky
    class C lavender
    class D sand
    class M pink
    class RW blue
```

| 브랜치 | 담당 | 주석 표기 | 맡은 부분 |
|---|---|---|---|
| `main` | 박은비 (팀장) | 팀장 | 서버 전체 흐름 · 운행 · 퀴즈 API · TTS · STT · 배포 · 병합 |
| `a-face` | 김세호 | A | 앱 ML Kit 판정 · 서버 EAR · CNN 확인 · 졸음 단계 규칙 |
| `b-llm` | 장수연 | B | CNN 학습 · LLM · RAG · 규정 안내 챗봇 · 음성 퀴즈 · 졸음쉼터 지도 |
| `c-app` | 전지혜 | C | 앱 UI/UX · 디자인 시스템 · 화면 · 서버 통신 |
| `d-admin` | 권덕윤 | D | DB API · 관리자 웹 · 메일 인증 · 개인정보 보호 · 모의 서버 |

## 2️⃣ 브랜치 규칙

- 각자 **담당 브랜치**에서 작업 · `main` 병합은 팀장
- `main`에 병합되면 Railway가 자동으로 빌드 · 배포
- 담당 브랜치에 `main`의 최신 내용을 받아 와 맞춘 뒤 이어서 작업 (충돌은 양쪽 내용을 모두 살려 해결)

---
# 작업 흐름

| 순서 | 할 일 |
|---|---|
| 1 | 담당 브랜치로 이동 · `main` 최신 내용 받기 |
| 2 | 작업 · 커밋 (커밋 메시지 규칙 참고) |
| 3 | 담당 브랜치에 push |
| 4 | 팀장이 `main`에 병합 ⇒ Railway 자동 배포 |

```bash
# 1) 담당 브랜치 · main 최신 내용 받기
git checkout b-llm
git pull origin b-llm
git merge origin/main        # 충돌이 나면 양쪽 내용을 살려 해결 후 커밋

# 2) 작업 후 커밋
git add .
git commit -m "무엇을 했는지 한 줄 요약 (12/03 B)"

# 3) 담당 브랜치에 올리기
git push origin b-llm
```

---
# 커밋 메시지 규칙

## 1️⃣ 형식

```
<무엇을 했는지 한국어 한 줄 요약> (<날짜> <담당>)
```

- 담당 = `A` · `B` · `C` · `D` · `팀장`
- 영역을 앞에 붙일 때: `서버:` · `README:` · `notebooks:`

## 2️⃣ 예시 (저장소 기록)

```
정차 뒤 [운행 종료]해도 15분 지나면 휴식 자동 인정 (11/28 팀장)
관리자 웹 조치완료 토스트 문구를 '2초 안팎'으로 고침 (11/26 D)
서버: 예비 경고 연결 — 운행 중 첫 졸음 (detect.py ↔ A sleep_state.try_pre_warn, 11/12 팀장)
README: 시작하기 명령의 깨진 링크 2곳 수정
```

## 3️⃣ 병합 커밋

```
Merge <브랜치>: <병합되는 내용 요약> (<날짜> <담당>)
```

```
Merge c-app: 운행 리포트 · 타임라인 · AI 보고서 화면 · 디자인 시스템 · 계정 찾기 · 내 정보 바꾸기 (11/18 ~ 19 C)
Merge b-llm: README 4개 · docs/images 스크린샷 (12/03~12/05 B)
```

---
# 협업 규칙

| 항목 | 규칙 |
| --- | --- |
| 파일 머리 주석 | 모든 파일 맨 위 = 담당 · 우선순위 (P0 필수 · P1 차별점 · P2 부가) · 하는 일 · 이름 약속 |
| 이름 약속 | 다른 파일이 부르는 함수 이름 · JSON 칸 이름 변경 금지 (서버 schema ⇔ 앱 models ⇔ 모의 서버) |
| 담당 표기 | 주석의 A = 김세호 · B = 장수연 · C = 전지혜 · D = 권덕윤 · 팀장 = 박은비 |
| 패키지 버전 | 서버 `requirements.txt` = 실제 설치 · 실행 버전 `==` 고정 · 새 패키지는 팀장과 정한 뒤 추가 |
| 모의 서버 | `mock_server.py` = 진짜 서버와 같은 주소 · 응답 모양 ⇒ 앱은 주소만 바꿔 전환 |
| 실험 | 합격선 · 판정 규칙을 결과 보기 전 커밋 ⇒ 결과 보고 기준 변경 X |
| 기록 | 일정 · 회의 · 결정 = Notion · 실험 숫자 = W&B (사진 X) · 소통 = Slack |

---
# 하면 안 되는 것

| 금지 | 내용 |
|---|---|
| 비밀 파일 커밋 | `.env` · `kaggle.json` · `google-services.json` · `GoogleService-Info.plist` (`.gitignore`에 등록) |
| 데이터 · 사진 커밋 | `data/` · `datasets/` · `*.zip` (개인정보 · 용량) |
| 학습 데이터 공유 | MRL Eye Dataset · AI-Hub 데이터 · 자른 눈 · 팀 얼굴 사진 · 사진별 결과 CSV = 저장소 · 단톡 · 공유 드라이브 업로드 금지 (AI-Hub 데이터 재배포 금지 · 본인 드라이브만) |
| 모델 파일 커밋 | `.pt` = 드라이브 보관 (서버 사용 모델 `eye_cnn_548.pt`만 저장소 포함) |
| 노트북 출력 | Colab에서 모든 출력 지우기 후 업로드 |
| API 키 노출 | Kaggle · AI-Hub · W&B 키 = Colab 보안 비밀 · `notebooks/.env` · 노트북 · 출력에 기록 금지 |
