# 🚛 AI 기반 상용차 운전자 졸음 감지 및 능동형 안전 대응 서비스

![졸음 가드 배너](docs/images/banner.jpg)

> **스마트폰 카메라 1차 분석 + 서버 AI 2차 판정으로 운전자의 졸음을 감지하고, 단계별 경고 · 음성 퀴즈 · 휴게 안내 · 관리자 긴급 대응으로 졸음운전 사고를 예방하는 서비스**

* **배포 주소**: [https://sleep-detector.168-110-15-196.sslip.io](https://sleep-detector.168-110-15-196.sslip.io) (관리자 웹은 주소 뒤에 `/admin`)
* **API 문서(Swagger)**: [https://sleep-detector.168-110-15-196.sslip.io/docs](https://sleep-detector.168-110-15-196.sslip.io/docs)
* **웹 시연판**: [https://kwu-kdt-ai.github.io/sleep-guard/app/](https://kwu-kdt-ai.github.io/sleep-guard/app/) (설치 없이 앱 화면 체험 · 카메라 · 서버 · AI는 흉내 낸 것)
* **팀 프로젝트 v1.1**: [https://github.com/kwu-kdt-ai/sleep_detector/tree/v1.1](https://github.com/kwu-kdt-ai/sleep_detector/tree/v1.1) · [릴리스](https://github.com/kwu-kdt-ai/sleep_detector/releases)
* **개발 기간**: 팀 프로젝트 2026.10.12 \~ 2026.11.26 (6주) · 배포 고도화 2026.12 \~ 진행 중
* **개발 형태**: [팀 프로젝트 (5인)](#3️⃣-팀-프로젝트에서-한-일-5인--v11까지) ⇒ [고도화 (장수연 1인)](#4️⃣-혼자-고도화한-일-장수연--v11-이후)
* **현재 단계**: 웹 시연판 공개 완료 (2026.12.20) · Oracle 서버 공개 완료 (2026.12.20)
* **상세 문서**: [서버 README](sleep_detector_api/README.md) · [앱 README](sleep_detector_app/README.md) · [노트북 README](notebooks/README.md)

---
# 프로젝트 개요

## 1️⃣ 기획 배경

### 주제 선정 배경

| 문제 | 근거 |
| --- | --- |
| 졸음운전은 가장 치명적인 사고 원인 | 사고 100건당 사망자 13.4명 ⇒ 과속의 **1.9배** |
| 사업용 화물차의 높은 위험 | 1만 대당 사망자 3.64명 ⇒ 자가용의 **2.8배** |
| 휴게 규정 확인 수단 부재 | 2시간 운전 후 15분 휴식 규정 존재 · 15분 미만 휴게 응답 **52.3%** · DTG 제출률 50% 미만 |

⇒ 졸음을 **감지하는 데서 끝나지 않고** 경고 · 각성 확인 · 휴게 안내 · 관리자 대응까지 이어지는 서비스 필요

### 화물차 사고 치사율 및 DTG 제출률 추이

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#5b76b8, #d5def2', 'width': 420 }
  }
}}%%
xychart-beta horizontal
    title "사고 100건당 사망자 (명)"
    x-axis ["졸음운전", "주시태만", "과속", "안전거리"]
    y-axis "명" 0 --> 15
    bar [13.4, 0, 0, 0]
    bar [0, 11.4, 7.1, 6.3]
```

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#d5def2, #5b76b8', 'width': 330 }
  }
}}%%
xychart-beta
    title "화물차 1만 대당 사망자 (명)"
    x-axis ["자가용", "사업용"]
    y-axis "명" 0 --> 4
    bar [1.3, 0]
    bar [0, 3.64]
```

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#5b76b8', 'width': 330 }
  }
}}%%
xychart-beta
    title "화물차 DTG 제출률 (%)"
    x-axis ["2023", "2024", "2025", "2026.8"]
    y-axis "%" 0 --> 60
    bar [43.1, 46.8, 49.1, 47.9]
```

### 기존 서비스와의 차이

| 구분 | 졸음 발생 전 | 졸음 발생 시 | 졸음 발생 후 |
| --- | --- | --- | --- |
| 현재 국내 화물차 | 운행기록장치 (DTG) | 차로이탈 경고 | 대응 없음 |
| **졸음 가드** | 개인 눈 기준 측정 · 2시간 휴게 알림 · 휴게 현황 관리자 공유 | 폰 ML Kit 1차 · 서버 CNN + EAR 2차 · 규칙 단계 즉시 경고 | 음성 퀴즈 · 졸음쉼터 안내 · 15분 휴식 · Agent 보고서 · 관리자 조치완료 |

## 2️⃣ 주요 기능

폰 ML Kit가 1차로 졸음을 감지하고 서버 EAR + CNN이 2차로 확인한 뒤, 규칙으로 경고 단계를 즉시 결정. 이를 기반으로 **기사 앱, 서버, 관리자 웹** 세 부분의 기능 제공

### 🚚 기사 앱

> **1차 졸음 감지**

- 폰 ML Kit 실시간 눈 감김 · 고개 숙임 판정
- 의심 순간만 사진 1장 전송

> **단계별 경고**

- 10분 안 졸음 횟수 ⇒ 1 \~ 3단계 화면 · 경고음 · 음성 안내

> **음성 퀴즈**

- 2단계 진입 시 따라 말하기로 각성 확인
- 2번 실패 시 단계 상승

> **휴게 관리**

- 2시간 연속 운전 휴게 알림
- 졸음쉼터 지도
- 15분 휴식 타이머

> **기록 · 도우미**

- 운행 리포트
- 운행 기록 달력
- RAG 규정 도우미 챗봇

### 🖥️ 서버

> **2차 판정**

- MediaPipe EAR + CNN 재확인
- 확실히 뜬 눈만 경고 취소

> **AI 보고서**

- LLM 상황 요약
- RAG 근거 규정
- Agent 관리자 보고서

### 🧑‍💻 관리자 웹

> **긴급 관제**

- 3단계 알림 띠 · 알림음
- 경고 상세
- [조치완료]로 앱 단계 해제

> **기사 관리 · 통계**

- 운행 중 기사
- 누적 경고
- 시간대별 · 주간 추이

## 3️⃣ 팀 프로젝트에서 한 일 (5인 · `v1.1`까지)

> 2026.10.12 \~ 2026.11.26 · 기사 앱 · 서버 · 관리자 웹을 기획부터 시연까지 완성

### 팀원 및 역할

| 이름 | 역할 | 브랜치 | 담당 업무 |
|:---|:---|:---|:---|
| [**박은비**](https://github.com/eunbipark0223-max) | 팀장 | `main` | <ul><li>서버 전체 흐름 (/detect ⇒ AI ⇒ Agent)</li><li>운행 · 퀴즈 API</li><li>TTS · STT</li><li>배포 · 병합</li></ul> |
| [**김세호**](https://github.com/ccanna95168-hash) | 팀원 | `a-face` | <ul><li>앱 ML Kit 판정</li><li>서버 EAR · CNN 확인 및 정확도 측정</li><li>졸음 단계 규칙</li></ul> |
| [**장수연**](https://github.com/syeonris72) | 팀원 | `b-llm` | <ul><li>EDA</li><li>CNN 학습 및 실험</li><li>LLM · RAG</li><li>규정 안내 챗봇</li><li>음성 퀴즈 출제 및 채점</li><li>졸음쉼터 지도</li></ul> |
| [**전지혜**](https://github.com/jihye-jeon2) | 팀원 | `c-app` | <ul><li>앱 UI/UX · 디자인 시스템</li><li>운행 · 경고 · 로그인 화면</li><li>서버 통신</li></ul> |
| [**권덕윤**](https://github.com/dukyoon13) | 팀원 | `d-admin` | <ul><li>DB API</li><li>관리자 웹</li><li>메일 인증 · 개인정보 보호</li><li>앱 개발용 모의 서버</li></ul> |

### 팀 성과

| 항목 | 결과 |
| --- | --- |
| 기능 요구사항 | 10개 전부 구현 |
| KPI | 6개 중 5개 달성 · 주행 소음 속 음성 인식 일부 미달 ([상세](#1️⃣-성능-평가-kpi)) |
| 경고 지연 시간 | 평균 0.21초 (목표 0.5초) |
| 서버 배포 | Railway 자동 배포 |

### 그중 장수연 담당

| 영역 | 한 일 | 결과 |
| --- | --- | --- |
| 눈 판정 CNN | EDA · AI-Hub 안구 움직임 영상 데이터로 학습 · 모델 비교 실험 | 반쯤 감은 눈 포함 정확도 **94.2%** |
| LLM · RAG | 규정 문서 검색 · 근거 번호가 붙는 규정 안내 챗봇 | 정답률 16% ⇒ **94%** · 지어낸 조항 26 ⇒ **0** |
| 음성 퀴즈 | 문장 출제 · 채점 규칙 | 틀린 문장이 통과하는 짝 36 ⇒ **0** |
| 졸음쉼터 지도 | 카카오맵 표시 · 도로 거리순 안내 | 휴게 안내 화면에 적용 |

## 4️⃣ 혼자 고도화한 일 (장수연 · `v1.1` 이후)

> 2026.12 \~ 진행 중 · 팀 서버 종료 뒤에도 쓸 수 있고, 폰 없이도 볼 수 있게 만드는 작업

### 고도화 배경

| 문제 | 영향 |
| --- | --- |
| 팀 서버(Railway) 운영이 2026.12.26까지 | 서버가 멈추면 앱 로그인부터 불가 |
| 시연에 안드로이드 폰과 APK 설치 필요 | 폰이 없으면 앱을 보여 줄 수 없음 |
| 릴리스 파일 이름의 한글 누락 (`01_.zip`) | 어떤 파일인지 알 수 없음 |

### 팀 버전과 달라진 점

| 구분 | 팀 프로젝트 `v1.1` | 1인 고도화 | 작업 |
| --- | --- | --- | --- |
| 서버 | Railway | Oracle 무료 ARM VM · Docker Compose (API + CNN · MySQL) · HTTPS 자동 발급 | [#3](https://github.com/kwu-kdt-ai/sleep_detector/pull/3) · [#6](https://github.com/kwu-kdt-ai/sleep_detector/pull/6) |
| 앱 시연 | 안드로이드 폰 + APK | 실제 앱 화면을 브라우저에서 실행하는 [웹 시연판](https://kwu-kdt-ai.github.io/sleep-guard/app/) · 1 \~ 3단계 경고 체험 | [#4](https://github.com/kwu-kdt-ai/sleep_detector/pull/4) |
| 자동 검사 | 없음 | GitHub Actions로 x86 · ARM 서버 실행 · CNN 계산 · DB 연결 · 시연판 빌드 확인 | [#3](https://github.com/kwu-kdt-ai/sleep_detector/pull/3) · [#4](https://github.com/kwu-kdt-ai/sleep_detector/pull/4) |
| 로그인 · 메일 | 팀 Firebase · 메일 설정 | 새 서버용 Firebase 프로젝트 · 허용 주소 · 인증 메일 연결 | 서버 설정 |
| 관리자 웹 | 가입 화면 입력 칸 테두리 잘림 | 컴퓨터 · 휴대폰 너비에서 온전히 표시 | [#7](https://github.com/kwu-kdt-ai/sleep_detector/pull/7) |
| 릴리스 | 제출 zip 6개 | 설치 파일(`v1.1`)과 [최종 제출본](https://github.com/kwu-kdt-ai/sleep_detector/releases/tag/submission-2026-12-18) 분리 · SHA-256 확인값 | [릴리스](https://github.com/kwu-kdt-ai/sleep_detector/releases) |

### 고도화 서버 구조

무료 VM 한 대에서 팀의 두 프로젝트(졸음 가드 · [따릉이](https://github.com/kwu-kdt-ai/seoul_bike))를 주소로 나눠 함께 운영

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'lineColor': '#94a3b8',
    'edgeLabelBackground': '#ffffff',
    'clusterBkg': '#f8fafc',
    'clusterBorder': '#cbd5e1'
  },
  'flowchart': { 'wrappingWidth': 500 }
}}%%
flowchart LR
    U["<b>사용자</b><br/><small>관리자 웹 · API</small>"] -->|HTTPS| C
    subgraph VM["Oracle 무료 VM (ARM · 2코어 · 12GB)"]
        C["<b>Caddy</b><br/><small>인증서 자동 발급 · 주소별 연결</small>"]
        C -->|sleep-detector 주소| S["<b>졸음 가드 API</b><br/><small>FastAPI · CNN · RAG</small>"]
        C -->|seoul-bike 주소| B["<b>따릉이</b><br/><small>별도 저장소</small>"]
        S --> D[("<b>MySQL</b>")]
    end
    W["<b>웹 시연판</b><br/><small>GitHub Pages · 서버 없이 동작</small>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    class U,C,B,D,W gray
    class S blue
```

### 서버 실측 (서버를 켠 직후)

| 항목 | x86 (GitHub Actions) | ARM (GitHub Actions) | 실제 Oracle VM |
| --- | --- | --- | --- |
| API 메모리 (CNN 포함) | 457MB | 507MB | 511MB |
| MySQL 메모리 | 195MB | 196MB | 200MB |

### 고도화 트러블슈팅

| 문제 | 해결 |
| --- | --- |
| 무료 VM 한도를 따릉이가 이미 모두 사용 | 새 VM 대신 한 VM을 공유 · Caddy가 주소별로 연결 |
| 카메라 · 마이크 · 서버가 없는 브라우저에서 앱 실행 | 화면 · 판정 규칙은 앱 코드 그대로 · 폰 기능과 서버만 가상으로 교체 |
| 화면을 돌리면 시연 앱이 처음부터 다시 시작 | 휴대폰 틀이 바뀌어도 앱 상태 유지 |
| 한 프로젝트의 설정이 다른 프로젝트를 멈출 위험 | 접속 설정을 파일로 분리 · 설정이 잘못되면 쓰던 설정 유지 |

### 남은 일

- 배포된 APK는 아직 Railway 서버에 연결 ⇒ 새 서버 주소로 다시 빌드 필요
- 새 서버 DB는 빈 상태로 시작 ⇒ 팀 서버의 계정 · 기록은 옮기지 않음
- 웹 시연판은 실제 졸음을 감지하지 않음 · 실제 휴대폰 브라우저 시험 필요

## 5️⃣ 기술 스택

### **기사 앱(Mobile)**

- ![Flutter](https://img.shields.io/badge/Flutter-3.44-555555?style=flat-square&logo=flutter&logoColor=white&labelColor=02569B) ![Dart](https://img.shields.io/badge/Dart-SDK-555555?style=flat-square&logo=dart&logoColor=white&labelColor=0175C2) — 운전자 앱
- ![ML Kit](https://img.shields.io/badge/ML%20Kit-Face%20Detection-555555?style=flat-square&logo=google&logoColor=white&labelColor=4285F4) — 1차 졸음 판정 (눈 감김 · 고개 숙임)
- ![flutter_tts](https://img.shields.io/badge/flutter__tts-TTS-555555?style=flat-square&logo=flutter&logoColor=white&labelColor=0277BD) ![speech_to_text](https://img.shields.io/badge/speech__to__text-STT-555555?style=flat-square&logo=dart&logoColor=white&labelColor=1565C0) — 음성 안내 · 음성 퀴즈
- ![Kakao Map](https://img.shields.io/badge/Kakao%20Map-WebView-555555?style=flat-square&logo=kakao&logoColor=black&labelColor=FFCD00) — 졸음쉼터 지도

### **API 서버(Backend)**

- ![Python](https://img.shields.io/badge/Python-3.11-555555?style=flat-square&logo=python&logoColor=white&labelColor=3776AB) ![FastAPI](https://img.shields.io/badge/FastAPI-0.115-555555?style=flat-square&logo=fastapi&logoColor=white&labelColor=009688) — REST API 서버
- ![OpenCV](https://img.shields.io/badge/OpenCV-Vision-555555?style=flat-square&logo=opencv&logoColor=white&labelColor=5C3EE8) ![MediaPipe](https://img.shields.io/badge/MediaPipe-Face%20Landmarker-555555?style=flat-square&logo=google&logoColor=white&labelColor=0097A7) — 서버 2차 판정 (EAR · 눈 자르기)
- ![JWT](https://img.shields.io/badge/JWT-Auth-555555?style=flat-square&logo=jsonwebtokens&logoColor=white&labelColor=222222) — 인증 토큰

### **인증**

- ![Firebase](https://img.shields.io/badge/Firebase-Auth-555555?style=flat-square&logo=firebase&logoColor=black&labelColor=FFCA28) ![Google](https://img.shields.io/badge/Google-OAuth%20%2F%20id__token-555555?style=flat-square&logo=google&logoColor=white&labelColor=4285F4) — 구글 로그인 · id_token 검증
- ![Argon2](https://img.shields.io/badge/Argon2-Password%20Hash-555555?style=flat-square&logo=jsonwebtokens&logoColor=white&labelColor=2B2D42) — 비밀번호 해시
- ![Gmail SMTP](https://img.shields.io/badge/Gmail-SMTP-555555?style=flat-square&logo=gmail&logoColor=white&labelColor=EA4335) — 메일 인증

### **데이터베이스**

- ![MySQL](https://img.shields.io/badge/MySQL-8-555555?style=flat-square&logo=mysql&logoColor=white&labelColor=4479A1) — 계정 · 졸음 경고 · 인증 사번
- ![ChromaDB](https://img.shields.io/badge/ChromaDB-Vector%20DB-555555?style=flat-square&logo=googlegemini&logoColor=white&labelColor=4264D2) — RAG 규정 벡터 DB

### **AI 모델**

- ![PyTorch](https://img.shields.io/badge/PyTorch-ResNet18-555555?style=flat-square&logo=pytorch&logoColor=white&labelColor=EE4C2C) ![Colab](https://img.shields.io/badge/Colab-T4-555555?style=flat-square&logo=googlecolab&logoColor=black&labelColor=F9AB00) — 눈 판정 CNN 학습
- ![Gemini](https://img.shields.io/badge/Gemini-RAG%20·%20Agent-555555?style=flat-square&logo=googlegemini&logoColor=white&labelColor=4264D2) ![Gemini 3.5 flash-lite](https://img.shields.io/badge/Gemini%203.5-flash--lite-555555?style=flat-square&logo=googlegemini&logoColor=white&labelColor=0288D1) — LLM 상황 요약 · RAG 답변 · Agent 보고서
- ![gemini-embedding-2](https://img.shields.io/badge/gemini--embedding--2-Embedding-555555?style=flat-square&logo=googlegemini&logoColor=white&labelColor=00897B) — RAG 임베딩

### **관리자 웹(Frontend)**

- ![HTML5](https://img.shields.io/badge/HTML5-Web-555555?style=flat-square&logo=html5&logoColor=white&labelColor=E34F26) ![JavaScript](https://img.shields.io/badge/JavaScript-ES6-555555?style=flat-square&logo=javascript&logoColor=black&labelColor=F7DF1E) — 관리자 웹 (`admin.html` · `api.js`)

### **외부 API 및 데이터**

- ![Kakao Mobility](https://img.shields.io/badge/Kakao%20Mobility-길찾기%20API-555555?style=flat-square&logo=kakao&logoColor=black&labelColor=FFCD00) — 졸음쉼터까지 도로 거리 · 시간
- ![공공데이터포털](https://img.shields.io/badge/공공데이터-졸음쉼터-555555?style=flat-square&logo=google&logoColor=white&labelColor=0052A4) — 졸음쉼터 위치
- ![AI-Hub](https://img.shields.io/badge/AI--Hub-Dataset-555555?style=flat-square&logo=google&logoColor=white&labelColor=1E40AF) ![MRL](https://img.shields.io/badge/MRL-Eye%20Dataset-555555?style=flat-square&logo=google&logoColor=white&labelColor=334155) — 눈 판정 학습 데이터
- ![국가법령정보센터](https://img.shields.io/badge/국가법령정보센터-법령%20데이터-555555?style=flat-square&logo=google&logoColor=white&labelColor=0F766E) — RAG 규정 문서

### **협업 및 배포**

- ![GitHub](https://img.shields.io/badge/GitHub-Repo-555555?style=flat-square&logo=github&logoColor=white&labelColor=181717) — 브랜치별 개발 · 병합
- ![Railway](https://img.shields.io/badge/Railway-Deploy-555555?style=flat-square&logo=railway&logoColor=white&labelColor=222222) — 자동 빌드 · 배포 (팀 프로젝트)
- ![Oracle Cloud](https://img.shields.io/badge/Oracle%20Cloud-ARM%20VM-555555?style=flat-square&labelColor=C74634) ![Docker](https://img.shields.io/badge/Docker-Compose-555555?style=flat-square&logo=docker&logoColor=white&labelColor=2496ED) ![Caddy](https://img.shields.io/badge/Caddy-HTTPS-555555?style=flat-square&logo=caddy&logoColor=white&labelColor=1F88C0) ![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-CI-555555?style=flat-square&logo=githubactions&logoColor=white&labelColor=2088FF) — 서버 배포 · 자동 검사 (1인 고도화)
- ![Weights & Biases](https://img.shields.io/badge/W%26B-Experiment-555555?style=flat-square&logo=weightsandbiases&logoColor=black&labelColor=FFBE00) — 실험 숫자 기록
- ![Notion](https://img.shields.io/badge/Notion-Docs-555555?style=flat-square&logo=notion&logoColor=white&labelColor=111111) — 일정 · 회의 · 결정 기록
- ![Slack](https://img.shields.io/badge/Slack-Chat-555555?style=flat-square&logo=slack&logoColor=white&labelColor=4264D2) — 소통

---
# API 설계 및 데이터베이스

## 1️⃣ 시스템 아키텍처

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'lineColor': '#94a3b8',
    'edgeLabelBackground': '#ffffff',
    'clusterBkg': '#f8fafc',
    'clusterBorder': '#cbd5e1'
  },
  'flowchart': { 'wrappingWidth': 500 }
}}%%
flowchart LR
    subgraph APP["운전자 앱 (Flutter)"]
        A1["<b>① 졸음 감지</b><br/><small>카메라 · ML Kit 1차 판정 · 개인 기준</small>"]
        A2["<b>② 운행 관리</b><br/><small>운행 시작 · 종료 · 연속 운전 시간</small>"]
        A3["<b>③ 음성 응답</b><br/><small>STT 퀴즈 정답 · 기사 음성 보고</small>"]
        A4["<b>④ 단계별 경고</b><br/><small>경고 단계별 화면 · TTS 안내</small>"]
        A5["<b>⑤ 부가 기능</b><br/><small>졸음쉼터 지도 · 규정 도우미 채팅</small>"]
    end
    subgraph API["API 서버 (FastAPI)"]
        R["<b>라우터</b><br/><small>/detect · /drive · /quiz · /chat · /admin<br/>/events · /users · /rest-areas</small>"]
        S1["<b>① 판정</b><br/><small>face_service<br/>EAR + CNN · 눈 자르기</small>"]
        S2["<b>② 단계 관리</b><br/><small>sleep_state<br/>단계 · 운전 시간</small>"]
        S3["<b>③ AI 판단</b><br/><small>llm · rag · agent<br/>요약 · 규정 · 결정</small>"]
        S4["<b>④ 부가 기능</b><br/><small>voice_quiz · chat<br/>퀴즈 채점 · 규정 안내</small>"]
        R --> S1 & S2 & S3 & S4
    end
    A1 -->|의심 사진| R
    A2 -->|30초 ping| R
    A3 -->|퀴즈 답| R
    R -->|경고 · 퀴즈| A4
    A5 -->|규정 질문| R
    S3 -->|요약 · 검색| GM["<b>Gemini</b><br/><small>LLM · 임베딩</small>"]
    S4 -->|쉼터 순위| KK["<b>카카오모빌리티</b><br/><small>도로 거리 · 시간</small>"]
    R -->|저장 · 복원| DB[("<b>MySQL</b><br/><small>계정 · 졸음 경고 · 인증 사번</small>")]
    DB -->|조회 · 조치| ADM["<b>관리자 웹</b><br/><small>admin.html</small>"]
    FB["<b>Firebase</b><br/><small>Authentication · 구글 로그인</small>"]
    APP -->|구글 로그인| FB
    ADM -->|구글 로그인| FB
    R -->|id_token 검증| FB
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    classDef yellow fill:#faf3dc,stroke:#d9b85c,stroke-width:1.5px,color:#1e293b
    class A1,A2,A3,A4,A5,GM,KK,DB,FB gray
    class R,S1,S2,S3,S4 blue
    class ADM yellow
```

### **시스템 전체 흐름**

> **앱 1차 판정 → 서버 2차 판정 → 규칙 단계 결정 → 앱 경고 → AI 보고서 → 관리자 웹**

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
    A["<b>① 앱 1차 판정</b><br/><small>ML Kit 실시간<br/>감김 1.5초 · PERCLOS 15% · 숙임 3초</small>"]
    B["<b>② 서버 2차 판정</b><br/><small>EAR + CNN<br/>둘 다 확실히 뜸 ⇒ 취소</small>"]
    C["<b>③ 규칙 단계 결정</b><br/><small>10분 안 졸음 횟수<br/>⇒ 1 ~ 3단계 (0.1초 미만 응답)</small>"]
    D["<b>④ 앱 경고</b><br/><small>화면 · 음성<br/>2단계 퀴즈 · 3단계 잠금</small>"]
    E["<b>⑤ AI 보고서</b><br/><small>2단계부터 백그라운드<br/>LLM · RAG · Agent</small>"]
    F["<b>⑥ 관리자 웹</b><br/><small>긴급 알림 · 보고서<br/>[조치완료] ⇒ 0단계</small>"]
    A -->|의심 사진 1장| B -->|졸음 확정| C --> D
    C --> E --> F
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    classDef blue fill:#e8eefb,stroke:#5b76b8,stroke-width:1.5px,color:#1e293b
    class A,D,F gray
    class B,C,E blue
```

1. **앱 1차 판정**: ML Kit 실시간 판정 (감김 1.5초 · PERCLOS 15% · 숙임 3초) ⇒ 의심 사진 1장 전송
2. **서버 2차 판정**: EAR + CNN ⇒ 둘 다 확실히 뜸이면 취소 · 아니면 졸음 확정
3. **규칙 단계 결정**: 10분 안 졸음 횟수 ⇒ 1 \~ 3단계 (0.1초 미만 응답)
4. **앱 경고**: 화면 · 음성 · 2단계 퀴즈 · 3단계 잠금
5. **AI 보고서**: 2단계부터 백그라운드에서 LLM · RAG · Agent
6. **관리자 웹**: 긴급 알림 · 보고서 · [조치완료] ⇒ 0단계

> 경고 단계는 AI가 아닌 **규칙**으로 즉시 결정 · AI는 응답 뒤 보고서만 작성 ⇒ 경고 지연 방지

### **경고 단계**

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
    S0["<b>0단계</b><br/><small>정상</small>"]
    S1["<b>1단계 주의</b><br/><small>알림 + 음성</small>"]
    S2["<b>2단계 휴식 권고</b><br/><small>음성 퀴즈 · 쉼터 안내</small>"]
    S3["<b>3단계 긴급</b><br/><small>잠금 경고 화면 · 관리자 알림</small>"]
    S0 -->|10분 내 1회| S1 -->|10분 내 2회| S2 -->|3회 · 퀴즈 2번 실패| S3
    S1 -.->|10분 졸음 없음| S0
    S2 -.->|휴식 15분| S1
    S3 -.->|관리자 조치완료| S0
    classDef green fill:#e7f4ec,stroke:#529e6c,stroke-width:1.5px,color:#1e293b
    classDef yellow fill:#faf3dc,stroke:#d9b85c,stroke-width:1.5px,color:#1e293b
    classDef orange fill:#faece0,stroke:#d98a4e,stroke-width:1.5px,color:#1e293b
    classDef red fill:#f9e6e6,stroke:#c95b5b,stroke-width:1.5px,color:#1e293b
    class S0 green
    class S1 yellow
    class S2 orange
    class S3 red
```

## 2️⃣ ERD(Entity-Relationship Diagram)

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

### **주요 핵심 테이블**

| 테이블 | 설명 | 주요 컬럼 |
| :--- | :--- | :--- |
| `users` | 기사 · 관리자 계정 | `id`, `email`, `role`(user / admin), `provider`(email / google), `phone`, `vehicle_no`, `emp_no` |
| `sleep_events` | 졸음 경고 기록 | `id`, `user_id`(FK), `stage`(1 \~ 3), `method`(ear / cnn / mlkit), `reason`, `summary`, `report`, `status` |
| `employees` | 가입 가능한 사번 목록 | `emp_no`(PK), `name` |

### **주요 테이블 관계**

- `users` **1 : N** `sleep_events` (한 기사에게 여러 졸음 경고 기록)
- `employees` **1 : 0..1** `users` (사번 확인 후 가입)
- 운행 중 상태 (단계 · 10분 졸음 기록 · 개인 기준 EAR · 휴식 시각 · 퀴즈 실패 횟수) = 서버 메모리 · 서버 재시작 시 DB 경고 기록으로 복원

## 3️⃣ API 문서

**`/docs`** 에서 전체 확인 가능 · 🔒 = JWT 토큰 필요 · 응답 형식 · 오류 코드는 [서버 README](sleep_detector_api/README.md)

### 주요 엔드포인트

> **🔓 기본 · 회원 가입 · 로그인 (`routers/user.py`)**

| 메서드 | 경로 | 설명 |
| --- | --- | --- |
| GET | `/` | 서버 안내 |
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

> **🔒 내 정보**

| 메서드 | 경로 | 설명 |
| --- | --- | --- |
| GET · PATCH | `/users/me` | 내 정보 조회 · 이름 · 전화번호 · 차량번호 수정 |
| PUT | `/users/me/password` | 비밀번호 변경 (지금 비밀번호 확인) |
| POST | `/users/me/email/request` · `/users/me/email/confirm` | 이메일 변경 (비밀번호 확인 ⇒ 새 이메일 인증) |
| POST · GET · DELETE | `/users/me/photo` | 프로필 사진 |

> **🔒 운행 · 감지 (`routers/detect.py`)**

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

> **🔒 음성 퀴즈 · 경고 기록 · 규정 도우미 · 졸음쉼터**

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

> **🔒 관리자 (`routers/admin.py`)**

| 메서드 | 경로 | 설명 |
| --- | --- | --- |
| POST | `/admin/signup/check` | 관리자 가입 1단계: 등록 사번 (`ADMIN_EMPLOYEE_NOS`) · 미가입 확인 |
| POST | `/admin/signup` | 관리자 가입 2단계: `role=admin` 계정 생성 (같은 접속 주소 5번 틀리면 10분 잠금) |
| GET | `/admin/events` | 전체 경고 목록 |
| GET | `/admin/users` | 기사 목록 |
| GET | `/admin/stats/stage` | 단계별 통계 |
| GET | `/admin/stats/hourly` | 시간대별 통계 |

---
# AI 모델 및 성능 평가

## 1️⃣ 성능 평가 (KPI)

| KPI | 목표 | 결과 | 판정 |
| --- | --- | --- | --- |
| 1️⃣ 눈 판정 정확도 | 판정 방식 비교 후 채택 · 진짜 졸음 오취소 0건 | CNN (AI-Hub 안구 움직임 영상 데이터) 반쯤 감은 눈 포함 **94.2%** · 오취소 0/159 | ✅ 달성 |
| 2️⃣ 경고 지연 시간 | 졸음 의심 ⇒ 경고 0.5초 이내 | 평균 **0.21초** · 최대 0.26초 (20/20) | ✅ 달성 |
| 3️⃣ 단계 전환 정확도 | 필수 시나리오 12개 전부 통과 | **12/12** (+ 추가 16개 통과) | ✅ 달성 |
| 4️⃣ RAG 도입 효과 | 지어낸 조문 0건 · 정답률 향상 | 정답률 16% ⇒ **94%** · 지어낸 조항 26 ⇒ **0** | ✅ 달성 |
| 5️⃣ 음성 인식 | 주행 소음 속 90% 이상 | 조용한 곳 **95%** · 주행 소음 **67%** | ⚠️ 일부 미달 |
| 6️⃣ 서버 전송량 | 1초마다 전송 대비 90% 감소 | 1,800장 ⇒ 180장 · 81.4MB ⇒ 8.1MB (**90% ↓**) | ✅ 달성 |

## 2️⃣ 눈 판정 정확도

### 판정 방식 비교

| 판정 방식 | 완전히 감음 | 반쯤 감은 눈 포함 |
| --- | --- | --- |
| 앱 EAR (0.2 미만) | 71.1% | 64.9% |
| 앱 ML Kit (0.4 미만) | 100% | 88.8% |
| 서버 EAR (0.23 미만) | 100% | 89.6% |
| CNN (MRL Eye Dataset) | 100% | 90.1% |
| **CNN (AI-Hub 안구 움직임 영상 데이터) · 채택** | **100%** | **94.2%** |

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#d5def2, #5b76b8', 'width': 420 }
  }
}}%%
xychart-beta horizontal
    title "졸음 놓친 비율 (%)"
    x-axis ["앱 EAR", "앱 ML Kit", "CNN(미세조정)", "서버 EAR", "CNN(MRL Eye)", "CNN(AI-Hub 안구 움직임)"]
    y-axis "%" 0 --> 80
    bar [70.1, 22.4, 22, 20.9, 19.8, 0]
    bar [0, 0, 0, 0, 0, 11.6]
```

- 측정 데이터: 팀 사진 · 영상 428장 (학습 미사용)
- 지표: 균형 정확도 = (감음 재현율 + 뜸 재현율) ÷ 2
- 결과 반영: 앱 = ML Kit 확률 · 서버 = EAR + CNN (AI-Hub 안구 움직임 영상 데이터) 이중 확인
- 서버 취소 규칙 안정성: 감은 눈 잘못 취소 **0/159** · AI-Hub 안구 움직임 영상 데이터 감은 눈 잘못 취소 0/900

### 조건별 결과

| 조건 | 결과 | 대응 |
| --- | --- | --- |
| 고개 숙임 | 뜬 눈 10장 감음 오판 | 앱 고개 숙임 규칙 (평소보다 6° · 3초) |
| 고개 돌림 | 20장 중 1장 오판 | 서버 2차 판정에서 취소 |
| 선글라스 + 감은 눈 | 10장 중 2장만 의심 | 남은 한계 |
| 마스크 | 40장 중 8장 판정 불가 | 3초 카메라 안내 · 6초 재전송 |

## 3️⃣ 경고 지연 시간

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#5b76b8, #d5def2', 'width': 420 }
  }
}}%%
xychart-beta horizontal
    title "경고 지연 시간 (초)"
    x-axis ["목표", "실제 평균", "사진 변환", "서버 왕복", "화면"]
    y-axis "초" 0 --> 0.5
    bar [0.5, 0.21, 0, 0, 0]
    bar [0, 0, 0.1, 0.07, 0.05]
```

- 측정: 실제 서버 · 갤럭시 S10 · 20회 · 폰 밀리초 자동 기록 (1차 판정 제외)
- 결과: 평균 0.21초 · 최대 0.26초 · 20/20 통과
- 가장 긴 구간: 사진 변환 (카메라 프레임 ⇒ jpg)

## 4️⃣ 단계 전환 정확도

| 구분 | 필수 시나리오 (12개) |
| --- | --- |
| 단계 올라가기 | 졸음 1번 ⇒ 1단계 · 10분 내 2번 ⇒ 2단계 · 10분 안 3번 ⇒ 3단계 |
| 단계 내려가기 | 10분 졸음 없음 1단계 ⇒ 0단계 · 15분 휴식 2단계 ⇒ 1단계 · 15분 전 출발 ⇒ 거절 · 관리자 조치 3단계 ⇒ 0단계 |
| 운전 시간 · 퀴즈 | 2시간 운전 ⇒ 휴식 알림 · 퀴즈 통과 ⇒ 단계 유지 · 퀴즈 2번 실패 ⇒ 한 단계 상승 |
| 잘못된 경고 막기 | 짧은 깜빡임 ⇒ 취소 · 얼굴 없는 사진 ⇒ 취소 |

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
    A["<b>① 채점 기준 정의</b><br/><small>시나리오별 정답 단계</small>"] --> B["<b>② 가상 기사 생성</b><br/><small>독립 테스트 계정</small>"] --> C["<b>③ 시나리오 전송</b><br/><small>졸음 · 정차 · 퀴즈 요청</small>"] --> D["<b>④ 응답 수신</b><br/><small>단계 · 출발 거절 · 로그 건수</small>"] --> E["<b>⑤ 자동 대조</b><br/><small>정답과 100% 일치 시 통과</small>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    class A,B,C,D,E gray
```

- 시험 도구: `tools/kpi3_scenarios.py` (임시 SQLite · 가짜 AI) · 결과 12/12 통과

## 5️⃣ RAG 도입 효과

| 비교 | LLM만 | LLM + RAG |
| --- | --- | --- |
| 지어낸 조항 (답 159개 중) | 26개 | **0개** |
| 자료로 답할 질문 정답률 | 16% | **94%** |
| 범위 외 질문 [모름] 응답 | 38% | 74% |
| 자료 밖 질문 오답 | 12개 | 2개 |
| 근거 표시 | 출처 없음 | 근거 번호 [n] · 규정 카드 · 출처 배지 |

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#d5def2, #5b76b8', 'width': 400 }
  }
}}%%
xychart-beta
    title "자료로 답할 질문 정답률 (%)"
    x-axis ["LLM만", "LLM + RAG"]
    y-axis "%" 0 --> 100
    bar [16, 0]
    bar [0, 94]
```

- 시험: 53문항 (자료 안 21 · 밖 32) × 2조건 × 3번 · 조건 가린 채 채점 후 직접 검토
- LLM만 사용 시 예: 삭제된 「시행규칙 제21조의3」 인용 · 택시 [4시간마다 30분] 같은 없는 규정 생성

## 6️⃣ 음성 인식

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#5b76b8', 'width': 420 }
  }
}}%%
xychart-beta
    title "주행 소음 속 통과율 (%)"
    x-axis ["첫 시험", "대책 적용", "덧셈 제외"]
    y-axis "%" 0 --> 100
    bar [64, 66, 67]
```

| 항목 | 내용 |
| --- | --- |
| 채점 | 폰이 들은 글자와 정답 문장 비교 · 70% 이상 같으면 통과 |
| 조용한 곳 | **95%** (달성) |
| 주행 소음 | **67%** (목표 90% 미달) |
| 적용한 대책 | 듣는 시간 7초 ⇒ 10초 · 오류 시 다시 듣기 · 기준 80% ⇒ 70% · 덧셈 문제 제외 |

- 미달 영향: 깨어 있어도 인식 실패 시 퀴즈 실패 ⇒ 단계 상승 가능 · 소음 환경 추가 시험 필요

## 7️⃣ 서버 전송량

```mermaid
%%{init: {
  'theme': 'base',
  'themeVariables': {
    'fontFamily': 'Pretendard, -apple-system, BlinkMacSystemFont, sans-serif',
    'xyChart': { 'backgroundColor': 'transparent', 'plotColorPalette': '#d5def2, #5b76b8', 'width': 420 }
  }
}}%%
xychart-beta horizontal
    title "30분 운행 사진 수 (장)"
    x-axis ["1초마다 전송", "졸음 가드"]
    y-axis "장" 0 --> 2000
    bar [1800, 0]
    bar [0, 180]
```

- 측정: mock 서버 · 30분 운행
- 방식: 의심 순간 1장 + 반쯤 감은 눈 확인용 10초마다 1장
- 결과: 180장 · 8.1MB (비교 81.4MB) ⇒ **90% 감소**

---

## 화면 구현

### 🚚 기사 앱

![기사 앱](docs/images/app_main.png)

> **홈 · 운행 준비**

![홈 · 운행 준비](docs/images/app_home.png)

> **단계별 경고**

![단계별 경고](docs/images/app_stage.png)

> **휴식 · 리포트**

![휴식 · 리포트](docs/images/app_rest.png)

> **기록 · 쉼터 · 도우미**

![기록 · 쉼터 · 도우미](docs/images/app_etc.png)

### 🧑‍💻 관리자 웹

> **실시간 관제 대시보드 · 3단계 긴급 알림 · 기사별 운행 및 경고 이력 관리**

![관리자 웹](docs/images/web_main.png)

> **로그인 · 관리자 가입**

![로그인 · 관리자 가입](docs/images/web_login.png)

> **홈 · 긴급 알림**

![홈 · 긴급 알림](docs/images/web_home.png)

> **졸음 경고 · AI 분석**

![졸음 경고 · AI 분석](docs/images/web_detail.png)

> **통계 · 기사 관리 · 내 정보**

![통계 · 기사 관리 · 내 정보](docs/images/web_stats.png)

### 📄 API 문서 (Swagger)

![Swagger 목록](docs/images/swagger_list.png)
![Swagger 상세](docs/images/swagger_detail.png)

---

## 설치 및 실행

```bash
git clone https://github.com/kwu-kdt-ai/sleep_detector.git

# 서버
cd sleep_detector/sleep_detector_api
py -3.11 -m venv venv
venv\Scripts\activate
pip install -r requirements.txt      # torch CPU 포함
copy .env.example .env               # DB · SECRET_KEY · GEMINI_API_KEY · SMTP 등 입력
python main.py                       # http://127.0.0.1:8000/docs

# 앱
cd ../sleep_detector_app
flutter pub get
flutter run
```

| 준비물 | 내용 |
| --- | --- |
| MySQL | 빈 DB `sleep_detector` (utf8mb4) · 테이블은 서버 시작 시 자동 생성 |
| 눈 판정 모델 | `eye_cnn_548.pt` · `face_landmarker.task` = 저장소 포함 |
| `google-services.json` | GitHub 미포함 · 팀 드라이브 공유 |
| 실기기 실행 | `flutter run --dart-define=API_BASE_URL=http://(PC IP):8000` (에뮬레이터 기본 `10.0.2.2:8000`) |
| 구글 로그인 | Firebase에 내 PC SHA-1 등록 (Gradle `signingReport`) |

> ML Kit · STT는 에뮬레이터에서 부정확 ⇒ 안드로이드 실기기 시험 필수 · 환경 변수 · 오류 해결은 [서버 README](sleep_detector_api/README.md) · [앱 README](sleep_detector_app/README.md)

## 배포 환경 및 설정

- **현재 서버 (1인 고도화)**: Oracle Cloud 무료 VM + Docker — VM에서 `deploy/update.sh`를 실행해 다시 배포 ([설치 방법](deploy/README.md))
- **팀 서버**: Railway (2026.12.26까지 운영) — `main`에 병합되면 자동 빌드 · 배포 ([브랜치 전략 · 배포](#브랜치-전략--배포) 참고)
- **실행 명령 (Railway)**: `Procfile` = `uvicorn main:app --host 0.0.0.0 --port $PORT`
- **시스템 패키지 (Railway)**: `railpack.json` = OpenCV · MediaPipe 실행용 (libgl1 · libglib2.0-0 등)
- **모델 파일**: 눈 판정 모델 2개 저장소 포함 · torch CPU 버전으로 용량 절약
- **환경 변수**: 배포 환경에 `.env`와 같은 환경 변수 등록 · `TRUST_X_REAL_IP` 자동 (접속 주소 구분)

---

## 개발 과정

### 요구사항

| ID | 영역 | 기능 요구사항 | 우선 |
| --- | --- | --- | --- |
| FR-01 | 인증 | 사번 회원가입 · 로그인 | P0 |
| FR-02 | 개인화 | 출발 전 개인 눈 기준 측정 (5초) | P1 |
| FR-03 | 1차 판정 | 연속 감김 1.5초 · PERCLOS 15% · 고개 숙임 3초 | P0 |
| FR-04 | 2차 판정 | CNN + EAR 재판정 · 확실히 뜬 눈은 취소 | P0 |
| FR-05 | 단계 경고 | 10분 내 졸음 횟수 ⇒ 0 \~ 3단계 화면 · 음성 | P0 |
| FR-06 | 각성 확인 | 2단계 음성 퀴즈 · 2회 실패 시 단계 상승 | P1 |
| FR-07 | 해제 | 정차 ⇒ 15분 휴식 ⇒ 1단계 / 조치완료 ⇒ 0단계 | P0 |
| FR-08 | 예방 | 2시간 연속 운전 휴게 알림 · 미준수 기록 | P1 |
| FR-09 | 관제 | 실시간 경고 · 긴급 알림 · AI 보고서 | P0 |
| FR-10 | 부가 | 졸음쉼터 안내 · 규정 도우미 · 운행 기록 · 통계 | P2 |

- P0 필수 · P1 차별점 · P2 부가 ⇒ **전부 구현**
- 비기능 요구사항: 정확성 · 성능 · 신뢰성 · 사용성 · 효율성 ⇒ KPI 1️⃣ \~ 6️⃣으로 검증 · 보안 (사진 즉시 삭제 · JWT · 해시) · 가용성 (AI 장애 시 템플릿 대체) ⇒ 설계 반영

### 주요 결정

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
    T1["<b>10/13</b><br/><small>폰 ML Kit 사용 확정</small>"] --> T2["<b>10/28</b><br/><small>CNN 서버 채택</small>"] --> T3["<b>10/29</b><br/><small>운전 중 음성 퀴즈</small>"] --> T4["<b>11/03</b><br/><small>컬러 사진 CNN 교체</small>"] --> T5["<b>11/04</b><br/><small>RAG 임베딩 교체</small>"] --> T6["<b>11/16</b><br/><small>규칙 경고 · AI 보고 분리</small>"] --> T7["<b>11/19</b><br/><small>따라 말하기 퀴즈 한정</small>"]
    classDef gray fill:#f5f7fb,stroke:#cbd5e1,stroke-width:1.5px,color:#1e293b
    class T1,T2,T3,T4,T5,T6,T7 gray
```

### 브랜치 전략 · 배포

> 팀 프로젝트 때의 방식 · 이후 고도화는 작업별 브랜치 ⇒ Pull Request ⇒ `main`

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

### 협업 규칙

| 항목 | 규칙 |
| --- | --- |
| 파일 머리 주석 | 모든 파일 맨 위 = 담당 · 우선순위 (P0 필수 · P1 차별점 · P2 부가) · 하는 일 · 이름 약속 |
| 이름 약속 | 다른 파일이 부르는 함수 이름 · JSON 칸 이름 변경 금지 (서버 schema ⇔ 앱 models ⇔ 모의 서버) |
| 담당 표기 | 주석의 A = 김세호 · B = 장수연 · C = 전지혜 · D = 권덕윤 · 팀장 = 박은비 |
| 패키지 버전 | 서버 `requirements.txt` = 실제 설치 · 실행 버전 `==` 고정 · 새 패키지는 팀장과 정한 뒤 추가 |
| 모의 서버 | `mock_server.py` = 진짜 서버와 같은 주소 · 응답 모양 ⇒ 앱은 주소만 바꿔 전환 |
| 실험 | 합격선 · 판정 규칙을 결과 보기 전 커밋 ⇒ 결과 보고 기준 변경 X |
| 기록 | 일정 · 회의 · 결정 = Notion · 실험 숫자 = W&B (사진 X) · 소통 = Slack |

## 프로젝트 정리

### 개선사항

| 영역 | 한계 | 현재 대응 | 향후 개선 |
| --- | --- | --- | --- |
| 감지 | 시선만 아래 · 선글라스 | 고개 숙임 규칙 일부 보완 · 선글라스 미해결 | 외장 IR 카메라 선택 사양 연동 |
| | 야간 · 역광 (적외선 없음) | 야간 미검증 | 야간 · 저조도 컬러 영상 수집 후 재학습 |
| | 정면 위주 감지 | 카메라 확인 음성 안내 | 실제 차량 거치 각도 반영 |
| | 반쯤 감은 눈 | 10초마다 1장 서버 판정 | 뜸 · 반쯤 · 감음 3분류 학습 |
| 검증 | 실제 차량 촬영 · 시험 불가 | 팀원 실제 사진 · 영상 활용 | 실차 촬영 ⇒ 학습 ⇒ 시연 |
| 운영 | 정차 GPS 미확인 | 기사 확인 + 서버 시각 검사 | GPS 속도 0 확인 뒤 휴식 인정 |
| 음성 | 주행 소음 인식 67% | 기준 70% · 다시 듣기 · 따라 말하기만 | 소음 환경 추가 시험 · 기준 재설계 |

### 트러블슈팅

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

## 프로젝트 구조

```txt
sleep_detector/
├── sleep_detector_api/      서버 (FastAPI + MySQL)
│   ├── main.py · config.py  서버 시작점 · 기준값
│   ├── routers/             API (user · detect · quiz · event · chat · rest_area · admin)
│   ├── services/            눈 판정 · 단계 · 타이머 · LLM · RAG · Agent · 퀴즈 · 메일
│   ├── database/ models/    MySQL 연결 · 테이블 정의
│   ├── knowledge/           RAG 규정 문서 · 퀴즈 문장
│   ├── ml_models/           눈 판정 모델 (CNN 548 · Face Landmarker)
│   ├── static/              관리자 웹
│   └── tools/               KPI · 시연 스크립트
├── sleep_detector_app/      운전자 앱 (Flutter)
│   └── lib/                 screens · services · models · widgets · tools
├── deploy/                  Oracle VM 배포 (Docker Compose · Caddy)
├── .github/workflows/       자동 검사 · 배포
└── notebooks/               CNN 학습 · KPI 노트북 (Colab) · 데이터 준비 스크립트 (PC)
```

| 문서 | 내용 |
| --- | --- |
| [`sleep_detector_api/README.md`](sleep_detector_api/README.md) | 실행 환경 · DB · API 명세 · 관리자 웹 · 졸음 판정 · CNN · AI · 보안 · 모듈 상세 |
| [`sleep_detector_app/README.md`](sleep_detector_app/README.md) | 실행 환경 · 화면 · 단계별 경고 · 눈 판정 · 서버 통신 · 음성 · 코드 구성 |
| [`notebooks/README.md`](notebooks/README.md) | CNN 학습 · 실험 · KPI 노트북 · AI-Hub 데이터 준비 · 졸음쉼터 데이터 |
| `sleep_detector_api/ml_models/README.md` | 서버 모델 파일 · 담당 · 사용 여부 |
| `sleep_detector_api/knowledge/README.md` | RAG 문서 11개 · 형식 규칙 · 이용 조건 |

> `.env` · `kaggle.json` · `google-services.json` · `uploads/` (얼굴 사진) · 팀 촬영 사진 · 학습 데이터 · 자른 눈 묶음 (`*.npz`) = 보안 · 데이터 이용 약관 (AI-Hub 데이터 재배포 금지) 문제로 GitHub 미업로드
