# ═══════════════════════════════════════════════════════════════
# schema/request.py — 앱이 보내는 JSON 모양 (Pydantic)
# ═══════════════════════════════════════════════════════════════
# 담당: 권덕윤   |   우선: P0
#
# [이 파일이 하는 일]
#   - 로그인 · 회원가입 · 채팅 · StatusUpdate (StatusUpdate 는 졸음용 상태)
#   - VoiceQuizAnswer — quiz_id · answer_text(STT 글자, 무응답이면 '') · answer_sec(무응답이면 null)
#   - DrivePing — perclos (기록용)
#   - ProfileUpdate — phone · vehicle_no (PATCH /users/me, 기사 연락용. 형식 검사 · 정리는 format_phone · format_vehicle_no)
#
# [주의]
#   - /detect 는 사진 업로드라 JSON 이 아니라 Form 으로 받음 (detect.py)
#
# [연결 약속 — 권덕윤이 정한 것. user.py · chat.py 가 이 이름으로 부르는지 확인]
#   - SignupRequest(email · password · name · phone? · vehicle_no? · privacy_agreed?) · LoginRequest(email · password) · GoogleLoginRequest(email · name · firebase_uid) · ChatRequest(message · history)
#
# 자세한 내용: 「파일 구조」 문서 · 「파이널 프로젝트 최종 기획안 10.13」
# ═══════════════════════════════════════════════════════════════
import re
from typing import Literal, Optional

from pydantic import BaseModel, EmailStr, Field, field_validator

# 경고 처리 상태 (sleep_events.status) — 미확인 → 확인 → 조치완료(3단계 해제) / 휴식완료(2단계 휴식 뒤 자동)
EventStatus = Literal["미확인", "확인", "조치완료", "휴식완료"]


# 비밀번호 규칙: 회원가입 · 비밀번호 변경이 같이 쓴다
def check_password_rules(value: str) -> str:
    if len(value) < 8:
        raise ValueError("비밀번호는 8자리 이상이어야 해요")
    if not re.search(r"[A-Z]", value):
        raise ValueError("비밀번호에 대문자를 1개 이상 넣어 주세요")
    if not re.search(r"[a-z]", value):
        raise ValueError("비밀번호에 소문자를 1개 이상 넣어 주세요")
    if not re.search(r"[0-9]", value):
        raise ValueError("비밀번호에 숫자를 1개 이상 넣어 주세요")
    if not re.search(r"[!@#$%^&*(),.?\":{}|<>]", value):
        raise ValueError("비밀번호에 특수문자를 1개 이상 넣어 주세요")
    return value


# ── 로그인 · 회원가입 (앱 auth_service.dart 가 이 모양으로 보냄, 10.14 팀장 확인) ──
class SignupRequest(BaseModel):
    email   : EmailStr = Field(..., description="사용자 이메일 주소")
    password: str      = Field(..., min_length=8, description="비밀번호(평문 입력)")
    name    : str      = Field(..., min_length=1, max_length=50, description="이름")
    # 앱 회원가입 화면은 아래 세 칸을 모두 받아서 보낸다. 서버에서는 빠져도 되게 둠 (make_admin · 시험 스크립트가 이 세 칸 없이 가입시킴)
    phone         : Optional[str]  = Field(None, max_length=30, description="전화번호 (예: 010-1234-5678). 하이픈 형식으로 정리해 저장")
    vehicle_no    : Optional[str]  = Field(None, max_length=30, description="차량번호 (예: 12가 3456). 형식을 맞춰 저장")
    privacy_agreed: Optional[bool] = Field(None, description="개인정보 수집 · 이용 동의. false 로 보내면 가입 거절 (DB 에는 저장하지 않음)")
    # (11/17 전지혜) 앱 회원가입은 사번 확인 → 전화번호 인증 뒤 가입. emp_no 를 보내면 phone_token(전화 인증 표)도 꼭 있어야 함.
    #   스크립트 · 관리자 웹처럼 emp_no 없이 가입하는 곳은 예전 그대로
    emp_no        : Optional[str]  = Field(None, max_length=20, description="사번 (employees 표에 있는 것만)")
    phone_token   : Optional[str]  = Field(None, max_length=64, description="POST /users/phone/verify 가 준 전화 인증 표")
    email_token   : Optional[str]  = Field(None, max_length=64, description="POST /users/email/verify 가 준 이메일 인증 표 (emp_no 와 같이 꼭)")

    @field_validator("phone")
    def check_signup_phone(cls, value):
        return format_phone(value) if value is not None and value.strip() else None

    @field_validator("vehicle_no")
    def check_signup_vehicle_no(cls, value):
        return format_vehicle_no(value) if value is not None and value.strip() else None

    @field_validator("privacy_agreed")
    def check_privacy_agreed(cls, value):
        if value is False:
            raise ValueError("개인정보 수집 · 이용에 동의해야 가입할 수 있어요.")
        return value

    @field_validator("password")
    def validate_password(cls, value):  # 앱이 422 메시지를 화면에 보여 줌
        return check_password_rules(value)


class EmployeeCheckRequest(BaseModel):
    """(11/17 전지혜) POST /users/employee/check — 회원가입 첫 단계 사번 확인"""
    emp_no: str           = Field(..., min_length=1, max_length=20, description="사번")
    name  : Optional[str] = Field(None, max_length=50, description="이름 (명단에 이름이 있으면 같아야 함)")


class PhoneSendRequest(BaseModel):
    """(11/17 전지혜) POST /users/phone/send — 인증번호 받기 (시연용: 문자 대신 응답으로 번호를 줌)"""
    phone: str = Field(..., max_length=30)

    @field_validator("phone")
    def check_phone(cls, value):
        return format_phone(value)


class PhoneVerifyRequest(BaseModel):
    """(11/17 전지혜) POST /users/phone/verify — 인증번호 확인"""
    phone: str = Field(..., max_length=30)
    code : str = Field(..., min_length=4, max_length=10)

    @field_validator("phone")
    def check_phone(cls, value):
        return format_phone(value)


class EmailSendRequest(BaseModel):
    """(11/17 전지혜) POST /users/email/send — 이메일 인증번호 받기 (시연용: 메일 대신 응답으로 번호를 줌)"""
    email: EmailStr


class EmailVerifyRequest(BaseModel):
    """(11/17 전지혜) POST /users/email/verify — 이메일 인증번호 확인"""
    email: EmailStr
    code : str = Field(..., min_length=4, max_length=10)


class FindEmailRequest(BaseModel):
    """(11/18 전지혜) POST /users/find-email — 전화번호 인증 뒤 가입한 이메일 찾기"""
    phone      : str = Field(..., max_length=30)
    phone_token: str = Field(..., max_length=64)

    @field_validator("phone")
    def check_phone(cls, value):
        return format_phone(value)


class PasswordResetRequest(BaseModel):
    """(11/18 전지혜) POST /users/password/reset — 이메일 인증 뒤 새 비밀번호로 바꾸기 (로그인 안 한 상태)"""
    email       : EmailStr
    email_token : str = Field(..., max_length=64)
    new_password: str

    @field_validator("new_password")
    def validate_new_password(cls, value):
        return check_password_rules(value)


class EmailChangeRequest(BaseModel):
    """(11/19) POST /users/me/email/request — 이메일 변경 인증번호 받기 (관리자 웹 '내 정보')"""
    new_email       : EmailStr = Field(..., description="바꿀 새 이메일")
    current_password: str      = Field(..., min_length=1, max_length=128, description="지금 비밀번호")


class EmailChangeConfirm(BaseModel):
    """(11/19) POST /users/me/email/confirm — 인증번호 확인 → 이메일 바꾸기"""
    new_email: EmailStr = Field(..., description="인증번호를 받은 새 이메일")
    code     : str      = Field(..., min_length=4, max_length=10, description="메일로 받은 6자리")


class AdminEmployeeCheck(BaseModel):
    """(11/19) POST /admin/signup/check — 관리자 가입 사번 확인 (관리자 웹 admin_signup.html 이 보내는 모양 그대로)"""
    employee_no: str = Field(..., max_length=30, description="관리자용 인증된 사번 (숫자 4~12자리)")


class AdminSignupRequest(BaseModel):
    """(11/19) POST /admin/signup — 관리자 가입. 비밀번호 규칙은 기사 가입과 같음"""
    employee_no: str      = Field(..., max_length=30, description="관리자용 인증된 사번 (숫자 4~12자리)")
    name       : str      = Field(..., min_length=1, max_length=50, description="이름")
    email      : EmailStr = Field(..., description="로그인에 쓸 이메일")
    password   : str      = Field(..., description="비밀번호 (가입 규칙 그대로)")

    @field_validator("name")
    def check_admin_name(cls, value):
        value = value.strip()
        if not value:
            raise ValueError("이름을 입력해 주세요")
        return value

    @field_validator("password")
    def validate_admin_password(cls, value):
        return check_password_rules(value)


class LoginRequest(BaseModel):
    email   : EmailStr = Field(..., description="사용자 이메일 주소")
    password: str      = Field(..., min_length=8, description="비밀번호(평문 입력)")


# ── 내 연락처 · 차량 (PATCH /users/me) ───────────────────────
# 안 보낸(빠진) 칸은 그대로 두고, 빈 글자("")를 보내면 지운다. 전화번호는 하이픈 형식으로 바꿔서 저장한다.
def format_phone(value: str) -> str:
    """'01012345678' → '010-1234-5678'. 형식이 맞지 않으면 ValueError."""
    digits = re.sub(r"\D", "", value)
    if re.search(r"[^0-9\-\s]", value) or not 9 <= len(digits) <= 11:
        raise ValueError("전화번호 형식이 올바르지 않아요 (예: 010-1234-5678)")
    if len(digits) == 11:
        return f"{digits[:3]}-{digits[3:7]}-{digits[7:]}"
    if digits.startswith("02"):
        return f"{digits[:2]}-{digits[2:-4]}-{digits[-4:]}"
    if len(digits) == 10:
        return f"{digits[:3]}-{digits[3:6]}-{digits[6:]}"
    raise ValueError("전화번호 형식이 올바르지 않아요 (예: 010-1234-5678)")


def format_vehicle_no(value: str) -> str:
    """'서울12가3456' · '서울  12가 3456' → '서울 12가 3456'. 형식이 맞지 않으면 ValueError."""
    # [지역] 숫자 2~3자리 + 한글 1자 + 숫자 4자리  (예: 12가 3456 · 123가 4567 · 서울 12가 3456)
    m = re.fullmatch(r"(?:([가-힣]{2,4})\s*)?(\d{2,3})\s*([가-힣])\s*(\d{4})", value.strip())
    if not m:
        raise ValueError("차량번호 형식이 올바르지 않아요 (예: 12가 3456, 서울 12가 3456)")
    region, head, kind, tail = m.groups()
    return f"{region + ' ' if region else ''}{head}{kind} {tail}"


class ProfileUpdate(BaseModel):
    name      : Optional[str] = Field(None, max_length=50, description="이름 (관리자 설정 화면). 안 보내면 그대로, 빈 글자는 거절")
    phone     : Optional[str] = Field(None, max_length=30, description="전화번호 (예: 010-1234-5678). ''면 지움, 안 보내면 그대로")
    vehicle_no: Optional[str] = Field(None, max_length=30, description="차량번호 (예: 12가 3456). ''면 지움, 안 보내면 그대로")
    # (11/25 박은비) 구글로 처음 들어온 기사의 사번 — 회사 명단에 있고 아직 안 쓰인 사번만, 한 번 넣으면 못 바꿈 (사번으로 가입한 계정은 이미 있음)
    emp_no    : Optional[str] = Field(None, max_length=20, description="사번 (사번이 아직 없는 계정만 한 번). 안 보내면 그대로")

    @field_validator("name")
    def check_name(cls, value):
        if value is None:
            return None
        value = value.strip()
        if not value:
            raise ValueError("이름을 입력해 주세요")
        return value

    @field_validator("phone")
    def check_phone(cls, value):
        if value is None or not value.strip():
            return "" if value is not None else None
        return format_phone(value)

    @field_validator("vehicle_no")
    def check_vehicle_no(cls, value):
        if value is None or not value.strip():
            return "" if value is not None else None
        return format_vehicle_no(value)


# ── 비밀번호 변경 (PUT /users/me/password, 관리자 설정 화면) ─────
class PasswordChange(BaseModel):
    current_password: str = Field(..., min_length=1, description="지금 쓰는 비밀번호")
    new_password    : str = Field(..., description="새 비밀번호 (가입 때와 같은 규칙, 8자리 이상 검사도 check_password_rules 가 한국어 문구로)")

    @field_validator("new_password")
    def validate_new_password(cls, value):
        return check_password_rules(value)


class GoogleLoginRequest(BaseModel):
    # 앱은 Firebase 로그인 뒤 email · name · firebase_uid · id_token 을 보낸다 (11/27 부터 id_token 도). FIREBASE_VERIFY=true 면 기사도 id_token 검증
    email       : EmailStr = Field(..., description="구글 계정 이메일")
    name        : str      = Field(..., min_length=1, max_length=50,  description="이름")
    firebase_uid: str      = Field(..., min_length=1, max_length=128, description="Firebase UID")
    id_token    : Optional[str] = Field(None, max_length=4096, description="Firebase ID 토큰 — 관리자 웹은 항상 보냄 (관리자 계정은 이 검증을 통과해야 로그인)")
    admin_only  : bool = Field(False, description="(11/27) 관리자 웹이 보냄 — 계정을 새로 만들지 않고, 관리자 계정일 때만 로그인 (아니면 403)")


# ── 채팅 ────────────────────────────────────────
class ChatMessage(BaseModel):
    role: str = Field(..., description="'user' 또는 'bot'")
    text: str = Field(..., max_length=2000, description="메시지 내용")


class ChatRequest(BaseModel):
    message: str = Field(..., min_length=1, max_length=500, description="사용자 질문")
    history: list[ChatMessage] | None = Field(None, description="이전 대화 (선택)")


# ── 경고 처리 상태 변경 (졸음용 상태) ─────
class StatusUpdate(BaseModel):
    status: EventStatus


# ── 운전 중 음성 퀴즈 답 (POST /quiz/answer) ──────────────────
class VoiceQuizAnswer(BaseModel):
    quiz_id: str
    answer_text: str = ""                # STT 로 알아들은 글자. 무응답이면 ''
    answer_sec: Optional[float] = None   # 질문이 끝나고 답하기까지 걸린 초. 무응답이면 null


# ── 30초마다 보내는 ping (POST /drive/ping, 사진 없음) ────────
class DrivePing(BaseModel):
    perclos: Optional[float] = None      # 기록용. 단계 판단에는 쓰지 않음
