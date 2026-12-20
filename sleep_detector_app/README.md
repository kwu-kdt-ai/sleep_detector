# 🚚 AI 기반 상용차 운전자 졸음 감지 및 능동형 안전 대응 모바일 앱

> **운전 중 거치대에 두고 쓰는 안드로이드 앱 · 전면 카메라 눈 상태 실시간 판정 ⇒ 졸음 의심 시 서버 확인 ⇒ 단계별 경고 · 음성 퀴즈 · 졸음쉼터 안내**

* **관련 문서**: [전체 README](../README.md) · [서버 README](../sleep_detector_api/README.md) · [노트북 README](../notebooks/README.md)

---
# 화면 미리보기

> **홈 · 운행 준비**

![홈](../docs/images/app_home.png)

> **단계별 경고**

![단계별 경고](../docs/images/app_stage.png)

> **휴식 · 리포트**

![휴식 · 리포트](../docs/images/app_rest.png)

> **기록 · 쉼터 · 도우미**

![기록 · 쉼터 · 도우미](../docs/images/app_etc.png)

---
# 실행 환경

| 항목 | 내용 |
| --- | --- |
| Dart SDK | ^3.12.2 |
| Android minSdk | 24 |
| 카메라 | `camera_android` Camera2 방식 |
| 시연 기기 | 안드로이드 실기기 (Android 12 · API 31) |
| 에뮬레이터 | Pixel_7_API_34 |
| IDE | Android Studio |

> ML Kit 얼굴 감지 · 음성 인식 (STT)은 에뮬레이터에서 부정확 ⇒ **실기기 시험 필수**<br/>
> 팀원 모두 아이폰 사용 ⇒ 개발은 Windows + 안드로이드 에뮬레이터 · 시연은 안드로이드 폰 1대 (Flutter라 Mac · Xcode로 아이폰 빌드 가능)

## 1️⃣ 실행 준비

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
    A["<b>① Firebase 설정 파일</b><br/><small>google-services.json<br/>⇒ android/app/</small>"]
    B["<b>② SHA-1 등록</b><br/><small>Gradle signingReport<br/>⇒ Firebase 콘솔</small>"]
    C["<b>③ 패키지 설치</b><br/><small>flutter pub get</small>"]
    D["<b>④ 서버 주소</b><br/><small>--dart-define<br/>API_BASE_URL</small>"]
    E["<b>⑤ 실행</b><br/><small>flutter run</small>"]
    A --> B --> C --> D --> E
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    class A,B,C,D,E gray
```

| 단계 | 내용 |
| --- | --- |
| Firebase 설정 파일 | `android/app/google-services.json` = GitHub 미포함 ⇒ 팀 드라이브 · Firebase 프로젝트 `sleep-detector` |
| 패키지 이름 | `com.example.sleep_detector_app` (Firebase 등록 이름과 동일해야 함) |
| SHA-1 등록 | Android Studio Gradle 탭 ⇒ `app` ⇒ `Tasks` ⇒ `android` ⇒ `signingReport` ⇒ SHA1 값 Firebase 등록 (구글 로그인용) |

## 2️⃣ 설치 및 실행

```bash
cd sleep_detector_app
flutter pub get
flutter run                                                  # 에뮬레이터 (서버 10.0.2.2:8000)
flutter run --dart-define=API_BASE_URL=http://<PC IP>:8000   # 실기기
flutter build apk --release --dart-define=API_BASE_URL=<배포 주소>
dart run flutter_launcher_icons                              # 앱 아이콘 다시 만들기
```

| 실행 환경 | 서버 주소 (`lib/config.dart`의 `baseUrl`) |
| --- | --- |
| 에뮬레이터 (기본값) | `http://10.0.2.2:8000` |
| 실기기 + 같은 와이파이 PC 서버 | `http://(PC의 IP):8000` |
| 배포 서버 (Oracle) | `https://sleep-detector.168-110-15-196.sslip.io` |

## 3️⃣ 앱 권한

| 권한 | 용도 | 안내 시점 |
| -- | --- | --- |
| 카메라 | 눈 상태 감지 · 눈 기준 측정 | 처음 [운행 시작] (한 번) |
| 마이크 | 운전 중 음성 퀴즈 답 듣기 | 처음 [운행 시작] (한 번) |
| 위치 | 경고 위치 기록 · 가까운 졸음쉼터 | 처음 [운행 시작] (한 번) |
| 사진 · 저장소 | 프로필 사진 · 사진 1장 테스트 | 사용 시 |
| 화면 켜 두기 | 운행 중 화면 꺼짐 방지 (wakelock) | 항상 |

> 개인정보 동의 = 회원가입 시 (얼굴 사진 · 위치 · 30일 보관 · AI에는 판정 숫자만) · MY 탭 「개인정보 처리방침」에서 다시 보기

---
# 화면 구성

## 1️⃣ 화면 흐름

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'lineColor': '#94a3b8',
    'edgeLabelBackground': '#ffffff'
  },
  'flowchart': { 'wrappingWidth': 500 }
}}%%
flowchart LR
    SP["<b>시작</b><br/><small>splash · 자동 로그인</small>"] --> LG["<b>로그인 · 회원가입</b><br/><small>login · signup</small>"]
    LG --> HM["<b>홈</b><br/><small>main · home</small>"]
    HM --> CB["<b>눈 기준 측정</b><br/><small>calibration 5초<br/>운행마다</small>"]
    CB --> DR["<b>운행</b><br/><small>drive · 카메라 감지<br/>1 · 2단계 카드</small>"]
    DR -->|2단계| QZ["<b>음성 퀴즈</b><br/><small>quiz · 따라 말하기</small>"]
    QZ -->|통과| DR
    DR -->|3단계| WN["<b>긴급 경고</b><br/><small>warning · 잠금</small>"]
    DR -->|쉼터 안내| MP["<b>졸음쉼터 지도</b><br/><small>map</small>"]
    WN -->|쉼터 안내| MP
    DR -->|정차했어요| RS["<b>휴식</b><br/><small>rest 15분</small>"]
    WN -->|정차했어요| RS
    RS -->|운행 재개| DR
    DR -->|운행 종료| RP["<b>운행 리포트</b><br/><small>drive_report</small>"]
    RP --> HM
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef orange fill:#faece0,stroke:#d98a4e,stroke-width:1.5px,color:#1e293b
    classDef red fill:#f9e6e6,stroke:#c95b5b,stroke-width:1.5px,color:#1e293b
    class SP,LG,HM,CB,DR,MP,RS,RP gray
    class QZ orange
    class WN red
```

- 하단 탭: **홈 · 운행 기록 · 가까운 졸음쉼터 · 규정 도우미 · MY**

## 2️⃣ 디자인

| 항목 | 내용 |
| --- | --- |
| 분위기 | 신한 슈퍼SOL 느낌 · 바탕 `#F0F4FB` 그라데이션 · 남색 탭바 |
| 글꼴 | 스포카 한 산스 Neo (예전 Pretendard) |
| 규격 | 버튼 높이 56 · 둥글기 16 · 누르면 살짝 작아지는 버튼 · 아이폰식 확인 창 |
| 캐릭터 | 단계별 표정의 동그란 해 캐릭터 (`widgets/buddy.dart`) · 3단계 캐릭터 콩콩 |
| 앱 아이콘 | 단계 표정 4개 · 스플래시 = 단계 얼굴 파도타기 + 스피너 |
| 문장 | 문장 끝 마침표 없음 · 한글 단어 중간 줄바꿈 방지 |

### 디자인 토큰 (`design_tokens.dart` · `theme.dart`)

| 구분 | 값 |
| --- | --- |
| 참고 | Apple Human Interface Guidelines (글자 단계 · 4의 배수 간격) + Headspace (따뜻한 회색 · 납작 그림자) + 앱 고유 남색 · 단계 색 |
| 바탕 | `#F0F4FB` 연파랑 (아래로 살짝 진해지는 그라데이션) · 카드 흰색 · 구분선 `#E1E6EF` |
| 글자 | 제목 · 본문 `#1C2033` (블랙 네이비) · 설명 `#63605D` · 힌트 `#8E8A84` |
| 브랜드 | 남색 `#1F2A5C` · 진한 남색 `#151D42` · AI 카드 보라 `#6A4CC2` |
| 단계 색 | 0 정상 `#2E9E5B` · 1 주의 `#F2B01E` · 2 휴식 권고 `#F28C28` · 3 긴급 `#D93025` (관리자 웹과 동일) |
| 글자 크기 | Large Title 34 · Title 28 / 22 / 20 · Headline · Body 17 · Callout 16 · Subheadline 15 · Footnote 13 · Caption 12 |
| 간격 | 4 · 8 · 12 · 16 · 20 · 24 · 32 |
| 둥글기 | 작은 칸 8 · 입력칸 12 · 카드 · 시트 16 · 홈 큰 카드 28 · 알약 999 |
| 크기 | 큰 버튼 높이 56 · 목록 한 줄 50 (장갑 · 운전 중 고려) · 탭 아이콘 25 |
| 그림자 | 버튼 = 아래로 2px 납작 · 카드 = 아래 8px 부드럽게 |
| 움직임 | 150 · 300 · 400ms · 캐릭터 숨쉬기 2.4초 (긴급 0.9초) |

### 화면 목록 (`lib/screens/`)

**시작 · 인증**

| 화면 | 파일 | 내용 |
| --- | --- | --- |
| 시작 | `splash_screen.dart` | 단계 얼굴 파도타기 · 자동 로그인 |
| 로그인 | `login_screen.dart` | 이메일 · 구글 로그인 (구글 첫 로그인 기사 = 사번 · 전화번호 · 차량번호 입력) |
| 회원가입 | `signup_screen.dart` | 사번 확인 ⇒ 정보 입력 ⇒ 전화번호 인증 (시연용) ⇒ 개인정보 동의 |
| 계정 찾기 | `find_account_screens.dart` | 이메일 찾기 (전화 인증) · 비밀번호 찾기 (이메일 인증) |

**메인 탭**

| 화면 | 파일 | 내용 |
| --- | --- | --- |
| 하단 탭 · MY | `main_screen.dart` | 떠 있는 탭바 · MY 탭 (이번 달 운행 분석 · 내 정보 · 가이드 · 개인정보 처리방침 · 로그아웃) |
| 홈 | `home_screen.dart` | 단계별 첫 카드 · 캐릭터 말풍선 · 장치 상태 · 오늘 / 총 운행 시간 · 휴식 표 · 운행 단위 리포트 · [운행 시작] / [이어서 운행] |
| 운행 기록 | `history_screen.dart` | 월 선택 (바퀴 날짜 창) · 달력 점 (오늘 · 누른 날) · 날짜별 경고 |
| 가까운 졸음쉼터 | `map_screen.dart` | 카카오맵 · 도로 시간순 '12분 · 9.3km' · 목록 접기 · 길찾기 연결 |
| 규정 도우미 | `chat_screen.dart` | RAG 챗봇 · 빠른 질문 · 근거 규정 카드 |

**운행**

| 화면 | 파일 | 내용 |
| --- | --- | --- |
| 눈 기준 측정 | `calibration_screen.dart` | 운행마다 5초 평소 눈 뜸 확률 · 사진 5장 서버 전송 (찍는 즉시 전송 · 서버 응답 기다리지 않음) |
| 운행 | `drive_screen.dart` | 큰 카메라 · 실시간 판정 · 30초 ping · 1 · 2단계 카드 · 감지 안 되면 빨간 눈 |
| 긴급 경고 | `warning_screen.dart` | 3단계 잠금 화면 · 10초 반복 · [깨어 있어요] ⇒ [쉼터 안내] · [정차했어요] |
| 음성 퀴즈 | `quiz_screen.dart` | 문장 큰 글자 · '듣는 중' · '들은 문장' 표시 · 채점 결과 |
| 휴식 | `rest_screen.dart` | [정차했어요] ⇒ 15분 타이머 ⇒ [운행 재개] · 휴게 규정 |
| 운행 리포트 | `drive_report_screen.dart` | 운행 시간 · 경고 요약 · 운행 타임라인 · AI 운행 정리 |

**기록 · 기타**

| 화면 | 파일 | 내용 |
| --- | --- | --- |
| 경고 상세 | `event_detail_screen.dart` | 단계 · 사진 · 실제 주소 · AI 보고서 · 법령 원문 · 운행 번호 |
| 규정 보기 | `regulation_screen.dart` | 근거 규정 카드 |
| 알림 | `notice_screen.dart` | 관리자 조치완료 알림 · 남색 점 |
| 내 정보 | `profile_screen.dart` · `account_edit_screens.dart` | 애플 설정 스타일 · 이름 · 전화 · 차량 · 비밀번호 · 이메일 변경 · 눈 기준 재측정 |
| 사용 가이드 · 개인정보 | `guide_screen.dart` · `privacy_screen.dart` | 앱 사용법 · 가입 동의문과 같은 처리방침 |
| 사진 1장 테스트 | `upload_screen.dart` | 카메라 없이 사진으로 판정 시험 (시연 대비) |

---
# 운행 중 단계별 화면

| 단계 | 화면 | 소리 · 음성 | 버튼 |
| --- | --- | --- | --- |
| 🟡 1단계 주의 | 운행 화면 카드 | 경고음 + "OO님, 졸음이 감지됐어요. 정신 차려 주세요." | — |
| 🟠 2단계 휴식 권고 | 운행 화면 유지 (경고 화면 X) + 음성 퀴즈 | 경고음 + "OO님, 쉼터에서 쉬어 가세요." ⇒ 퀴즈 | 퀴즈 뒤 [쉼터 안내] · [정차했어요] |
| 🔴 3단계 긴급 | 잠금 경고 화면 (`<` 표시 · 잠금 유지) | 10초마다 알람 + "OO님, 지금 바로 정차하세요." | [깨어 있어요] (10초) ⇒ 반복 멈춤 ⇒ [쉼터 안내] · [정차했어요] |

## 단계 전환 세부 규칙

- 2단계 퀴즈 중에도 판정 계속 ⇒ 졸음 확정이면 퀴즈를 닫고 바로 3단계
- 퀴즈 2번 실패 ⇒ 운행 화면 단계도 바로 3단계
- 쉼터 화면을 보는 동안: 2단계 = 감지 쉼 · 3단계 = 감지 계속
- 관리자 [조치완료] ⇒ 앱이 2초 안팎에 반영 (3단계 동안 2초마다 확인)
- 2단계를 [이어서 운행]으로 다시 열면 경고음 · 음성 없이 화면만 (3단계는 다시 울림)
- 쉬는 중 [새로운 운행 시작] ⇒ 눈 기준 측정 ⇒ 남은 휴식 화면부터 ⇒ [운행 재개] ⇒ 0단계 새 운행 (15분이 지났어도 휴식 완료 화면부터 · [이어서 운행]은 휴식 뒤 1단계)
- 정차 뒤 [운행 종료]해도 서버 시각 15분이 지나면 휴식 자동 인정 (정차 없이 종료한 2단계는 그대로)

**단계별 문구 (`stage_texts.dart`)**

| 단계 | 화면 큰 글씨 · 음성 |
| --- | --- |
| 0단계 | 안전 운전 중이에요 |
| 1단계 | 졸음이 감지됐어요 / 정신 차려 주세요 |
| 2단계 | 쉼터에서 쉬어 가세요 |
| 3단계 | 관리자에게 알렸어요 / 지금 바로 정차하세요 (10초 반복 음성) |
| 고개 숙임 취소 | 고개를 들고 앞을 봐 주세요 (단계 변화 없음) |

- 말투: 경고 (큰 글씨 · 음성) = 짧고 단호하게 · 그 밖의 안내 = -어요
- 음성 = 큰 글씨와 같은 문장 (줄바꿈만 제거) ⇒ 기사가 어디서 보든 같은 말

---
# 눈 판정 (`services/eye_monitor.dart`)

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'lineColor': '#94a3b8',
    'edgeLabelBackground': '#ffffff'
  },
  'flowchart': { 'wrappingWidth': 500 }
}}%%
flowchart LR
    F["<b>카메라 프레임</b>"] --> M["<b>ML Kit</b><br/><small>눈 뜸 · 웃음 확률<br/>고개 각도</small>"]
    M --> J{"<b>프레임 판정</b>"}
    J -->|웃음 0.8 이상| O["<b>뜸으로 처리</b>"]
    J -->|확률 없음| U["<b>모름</b><br/><small>3초 ⇒ 카메라 확인 안내</small>"]
    J -->|0.4 미만| C["<b>감김</b>"]
    C --> MS["<b>순간 졸음 의심</b><br/><small>1.5초 연속</small>"]
    C --> PC["<b>졸음 잦음 의심</b><br/><small>30초 중 15% 이상</small>"]
    M --> HD["<b>고개 숙임 의심</b><br/><small>평소보다 6° · 3초</small>"]
    MS --> SV["<b>서버 /detect</b><br/><small>사진 1장</small>"]
    PC --> SV
    HD --> SV
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    class F,M,J,O,U,C,MS,PC,HD gray
    class SV blue
```

| 감지 | 조건 | 경고 이유 이름 |
| --- | --- | --- |
| 순간 졸음 | 두 눈 평균 뜸 확률 0.4 미만이 1.5초 이상 | `microsleep` |
| 졸음 잦음 (PERCLOS) | 최근 30초 중 눈 감은 비율 15% 이상 | `perclos` |
| 고개 숙임 | 평소보다 6° 이상 숙인 채 3초 이상 (얼굴 놓치면 사진 없이 전송) | 순간 졸음과 같이 처리 |
| 얼굴 없음 · 모름 | 3초 이상 판정 불가 | 카메라 위치 확인 안내 |

- 판정은 **시간 기준** (1.5초 · 30초) ⇒ 폰마다 fps가 달라도 같은 기준
- 평소: 30초마다 `POST /drive/ping` (사진 없음) · 졸음 의심: `POST /detect` (사진 1장 + 이유 · 수치 · 위치)

## 1️⃣ 오경보 줄이는 장치

| 장치 | 이유 | 효과 |
| --- | --- | --- |
| 웃음 확률 0.8 이상 감김 제외 | 웃으면 눈이 가늘어짐 | 웃는 얼굴 오판 24/96 ⇒ **0/96** |
| 고개 숙임 별도 규칙 | 숙인 뜬 눈을 ML Kit가 10/10 감음으로 오판 | 눈 감고 고개 떨구기 6/6 감지 |
| 작은 얼굴 무시 (`minFaceSize` 0.15) | 조수석 · 뒷좌석 얼굴 | 다른 사람 얼굴 판정 제외 |
| 운행마다 5초 개인 기준 | 사람마다 눈 크기 · 실눈 정도 차이 | 개인별 기준 (0.2 \~ 0.4 범위 제한) |
| 경고 뒤 10초 유예 | 눈을 뜬 직후 같은 경고 반복 | 경고 남발 방지 |
| 짧은 뜸 무시 (`openBlipSec` 0.3초) | 감은 채 잠깐 떴다 다시 감음 | 연속 감김 끊김 방지 |
| 감긴 프레임 보관 후 전송 | 의심 확정 뒤 찍으면 이미 눈을 떴을 수 있음 | 서버 확인 정확도 유지 |
| PERCLOS 재경고 30초 제한 | 같은 30초 구간으로 연속 의심 | 단시간 경고 반복 방지 |

### 시연 폰 검증 · 경고 뒤에도 깨지 않을 때

| 상황 | 결과 |
| --- | --- |
| 눈 감고 고개 떨구기 | 6/6 감지 |
| 손으로 4초 가림 · 눈 뜬 채 숙였다 들기 | 오경보 0회 |
| 내비 약 5초 주시 | 경고 0회 |
| 평상 운전 2명 × 10분 | 반쯤 감은 눈 오경보 0회 |
| 고개 숙임 지속 | 10.07초에 확정 |
| 얼굴 화면 이탈 | 6.01초에 확정 |

| 상황 | 처리 |
| --- | --- |
| 눈 뜸 · 눈 비비기 | 10초 동안 재경고 X ⇒ 단계 유지 |
| 눈 계속 감음 · 얼굴 화면 밖 | 6초 대기 ⇒ 사진 없이 재전송 ⇒ 한 단계 위 |
| 고개 계속 숙임 | 10초 대기 · [고개를 들어 주세요] ⇒ 재전송 ⇒ 한 단계 위 |
| 끝까지 깨지 않음 | 1단계 ⇒ 2단계 (음성 퀴즈) ⇒ 3단계 확정 |

## 2️⃣ ML Kit 확률을 쓰는 이유

| 방법 | 완전히 감음 | 반쯤 포함 |
| --- | --- | --- |
| 폰 EAR (윤곽 점) | 71.1% | 64.9% |
| **ML Kit 확률** | **100%** | **88.8%** |

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#d5def2, #5b76b8', 'width': 420 }
  }
}}%%
xychart-beta
    title "완전히 감은 눈 균형 정확도"
    x-axis ["폰 EAR", "ML Kit 확률"]
    y-axis "균형 정확도 (%)" 50 --> 100
    bar [71.1, 0]
    bar [0, 100]
```

- 폰 화면 속 눈 폭 약 17px ⇒ 폰 EAR은 완전히 감은 눈도 57.9% 놓침
- 반쯤 감은 눈 = 서버 EAR · CNN으로 보완

### 주요 설정값 (`lib/config.dart`)

| 설정 | 값 | 설명 |
| --- | --- | --- |
| `eyeClosedProb` | 0.4 | 눈 뜸 확률이 이보다 작으면 감김 |
| `smileOpenProb` | 0.8 | 웃음 확률 이상이면 감김 제외 |
| `closedSec` · `openBlipSec` | 1.5초 · 0.3초 | 순간 졸음 의심 시간 · 무시하는 짧은 뜸 |
| `microsleepPhotos` | 1장 | 순간 졸음 사진 수 (11/23 3장 ⇒ 1장) |
| `perclosWindowSec` · `perclosThreshold` | 30초 · 0.15 | PERCLOS 구간 · 기준 |
| `headDownDeg` · `headDownSec` · `headResendSec` · `headResendFaceSec` | 6° · 3초 · 6초 · 10초 | 고개 숙임 기준 · 서버 취소 뒤 재전송 (얼굴 없음 6초 · 얼굴 있는 숙임 10초) |
| `halfCheckOn` · `halfCheckSec` | true · 10초 | 반쯤 감은 눈 서버 확인 · 간격 |
| `unknownSec` · `minFaceSize` | 3초 · 0.15 | 얼굴 없음 안내 · 최소 얼굴 크기 |
| `calibSec` · `calibRatio` · `calibMin` · `calibMax` · `calibMinFaces` | 5초 · 0.5 · 0.2 · 0.4 · 3장 | 개인 기준 = 평소 눈 뜸 확률 중간값 × 0.5 (0.2 \~ 0.4) · 확률 나온 사진 3장 미만이면 측정 실패 |
| `graceAfterWarningSec` | 10초 | 경고 뒤 재의심 유예 |
| `pingSec` | 30초 | 서버 상태 전송 (서버 `PING_SEC`과 동일) |
| `headBaseSec` · `headUpResetSec` | 60초 · 0.5초 | 평소 고개 각도 기준 구간 · 이만큼 계속 들어야 숙임 시간 초기화 |
| `useContourEar` · `earClosed` · `minEyeWidthPx` | false · 0.2 · 20px | 폰 EAR (ML Kit 윤곽) 미사용 (KPI 1️⃣ 균형 71.1%) · 켜면 쓸 기준 · 최소 눈 폭 |
| `baseUrl` | `http://10.0.2.2:8000` | 서버 주소 (`--dart-define=API_BASE_URL`로 변경) |

### 눈 판정 세부 동작

| 동작 | 내용 |
| --- | --- |
| ML Kit 설정 | 분류 (눈 뜸 · 웃음 확률) 켬 · 빠른 모드 · 최소 얼굴 0.15 · 윤곽 · 랜드마크 · 추적 끔 |
| 프레임 처리 | 분석 중이면 새 프레임 버림 · 두 눈 평균 눈 뜸 확률 ⇒ 감김 / 뜸 / 모름 |
| 미세수면 | 연속 감김 1.5초 · 다시 떠야 다음 졸음 셈 |
| PERCLOS | 최근 30초 15% 이상 · 모름 제외 계산 · 내려갔다 다시 넘어야 셈 · 직전 의심 뒤 30초 안 X |
| 고개 숙임 | 평소 각도 = 최근 60초 눈 뜬 · 숙이지 않은 프레임 중간값 · 6° 이상 3초 · 화면 밖으로 떨궈도 숙임으로 계속 셈 · 계기판 보기 1.0 \~ 2.3초 vs 졸아서 숙이기 3.8 \~ 7.4초 (10/29 시험) |
| 웃음 제외 | 웃음 0.8 이상 = 뜸 (감김 · 숙임 · 평소 각도 계산 제외) |
| 사진 | 감긴 프레임 미리 보관 ⇒ 의심 확정 시 그 프레임 전송 (순간 졸음 1장 · 11/23 3장 ⇒ 1장) |
| 경고 뒤 유예 | 경고 뒤 눈을 한 번이라도 뜨면 10초 재의심 X · 계속 감고 있으면 유예 없음 |
| 재전송 | 서버 취소 뒤 계속 감음 · 숙임 ⇒ 사진 없이 다시 전송 (`eye_resend`) ⇒ 서버가 앱 판단대로 확정 |
| 반쯤 감은 눈 | 눈 뜬 상태면 10초마다 사진 1장 ⇒ 서버 EAR (출발 전 뜬 눈 × 0.85 미만 · 4번 중 3번) |
| 모름 | 3초 이어지면 카메라 확인 신호 |

---
# 서버 통신

| 상황 | 요청 | 내용 |
| --- | --- | --- |
| 평소 | `POST /drive/ping` | 30초마다 · 사진 없음 · 단계 · 연속 운전 시간 · 휴게 알림 · 토큰 갱신 |
| 졸음 의심 | `POST /detect` | 감긴 순간 사진 1장 + 이유 · 수치 · 위치 |
| 반쯤 감은 눈 확인 | `POST /detect` | 눈 뜬 동안 10초마다 사진 1장 |
| 연결 끊김 | — | [다시 시도] 창 + 음성 안내 · [이어서 운행]으로 경고 · 휴식 복원 |

- 성능: 경고 지연 평균 **0.21초** (KPI 2️⃣) · 서버 전송량 **90% 감소** (KPI 6️⃣) ⇒ [전체 README](../README.md)

---
# 음성 (TTS · STT)

| 상황 | 음성 |
| --- | --- |
| 1단계 | 경고음 + "OO님, 졸음이 감지됐어요. 정신 차려 주세요." (1번) |
| 2단계 | 경고음 + "OO님, 쉼터에서 쉬어 가세요." (1번) ⇒ 음성 퀴즈 |
| 3단계 | 10초마다 알람 + "OO님, 지금 바로 정차하세요." ([깨어 있어요] 누르면 멈춤) |
| 음성 퀴즈 | "크게 말하세요" + 문장 읽기 ⇒ 띠링 ⇒ 10초 듣기 ⇒ "다시 한번 말씀해 주세요" (기회 2번) |
| 휴게 알림 · 쉼터 | 연속 운전 시간 안내 · 카카오맵 안내 음성 |

- TTS 끝난 뒤에만 마이크 켜기 ⇒ 자기 목소리 인식 방지
- 새 경고 시 이전 음성 끊기 · 단계가 오를 때만 다시 말하기
- 화면 큰 글자 · '들은 문장' = 소리를 놓쳤을 때 보조 (터치 불필요)

## 음성 듣는 방식 (`voice_service.dart`)

| 항목 | 규칙 |
| --- | --- |
| TTS | `flutter_tts` · ko-KR · 말이 끝날 때까지 대기 · 새 음성 시 이전 음성 끊기 (겹침 방지) |
| 마이크 켜기 | TTS 끝나고 1초 뒤 (자기 목소리 인식 · 첫 듣기 실패 방지) |
| STT | `speech_to_text` · ko_KR · 최대 10초 · 중간 결과 화면 표시 · 반환은 최종 결과 (무응답 '') |
| 자동 재시작 | 안드로이드 인식기가 약 3초 무음 · 1초 쉼에 끊김 ⇒ 10초 안이면 다시 켜서 계속 듣기 (두 번째부터 '다시 한번 말씀해 주세요') |
| 따라 말하기 종료 | 문장과 0.7 이상 비슷해지면 그 자리에서 종료 · 두 번째 띠링부터 10초 새로 |
| 최종 결과 대기 | 멈춘 뒤 최대 1.5초 (중간 결과만 남는 문제 방지) |
| 채점 | 서버만 (앱 유사도 계산은 '그만 들을 때' 판단용) |
| 기록 | 녹음 · 음성 파일 저장 X · 인식 글자만 |

---
# 코드 구성

> 각 파일 맨 위 주석 = 담당 · 우선순위 · 하는 일 · 이름 약속 (다른 파일이 부르는 함수 이름 · JSON 칸 이름은 변경 금지)

## 1️⃣ 서비스 (`lib/services/`)

| 파일 (`lib/services/`) | 담당 | 주요 함수 · 내용 |
| --- | --- | --- |
| `eye_monitor.dart` | 김세호 | `processFrame` · `onSuspect` 콜백 · `lastSuspectJpgs` · 개인 기준 측정 (`calibrateFromProbs`) · 사진 1장 분석 |
| `api_service.dart` | 전지혜 | `sendDetect` · `sendPing` · `fetchDriveState` · `startDrive` · `endDrive` · `sendCalibration` · `startRest` · `resumeDrive` · `submitAnswer` · `fetchMyEvents` · `sendChat` (모든 요청 JWT 첨부) |
| `auth_service.dart` | 권덕윤 | 가입 · 로그인 · 구글 로그인 · 내 정보 · 프로필 사진 · 토큰 저장 (`flutter_secure_storage`) · `authHeaders()` · 실패 = `AuthException` (화면에 그대로 표시 가능한 문구) |
| `voice_service.dart` | 박은비 | `speak` · `alarm` (진동 3번 + `alarm.wav`) · `listen` · `lastAnswerSec` · `stop` |
| `rest_area_service.dart` | 장수연 | `nearestRestAreas` (직선) · `nearestRestAreasByRoad` (직선 8곳 ⇒ 서버 도로 시간순) · 음성 안내 문장 |
| `drive_log.dart` | 전지혜 | 운행 시작 · 종료 시각 폰 저장 · `groupDrives` (운행 시간 안 경고 묶기 · 기록 없는 예전 경고는 60분 간격으로 추정) |

## 2️⃣ 담당별 화면

| 담당 | 화면 |
| --- | --- |
| 전지혜 | 운행 (`drive`) · 경고 (`warning`) · 로그인 · 스플래시 · 회원가입 (사번 · 전화 인증) · 계정 찾기 · 내 정보 수정 · 알림 · 규정 보기 · 사용 가이드 · 사진 1장 테스트 |
| 권덕윤 | 홈 · 하단 탭 · 운행 기록 · 내 정보 · 눈 기준 측정 · 휴식 · 음성 퀴즈 화면 |
| 장수연 | 가까운 졸음쉼터 지도 · 규정 도우미 채팅 |
| 박은비 | 운행 리포트 · 경고 상세 · 단계 공통 틀 (`stage_layout`) · 연락처 입력 창 |

### 모델 · 유틸 · 공통 파일 · 패키지

| 파일 | 내용 |
| --- | --- |
| `models/sleep_response.dart` | `/detect` 응답 (`isSleep` · `stage` · `driverVoice` · `sleepCount10min` · `eventId` 등) · `VoiceQuiz` (`quizId` · `type` · `speak` · `display` · `listenSec` · 정답 없음) · `Regulation` |
| `models/drive_status.dart` | `/drive/ping` 응답 (`stage` · `driveMin` · `restDue` · `restMessage`) · `DriveState` (`/drive/state`) |
| `models/sleep_event.dart` | `/events/my` 한 줄 · 단계 이름 · 경고 이유 이름 · `report` 객체 (문자열이면 JSON 해석) |
| `utils/camera_image_utils.dart` | `toInputImage` (CameraImage ⇒ ML Kit 입력 · Android nv21) · `toJpg` (의심 순간만 jpg 변환) |
| `utils/phone_format.dart` | 전화번호 자동 하이픈 (`010-1234-5678` · `02-1234-5678`) · 서버 `format_phone`과 같은 모양 |
| `stage_texts.dart` | 단계별 문구 한 곳 관리 (화면 파일에 단계 문구 직접 작성 금지) |
| `rest_regulations.dart` | 휴식 화면 [관련 규정 보기] 고정 규정 (`knowledge/` 제45조 · 화물 제21조 · 여객 제44조의6 원문 발췌) |
| `theme.dart` · `design_tokens.dart` | 색 · 글자 · 간격 · 둥글기 토큰 (관리자 웹과 같은 단계 색) |
| `main.dart` | Firebase 초기화 ⇒ `SplashScreen` (저장 토큰 확인 ⇒ 메인 / 로그인) |

| 구분 | 패키지 (`pubspec.yaml`) |
| --- | --- |
| 눈 판정 · 카메라 | `google_mlkit_face_detection` · `camera` · `camera_android` (Camera2) · `image` (프레임 ⇒ jpg) |
| 서버 · 인증 | `http` · `http_parser` · `flutter_secure_storage` (토큰) · `firebase_core` · `firebase_auth` · `google_sign_in` |
| 음성 · 소리 | `flutter_tts` · `speech_to_text` · `audioplayers` (경고음) |
| 위치 · 지도 | `geolocator` · `geocoding` (주소) · `webview_flutter` (카카오맵) · `url_launcher` (길찾기) |
| 기타 | `wakelock_plus` (화면 켜 두기) · `permission_handler` · `image_picker` · `flutter_launcher_icons` (개발용) |

---
# 도구 · 문제 해결

| 시험용 도구 (`lib/tools/`) | 용도 | 담당 브랜치 |
| --- | --- | --- |
| `eye_live_main.dart` | 실시간 눈 판정 확인 | 김세호 · `a-face` |
| `eye_measure_main.dart` | 사진 여러 장 ML Kit 측정 (KPI 1️⃣) | 김세호 · `a-face` |
| `stt_test_main.dart` | 음성 퀴즈 STT 인식률 시험 · 따라 말하기 100문장 모드 (KPI 5️⃣) | 박은비 · `main` |
| `quiz_preview_main.dart` | 음성 퀴즈 화면 미리보기 | 박은비 · `main` |
| `map_preview_main.dart` | 졸음쉼터 지도 미리보기 | 장수연 · `b-llm` |

```bash
flutter run -t lib/tools/eye_live_main.dart
flutter test
```

## 자주 나는 오류

| 오류 | 원인 · 해결 |
| --- | --- |
| 구글 로그인 실패 (`ApiException: 10`) | SHA-1 미등록 ⇒ Firebase 콘솔 등록 |
| `google-services.json` 없음 | `android/app/`에 파일 추가 |
| 실기기 서버 연결 실패 | `10.0.2.2` = 에뮬레이터 전용 ⇒ PC IP 또는 배포 주소로 `API_BASE_URL` 지정 |
| 눈 판정 안 됨 (빨간 눈) | 카메라 권한 · 얼굴이 충분히 크게 나오도록 거치 |
| 음성 퀴즈 인식 실패 | 마이크 권한 · 실기기 사용 · 인식 엔진 · 인터넷 확인 |
| 띠링을 "다시 말하라"로 오해 | 안드로이드가 내는 소리 ⇒ 화면에 "말씀해 주세요" 크게 안내 |

**남은 한계**

- 앱이 화면에 떠 있을 때만 감지 (앱 밖 감지는 시험 후 제외 · 11/26)
- 선글라스 + 감은 눈 감지 약함 (10번 중 2번만 의심)
- 계기판 내려다보기 = 실제로 눈꺼풀이 내려와 경고 가능 ⇒ 거치대를 눈높이에
- 고개는 그대로 두고 눈만 내리까는 졸음 감지 어려움
- 주행 소음 속 STT 인식률 67% (목표 90% 미달 · 조용한 곳 95%)

---
# 폴더 구조

```txt
lib/
├── main.dart              앱 시작점
├── config.dart            판정 기준 · 서버 주소
├── theme.dart · design_tokens.dart   색 · 글꼴 · 버튼 규격
├── stage_texts.dart       단계별 안내 문장 · 경고 이유 이름
├── rest_regulations.dart  휴게 규정 문장
├── screens/               화면 23개 파일
├── services/              eye_monitor · api_service · voice_service · auth_service · rest_area_service · drive_log
├── models/                sleep_response · drive_status · sleep_event
├── utils/                 카메라 영상 ⇒ ML Kit 입력 · 전화번호 형식
├── widgets/               buddy (단계 캐릭터) · month_picker · system_status · stage_layout 등
└── tools/                 시험용 별도 실행 화면
assets/
├── icon/                  앱 아이콘 (단계 표정 4개)
├── sounds/                경고음 alarm.wav
├── fonts/                 스포카 한 산스 Neo · Pretendard
└── rest_areas.json        졸음쉼터 · 휴게소 위치
```

- `services/drive_log.dart` = [운행 시작] \~ [운행 종료]를 폰에 기록 ⇒ 홈 리포트 '운행 1 · 운행 2' 묶음
- `services/rest_area_service.dart` = `assets/rest_areas.json` 읽기 · 서버 도로 거리 요청 (실패 시 직선 거리)
- `assets/rest_areas.json` = 공공데이터 「전국졸음쉼터표준데이터」 ⇒ `notebooks/rest_areas_json.py`로 생성
- `widgets/` 전체: auth_ui · buddy · chatbot_icon · contact_dialog · google_logo · home_ui · month_picker · month_report · owl_says · press · stage_layout · system_status · verify_field · web_ui
