# ═══════════════════════════════════════════════════════════════
# schema/response.py — 서버가 돌려주는 JSON 모양 (Pydantic)
# ═══════════════════════════════════════════════════════════════
# 담당: 권덕윤   |   우선: P0
#
# [이 파일이 하는 일]
#   - SleepEventResponse (경고 1건, 운행 기록 · 관리자 목록에서 씀)
#
# [주의]
#   - 경고 1건의 칸은 models.py 의 SleepEvent 칸 그대로 (칸을 새로 만들지 않음 — 새 정보는 report JSON 안에)
#   - DB 의 report 는 JSON 문자열 → 응답에서는 객체로 풀어서 내려보냄 (앱 sleep_event.dart · 관리자 웹이 바로 읽게)
#   - /detect · /drive/ping · /quiz/answer 응답은 각 router 가 직접 만든다 (앱 sleep_response.dart · drive_status.dart 와 맞춤)
#
# 자세한 내용: 「파일 구조」 문서 · 「파이널 프로젝트 최종 기획안 10.13」
# ═══════════════════════════════════════════════════════════════
import json
import os
from datetime import datetime
from typing import Any, Optional

from pydantic import BaseModel, ConfigDict, field_validator

STAGE_LABELS = {0: "정상", 1: "주의", 2: "휴식 권고", 3: "긴급"}


# ── 로그인 · 내 정보 ────────────────────────────
class UserResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    email: str
    name: str
    role: str  # user / admin
    phone: Optional[str] = None        # 기사 연락처 (관리자가 경고를 보고 전화할 때). 안 적었으면 null
    vehicle_no: Optional[str] = None   # 차량번호. 안 적었으면 null
    emp_no: Optional[str] = None       # 사번 (11/17 전지혜 · 사번으로 가입한 기사만)


class LoginResponse(BaseModel):
    success: bool = True
    access_token: str
    token_type: str = "bearer"
    user: UserResponse


# ── 경고 1건 (GET /events/my 의 한 줄) ────────────────────────
class SleepEventResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    user_id: int
    stage: int
    stage_label: str = ""
    status: str                              # 미확인 / 확인 / 조치완료 / 휴식완료
    reason: str                              # microsleep / perclos / rest_overdue / no_response
    ear: Optional[float] = None
    eye_closed_prob: Optional[float] = None
    method: Optional[str] = None             # ear / cnn / mlkit
    perclos: Optional[float] = None
    summary: str = ""
    guidance: str = ""
    report: dict[str, Any] = {}              # situation · stage_reason · regulation · recommended_action · location · eye · driving_quiz · rest
    photo_url: Optional[str] = None          # /events/{id}/photo (토큰을 붙여 불러야 열림)
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    created_at: datetime

    @field_validator("report", mode="before")
    @classmethod
    def _report_to_dict(cls, value):
        if isinstance(value, str):
            try:
                value = json.loads(value)
            except ValueError:
                return {}
        return value if isinstance(value, dict) else {}

    @field_validator("summary", "guidance", mode="before")
    @classmethod
    def _none_to_empty(cls, value):
        return "" if value is None else value

    @classmethod
    def from_event(cls, event) -> "SleepEventResponse":
        """DB 줄(SleepEvent) → 응답. photo_path 는 서버 안 경로라 내보내지 않고 photo_url 만 만든다."""
        data = cls.model_validate(event)
        data.stage_label = STAGE_LABELS.get(event.stage, "")
        # 파일 주소가 아니라 사진을 내주는 API 주소 (GET /events/{id}/photo — 로그인 토큰 + 본인 또는 관리자만). 폴더는 공개하지 않는다 (11/10)
        data.photo_url = f"/events/{event.id}/photo" if event.photo_path else None
        # (11/26) 퀴즈 뒤 사진으로 바뀌면 주소도 바뀌게 — 관리자 웹이 먼저 받아 둔 사진을 계속 보여 주지 않도록
        if data.photo_url and (data.report or {}).get("photo_at") == "after_quiz":
            data.photo_url += "?v=after_quiz"
        return data


# ── 관리자 목록의 한 줄 (경고 + 기사 + 도로명 주소) ──────────────
class AdminEventResponse(SleepEventResponse):
    user_name: str = ""
    user_email: str = ""
    user_phone: str = ""                     # 기사 전화번호 (없으면 빈 값)
    user_vehicle_no: str = ""                # 기사 차량번호 (없으면 빈 값)
    address: str = ""                        # 카카오 도로명 주소 (실패하면 빈 값)
    urgent: bool = False                     # 3단계 또는 음성 응답 없음 → 빨간 줄


class AdminUserResponse(UserResponse):
    event_count: int = 0
    last_event_at: Optional[datetime] = None
    driving: bool = False   # (11/16) 지금 주행 중 — 앱이 /drive/ping 을 30초마다 보내므로 마지막 ping 이 2분 안이면 주행 중. 관리자 홈의 '주행 중 기사'
    drive_min: int = 0      # 주행 중일 때 연속 운전 분


# ── 통계 (P2) ─────────────────────────────────────────────────
class StageStat(BaseModel):
    stage: int
    label: str
    count: int


class HourStat(BaseModel):
    hour: int
    count: int
