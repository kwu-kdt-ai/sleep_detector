# 졸음 가드 서버 이미지 (FastAPI + MediaPipe + CNN, CPU 전용)
#
# - 빌드 기준 폴더는 sleep_detector_api/ 입니다 (deploy/docker-compose.yml 의 context).
# - 이 파일을 sleep_detector_api/ 안에 두지 마세요.
#   Railway 는 서비스 폴더에서 Dockerfile 을 발견하면 지금 쓰는 railpack.json 대신 그것으로 빌드합니다.
# - x86(amd64) · ARM(arm64, Oracle 무료 VM) 둘 다 같은 파일로 빌드됩니다.
FROM python:3.11-slim-bookworm

# railpack.json 과 같은 시스템 라이브러리 (OpenCV · MediaPipe 실행용) + 한국 시간
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libgomp1 libgl1 libglib2.0-0 libxcb1 libx11-6 libxext6 libsm6 libice6 libegl1 libgles2 tzdata \
    && rm -rf /var/lib/apt/lists/*

ENV TZ=Asia/Seoul \
    PYTHONUTF8=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

RUN useradd -m -u 1000 app
WORKDIR /app

COPY requirements.txt .
RUN pip install -r requirements.txt

COPY --chown=app . .
# 볼륨이 붙는 폴더를 app 소유로 미리 만들어 둔다 (사진 · RAG 색인)
RUN mkdir -p uploads/tmp uploads/events uploads/profiles chroma_db && chown -R app uploads chroma_db
USER app

EXPOSE 8000
# 운행 단계 · 퀴즈 · 인증번호를 서버 메모리에 두므로 프로세스는 1개만 띄운다 (--workers 를 늘리지 않기)
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
