# ═══════════════════════════════════════════════════════════════
# routers/event.py — 내 경고 목록 · 처리 상태 변경
# ═══════════════════════════════════════════════════════════════
# 담당: 권덕윤   |   우선: P0
#
# [이 파일이 하는 일]
#   - GET /events/my — 내 경고 목록 (앱 운행 기록 화면)
#   - PATCH /events/{id}/status — 관리자가 상태 변경. '조치완료'면 sleep_state reset → 3단계 해제 (앱은 다음 ping 에서 0단계)
#     '확인'은 미확인일 때만 바뀐다 (관리자 웹이 상세를 열 때 자동으로 보냄, 11/09)
#     '조치완료'는 그 기사의 미처리 긴급 경고(3단계 · 퀴즈 응답 없음)를 모두 함께 조치완료로 바꾼다 — 응답 resolved_ids (11/16)
#   - GET /events/{id}/photo — 졸음 확정 사진 (얼굴 사진이라 로그인 필요: 그 경고의 기사 본인 또는 관리자만, 11/10)
#     uploads/events/ 폴더를 주소로 공개하지 않고 이 API 로만 내준다. 관리자 웹은 토큰을 붙여 받아서 그린다
#
# [주의]
#
# [연결 약속 — 다른 사람 파일의 이름. 다르면 아래 import 한 줄만 고친다]
#   - services.sleep_state.reset(user_id) — 그 기사의 졸음 기록 · 단계를 0 으로 (김세호)
#   - 휴식완료 상태는 /drive/resume (detect.py) 가 직접 바꾼다. 여기서는 관리자 화면의 변경만
#
# 자세한 내용: 「파일 구조」 문서 · 「파이널 프로젝트 최종 기획안 10.13」
# ═══════════════════════════════════════════════════════════════
import os

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import FileResponse
from sqlalchemy import and_, or_, select
from sqlalchemy.orm import Session

import config
from auth.jwt import get_current_user
from database.orm import get_db
from models.models import SleepEvent, User
from routers.admin import require_admin
from schema.request import StatusUpdate
from schema.response import SleepEventResponse
from services import sleep_state

router = APIRouter(prefix="/events", tags=["events"])


@router.get("/my", response_model=list[SleepEventResponse])
def my_events(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """내 경고 목록, 최신순 (앱 운행 기록 · 홈의 최근 경고)."""
    events = db.execute(
        select(SleepEvent).where(SleepEvent.user_id == user.id).order_by(SleepEvent.id.desc())
    ).scalars().all()
    return [SleepEventResponse.from_event(e) for e in events]


@router.get("/{event_id}/photo")
def event_photo(event_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """졸음 확정 사진. 그 경고의 기사 본인이나 관리자만 (남의 경고 · 없는 사진은 똑같이 404 로, 번호가 있는지 알려 주지 않음)."""
    event = db.get(SleepEvent, event_id)
    if event is None or not event.photo_path or (user.role != "admin" and event.user_id != user.id):
        raise HTTPException(status_code=404, detail="사진이 없습니다")
    path = os.path.join(config.UPLOAD_EVENT_DIR, os.path.basename(event.photo_path))   # 파일 이름만 씀 (폴더 밖으로 못 나감)
    if not os.path.isfile(path):
        raise HTTPException(status_code=404, detail="사진이 없습니다")
    return FileResponse(path, headers={"Cache-Control": "private, no-store"})


@router.patch("/{event_id}/status")
def update_status(
    event_id: int,
    body: StatusUpdate,
    db: Session = Depends(get_db),
    _admin: User = Depends(require_admin),
):
    """관리자가 경고 처리 상태를 바꾼다. 조치완료 → 그 기사의 3단계를 푼다."""
    event = db.get(SleepEvent, event_id)
    if event is None:
        raise HTTPException(status_code=404, detail="없는 경고입니다")
    # '확인' = 관리자 웹이 경고 상세를 열면 자동으로 보내는 '열어 봄' 표시 (11/09).
    # 미확인일 때만 바꾼다 — 이미 조치완료 · 휴식완료인 경고를 늦게 도착한 '확인'이 되돌리지 않게
    if body.status == "확인" and event.status != "미확인":
        return {"success": True, "id": event.id, "status": event.status, "stage_reset": False}
    event.status = body.status
    stage_reset = body.status == "조치완료"
    resolved_ids: list[int] = []
    if stage_reset and event.user_id is not None:
        # (11/16 권덕윤) 같은 기사의 미처리 긴급 경고(3단계 · 퀴즈 응답 없음)를 한꺼번에 조치완료 — 배너 · 옛 줄이 남지 않게
        # (11/18 전지혜) + 그 기사의 아직 처리 안 된 경고(미확인 · 확인)도 모두 조치완료 — [조치완료] = 0단계로 완전 해제.
        #   한 줄만 바뀌면 서버를 다시 켤 때 restore_all 이 남은 경고로 단계를 되살렸음
        # user_id 가 비어 있는 경고는 묶지 않는다 (IS NULL 로 엉뚱한 경고까지 바뀌지 않게) — 눌린 그 줄만
        others = db.execute(
            select(SleepEvent).where(
                SleepEvent.user_id == event.user_id,
                SleepEvent.id != event.id,
                or_(
                    SleepEvent.status.in_(("미확인", "확인")),
                    and_(SleepEvent.status != "조치완료", or_(SleepEvent.stage == 3, SleepEvent.reason == "no_response")),
                ),
            )
        ).scalars().all()
        for other in others:
            other.status = "조치완료"
            resolved_ids.append(other.id)
    db.commit()    # 누른 줄과 함께 풀린 줄이 한 번에 저장됨 (중간에 실패하면 모두 그대로)
    if stage_reset:
        sleep_state.reset(event.user_id)  # 앱은 다음 ping 에서 0단계를 받는다
    return {"success": True, "id": event.id, "status": event.status, "stage_reset": stage_reset,
            "resolved_ids": resolved_ids}   # 함께 조치완료된 다른 경고 번호 (없으면 [])
