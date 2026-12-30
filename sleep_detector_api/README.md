# 🚚 AI 기반 상용차 운전자 졸음 감지 및 능동형 안전 대응 백엔드 API

> **졸음 의심 사진 2차 확인 · 경고 단계 결정 · AI 관리자 보고서 생성 · 관리자 웹 · 규정 도우미 챗봇 · 음성 퀴즈 채점 · 졸음쉼터 도로 거리 · 이메일 인증**

* **배포 주소**: [https://sleep-detector.168-110-15-196.sslip.io](https://sleep-detector.168-110-15-196.sslip.io) (Oracle 무료 VM · 관리자 웹)
* **API 문서(Swagger)**: [https://sleep-detector.168-110-15-196.sslip.io/docs](https://sleep-detector.168-110-15-196.sslip.io/docs)
* **관련 문서**: [전체 README](../README.md) · [앱 README](../sleep_detector_app/README.md) · [노트북 README](../notebooks/README.md)

---
# 실행 환경

## 1️⃣ 사전 요구사항

| 항목 | 내용 |
| --- | --- |
| Python | 3.11 (`.python-version`) |
| DB | MySQL 8.x |
| API 키 | Gemini (LLM · 임베딩) · 카카오 REST · Firebase |
| 메일 | 메일 전용 구글 계정 + 앱 비밀번호 (Gmail SMTP) |
| 모델 파일 | `ml_models/eye_cnn_548.pt` · `face_landmarker.task` (저장소 포함 · CNN 모델 없으면 EAR만으로 판정) |

## 2️⃣ 설치 및 실행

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
    A["<b>① 가상환경</b><br/><small>py -3.11 -m venv venv</small>"]
    B["<b>② 패키지 설치</b><br/><small>requirements.txt<br/>(torch CPU 포함)</small>"]
    C["<b>③ 환경 변수</b><br/><small>.env.example ⇒ .env</small>"]
    D["<b>④ DB 생성</b><br/><small>빈 DB sleep_detector</small>"]
    E["<b>⑤ 서버 실행</b><br/><small>python main.py</small>"]
    A --> B --> C --> D --> E
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    class A,B,C,D,E gray
```

```bash
cd sleep_detector_api
py -3.11 -m venv venv
venv\Scripts\activate                     # macOS · Linux: source venv/bin/activate
pip install -r requirements.txt           # 버전 고정 · 임의 변경 금지 (torch · torchvision CPU 포함)
copy .env.example .env                    # 값 입력
python main.py
```

| 주소 | 내용 |
| --- | --- |
| `http://127.0.0.1:8000/docs` | Swagger API 문서 |
| `http://127.0.0.1:8000/admin` | 관리자 웹 |
| `http://127.0.0.1:8000/health` | 서버 상태 · 시연 모드 · `firebase_verify` · 눈 판정 모델 상태 (`eye.loaded` · `judged`) |

- 서버 시작 시: 눈 판정 모델 · RAG 색인 미리 준비 · 졸음 확정 사진 30일 정리 (시작 때 1번 + 24시간마다)

### 주요 패키지 (`requirements.txt`)

| 구분 | 패키지 |
| --- | --- |
| 웹 프레임워크 | `fastapi==0.115.12` · `uvicorn[standard]==0.34.3` · `gunicorn==26.2.0` |
| DB | `sqlalchemy==2.0.41` · `pymysql==1.1.1` · `cryptography==44.0.2` (MySQL 8 로그인 방식) |
| 인증 | `pwdlib[argon2]==0.3.0` · `PyJWT==2.13.0` · `email-validator==2.2.0` |
| 얼굴 · 눈 판정 | `mediapipe==1.1.0` (Face Landmarker 방식) · `opencv-python-headless==5.0.0.93` · `numpy==2.4.6` |
| CNN | `torch==2.14.1+cpu` · `torchvision==0.29.1+cpu` (CPU 판 · 배포 용량 절약) |
| LLM · RAG | `openai==3.29.0` · `langchain-core` · `langchain-openai` · `langchain-chroma` · `langchain-text-splitters` |
| 기타 | `python-dotenv` · `requests` (카카오) · `python-multipart` · `itsdangerous` |

- 버전 = 팀장 PC 실제 설치 · 실행 버전 고정 · 새 패키지는 `==`로 고정 추가
- 음성 퀴즈 채점 = 파이썬 기본 `difflib` (추가 설치 없음)
- torch 미설치 ⇒ 오류 없이 EAR만 사용 (`/health`의 `eye.loaded: false`)

### 환경 변수 (`.env`)

| 변수 | 필수 | 설명 |
| --- | --- | --- |
| `DB_HOST` · `DB_PORT` · `DB_USER` · `DB_PASSWORD` · `DB_NAME` | ✅ | MySQL 접속 정보 (DB 이름 `sleep_detector`) |
| `SECRET_KEY` | ✅ | JWT 서명 키 (비어 있으면 로그인 오류) |
| `GEMINI_API_KEY` · `GEMINI_BASE_URL` | ✅ | Gemini 키 · OpenAI 호환 주소 |
| `GEMINI_MODEL` | | LLM 모델 (기본 `gemini-3.5-flash-lite`) |
| `GEMINI_EMBEDDING_MODEL` | | 임베딩 모델 (기본 `gemini-embedding-2` · 바꾸면 `chroma_db` 재생성) |
| `KAKAO_API_KEY` | | 카카오 REST 키 · 관리자 웹 경고 위치 주소 변환 · 졸음쉼터 도로 거리 (`KAKAO_JS_KEY`는 서버가 쓰지 않음 · 앱 빌드 때 `--dart-define`으로 넣는 지도 키) |
| `FIREBASE_VERIFY` | | `true` = 기사 앱 구글 로그인도 id_token 검증 (관리자는 항상 검증) |
| `FIREBASE_PROJECT_ID` · `FIREBASE_API_KEY` · `FIREBASE_APP_ID` | | 관리자 웹 구글 로그인 |
| `SMTP_HOST` · `SMTP_PORT` · `SMTP_USER` · `SMTP_PASSWORD` · `SMTP_FROM_NAME` | | 이메일 인증번호 발송 (Gmail · 587 STARTTLS) |
| `MAIL_DAILY_LIMIT` | | 서버 전체 하루 메일 한도 (기본 100) |
| `ADMIN_EMPLOYEE_NOS` | | 관리자로 가입할 수 있는 사번 목록 (쉼표 구분) |
| `DEMO_MODE` | | `true` = 시연용 시간 단축 (졸음 횟수 창 10분 ⇒ 3분 · 휴식 인정 15분 ⇒ 10초 · 휴게 유예 15분 ⇒ 1분 · 연속 운전 2시간 ⇒ 2분) |
| `PRE_WARN_ON` · `REST_WAIT_SEC` · `TRUST_X_REAL_IP` | | 예비 경고 · 휴식 대기 시간 · Railway 접속 주소 구분 (Railway면 자동) |

- `SECRET_KEY` 생성: `python -c "import secrets; print(secrets.token_urlsafe(48))"`
- 메일 발송 시험: `python tools/send_test_mail.py`
- `.env` = GitHub 업로드 금지 · `.env.example`에는 변수 이름만
- `SMTP_USER` · `SMTP_PASSWORD` 둘 다 비어 있음 ⇒ 메일 미발송 · 인증번호를 응답 (`demo_code`)으로 반환하는 시연 모드
- 메일 계정 준비: 메일 전용 구글 계정 ⇒ 2단계 인증 ⇒ 앱 비밀번호 16자리 발급 (계정 실제 비밀번호 X · 띄어쓰기 자동 제거)
- `ADMIN_EMPLOYEE_NOS` 비어 있음 ⇒ 관리자 가입 닫힘 · 배포 서버는 알아맞히기 어려운 번호 사용 (사번 = 관리자 초대 코드)
- `REST_WAIT_SEC` = 휴식 인정 시간만 따로 줄이는 값 (기본 15분 · 시연 모드 10초)
- 카카오 도로 거리 = 카카오 개발자 콘솔 '카카오모빌리티 자동차 길찾기' 권한 필요 (없으면 앱은 직선 거리)
- 관리자 웹 구글 로그인 = Firebase 콘솔 ⇒ Authentication ⇒ 승인된 도메인에 관리자 웹 주소 추가

---
# 데이터베이스

```sql
CREATE DATABASE sleep_detector CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
```

- 빈 DB만 생성 ⇒ 테이블은 서버 시작 시 자동 생성 (SQLAlchemy) · 시연 데이터 `python tools/seed_demo.py`

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'lineColor': '#94a3b8',
    'primaryColor': '#e8eefb',
    'primaryTextColor': '#1e293b',
    'primaryBorderColor': '#5b76b8',
    'edgeLabelBackground': '#ffffff'
  }
}}%%
erDiagram
    users ||--o{ sleep_events : "경고 기록"
    employees ||..o| users : "사번 확인"
    users {
        int id PK
        string email
        string hashed_password
        string name
        string role "user / admin"
        string provider "email / google"
        string firebase_uid
        string photo_url
        string phone
        string vehicle_no
        string emp_no
        datetime created_at
    }
    sleep_events {
        int id PK
        int user_id FK
        int stage "1~3"
        float ear
        float eye_closed_prob
        string method "ear / cnn / mlkit"
        string reason
        float perclos
        text summary "LLM 요약"
        text guidance "기사가 들은 문장"
        text report "Agent 보고서 JSON"
        string photo_path
        float latitude
        float longitude
        string status
        datetime created_at
    }
    employees {
        string emp_no PK
        string name
        datetime created_at
    }
```

## 테이블 상세

**`users` — 기사 · 관리자 계정**

| 컬럼 | 설명 |
| --- | --- |
| `role` | `user` (기사) / `admin` (관리자) |
| `provider` | `email` / `google` 가입 방식 |
| `phone` · `vehicle_no` · `emp_no` | 전화번호 · 차량 번호 · 사번 (구글 첫 로그인 기사는 입력 필수) |
| `hashed_password` | argon2 해시 (구글 가입은 비어 있음 ⇒ 비밀번호 변경 · 찾기 거절) |

**`sleep_events` — 졸음 경고 기록**

| 컬럼 | 설명 |
| --- | --- |
| `stage` | 경고 단계 1 \~ 3 |
| `reason` | `microsleep` 순간 졸음 · `perclos` 졸음 잦음 · `rest_overdue` 휴식 안 함 · `no_response` 퀴즈 응답 없음 |
| `method` | 판정 방법 `ear` / `cnn` / `mlkit` (사진 없이 온 경우) |
| `ear` · `eye_closed_prob` · `perclos` | 서버 EAR · CNN 감음 확률 · 앱 PERCLOS |
| `summary` · `guidance` · `report` | LLM 상황 요약 · 기사가 실제로 들은 문장 · Agent 관리자 보고서 (JSON) |
| `photo_path` · `latitude` · `longitude` | 졸음 확정 사진 · 위치 |
| `status` | `미확인` · `확인` · `조치완료` · `휴식완료` |

**`employees` — 가입 가능한 사번 목록**

| 컬럼 | 설명 |
| --- | --- |
| `emp_no` | 사번 (PK) |
| `name` | 비워 두면 이름 확인 생략 |

- `users` **1 : N** `sleep_events`
- 운행 중 상태 (단계 · 10분 졸음 기록 · 개인 기준 EAR · 휴식 시각 · 퀴즈 실패 횟수) = 서버 메모리
- 서버 재시작 시 DB 경고 기록으로 단계 · 10분 졸음 기록 복원 (조치완료 · 휴식완료 이전 기록 제외)

---
# API 명세

> 🔒 = JWT 토큰 필요 (12시간 · 운행 중 남은 시간 6시간 미만이면 `/drive/ping`이 새 토큰 발급) · 전체 형식은 `/docs`

## 1️⃣ 핵심 API · `POST /detect`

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
    IN["<b>앱 요청</b><br/><small>사진 1장 + reason · closed_sec<br/>perclos · eye_open_prob · 위치</small>"]
    REST["<b>휴식 중 여부 확인</b>"]
    FACE["<b>① 2차 확인</b><br/><small>face_service<br/>EAR + CNN</small>"]
    CANCEL["<b>취소</b><br/><small>둘 다 확실히 뜸<br/>사진 삭제</small>"]
    STAGE["<b>② 단계 결정</b><br/><small>sleep_state<br/>10분 안 졸음 횟수</small>"]
    SAVE["<b>③ DB 저장</b><br/><small>사진 · 위치<br/>기사가 들은 문장</small>"]
    RES["<b>④ 응답 (0.1초 미만)</b><br/><small>stage · 음성 문장<br/>2단계 퀴즈</small>"]
    BG["<b>⑤ 백그라운드</b><br/><small>LLM 요약 · RAG 검색<br/>Agent 보고서 (2단계부터)</small>"]
    IN --> REST
    REST -->|예| SKIP["<b>기록 안 함</b>"]
    REST -->|아니오| FACE
    FACE -->|확실히 뜸| CANCEL
    FACE -->|졸음 확정| STAGE --> SAVE --> RES
    SAVE --> BG
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    class IN,REST,CANCEL,STAGE,SAVE,RES,BG,SKIP gray
    class FACE blue
```

| 요청 항목 (multipart/form-data) | 설명 |
| --- | --- |
| `file` | 졸음 의심 순간 사진 1장 (감긴 프레임을 메모리에 들고 있다가 전송 · 고개를 떨궈 얼굴이 없으면 사진 없이) |
| `reason` | `microsleep` / `perclos` 등 감지 이유 (비어 있으면 '사진 1장 테스트' ⇒ 서버 EAR만) |
| `closed_sec` | 연속 감김 시간 (초) |
| `perclos` | 최근 30초 눈 감은 비율 (0 \~ 1) |
| `eye_open_prob` | ML Kit 눈 뜸 확률 |
| `latitude` · `longitude` | 위치 |

| 응답 칸 | 내용 |
| --- | --- |
| `is_sleep` | 졸음 확정 여부 (`false` = 서버 취소 · 휴식 중 무시) |
| `stage` · `status` | 단계 0 \~ 3 · 단계 이름 (정상 · 주의 · 휴식 권고 · 긴급) |
| `reason` | `microsleep` · `perclos` · `half` · `pre_warning` (예비 경고 · 기본 꺼짐) |
| `face_found` · `ear` · `eye_closed_prob` · `eye_open_prob` · `method` · `ear_threshold` | 서버 판정 숫자 (얼굴 · EAR · CNN 감음 확률 · 앱 확률 · 판정 방법 · 개인 기준) |
| `summary` · `guidance` · `driver_voice` | 상황 요약 · 기사가 들은 안내 · TTS 문장 ('○○님, 사실 하나 + 행동 하나' · 약 4초) |
| `sleep_count_10min` | 10분 안 졸음 횟수 |
| `voice_quiz` | 2단계일 때만 `{quiz_id, type, speak, display, listen_sec}` (정답은 서버에만) |
| `regulations` | 근거 규정 `[{title, source, content}]` (앱 [규정 보기]) |
| `event_id` | 저장된 경고 번호 |

## 2️⃣ 전체 엔드포인트

### 🔓 기본 · 회원 가입 · 로그인

| 메서드 | 경로 | 설명 |
| --- | --- | --- |
| GET | `/` | 관리자 웹으로 이동 |
| GET | `/health` | 서버 · 눈 판정 모델 · `firebase_verify` 상태 |
| GET | `/admin` | 관리자 웹 페이지 |
| POST | `/users/employee/check` | 가입 1단계: 사번이 명단에 있고 아직 가입 안 했는지 |
| POST | `/users/phone/send` · `/users/phone/verify` | 전화번호 인증 (시연용 · 문자 대신 응답에 번호) ⇒ `phone_token` (30분) |
| POST | `/users/email/send` · `/users/email/verify` | 이메일 인증번호 (5분) ⇒ `email_token` (30분) |
| POST | `/users/signup` | 회원가입 (개인정보 동의 포함) |
| POST | `/users/login` | 이메일 로그인 ⇒ JWT |
| POST | `/users/google` | 구글 로그인 (관리자는 id_token 검증 필수 · 사번으로 가입한 관리자만 · 이메일로 가입한 Gmail 기사는 그 계정에 연결) |
| GET | `/users/google/config` | 관리자 웹용 Firebase 공개 설정 |
| POST | `/users/find-email` | 이메일 찾기 (전화 인증 뒤 가린 이메일) |
| POST | `/users/password/reset` | 비밀번호 찾기 (이메일 인증 뒤 새 비밀번호 · 구글 계정 거절) |

### 🔒 내 정보

| 메서드 | 경로 | 설명 |
| --- | --- | --- |
| GET · PATCH | `/users/me` | 내 정보 조회 · 이름 · 전화번호 · 차량번호 수정 |
| PUT | `/users/me/password` | 비밀번호 변경 (지금 비밀번호 확인) |
| POST | `/users/me/email/request` · `/users/me/email/confirm` | 이메일 변경 (비밀번호 확인 ⇒ 새 이메일 인증) |
| POST · GET · DELETE | `/users/me/photo` | 프로필 사진 |

### 🔒 운행 · 감지 (`routers/detect.py`)

| 메서드 | 경로 | 설명 |
| --- | --- | --- |
| POST | `/drive/start` | 운행 시작 (0 · 1단계만 초기화 · 2 · 3단계 유지 · 정차 뒤 15분 지났으면 휴식 먼저 인정 ⇒ 0단계 새 운행) |
| POST | `/drive/calibrate` | 눈 기준 측정 사진 1장씩 (5장 중 얼굴 3장 이상 ⇒ 개인 기준 EAR · 계산은 별도 스레드라 다른 요청 안 막음) |
| POST | `/drive/ping` | 30초마다 ⇒ stage · drive_min · rest_due · rest_message · (필요 시) 새 토큰 |
| GET | `/drive/state` | 앱을 다시 켰을 때 진행 중인 운행 · 단계 · 휴식 남은 시간 |
| POST | `/detect` | 졸음 의심 사진 확인 ⇒ 경고 단계 결정 |
| POST | `/drive/wake` | 3단계 [깨어 있어요] 응답 (10초 안 눌렀는지) 기록 |
| POST | `/drive/rest` | [정차했어요] ⇒ 휴식 시작 (서버 시각) · 이미 쉬는 중이면 남은 시간 |
| POST | `/drive/resume` | [운행 재개] ⇒ 15분 검사 ⇒ 2단계면 1단계 · 경고 '휴식완료' |
| POST | `/drive/end` | [운행 종료] ⇒ 운행만 종료 (2 · 3단계 유지) · AI 운행 리포트 (백그라운드) |
| GET | `/drive/report/{report_id}` | 운행 리포트 AI 문장 (준비 전이면 `done=false`) |

### 🔒 음성 퀴즈 · 경고 기록 · 규정 도우미 · 졸음쉼터

| 메서드 | 경로 | 설명 |
| --- | --- | --- |
| POST | `/quiz/answer` | 운전 중 음성 퀴즈 답 채점 |
| POST | `/quiz/no-response-photo` | 2번째 퀴즈가 끝난 순간 사진 ⇒ '퀴즈 응답 없음' 경고 사진으로 교체 (경고마다 1번) |
| GET | `/events/my` | 내 경고 목록 (최신순) |
| GET | `/events/{event_id}/photo` | 경고 사진 (본인 · 관리자만 · 아니면 404) |
| PATCH | `/events/{event_id}/status` | 처리 상태 변경 (조치완료 ⇒ 그 기사 3단계 해제 · 미처리 경고 일괄 조치완료) |
| GET | `/chat/hello` | 규정 도우미 첫 인사말 |
| POST | `/chat` | 규정 도우미 (질문 ⇒ RAG ⇒ 근거 안에서만 답변 · AI 실패 시 규정 원문) |
| POST | `/rest-areas/road-distance` | 졸음쉼터까지 자동차 도로 거리 · 시간 (실패 시 빈 결과 ⇒ 앱은 직선 거리) |

### 🔒 관리자 (`routers/admin.py`)

| 메서드 | 경로 | 설명 |
| --- | --- | --- |
| POST | `/admin/signup/check` | 관리자 가입 1단계: 등록 사번 (`ADMIN_EMPLOYEE_NOS`) · 미가입 확인 |
| POST | `/admin/signup` | 관리자 가입 2단계: `role=admin` 계정 생성 (같은 접속 주소 5번 틀리면 10분 잠금) |
| GET | `/admin/events` | 전체 경고 목록 |
| GET | `/admin/users` | 기사 목록 |
| GET | `/admin/stats/stage` | 단계별 통계 |
| GET | `/admin/stats/hourly` | 시간대별 통계 |

### 응답 형식 · 검증 규칙 · 오류 코드

> 응답 칸 이름 = 앱 `sleep_response.dart` · `drive_status.dart` · `sleep_event.dart` · `mock_server.py`와 팀 약속 (변경 금지) · 숫자는 서버에서 int / float 확정 후 전송

**운행 API 응답**

| API | 응답 칸 |
| --- | --- |
| `POST /drive/start` | `success` · `message` · `stage` · `status` |
| `POST /drive/calibrate` | `count` · `needed` (5) · `done` · `ear_threshold` (5장 완료 시) |
| `POST /drive/ping` | `stage` · `status` · `drive_min` · `rest_due` · `rest_message` ('○○님, 2시간 연속 운전했어요. 15분 이상 쉬어 가세요.') · `access_token` (갱신 시만) |
| `GET /drive/state` | `active` · `stage` · `status` · `resting` · `rest_left_sec` · `drive_min` · `summary` · `guidance` |
| `POST /drive/wake` | `success` · `event_id` · `pressed` (10초 안 [깨어 있어요]) ⇒ 보고서 `wake` 칸 기록 |
| `POST /quiz/answer` | `success` · `passed` · `next_quiz` (1번 실패 시) · `stage_up` · `stage` · `status` · `message` · `no_response_event_id` (2번 실패 시) |
| `POST /chat` | `success` · `answer` · `sources` `[{title, source, content, is_real}]` · `is_real` |
| `POST /rest-areas/road-distance` | `available` (서버 키 여부) · `results` `{key: {distance_m, duration_s}}` (못 구한 쉼터 제외) |

**경고 기록 (`GET /events/my` · `GET /admin/events`)**

| 칸 | 내용 |
| --- | --- |
| `id` · `user_id` · `stage` · `stage_label` · `status` · `reason` | 기본 정보 |
| `ear` · `eye_closed_prob` · `method` · `perclos` | 판정 숫자 |
| `summary` · `guidance` · `report` | 요약 · 안내 · 보고서 (`situation` · `stage_reason` · `regulation` · `recommended_action` · `location` · `eye` · `driving_quiz` · `rest` · `wake` · `is_real`) |
| `photo_url` · `latitude` · `longitude` · `created_at` | 사진 주소 (`/events/{id}/photo` · 토큰 필요) · 위치 · 시각 |
| 관리자 전용 추가 칸 | `user_name` · `user_email` · `user_phone` · `user_vehicle_no` · `address` (카카오 도로명) · `urgent` (3단계 · 퀴즈 응답 없음) |
| `GET /admin/users` 추가 칸 | `event_count` · `last_event_at` · `driving` (마지막 ping 2분 안) · `drive_min` |

**요청 검증 규칙**

| 항목 | 규칙 |
| --- | --- |
| 비밀번호 | 8자리 이상 · 대문자 · 소문자 · 숫자 · 특수문자 각 1개 이상 (가입 · 변경 · 찾기 공통 · 한국어 오류 문구) |
| 가입 동의 | `privacy_agreed=false` ⇒ 422 · 동의 여부는 DB 미저장 |
| 관리자 사번 | 숫자 4 \~ 12자리 · 한 사번 = 한 계정 |
| 업로드 사진 | 이미지 확장자만 · 빈 파일 거절 · 최대 10MB (413) |
| 채팅 | 질문 1 \~ 500자 · 이전 대화 1개 2,000자 이하 |
| 인증번호 | 6자리 · 전화 5분 · 이메일 5 \~ 10분 · 인증 표 (`phone_token` · `email_token`) 30분 · 1번 사용 후 삭제 |

**주요 오류 응답**

| 코드 | 상황 |
| --- | --- |
| 400 | 사진 없는 사진 1장 테스트 · 정차 기록 없는 [운행 재개] · 인증번호 불일치 · 만료 · 구글 계정 비밀번호 / 이메일 변경 · 등록되지 않은 사번 |
| 401 | 토큰 없음 · 만료 · 구글 인증 실패 (id_token 검증) |
| 403 | 기사 계정의 관리자 API 호출 · 사번 가입이 아닌 관리자 구글 로그인 |
| 404 | 없는 퀴즈 (채점 완료 · 서버 재시작) · 없는 경고 · 권한 없는 사진 · 가입되지 않은 이메일 |
| 409 | 15분 전 [운행 재개] (남은 초 안내) · 이미 가입된 이메일 · 사번 · 퀴즈 사진 중복 |
| 413 | 10MB 초과 사진 |
| 422 | 요청 형식 오류 · 비밀번호 규칙 · 개인정보 미동의 |
| 429 | 메일 요청 횟수 초과 · 관리자 사번 5번 틀림 (10분 잠금) |
| 503 | 관리자 가입 닫힘 (`ADMIN_EMPLOYEE_NOS` 비어 있음) · 메일 하루 한도 초과 |

## 3️⃣ 회원 가입 · 로그인 흐름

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
    A["<b>① 사번 확인</b><br/><small>/users/employee/check<br/>employees 명단 · 미가입</small>"] --> B["<b>② 전화 인증</b><br/><small>/users/phone/send · verify<br/>시연용 demo_code</small>"] --> C["<b>③ 이메일 인증</b><br/><small>/users/email/send · verify<br/>Gmail SMTP</small>"] --> D["<b>④ 회원가입</b><br/><small>/users/signup<br/>개인정보 동의 필수</small>"] --> E["<b>⑤ 로그인</b><br/><small>/users/login · /users/google<br/>JWT 12시간</small>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    class A,B,C,D,E gray
```

- 로그인 응답: `{success, access_token, token_type, user}` (모의 서버와 같은 모양)
- 이메일로 가입한 Gmail 기사의 구글 로그인 ⇒ 그 계정에 연결 (이 경우 id_token 항상 검증)
- 구글 첫 로그인 기사 = 사번 · 전화번호 · 차량번호 입력 필수
- 전화 인증 = 시연용 (문자 대신 응답에 번호) ⇒ 실제 문자는 `send_code`에 문자 서비스 (예: 네이버 클라우드 SENS) 연결
- 인증 기록 · 메일 횟수 = 서버 메모리 (재시작 시 초기화)

## 4️⃣ Swagger (`/docs`)

> 배포 서버 `/docs` 직접 캡처 (2026.12.04)

![Swagger 목록](../docs/images/swagger_list.png)

![Swagger 상세](../docs/images/swagger_detail.png)

---
# 관리자 웹 (`/admin`)

| 메뉴 | 내용 |
| --- | --- |
| 로그인 · 가입 | 이메일 · 구글 로그인 (사번 가입 관리자만) · 등록 사번 확인 뒤 관리자 계정 생성 |
| 홈 | 긴급 (3단계) 카드 맨 위 · 운행 중 기사 · 오늘 경고 · 휴식 미준수 · 새 긴급 경고 알림 [바로 보기] |
| 졸음 경고 | 달력 · 월 합계 도넛 · 단계 필터 · 경고 상세 (사진 · 주소 · AI 분석 · [전화 연결] · [조치완료]) |
| 통계 | 시간대별 경고 · 기사 상태 · 주간 경고 추이 · 경고 분석 |
| 기사 관리 | 운행 중 / 운행 안 함 목록 · 기사별 달력 · 경고 이력 |
| 내 정보 | 프로필 사진 · 이름 · 전화번호 · 이메일 변경 (인증번호) |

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
    A["<b>① 앱 3단계</b>"] --> B["<b>② 알림 띠 · 알림음</b><br/><small>최대 10초 안</small>"] --> C["<b>③ 경고 상세</b><br/><small>위치 · 보고서 · 연락처</small>"] --> D["<b>④ 기사 전화 · [조치완료]</b>"] --> E["<b>⑤ 앱 0단계</b><br/><small>2초 안 반영</small>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef red fill:#f9e6e6,stroke:#c95b5b,stroke-width:1.5px,color:#1e293b
    class B,C,D,E gray
    class A red
```

- 공통: 10초 자동 갱신 · 새 3단계 · 퀴즈 응답 없음 시 알림 띠 · 알림음 (삐 3번) · 탭 제목 깜빡임
- 경고 상세를 열면 미확인 ⇒ 확인 자동 변경 · 긴급 경고 먼저 정렬

> **로그인 · 관리자 가입**

![로그인 · 가입](../docs/images/web_login.png)

> **홈 · 긴급 알림**

![홈](../docs/images/web_home.png)

> **졸음 경고 · AI 분석**

![경고 상세](../docs/images/web_detail.png)

> **통계 · 기사 관리 · 내 정보**

![통계](../docs/images/web_stats.png)

---
# 졸음 판정 및 경고

## 1️⃣ 서버 2차 확인 규칙

| 조건 | 처리 |
| --- | --- |
| CNN 감음 확률 0.3 미만 **그리고** EAR 0.26 이상 (기준 0.23 + 0.03) | 앱 의심 취소 (사진 삭제 · AI 호출 X) |
| 사진 없음 · 서버 오류 · PERCLOS 의심 | 바로 졸음 확정 |
| 그 밖의 경우 | 졸음 확정 |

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
    A["<b>앱 의심 사진</b><br/><small>POST /detect</small>"] --> B["<b>MediaPipe</b><br/><small>얼굴 점 478개</small>"] --> C["<b>눈 점 12개</b><br/><small>좌 6 · 우 6</small>"]
    C --> D["<b>EAR</b><br/><small>눈 세로 ÷ 가로 · 평균 < 0.23 = 감김</small>"]
    C --> E["<b>CNN</b><br/><small>눈 크롭 ⇒ ResNet18 · 감음 확률</small>"]
    D & E --> F["<b>둘 다 확실히 뜸?</b>"]
    F -->|예| G["<b>경고 취소</b><br/><small>사진 즉시 삭제</small>"]
    F -->|아니오| H["<b>졸음 확정</b><br/><small>단계 결정 · 사진 30일 보관</small>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    class A,B,C,G,H gray
    class D,E,F blue
```

- 두 방법 **모두** '확실히 뜸'일 때만 취소 ⇒ 진짜 졸음을 놓치지 않는 쪽 우선
- 반쯤 감은 눈: 평소 뜬 눈 EAR × 0.85 미만이 최근 4번 중 3번 ⇒ 확정
- 평가 결과: 진짜 졸음 잘못 취소 **0/159** · 뜬 눈 걸러 냄 159/160 · AI-Hub 안구 움직임 영상 데이터 감은 눈 잘못 취소 0/900

### 기준값 · 반쯤 감은 눈 취소율

| 항목 | 내용 |
| --- | --- |
| EAR 기준 0.23 | 감은 눈 159장 · 뜬 눈 160장 비교 · 0.26 초과 시 오경보 급증 |
| 개인 기준 | 평소 EAR × 0.7 (0.15 \~ 0.25) |
| CNN 구간 | 0 \~ 0.3 취소 가능 · 0.3 \~ 0.4 애매 ⇒ 경고 쪽 · 0.4 이상 감김 |
| 얼굴 없음 | 취소 ⇒ 앱이 6초 뒤 사진 없이 재전송 ⇒ 확정 |
| 작은 눈 | 8px 미만 ⇒ CNN 없이 EAR만 |

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#d5def2, #5b76b8', 'width': 420 }
  }
}}%%
xychart-beta horizontal
    title "반쯤 감은 눈 잘못 취소율 (팀 사진 109장, %)"
    x-axis ["CNN 단독", "CNN(미세조정) + EAR", "CNN(AI-Hub 안구 움직임) + EAR"]
    y-axis "%" 0 --> 50
    bar [48.6, 26.6, 0]
    bar [0, 0, 22.9]
```

## 2️⃣ 눈 사진 전처리 (`services/eye_preprocess.py`)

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
    S0["<b>원본 사진</b><br/><small>앱 컬러 프레임</small>"]
    S1["<b>① 눈꼬리 좌표</b><br/><small>MediaPipe<br/>Face Landmarker</small>"]
    S2["<b>② 눈 영역 크롭</b><br/><small>눈 폭 × 1.5<br/>중심 0.03 위</small>"]
    S3["<b>③ 흑백 · 64×64</b><br/><small>1채널 ⇒ 3채널 복사</small>"]
    S4["<b>④ 이미지별 정규화</b><br/><small>평균 0 · 표준편차 1</small>"]
    S5["<b>⑤ CNN</b><br/><small>ResNet18<br/>감음 확률</small>"]
    S0 --> S1 --> S2 --> S3 --> S4 --> S5
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    class S0,S1,S2,S3,S4,S5 gray
```

- 서버 CPU 눈 1개 약 5 \~ 13ms · 모델 파일 44.8MB
- 같은 MediaPipe 결과로 EAR (눈 세로 ÷ 가로 비율) 함께 계산

## 3️⃣ 경고 단계 규칙

| 단계 | 조건 | 서버 처리 |
| --- | --- | --- |
| 🟡 1단계 주의 | 10분 안 졸음 1회 | 기록만 · AI 호출 X · 고정 문장 |
| 🟠 2단계 휴식 권고 | 10분 안 졸음 2회 | 음성 퀴즈 출제 (2단계에 들어갈 때마다) · Agent 보고서 |
| 🔴 3단계 긴급 | 3회 이상 · 2단계 퀴즈 중 졸음 확정 · 퀴즈 2번 실패 | 관리자 긴급 알림 · [깨어 있어요] 응답 기록 |

- 단계는 올라가기만 (`set_stage` = 지금 단계와 새 단계 중 큰 값 · `AGENT_MAX_STEP_UP = 0`)
- AI 처리 중 관리자가 조치완료 ⇒ 단계 다시 올리지 않음 (`reset_count` 비교)
- 휴식 중 들어온 `/detect` = 기록 안 함
- 휴게 알림 뒤 15분 안에 안 쉬면 `rest_overdue` (휴식 안 함) 기록
- 정차 뒤 [운행 종료]해도 15분이 지나면 휴식 자동 인정

## 4️⃣ 운전 중 음성 퀴즈 (`services/voice_quiz_service.py`)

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
    A["<b>2단계 진입</b>"] --> B["<b>문장 읽기</b><br/><small>TTS · '크게 말하세요'</small>"]
    B --> C["<b>따라 말하기 듣기</b><br/><small>STT 10초</small>"]
    C --> D["<b>서버 채점</b><br/><small>/quiz/answer</small>"]
    D -->|통과| E["<b>2단계 버튼</b><br/><small>[쉼터 안내] · [정차했어요]</small>"]
    D -->|실패| F["<b>다시 한번</b><br/><small>기회 2번</small>"]
    F --> C
    F -->|2번 실패| G["<b>3단계</b><br/><small>퀴즈 응답 없음 · 관리자 알림</small>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    class A,B,C,D,E,F,G gray
```

| 항목 | 내용 |
| --- | --- |
| 유형 | **따라 말하기만** (`VOICE_QUIZ_TYPES = ("repeat",)`) · 10 \~ 15글자 안전 다짐 문장 100개 |
| 채점 | 공백 · 문장부호 제거 후 1 − 편집 거리 ÷ 글자 수 ≥ **0.7** (들은 말 중 가장 비슷한 부분) |
| 시간 · 기회 | 듣기 10초 · 기회 2번 |
| 덧셈 제외 이유 | 숫자를 기억해 계산하느라 폰 화면을 보게 됨 (11/19 시연에서 발견) |
| 인식률 (KPI 5️⃣) | 조용한 곳 95% · 주행 소음 64 ⇒ 66 ⇒ 67% (목표 90% 미달) |

- 근거: 도로교통법 제49조 + 시행령 제29조 (손 안 쓰는 장치 예외) ⇒ 음성 방식
- 정답은 서버에만 · 채점한 문제 삭제 (재전송 방지) · 같은 문장 연달아 출제 X
- 100문장 × 99 = 9,900짝 전수 채점 ⇒ 다른 문장으로 통과되는 짝 36 ⇒ 0
- 퀴즈 통과해도 단계 유지 (회복은 휴식으로만) · 퀴즈 중에도 졸음 감지 계속
- 문장 틀이 같은 짝 (유사도 0.92) ⇒ 22문장 재작성 · 참고 연구 Takayama & Nass (2008) · Zhang 외 (2025)

---
# 눈 판정 모델 (CNN)

## 1️⃣ 데이터셋

| 용도 | 데이터 | 대상 · 규모 |
| --- | --- | --- |
| 기본 학습 | MRL Eye Dataset | 외국인 · 적외선 · 37명 · 8.5만 장 |
| 미세 학습 | AI-Hub 졸음운전 예방을 위한 운전자 상태 정보 영상 | 한국인 · 적외선 · 599명 |
| 미세 학습 | AI-Hub 안구 움직임 영상 데이터 (TS_G1_1) | 한국인 · 컬러 · 324명 |
| 측정 | AI-Hub 안구 움직임 영상 데이터 (Validation) | 한국인 · 컬러 · 151명 |
| 최종 시험 | AI-Hub 안구 움직임 영상 데이터 (TS_G1_2) · AI-Hub 디스플레이 시청자 시선 및 안구 움직임 영상 | 한국인 · 컬러 · 255명 / 컬러 영상 47명 |
| 확인 · 비교 | 팀 사진 · CEW | 5명 458장 / 외국인 인터넷 사진 2,423장 (학습 미사용) |

- 클래스 불균형: [뜸]만 답해도 정확도 98% ⇒ 학습 1:1 균등 추출 · 평가 = 균형 정확도
- 피험자 중복: MRL Eye Dataset 피험자 기준 재분할 · AI-Hub 안구 움직임 영상 데이터 Validation과 겹치는 피험자 학습 제외
- 학습 사진 GitHub 미업로드 (AI-Hub 데이터 재배포 금지) · 학습 노트북 = [`notebooks/`](../notebooks/README.md)

## 2️⃣ 모델 사양

| 항목 | 내용 |
| --- | --- |
| 모델 | ResNet18 · ImageNet 사전학습 · `ml_models/eye_cnn_548.pt` (44.8MB) |
| 입력 | 눈 폭 × 1.5 크롭 ⇒ 흑백 64×64 ⇒ 사진별 정규화 (`eye_preprocess.py` 학습 · 서버 공용) |
| 학습 | AdamW (lr 3e-4 · weight decay 1e-4) · Cosine · 배치 256 · 최대 12 에포크 (조기 종료) |
| 미세조정 | lr 3e-5 · 5 에포크 · BCE · 감음 : 뜸 = 1 : 1 |
| 속도 | 서버 CPU 눈 1개 5 \~ 13ms |
| 선정 이유 | EfficientNet-B0 · MobileNetV3와 한국인 정확도 동일 · 적외선 성능 유지 · 서버 코드 그대로 |

## 3️⃣ 개선 과정

| 단계 | 학습 데이터 | 결과 |
| --- | --- | --- |
| 베이스라인 | MRL Eye Dataset (외국인) | 공개 95.9% ≠ 한국인 82.5% |
| 미세조정 | MRL Eye Dataset ⇒ AI-Hub 졸음운전 예방을 위한 운전자 상태 정보 영상 | 93.8% (트럭 96.5%) · 적외선용 보관 |
| **최종 채택** | MRL Eye Dataset ⇒ AI-Hub 졸음운전 예방을 위한 운전자 상태 정보 영상 ⇒ AI-Hub 안구 움직임 영상 데이터 TS_G1_1 | 151명 83.1 ⇒ **99.4%** · 감은 눈 취소 9.2 ⇒ 0% |

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#d5def2, #5b76b8', 'width': 420 }
  }
}}%%
xychart-beta
    title "한국인 균형 정확도 (%)"
    x-axis ["MRL Eye", "+ AI-Hub 졸음운전", "+ AI-Hub 안구 움직임"]
    y-axis "%" 50 --> 100
    bar [82.5, 93.8, 0]
    bar [0, 0, 99.4]
```

> 정확도를 바꾼 것 = 모델 종류가 아닌 **한국인 · 컬러 데이터**

### 실험 관리 · 후보 선정 · 최종 검증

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
    A["<b>① 가설 · 합격선</b><br/><small>결과 전 커밋</small>"] --> B["<b>② Colab 학습</b><br/><small>T4 · 시드 0 / 1</small>"] --> C["<b>③ W&B 기록</b><br/><small>eye-cnn 29개 run</small>"] --> D["<b>④ 후보 1개 선택</b><br/><small>두 시드 모두 감은 눈 취소 0<br/>오경보 3% 이하</small>"] --> E["<b>⑤ 새 시험지 1번</b><br/><small>처음 쓰는 사람</small>"] --> F["<b>⑥ 채택 / 탈락</b>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    class A,B,C,D,E gray
    class F blue
```

| 후보 | 반쯤 감은 눈 취소 (시드 0 / 1 평균) | 감은 눈 취소 | 결과 |
| --- | --- | --- | --- |
| half1 | 24.0% | 0 / 0 | 최종 시험 후보 ⇒ 탈락 |
| focal | 25.0% | 0 / 0 | 후보 |
| 기존 설정 | 37.9% | 0 / 1 | 탈락 |
| **eye_cnn_548** | — | 0 | **서버 채택** |

- 같은 모델도 시드만 바꾸면 한국인 감음 재현율 79 \~ 92% ⇒ 공개 데이터 점수로 선택 X

| 검증 | 결과 |
| --- | --- |
| 학습 · 시험 같은 피험자 | 0명 · 0장 |
| 균형 정확도 (부트스트랩) | 99.4% (99.2 \~ 99.7%) · 라벨 무작위 섞기 49.2% ⇒ 누수 없음 |
| 틀린 사진 직접 검토 | 60장 중 57장 = 라벨 오류 |
| 노트북 vs 실제 서버 | 458 / 458 일치 |
| 처음 보는 데이터 (AI-Hub 디스플레이 시청자 시선 및 안구 움직임 영상 · 6명) | 감은 눈 261 / 261 · 균형 97.3% |

| 탈락한 시도 | 이유 |
| --- | --- |
| 반쯤 감은 눈 = 감음 학습 | 최종 시험 (255명) 오경보 3.4 ⇒ 6.2% (+2.9%p) |
| half1 | 최종 시험 (AI-Hub 디스플레이 시청자 시선 및 안구 움직임 영상 · 47명) 오경보 29.1 ⇒ 37.5% (+8.4%p) |
| 세로 누르기 증강 | 측정용 데이터에서 효과 재현 X |

---
# AI 구성

| 구성 | 파일 | 역할 |
| --- | --- | --- |
| 눈 판정 | `services/face_service.py` · `eye_preprocess.py` | MediaPipe EAR · CNN 2차 확인 · 눈 크롭 전처리 |
| 단계 상태 | `services/sleep_state.py` | 기사별 단계 · 10분 졸음 기록 · 개인 기준 · 반쯤 감은 눈 |
| 운행 타이머 | `services/drive_timer.py` | 연속 운전 시간 · 휴게 알림 · 휴식 안 함 |
| LLM | `services/llm_service.py` | 상황 요약 (판정 숫자만 입력 · 1 \~ 2문장) |
| RAG | `services/rag_service.py` | `knowledge/` 규정 문서 임베딩 · 검색 (Chroma) |
| Agent | `services/agent_service.py` | 관리자 보고서 · 운행 정리 (Function Calling) |
| 규정 챗봇 | `services/chat_service.py` | 질문 ⇒ 근거 번호 [n] 포함 해요체 답변 |
| 음성 퀴즈 | `services/voice_quiz_service.py` | 출제 · 채점 |
| 쉼터 거리 | `services/route_distance_service.py` | 카카오 길찾기 도로 거리 · 시간 |
| 메일 | `services/mail_service.py` | 인증번호 메일 (1분 간격 · 1시간 5통 · 하루 한도) |
| 사번 | `services/employee_service.py` | 기사 · 관리자 사번 확인 |
| 구글 검증 | `services/firebase_verify.py` | Firebase id_token 검증 |
| 사진 정리 | `services/photo_cleanup.py` | 오래된 경고 사진 삭제 |

## 1️⃣ 관리자 보고서 (Agent)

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
    T["<b>템플릿 보고서 먼저 저장</b><br/><small>경고와 동시 · 숫자만 채움</small>"] --> AG["<b>Agent</b><br/><small>졸음 기록 조회 · 규정 검색</small>"]
    AG --> CK["<b>코드 검사</b><br/><small>숫자 일치 여부</small>"]
    CK -->|예| AI["<b>AI 보고서로 교체</b>"]
    CK -->|아니오| TP["<b>템플릿 유지</b>"]
    AI & TP --> OUT["<b>관리자 웹 · 앱 운행 리포트</b>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    class T,CK,TP,OUT gray
    class AG,AI blue
```

| 항목 | 내용 |
| --- | --- |
| 도구 | 최근 졸음 기록 조회 · 규정 검색 (Function Calling) |
| 출력 | JSON (`situation` · `stage_reason` · `regulation` · `recommended_action`) + 위치 |
| 관리자 웹 표시 | 위 4칸 + **기사님이 한 일** (퀴즈 결과 · [깨어 있어요] · [정차했어요] · 휴식을 일어난 순서대로) + 휴식 기록 |
| 규칙 | 결정된 단계 변경 금지 · 조치는 정해진 범위 안에서만 (기사에게 전화 · 정차 · 휴식 확인 · 조치완료) |
| 근거 규정 | 연속 운전 기준 미만 ⇒ 도로교통법 제45조 / 이상 ⇒ 휴게시간 규정 + 제45조 |
| 안정성 | AI 실패 · 시간 초과에도 보고서가 비지 않도록 템플릿 우선 저장 (Agent 제한 30초) |

## 2️⃣ 규정 도우미 (RAG)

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
    Q1["<b>① 규정 질문</b><br/><small>채팅 · 경고 상황</small>"] --> Q2["<b>② 후속 질문 처리</b><br/><small>짧은 질문만 직전 질문 결합</small>"] --> Q3["<b>③ 라우팅</b><br/><small>법령 · 일반 자료 구분</small>"] --> Q4["<b>④ 검색</b><br/><small>gemini-embedding-2</small>"]
    Q4 <--> CH[("<b>Chroma</b><br/><small>chroma_db/</small>")]
    KN["<b>knowledge/</b><br/><small>법령 8조 · 공식 자료 3건</small>"] -->|처음 1번 색인| CH
    Q4 --> L1["<b>⑤ LLM 답변</b><br/><small>gemini-3.5-flash-lite</small>"] --> L2["<b>⑥ 코드 검사</b><br/><small>숫자 불일치 시 템플릿</small>"] --> L3["<b>⑦ 답 + 근거 카드</b><br/><small>출처 배지 · 원문</small>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    classDef yellow fill:#faf3dc,stroke:#d9b85c,stroke-width:1.5px,color:#1e293b
    class Q1,Q2,Q3,L2,L3 gray
    class Q4,L1 blue
    class CH,KN yellow
```

| 항목 | 내용 |
| --- | --- |
| 문서 | 도로교통법 · 화물 · 여객 시행규칙 · 교통사고처리 특례법 등 법령 8조 + 공식 자료 3건 |
| 자동 재생성 | `.txt` 문서 · 임베딩 모델 변경 시 `chroma_db` 다시 만듦 |
| AI 실패 | 검색한 규정 원문 4건 + [규정 원문으로 안내] |
| 자료 밖 주제 | [제가 가진 자료에 없어요] |
| 졸음운전 처벌 질문 | 명시 조문 없음 ⇒ 제45조 (과로) · 제154조 · 특례법 근거 안내 |
| 2시간 · 15분 휴게 대상 | 화물차 · 시외 · 전세버스만 (시내버스 · 택시 별도) |

| 검색 개선 | 결과 |
| --- | --- |
| 임베딩 교체 (001 ⇒ 2) | MRR 0.891 ⇒ 0.948 · 1위 정답 0.875 ⇒ 0.938 |
| 일상어 질문에 법령 낱말 덧붙이기 | 정답률 66.7 ⇒ 96.7% (2차 88.9 ⇒ 97.2%) |
| 문서 종류 구분 · 핵심 경로 법령만 | 법령 1위 4/6 ⇒ 6/6 |

### RAG 문서 (`knowledge/` 14개)

| 파일 | 내용 | 쓰는 곳 |
| --- | --- | --- |
| `law_road_traffic_act_art45.txt` | 도로교통법 제45조 — 과로 · 질병 · 약물 등 상태 운전 금지 (졸음운전 법적 근거) | 경고 안내 · 보고서 근거 (경고 경로 1순위) |
| `law_road_traffic_act_art49.txt` | 도로교통법 제49조 — 운전 중 휴대전화 · 영상표시장치 | 핸즈프리 예외 (음성 퀴즈) |
| `law_road_traffic_act_art154.txt` | 도로교통법 제154조 — 제45조 위반 30만원 이하 벌금 · 구류 | 규정 도우미 처벌 질문 |
| `law_road_traffic_act_art64.txt` | 도로교통법 제64조 — 고속도로 정차 · 주차 금지 (갓길은 고장 등 부득이한 경우만 예외) | 갓길 질문 · 갓길 안내 차단 때 법령 근거 |
| `law_road_traffic_decree_art29.txt` | 도로교통법 시행령 제29조 — 손으로 잡지 않고 쓰는 장치 | 핸즈프리 예외 |
| `law_road_traffic_decree_annex8.txt` | 도로교통법 시행령 별표 8 — 운전자 범칙금액 (휴대전화, 영상표시장치, 갓길 통행, 고속도로 정차 및 주차, 속도위반 등 10개 행) | 규정 도우미 범칙금 질문 |
| `law_freight_transport_rule_art21.txt` | 화물자동차 운수사업법 시행규칙 제21조 — 휴게시간 보장 (2시간 ⇒ 15분) | 휴게 알림 · 관리자 보고서 |
| `law_freight_transport_rule_art22.txt` | 같은 규칙 제22조 — 운전자 휴게 · 휴대전화 준수사항 | 휴게 알림 |
| `law_freight_transport_decree_annex5.txt` | 화물자동차 운수사업법 시행령 별표 5 — 운수종사자 준수사항 위반 과태료 (50만원, 제12조제1항제8호 및 제9호는 200만원) | 규정 도우미 과태료 질문 |
| `law_passenger_transport_rule_art44_6.txt` | 여객자동차 운수사업법 시행규칙 제44조의6 — 버스 휴식시간 | 버스 기사 안내 |
| `law_traffic_accident_act_art3.txt` | 교통사고처리 특례법 제3조 — 처벌의 특례 | 사고 처벌 질문 |
| `guide_drowsy_driving_koroad_20250411.txt` | 한국도로교통공단 보도자료 — 졸음운전 통계 · 예방수칙 | 쉬는 방법 · 통계 |
| `guide_drowsy_driving_nfa_20240409.txt` | 정책브리핑 (소방청) — 졸음운전 예방수칙 | 쉬는 방법 · 통계 |
| `guide_rest_area_molit_20260811.txt` | 정책브리핑 (국토교통부) — 졸음쉼터 이용 안내 | 졸음쉼터 안내 |

- 문서 형식: 파일 1개 = 조 1개 · 첫 줄 머리말 4칸 (법령명 · 조항 · 시행일 · 출처 URL) · 조항에 '해당 없음' = 일반 자료 · '벌칙', '처벌', '범칙금', '과태료' = 처벌 주제 분류 · 별표는 행 하나를 문단 하나로 (제목: 별표 번호와 호)
- 파일 이름: `law_` = 법령 · `guide_` = 일반 자료 · `law_freight` = 화물차 규정
- 색인: 문서 변경 시 다음 검색 때 `chroma_db/` 재생성 · 문단 100개 초과 시 90개씩 1분 간격 (임베딩 무료 한도 분당 100)
- 법령 원문 = 국가법령정보센터 HWP와 130문단 전부 대조 완료 · 정책브리핑 자료 = 공공누리 제4유형 (변경 금지 · 출처 표기)
- 범칙금과 과태료 액수: 국가법령정보센터 별표 원문 화면과 대조해 졸음운전 질문에 쓰는 행만 넣음 (여객 운수종사자 과태료는 아직 없음)

## 3️⃣ LLM · 프롬프트

| 모델 | 결과 |
| --- | --- |
| **gemini-3.5-flash-lite** | 채택 · 21회 시도 전부 성공 · 1 \~ 2초 |
| gemini-3.8-flash | 탈락 · 503 · 60초 초과 반복 |
| gemini-3.1-flash-lite | 예비 · 실패 시 자동 전환 |

| 프롬프트 설정 | 내용 |
| --- | --- |
| temperature | 0.2 (규정 도우미 · 경고 보고서) · 0.3 (운행 종료 리포트) |
| 근거 · 범위 | 근거 문단만 사용 · 가까운 규정은 대상 밝혀 안내 · 관계없는 질문만 거절 |
| 말투 | -해요체 · 법령은 단정 X · 사안별 안내 |
| 시간 제한 | 규정 도우미 20초 · 경고 요약 5초 · Agent 30초 ⇒ 늦으면 기본 문장 |
| 호출 최적화 | 1단계는 LLM 호출 X (템플릿) |

**안정성 · 개인정보 장치**

- 얼굴 사진은 Gemini로 보내지 않음 ⇒ 판정 숫자 글자만 전송 (11/26)
- `USE_REAL_AI` · `FALLBACK_ON_ERROR`: 호출 실패 시 템플릿 문장 · 대표 규정 원문 3건 반환
- 주 모델 실패 시 `gemini-3.1-flash-lite`로 자동 전환
- 답변 속 숫자를 근거 · `facts`와 대조 ⇒ 불일치 시 템플릿 교체 (`is_real = false`)

---
# 보안 · 개인정보

| 데이터 | 보관 | 처리 위치 |
| --- | --- | --- |
| 출발 전 얼굴 사진 (5장) | 개인 기준 EAR 계산 직후 삭제 | `/drive/calibrate` |
| 졸음 의심 사진 (취소) | 확인 직후 삭제 | `/detect` (`uploads/tmp/`) |
| 인증번호 | 5 \~ 10분 | 메일 · 전화 인증 |
| 로그인 토큰 | 12시간 (운행 중 ping으로 갱신) | JWT |
| 졸음 확정 사진 · 기록 | 30일 뒤 자동 삭제 | `services/photo_cleanup.py` |

- 외부 전송: Gemini (졸음 판정 수치 · 규정 도우미 질문 · 얼굴 사진 X) · Firebase · 구글 SMTP · Kakao (확정 위치 좌표 · 쉼터 길찾기 출발 위치)
- 미수집: 주행 영상 · 음성 녹음 · 가짜 얼굴 사진

| 접근 통제 | 내용 |
| --- | --- |
| 동의 | 가입 시 사진 · 위치 수집 및 외부 전송 · 보관 동의 필수 (미동의 422) |
| 권한 분리 | 기사 계정의 관리자 API 호출 403 · 연락처는 관리자 전용 API |
| 사진 열람 | 본인 · 관리자만 · 권한 없음 · 미존재 모두 404 · 캐싱 비활성화 |
| 암호화 | 비밀번호 Argon2 단방향 해시 · 비밀 키 `.env` 분리 |
| 관리자 가입 | 등록 사번만 (`ADMIN_EMPLOYEE_NOS`) · 같은 접속 주소 5번 틀리면 10분 잠금 |
| 구글 로그인 | 관리자는 id_token 항상 검증 · 기사는 `FIREBASE_VERIFY` |

## 메일 인증 구조 · 요청 제한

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
    A["<b>앱 · 관리자 웹</b><br/><small>메일 계정 없음</small>"] --> B["<b>우리 서버</b><br/><small>.env 계정 · 횟수 확인</small>"] --> C["<b>구글 SMTP</b><br/><small>TLS · 인증서 검증</small>"] --> D["<b>받은 메일함</b><br/><small>6자리 인증번호</small>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    class A,C,D gray
    class B blue
```

| 요청 제한 | 값 |
| --- | --- |
| 같은 이메일 재요청 | 1분에 1번 (`MAIL_COOLDOWN_SEC`) |
| 같은 이메일 시간당 | 1시간에 5번 (`MAIL_PER_EMAIL_HOURLY`) |
| 서버 전체 하루 | 100통 (`MAIL_DAILY_LIMIT`) |

---
# 설정값 (`config.py`)

| 설정 | 값 | 설명 |
| --- | --- | --- |
| `EAR_THRESHOLD` | 0.23 | 기본 EAR 기준 (10/28 KPI 1️⃣ 0.20 ⇒ 0.23) |
| `CONFIRM_OPEN_MARGIN` | 0.03 | EAR ≥ 기준 + 이 값 ⇒ 확실히 뜸 |
| `CNN_CLOSED_PROB` | 0.4 | CNN 감음 기준 (`eye_cnn_548.pt`) |
| `CALIB_FRAMES` · `CALIB_RATIO` | 5장 · 0.7 | 개인 기준 = 뜬 눈 EAR 중간값 × 0.7 (0.15 \~ 0.25) |
| `WINDOW_MIN` | 10분 (시연 3분) | 졸음 횟수 구간 · 1단계 자동 해제 |
| `DRIVE_LIMIT_MIN` | 120분 (시연 2분) | 연속 운전 휴게 알림 |
| `REST_MIN` · `REST_GRACE_MIN` | 15분 · 15분 | 휴식 인정 시간 · 알림 뒤 휴식 유예 |
| `PING_SEC` | 30초 | 앱 상태 전송 간격 (앱 `pingSec`과 동일) |
| `TOKEN_EXPIRE_MIN` | 12시간 | 운행 중 로그인 끊김 방지 |
| `VOICE_QUIZ_MAX_TRIES` · `LISTEN_SEC` | 2번 · 10초 | 퀴즈 기회 · 듣는 시간 |
| `REPEAT_MIN_SCORE` | 0.7 | 따라 말하기 통과 기준 (KPI 5️⃣ 0.8 ⇒ 0.7) |
| `ADMIN_SIGNUP_MAX_FAILS` · `LOCK_MIN` | 5번 · 10분 | 관리자 사번 알아맞히기 방지 |

---
# 모듈별 상세

> 각 파일 맨 위 주석 = 담당 · 우선순위 · 하는 일 · 이름 약속 (다른 파일이 부르는 함수 이름 · JSON 칸 이름은 변경 금지)

## 라우터 (`routers/`) · `/detect` 처리 순서

| 파일 | 담당 | 우선 | 내용 |
| --- | --- | --- | --- |
| `detect.py` | 박은비 | P0 | `/detect` 졸음 확인 + 운행 API 전체 (start · calibrate · ping · state · wake · rest · resume · end · report) |
| `quiz.py` | 박은비 | P1 | 음성 퀴즈 채점 · 2번 실패 시 단계 +1 · `no_response` 경고 저장 · 퀴즈 종료 사진 |
| `event.py` | 권덕윤 | P0 | 내 경고 목록 · 사진 (본인 · 관리자만) · 처리 상태 변경 |
| `admin.py` | 권덕윤 | P0 | 관리자 경고 · 기사 목록 · 통계 · 사번 가입 · `require_admin` · 카카오 주소 변환 |
| `user.py` | 공통 | P0 | 가입 · 로그인 · 구글 로그인 · 사번 · 전화 · 이메일 인증 · 내 정보 · 프로필 사진 |
| `chat.py` | 장수연 | P2 | 규정 도우미 인사말 · 답변 |
| `rest_area.py` | 장수연 | P2 | 졸음쉼터 도로 거리 · 시간 |

**`/detect` 처리 순서 (`detect.py`)**

| 순서 | 처리 |
| --- | --- |
| ① | 로그인 · 사진 임시 저장 (`uploads/tmp/`) · 휴식 중이면 무시 · 반쯤 감은 눈 (`half`)은 최근 4번 중 3번일 때만 확정 |
| ② | `face_service` 2차 확인 (CNN + EAR) ⇒ 취소면 사진 삭제 후 바로 응답 (AI 호출 X) |
| ③ | `sleep_state`에 졸음 1회 ⇒ 규칙 단계 · facts (10분 졸음 횟수 · 감은 시간 · 운전 시간) |
| ④ | 단계 · 기사 음성 · 요약 = 규칙 템플릿 (`template_summary` · `rule_response`) |
| ⑤ | 확정 사진 `uploads/events/` · DB 1줄 (`guidance` = 기사가 실제로 들은 문장) |
| ⑥ | 2단계 = 음성 퀴즈 1문제 (quiz_id ↔ event_id 연결) · 3단계 = [깨어 있어요] 버튼 |
| ⑦ | 2단계부터 `BackgroundTasks`로 AI 보고서 예약 ⇒ 응답 |
| 응답 뒤 | LLM 요약 ⇒ RAG 규정 ⇒ Agent 보고서 ⇒ 같은 경고의 `summary` · `report` 채움 (약 3 \~ 6초 · 단계 · `guidance` 변경 X) |

- 1단계 = AI 미호출 (첫 졸음 · 무료 한도 보호)
- `reason` 없음 = 사진 1장 테스트 ⇒ 서버 EAR만 판정 (사진 필수)
- 사진 없이 온 의심 (고개를 떨궈 얼굴을 놓침) ⇒ 앱 판단대로 확정 (`method = mlkit`)
- 휴식 중 ([정차했어요] \~ [운행 재개]) `/detect` 미기록 ⇒ 휴식 화면 아래 카메라로 단계가 오르던 문제 해결 (11/03)

## 서비스 (`services/`)

| 파일 | 담당 | 주요 함수 | 상세 |
| --- | --- | --- | --- |
| `face_service.py` | 김세호 | `check_eyes` · `calibrate` · `calibrate_detail` · `check_half` · `cnn_status` | 눈 점 12개 (사진 왼쪽 33 · 160 · 158 · 133 · 153 · 144 / 오른쪽 362 · 385 · 387 · 263 · 373 · 380) ⇒ EAR · CNN · 판정 실패 = 얼굴 없음과 같이 앱 판단대로 · torch · 모델 없으면 EAR만 |
| `eye_preprocess.py` | 김세호 (`crop_eye`) · 장수연 (`prep_eye`) | `crop_eye` · `prep_eye` · `vscale` | 학습 노트북 · 서버 공용 전처리 (`vscale`은 학습 실험 전용) |
| `sleep_state.py` | 김세호 | `start_drive` · `add_sleep` · `set_stage` · `reset` · `facts` · `start_rest` · `add_half` · `set_open_ear` | 기사별 단계 · 10분 졸음 기록 · 개인 기준 · 휴식 시각 · 퀴즈 실패 · 반쯤 감은 눈 4번 중 3번 (서버 메모리) |
| `drive_timer.py` | 박은비 | `start` · `ping` · `rest_done` · `drive_min` · `end` · `last_ping_age` | 연속 운전 = 운행 시작 뒤 ping이 이어진 시간 · ping 15분 끊김 = 앱 끄고 쉰 것으로 보고 0부터 · 2시간 알림 1번 · 15분 미휴식 `rest_overdue` |
| `llm_service.py` | 장수연 | `interpret_situation` · `template_summary` | 숫자만 입력 (사진 X · 11/26) · 1 \~ 2문장 · 요약 속 숫자가 입력과 다르면 템플릿 교체 · 주 모델 1회 + 대체 모델 1회 |
| `rag_service.py` | 장수연 | `search_regulations` · `search_by_text` | 처음 1번 색인 (호 단위 · gemini-embedding-2 · 3072차원) · 경고 = 제45조 고정 + 휴게 규정 2개 · 채팅 = 법령 / 일반 자료 구분 검색 · 실패 시 대표 규정 3개 |
| `agent_service.py` | 박은비 | `generate_response` · `rule_response` · `drive_report_template` | 운행 종료 리포트 문장 (숫자 검사 · 실패 시 템플릿) · 도구 2개 (최근 졸음 기록 · 규정 검색) · 관리자 보고서 5칸 · 단계 바닥 = 천장 = 규칙 단계 (`AGENT_MAX_STEP_UP = 0`) |
| `chat_service.py` | 장수연 | `hello` · `answer` | 근거 안에서만 답변 · 자료 밖 질문 안내 + 근거 카드 숨김 · 안전 검사 (근거에 없는 단위 숫자 · 위험한 정차 안내 차단, 막을 때 제64조 근거가 있으면 법령을 밝힌 안내, v2) · 짧은 후속 질문 = 직전 질문 결합 · 일상어 질문 법령 낱말 덧붙임 (`QUERY_WORDS`) · 법령 없으면 법령만 재검색 · 출처 번호 문장 끝만 · 20초 제한 |
| `voice_quiz_service.py` | 장수연 | `make_quiz` · `check_answer` · `get_quiz` | 따라 말하기 출제 (`repeat_sentences.txt` 100문장) · 공백 · 문장부호 제거 후 유사도 채점 · 채점 문제 삭제 · 덧셈 코드 보존 (미사용) |
| `route_distance_service.py` | 장수연 | `road_distances` · `available` | 카카오모빌리티 자동차 길찾기 · 여러 쉼터 동시 요청 (스레드) · 전체 시간 제한 · 같은 출발점 (약 100m) 결과 캐시 |
| `mail_service.py` | 권덕윤 | `reserve` · `release` · `send_verification_code` · `send_mail` | 표준 `smtplib` · STARTTLS 필수 · 1분 간격 · 1시간 5번 · 하루 100통 · Railway 저가 요금제 SMTP 포트 차단 주의 |
| `employee_service.py` | 전지혜 | `ensure_schema` · `check_employee` · `send_code` · `verify_code` · `use_phone_token` | 사번 명단 · 시연용 사번 자동 입력 · 전화 · 이메일 인증번호 기억 · 인증 표 1회용 |
| `firebase_verify.py` | 권덕윤 | id_token 검증 | 구글 공개 인증서 RS256 서명 · aud (프로젝트) · iss · 만료 · 이메일 / uid 일치 확인 · 추가 패키지 없음 |
| `photo_cleanup.py` | 권덕윤 | `cleanup_old_photos` · `daily_loop` | 30일 지난 경고 사진 삭제 · `photo_path` 비움 · 서버 시작 1번 + 24시간마다 |

## 인증 · DB · 모의 서버 · 메모리 상태

| 파일 | 내용 |
| --- | --- |
| `auth/jwt.py` | `create_access_token` · `decode_access_token` · `get_current_user` (토큰 없음 · 만료 401 · 지워진 사용자 404) |
| `auth/password.py` | `hash_password` · `verify_password` (Argon2) |
| `database/db_connection.py` · `orm.py` | MySQL 연결 (`pool_pre_ping`) · `Base` · `get_db` |
| `models/models.py` | `User` · `SleepEvent` · `Employee` 테이블 정의 |
| `schema/request.py` · `response.py` | Pydantic 요청 · 응답 형식 · 비밀번호 규칙 |
| `main.py` | 라우터 등록 · 눈 판정 모델 · RAG 미리 준비 · 사진 정리 작업 · `/admin.html` 캐시 끄기 · `/health` |
| `static/` | `admin.html` · `admin_login.html` · `admin_signup.html` · `js/api.js` (공통 요청 함수) · 로고 · 파비콘 |

**모의 서버 (`mock_server.py`)**

| 항목 | 내용 |
| --- | --- |
| 목적 | DB · AI 없이 앱 화면 개발 (진짜 서버와 같은 주소 · JSON 칸 이름) |
| 진짜처럼 동작 | 10분 졸음 횟수 ⇒ 규칙 단계 · 올리기만 · 1단계 자동 해제 · 휴식 뒤 재개 · 관리자 조치완료 · 퀴즈 출제 · 채점 · 2번 실패 단계 +1 |
| 가짜 | 눈 판정 · LLM · RAG · Agent (단계별 고정 문장) · JWT 미검사 · DB 대신 메모리 |
| 시간 단축 | 휴식 15분 ⇒ 10초 · 1단계 해제 10분 ⇒ 60초 |
| 개발용 API | `POST /dev/scenario` (`auto` · `normal` · `stage1` \~ `stage3` · `rest_due`) · `GET /dev/state` · `POST /dev/reset` |
| 실행 | `python mock_server.py` ⇒ `http://127.0.0.1:8000/docs` |

**서버 메모리 상태 (재시작 시 초기화)**

| 상태 | 위치 | 재시작 시 |
| --- | --- | --- |
| 단계 · 10분 졸음 기록 | `sleep_state` | DB 경고 기록으로 복원 (조치완료 · 휴식완료 이전 제외) |
| 개인 기준 EAR · 평소 뜬 눈 EAR | `sleep_state` | 다음 운행 눈 기준 측정으로 재설정 |
| 연속 운전 시간 · 휴식 시각 | `drive_timer` · `sleep_state` | 0부터 |
| 출제한 퀴즈 | `voice_quiz_service` | 삭제 ⇒ 앱 404 ⇒ 퀴즈만 종료 |
| 인증번호 · 메일 횟수 | `employee_service` · `mail_service` | 다시 인증 |

---
# 도구 · 배포 · 문제 해결

## 1️⃣ 도구 목록

| 도구 | 용도 |
| --- | --- |
| `mock_server.py` | DB · AI 없이 앱 화면 개발용 모의 서버 (진짜 서버와 같은 응답 모양) |
| `tools/seed_demo.py` | 시연 데이터 입력 |
| `tools/send_test_mail.py` | SMTP 메일 발송 시험 |
| `tools/kpi3_scenarios.py` | KPI 3️⃣ 단계 전환 시나리오 자동 시험 (임시 SQLite · 가짜 AI) |
| `tools/kpi4_rag.py` | KPI 4️⃣ RAG 효과 비교 (질문 CSV는 드라이브) |
| `tools/kpi4_safety.py` | 규정 도우미 안전 검사 시험 (같은 AI 답에 고치기 전 · 후 검사 적용 · AI 없는 selftest) |
| `tools/stt_score.py` | KPI 5️⃣ STT 채점 |
| `tools/check_cnn.py` · `webcam_eye_cnn.py` | CNN 모델 확인 · 웹캠 실시간 확인 |
| `tools/eye_replay.py` · `kpi_frames.py` · `phone_drive_wandb.py` | 영상 재생 · 프레임 정리 (앱 카메라 크기 640×480) · 시연 폰 운행 W&B 기록 |
| `tools/requirements-cnn.txt` | CNN 도구용 torch 설치 목록 |
| `services/photo_cleanup.py --days 7` | 사진 정리 기준 일수 바꿔 수동 실행 (시연 · 시험용) |

## 2️⃣ 배포

- **현재 서버 (1인 고도화)**: Oracle Cloud 무료 VM + Docker Compose · VM에서 `deploy/update.sh` 실행 ([설치 방법](../deploy/README.md))
- **팀 서버 (Railway · 2026.12.26까지)**: 아래 설정으로 `main` 병합 시 자동 배포

- `Procfile`: `uvicorn main:app --host 0.0.0.0 --port $PORT`
- `railpack.json`: OpenCV · MediaPipe 실행용 시스템 패키지 (libgl1 · libglib2.0-0 등)
- 눈 판정 모델 2개 저장소 포함 · torch CPU 버전으로 용량 절약
- 배포 환경에 `.env`와 같은 환경 변수 등록 · `TRUST_X_REAL_IP` 자동 (접속 주소 구분)

### 자주 나는 오류

| 오류 | 원인 · 해결 |
| --- | --- |
| `HMAC key must not be empty` | `SECRET_KEY` 비어 있음 ⇒ 키 생성 후 입력 |
| `Unknown database 'sleep_detector'` | DB 미생성 ⇒ `CREATE DATABASE` |
| `cryptography package is required` | MySQL 8 로그인 방식 ⇒ `cryptography` 설치 확인 |
| `MySQL server has gone away` | 오래 쉰 연결 ⇒ `pool_pre_ping` 적용됨 · 서버 재시작 |
| `/health`의 `eye.loaded: false` | 모델 파일 없음 ⇒ `ml_models/README.md` 참고 |
| 인증 메일 안 감 | 앱 비밀번호 틀림 · 한도 초과 ⇒ 서버 로그의 원인 안내 확인 · `send_test_mail.py` |
| 졸음쉼터 거리가 직선 거리 | 카카오 '자동차 길찾기' 권한 없음 |

### 개발 중 해결한 문제

| 문제 | 해결 |
| --- | --- |
| LLM · RAG · Agent를 모두 거친 뒤 경고 ⇒ 경고 지연 | 단계는 규칙으로 즉시 결정 · AI는 응답 뒤 백그라운드 |
| 7초 제한으로 보고서 끊김 | Agent 30초 · 템플릿 보고서 먼저 저장 |
| 감은 눈에서만 CNN 미작동 | 눈 높이 기준 크롭 ⇒ 눈 폭 기준으로 변경 |
| 서버가 반쯤 감은 눈을 취소 | CNN · EAR 둘 다 [뜸]일 때만 취소 (48.6 ⇒ 22.9%) |
| 시드에 따라 모델 결과 흔들림 | 합격선 먼저 정함 · 두 시드 모두 검증 |
| 일상어 질문 법령 검색 실패 | 검색어에 법령 낱말 추가 (96.7%) |
| 퀴즈에서 틀린 문장도 통과 | 9,900짝 전수 검사 · 22문장 재작성 (36 ⇒ 0짝) |
| 서버 재시작 시 3단계 초기화 | DB 경고 기록으로 단계 복원 · 토큰 갱신 |
| 배포 환경에서 감지 기능 누락 | 필수 시스템 라이브러리 추가 (`railpack.json`) |
| 실제 메일 연동에서만 오류 | 인증 방식 고정 · 로그 폭주 방지 |
| 사진 주소만 알면 누구나 열람 | 로그인 필수 · 본인 / 관리자만 · 나머지 404 |

---
# 폴더 구조

```txt
sleep_detector_api/
├── main.py              서버 시작점 (라우터 등록 · 관리자 웹 · /health)
├── config.py            기준값 · 스위치
├── auth/                JWT · 비밀번호 해시
├── database/            MySQL 연결 · ORM
├── models/              테이블 정의
├── schema/              요청 · 응답 형식 (Pydantic)
├── routers/             API (user · detect · quiz · event · chat · rest_area · admin)
├── services/            판정 · 단계 · 타이머 · AI · 퀴즈 · 메일 · 인증
├── knowledge/           RAG 규정 문서 12개 · 퀴즈 문장 100개 · README.md (문서 목록 · 형식 규칙)
├── ml_models/           eye_cnn_548.pt · face_landmarker.task · README.md (모델 목록)
├── static/              관리자 웹 (admin · 로그인 · 가입 · api.js)
├── uploads/             경고 · 프로필 사진 (GitHub 미포함)
├── tools/               KPI · 시연 스크립트
├── Procfile · railpack.json   Railway 배포
└── mock_server.py       앱 개발용 모의 서버
```
