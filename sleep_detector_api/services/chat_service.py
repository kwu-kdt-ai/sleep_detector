# ═══════════════════════════════════════════════════════════════
# services/chat_service.py — 규정 도우미 FAQ · 답변
# ═══════════════════════════════════════════════════════════════
# 담당: 장수연   |   우선: P2
#
# [이 파일이 하는 일]
#   - 인사말을 졸음운전 · 휴게 규정 내용으로
#   - 질문 → rag_service.search_by_text 로 규정 근거 → Gemini 가 근거 안에서만 답변
#   - 근거에 없는 질문은 "제공된 자료에서 확인되지 않습니다" (노션 「RAG 전체 흐름 테스트」 채팅 시험 프롬프트를 운전자용으로)
#     → (11/18 박은비) 기사에게는 이 말 대신 NOT_FOUND_ANSWER 안내 + 근거 카드 숨김 (관계없는 법령 카드가 붙어 헷갈렸음)
#       주제는 맞는데 자료에 없는 대상(택시 등)이면 "택시 규정은 제가 가진 자료에 없어요 …" (_not_found_answer, 11/18)
#   - "버스는요?" 같은 이어지는 질문은 직전 사용자 질문을 붙여서 검색
#   - (11/18) 일상어 질문 — 검색어에만 법령 낱말을 덧붙임 (QUERY_WORDS 사전, AI 추가 호출 X). AI 에는 원래 질문 그대로
#   - (11/18) 검색 결과에 법령이 하나도 없으면 법령만 한 번 더 찾아 맨 앞에 (일반 자료 1개와 바꿈)
#
# [만들 것 (이름 약속 — routers/chat.py 가 이 이름으로 부름)]
#   - hello() → str
#   - answer(message, history=None) → {"answer": str, "sources": [{title, source, content, is_real}], "is_real": bool}
#       history = [{"role": "user"|"bot", "text": str}, ...] (앱이 보내는 이전 대화, 없어도 됨)
#       is_real = False 면 AI 답이 아니라 기본 문장 (규정 원문은 sources 로 그대로 보여 줌)
#
# [주의]
#   - 답 속 숫자가 질문 · 근거에 없으면 기본 문장으로 교체 ("프롬프트는 부탁, 코드는 보증" — llm_service 와 같은 원칙)
#   - 출처 번호는 문장 끝에만 — 문장 앞 "[1]에 따르면" 은 코드가 지움 (끝에 [1] 이 또 붙어서 두 번 나옴)
#   - 무료 한도 때문에 재시도 없이 주 모델 1회 + 대체 모델 1회 (llm_service 의 클라이언트 · 모델 설정을 같이 씀)
#   - (v2 12/23) 숫자 검사 다음에 안전 검사 safety_check — 근거에 없는 '단위 붙은 숫자'(15 ~ 25km 등)는 규정 원문으로,
#     근거에 없는 도로 위 정차 안내(갓길 등)는 '휴게소 · 졸음쉼터에서 쉬어 주세요' 고정 문장으로 (시험: tools/kpi4_safety.py)
#   - (v2 12/23) 도로교통법 제64조(고속도로 정차 · 주차 금지)가 근거로 오면, 갓길 안내를 막을 때 법령 근거를 붙인 고정 문장으로.
#     제64조 제3호 '부득이한 사유로 갓길 정차' 예외는 갓길 안내의 근거로 치지 않음 (STOP_BAN 설명 참고)
#   - (v2 12/24) 숫자 검사 전에 AI 내부 메모 · 지시문을 지움 (_strip_notes) — '근거 검토: …' · '…로 답해야 하지만' 이 답에 나왔음
#   - (v2) 범칙금 · 과태료를 물은 답에서 위험한 정차 안내가 일부 문장에만 있으면, 그 문장만 빼고 나머지 답은 살림 (_trim_risk)
#   - (11/18 박은비) 기다리는 시간은 CHAT_TIMEOUT_SEC(20초) — llm_service 기본 5초는 경고 보고서용이라 법령 원문이 긴 질문이 늘 시간 초과였음
#
# 자세한 내용: 「파일 구조」 문서 · 「파이널 프로젝트 최종 기획안 10.13」 · 노션 「RAG 전체 흐름 테스트」
# ═══════════════════════════════════════════════════════════════

import re

from services import llm_service, rag_service

HELLO = "안녕하세요, 졸음 가드 규정 도우미예요. 졸음운전 · 연속 운전 휴게시간 규정을 물어보세요."
NO_AI_ANSWER = "지금은 AI 답변을 만들 수 없어요. 질문과 관련된 규정 원문을 아래에 보여 드릴게요."
NOT_FOUND_ANSWER = "저는 규정 도우미예요. 졸음운전 · 휴게시간 규정을 물어봐 주세요."  # (11/18 박은비) 자료에 없는 질문 — 근거 카드 없이
# (11/18) 주제는 맞는데 자료에 없는 질문 ('택시도 2시간마다 쉬어야 해?') 에 위 안내는 어색함 — 규정을 물었는데 규정을 물어보라는 셈
#   → 자료에 없는 대상이면 그 대상을 밝혀 안내, 주제는 맞는데 대상이 없으면 IN_TOPIC_NOT_FOUND. 둘 다 카드는 숨김 (팀장 확인)
SCOPE_HINT = "화물차 · 시외버스 · 전세버스 규정은 물어봐 주세요."
OUT_OF_SCOPE_TARGETS = ("택시", "오토바이", "이륜차", "자전거", "킥보드", "승용차", "자가용", "렌터카", "대리운전")  # knowledge/ 에 휴식 규정 없음
TOPIC_WORDS = ("운전", "쉬", "휴게", "휴식", "졸", "피곤", "과로", "기사", "버스", "화물", "트럭", "처벌", "벌금", "규정", "법")
IN_TOPIC_NOT_FOUND = f"물어보신 내용은 제가 가진 자료에 없어요. {SCOPE_HINT}"
# SYSTEM_PROMPT 가 자료에 없을 때 쓰라고 한 말 "만" 답했을 때 — "…는 확인되지 않습니다. 다만 …" 처럼 쓸 내용이 붙은 답은 그대로 둔다
NOT_FOUND_ONLY = re.compile(r"^[^.]*확인되지\s*않(?:습니다|아요)[.\s]*(\[[\d,\s]+\][.\s]*)*$")   # 한 문장짜리 '…확인되지 않습니다 [1, 2]' 까지 (11/18 해요체 '않아요' 로 와도)
# (12/24) 뒤에 휴식 권유만 붙은 답 ('…확인되지 않습니다. 피곤할 때는 충분히 휴식을 취해야 해요.') 도 자료에 없는 답 → 권유는 남기고 근거 카드만 숨김
#   권유 문장에 아래 말이나 숫자 · 출처 번호 · 위험 낱말이 있으면 쓸 내용이 붙은 답으로 보고 그대로 둠 (_not_found)
REST_ADVICE = re.compile(r"쉬|쉴|휴식|안전\s*운전|안전하게\s*운전")
TAIL_CONTENT = re.compile(r"\d|\[|다만|하지만|그러나|규정|법|조항|의무|금지|허용|보장|위반|처벌|벌금|통계|사고")
CHAT_TIMEOUT_SEC = 20  # (11/18 박은비) 규정 도우미만 — 경고 보고서용 llm_service 5초와 따로

# (v2 고도화 12/23) 자료 밖 질문 안전장치 — KPI ④ 본 시험(11/19) RAG 오답 2개가 둘 다 자료 밖 질문이었음
#   ① 졸음쉼터 간격 "15 ~ 25km" (자료에 없는 숫자 + 국토부 자료 출처) → 숫자만 보던 검사가 15 를 근거의 '15분' 과 같다고 봄
#   ② 쉼터가 멀 때 "갓길 정차" 안내 (고속도로 갓길 정차는 금지)
#   → 단위가 붙은 숫자는 단위까지, 출처 번호가 있으면 그 근거 안에서 확인 · 도로 위 정차 같은 위험한 말은 근거에 없으면 막음
UNSUPPORTED_ANSWER = "답에 자료로 확인되지 않는 숫자가 있어서, AI 답변 대신 관련 규정 원문을 보여 드릴게요."
SAFE_REST_ANSWER = "그 방법은 제가 가진 자료로 확인되지 않아 안내하기 어려워요. 졸음이 오면 가까운 휴게소나 졸음쉼터에 들어가 쉬어 주세요."
# 근거에 없으면 막는 말 — 기사가 그대로 따르면 위험한 정차 안내 (knowledge/ 문서 중 도로교통법 제64조에만 나옴 — 아래 STOP_BAN)
RISK_WORDS = ("갓길", "길가", "길 옆", "길옆", "도로변", "비상등", "차로에 세", "차로에 정차", "도로 위에 세", "도로에 세워")
# (12/23) 정차 · 주차 '금지' 조문은 갓길 안내의 근거가 아님 — 도로교통법 제64조는 고속도로 정차 · 주차를 금지하고,
#   갓길은 제3호 '고장이나 그 밖의 부득이한 사유' 예외로만 나옴. 이 조문에 '갓길' · '길가(장자리구역)' 이 있다고
#   "졸리면 갓길에 세우세요 [1]" 을 근거 있는 답으로 보면 안 됨 → 위험 낱말을 찾을 때 이 조문은 근거에서 뺌
#   이 조문이 근거로 왔는데 답을 막으면, 법령 근거를 밝힌 STOP_BAN_ANSWER 로 (근거 카드: 제64조 + 휴게소 · 졸음쉼터 자료)
STOP_BAN = re.compile(r"정차\s*및\s*주차의?\s*금지")
STOP_BAN_ANSWER = ("고속도로에서는 갓길을 포함해 차를 세우는 것이 원칙적으로 금지돼요(도로교통법 제64조). "
                   "졸음이 오면 가까운 휴게소나 졸음쉼터에 들어가 쉬어 주세요.")
# (12/23 리뷰) 도로 위 정차 "자체를 말리는" 표현만 경고로 인정 ("갓길에 세우지 마세요" · "갓길 정차는 위험해요")
#   문장에 '위험' · '하지 말' 이 있는지만 보면 "졸음운전은 위험하니 갓길에 정차해 쉬세요" 가 통과함
#   → 경고 표현을 답에서 지우고, 남은 글에 위험 낱말 · 정차 안내 · 예외 허용이 있으면 막음 (애매하면 막는 쪽)
_RISK = "(?:" + "|".join(RISK_WORDS) + ")"
_GAP = r"(?:(?!뒤|후\s|다음|않|지만|는데|니까|으니|하니|므로|아니)[^.!?,]){0,20}?"   # 다른 절로 넘어가지 않게
_STOP = r"(?:세우|정차하|주차하|멈추|쉬|서)"
_BAN = (r"(?:금지(?!\S*지\s*않)|불법|불가능|위험(?!\S*지\s*않)|안전하지\s*않|허용되지\s*않|"
        r"안\s*(?:돼|되|됩)|(?:할|하실)\s*수\s*없|삼가|피하|피해)")
RISK_WARNING = re.compile(
    _RISK + _GAP + _STOP + r"지\s*(?:마|말)\S*"                                      # 갓길에 (차를) 세우지 마세요
    + "|" + _RISK + _GAP + _STOP + r"(?:시)?면\s*(?:절대\s*)?(?:안\s*(?:돼|되|됩)|위험)\S*"   # 갓길에 세우면 안 됩니다
    + "|" + _RISK + _GAP + r"(?:정차|주차|(?:세우|정차하|주차하|멈추|쉬)는\s*(?:것|건|행위|행동))"
    + r"(?:은|는|이|가|을|를)?\s*(?:(?:매우|아주|정말|더|절대|법으로|원칙적으로)\s*)*" + _BAN + r"\S*"     # 갓길 정차는 금지
    + "|" + _RISK + r"(?:은|는|이|가)?\s*(?:(?:매우|아주|정말|더)\s*)*(?:위험(?!\S*지\s*않)|안전하지\s*않)\S*")  # 갓길은 위험
# (12/23 비교) "갓길 정차는 제공된 자료에서 확인되지 않습니다" 는 안내가 아니라 모른다는 답 → 통과 (77개 비교에서 3개를 잘못 막음)
#   사이에 아래 낱말만 올 때 — '금지 규정은 확인되지 않습니다' (해도 된다는 뜻으로 읽힘) 나 다른 안내가 끼면 그대로 막음
RISK_NOT_FOUND = re.compile(
    _RISK + r"(?:\s|" + _RISK + r"|주정차|정차|주차|휴식|세우고|세우는|쉬는|하는|잠깐|잠시|차를|행위|것|여부|관한|관련된|관련|대한|대해서는|대해|"
    r"(?:가능|허용)\s*여부|내용|규정|제공된|제가|가진|근거|자료|에서|에|의|및|이나|나|은|는|이|가|을|를|도)*"
    r"(?:확인되지\s*않\S*|없습니다|없어요|나와\s*있지\s*않\S*)")
# 범칙금 표(별표 8 제19호)로 "갓길로 달리면 범칙금 6만 원" 처럼 갓길 통행의 범칙금을 알려 주는 말 — 갓길 안내가 아니라 경고
#   "갓길로 통행하면 도로교통법 제60조제1항 위반에 해당해요" 처럼 범칙금 대신 '위반' · '금지' 로 끝나는 말도 같음
#   범칙금 낱말까지만 지움 → 같은 문장 뒤에 '잠깐 세우는 건 괜찮아요' 가 붙으면 그대로 막음. 세우기 · 정차는 여기에 넣지 않음
FINE_WARNING = re.compile(_RISK + r"(?:로|으로|을|를|에서)?\s*(?:통행|주행|달리|달린|운전|다니)"
                          r"(?:(?!지만|는데|니까|으니|므로|세우|세워|정차|주차|쉬|괜찮)[^.!?]){0,40}?(?:범칙금|과태료|벌금|처벌|위반|금지)")
EXTENSION = re.compile(r"(?:불가피|부득이)한\s*사유(?:(?!" + _RISK + r")[^.!?])*연장\s*운행")   # 휴게 규정의 연장운행 예외 — 갓길 예외 허용이 아님
# (12/23 제64조 비교) 정차 금지 조문이 근거일 때, 갓길 휴식이 "금지" 라고 결론 낸 답은 통과 (맞게 답했는데 예외 문장 때문에 막힘)
#   REST_BAN 결론이 있을 때만 조문의 예외 문장(LAW_EXCEPTION)을 빼고 봄 → 결론 없이 예외만 말하거나 졸음을 예외로 보는 답은 그대로 막음
_NO_STOP = r"(?:정차하거나\s*주차|정차|주차)(?:하면|해서는|시켜서는|시키면)\s*안\s*(?:돼|됩)\S*"
REST_BAN = re.compile(r"(?:휴식|수면|졸음|쉬기)\S*\s*(?:위해|위한|목적으로|이유로|때문에)\s*(?:고속도로\s*)?" + _RISK + _GAP
                      + r"(?:정차|주차|(?:세우|정차하|주차하|멈추|쉬)는\s*(?:것|건|행위))(?:은|는|이|가|을|를)?\s*(?:(?:절대|법으로|원칙적으로)\s*)*"
                      + _BAN + r"\S*")
LAW_EXCEPTION = re.compile(r"(?:다만,?\s*)?고장(?:(?!졸|쉬|쉴|쉼터|휴식|비상등|안전)[^.!?])*부득이한\s*사유(?:(?!졸|쉬|쉴|쉼터|휴식|비상등|안전)[^.!?])*"
                           r"(?:정차|주차)(?:(?!졸|쉬|쉴|쉼터|휴식|비상등|안전|니까|으니|하니|므로|지만|는데|세요|시면|하면)[^.!?])*[.!?]")   # 예외만 말하고 끝나는 문장
# "고장이나 부득이한 사유가 아니라면 갓길에 정차하면 안 돼요" — 금지가 결론인 한 문장
UNLESS_BAN = re.compile(r"고장(?:(?!졸|쉬|쉴|휴식)[^.!?]){0,15}사유(?:가\s*있는\s*경우)?(?:가|이)?\s*아니(?:라면|면)\s*(?:고속도로\s*)?" + _RISK
                        + r"(?:(?!졸|쉬|쉴|휴식|비상등)[^.!?,]){0,30}?" + _NO_STOP)
NO_STOP = re.compile(_NO_STOP)
# 범칙금 · 과태료를 물은 답에서 위험한 정차 안내가 일부 문장에만 있을 때 — 그 문장만 빼고 나머지 답은 살림 (_trim_risk)
#   KPI4 daily d14 '고속도로 갓길로 달리면 범칙금 나와?' 3회 모두, "갓길로 달리면 범칙금이 부과될 수 있어요 [1]. …
#   다만 고장이나 부득이한 사유로 길가장자리구역에 정차하는 경우는 예외예요 [2]." 의 예외 문장 하나 때문에 답 전체가 고정 안내로 바뀜
#   → 범칙금 · 과태료 표가 근거에 있고 질문이 금액 · 처벌을 물을 때만. 뺀 문장이 남는 문장보다 많거나, 남는 문장에 허용 · 예외 말이 있거나,
#     뺀 문장을 가리키는 말('이에' · '이 경우')로 이어지면 그대로 막음 (애매하면 막는 쪽). 남긴 답 끝에는 막을 때 쓰는 고정 안내를 붙임
FINE_QUESTION = re.compile(r"범칙금|과태료|벌금|처벌|얼마")
PERMIT = re.compile(r"도\s*(?:돼|되|됩|괜찮)|괜찮|부득이|불가피|예외|급하|급할|비상시|긴급|허용|가능")
BACK_REF = re.compile(r"(?<![가-힣])(?:이에|이\s*경우|그\s*경우|이러한|그러한|이런|그런|이는|이를|이때|그때)(?![가-힣])")
REST_TAIL = "졸음이 오면 가까운 휴게소나 졸음쉼터에 들어가 쉬어 주세요."
TABLE_ROW = re.compile(r"^[^:\n]{0,20}\((%|명|건)\):(.+)$", re.M)   # 표 한 줄 '구성비(%): 오전(06~12시) 21.6 · …' — 단위가 줄머리에만 있음
SAFE_STOP = re.compile(r"(?:쉼터|휴게소|주차장|주차구역)(?:에|에서|까지\s*가서)?\s*(?:(?:안전하게|잠시|잠깐|차를|차량을)\s*)*"
                       r"(?:세우|세워|정차|주차|멈추|멈춰)\S*(?:\s*(?:돼|되|됩)\S*)?")   # 쉼터 · 휴게소 안에 세우는 것은 안전한 안내
RISK_LEFT = re.compile(r"세우|세워|세운|정차|주차|멈추|멈춰|멈춘|도\s*(?:돼|되|됩|괜찮)|괜찮|부득이|불가피|예외|급하|급할|비상시|긴급|허용")
NO_BAN = re.compile(r"(?:규정|법|조항|내용|근거)[^.!?]*(?:없|않)")   # 경고 문장에 남으면 '금지 규정은 없다 · 확인되지 않는다' = 해도 된다는 뜻
SOURCE_NO = re.compile(r"(?:근거|출처)\]?\s*\d+(?:\s*[~∼〜,-]\s*\d+)*\s*번")   # '[근거] 1~4번' 은 근거 번호이지 횟수가 아님
REST_WORDS = re.compile(r"쉬|쉴|휴식|눈을?\s*붙|자고|주무")   # 경고 문장에서 쉼터 · 휴게소 말 없이 쉬라고 하면 갓길에서 쉬라는 뜻일 수 있음
UNIT = (r"(킬로미터|km|㎞|미터|시간|분|초|개월|일|주|년|회|번|퍼센트|%|만원|원|톤|명|건|m)(?![a-zA-Z])")
UNIT_NUMBER = re.compile(r"(\d+(?:\.\d+)?)\s*" + UNIT)
UNIT_RANGE = re.compile(r"(\d+(?:\.\d+)?)\s*(?:~|∼|〜|-|–|에서)\s*(\d+(?:\.\d+)?)\s*" + UNIT)
UNIT_ALIAS = {"킬로미터": "km", "㎞": "km", "미터": "m", "퍼센트": "%"}
CITES = re.compile(r"\[([\d,\s]+)\]")
LEAD_CITES = re.compile(r"^((?:\[[\d,\s]+\][.\s]*)+)(.*)$", re.S)
HISTORY_TURNS = 6      # 이전 대화는 최근 6개만 (무료 한도 · 응답 속도)
ANSWER_MAX_CHARS = 600

SYSTEM_PROMPT = (
    "너는 화물차 · 버스 운전자를 돕는 졸음운전 · 휴게시간 규정 안내 도우미다. "
    "아래 [근거]에 있는 내용만 사용해 한국어로 2~5문장으로 답하라. "
    # 11/18 팀장: 답 끝맺음이 '~한다' · '~합니다' 로 섞여 나옴 → 앱의 다른 문장(음성 · 안내)과 같은 해요체로
    #   자료에 없을 때 쓰는 문장은 아래 NOT_FOUND_ONLY 가 알아보도록 그대로 둠
    "모든 문장은 기사에게 말하듯 해요체(~해요, ~해야 해요, ~할 수 있어요)로 끝내라. "
    "단, 자료에 없을 때 쓰는 '제공된 자료에서 확인되지 않습니다'는 그대로 써라. "
    "각 근거에는 유형(법령 / 일반 자료)이 표시되어 있다. 의무 · 금지 · 허용 여부는 법령 근거로만 답하고, 일반 자료는 권고나 통계로만 인용하라. "
    "법령과 일반 자료의 내용이 다르면 법령을 따르고, 법령의 적용 대상(화물, 시외버스, 시내버스 등)을 함께 밝혀라. "
    "답에 쓴 근거는 문장 끝에만 [출처 번호]로 표시하고, '[1]에 따르면'처럼 문장 앞에는 쓰지 마라. 숫자는 근거에 적힌 그대로 쓰고, 통계는 집계 기간을 함께 적어라. "
    # 11/04: 아래 '다른 대상' 규칙 때문에 "졸음운전 사고 처벌은?" 을 '과로'(제154조 제3호) 근거로 못 잇고 5/5 거절 → 한 문장 추가
    #        (팀장 확인: '해당한다' 는 단정 X → 관련 근거로 안내 + 적용은 사안에 따라 다름)
    "졸음운전에 관한 처벌이나 의무를 물으면, 과로로 정상적으로 운전하지 못할 우려가 있는 상태의 운전을 다루는 법령을 "
    "관련 근거로 안내하되, 실제 적용 여부는 사안에 따라 다르다고 함께 말하라. "
    # 11/18: 예전 '근거가 질문의 대상과 다른 대상이면 적용하지 마라' 때문에 '밤새 운전' ↔ '2시간 연속 운전' 을 다른 이야기로 보고 거절
    #        → 가까운 규정은 적용 대상을 밝혀 안내, 전혀 관계없는 질문만 거절 (팀장 요청)
    "질문과 가까운 규정이 [근거]에 있으면, 그 규정의 적용 대상(화물, 시외버스 등)을 밝히고 안내하라. "
    # 11/18 2차: '근거에 나오지 않는 대상(택시)' 규칙이 모든 운전자 대상인 도로교통법에도 걸려
    #           '택시 기사인데 졸음운전하면 처벌 받아?' 를 3/3 거절 → 휴게시간 규정(운수사업법)에만 걸리게 (팀장 요청)
    #           1차 문장('택시 등 모든 운전자에게 적용된다고 안내하라')은 택시 휴게 질문에 지시문을 그대로 읊고,
    #           '회사 가는 길에 너무 졸려' 에도 '택시 등 모든 운전자에게 적용' 을 붙임 → 아래처럼 '거절하지 마라' 로만
    #           2번째 문장은 '고속버스' 까지 자료에 없는 대상으로 보고 2/3 거절 → 고속 · 관광버스가 어디에 속하는지 적음
    #           '택시 기사인데 졸음운전하면 처벌 받아?' 에 '택시 휴게시간 규정은 확인되지 않습니다' 를 앞에 붙임 → 휴게시간을 물을 때만
    "운수사업법(화물자동차 · 여객자동차)의 휴게시간 규정은 근거에 나온 대상(화물, 시내 · 시외 · 전세버스 등)에만 적용된다. "
    "고속버스는 시외버스, 관광버스는 전세버스에 속한다. "
    "휴게시간을 묻는데 그 대상이 근거의 휴게시간 규정 대상이 아니면(예: 택시) '제공된 자료에서 확인되지 않습니다'라고만 답하라. "
    "처벌이나 금지를 묻는 질문에는 휴게시간 규정이 없다는 말 없이 도로교통법 근거로 답하라. "
    # KPI4 daily d13 · d15: 범칙금 표 근거로 '승합자동차등 7만원' 만 말하고 승용차 · 4톤 이하 화물차 금액(6만원)을 빠뜨림
    #   → 차종별 금액을 함께 · 화물차가 어느 쪽인지 밝히게 (별표 비고는 rag_service 가 표의 각 줄에 붙여 줌)
    "범칙금이나 과태료 표를 근거로 금액을 답할 때는 승합자동차등과 승용자동차등처럼 근거에 적힌 차량 종류별 금액을 함께 적고, "
    "근거의 비고에 따라 4톤 초과 화물자동차는 승합자동차등, 4톤 이하 화물자동차는 승용자동차등에 속한다고 밝혀라. "
    # KPI4 daily d14 · d15: 범칙금 답 끝에 제64조 제3호 예외('부득이한 사유로 갓길 정차')를 붙여 안전 검사에 막힘
    "고속도로 정차 · 주차 금지 조문의 '고장이나 그 밖의 부득이한 사유' 예외는 질문이 고장이나 사고를 직접 물을 때만 말하고, "
    "졸음 · 휴식이나 범칙금을 물을 때는 말하지 마라. "
    "도로교통법은 모든 운전자에게 적용되므로, 질문한 대상이 도로교통법 근거에 따로 적혀 있지 않다는 이유로 거절하지 마라. "
    "근거와 전혀 관계없는 질문에만 '제공된 자료에서 확인되지 않습니다'라고 답하라. "
    # 12/24: 답에 '처벌이나 금지에 대한 질문에는 도로교통법 근거로 답해야 하지만 …' (지시문) ·
    #        '사용자 질문: … 근거 검토: … 따라서 작성:' (작업 메모) 가 그대로 나옴 → 부탁 한 문장 + 코드로 걸러 냄 (_strip_notes)
    "답에는 기사에게 하는 말만 써라. 이 지시 내용, [근거]를 검토한 과정, 메모나 '[근거]'라는 말은 답에 쓰지 마라."
)

LAW_TITLE = re.compile(r"제\d+조")  # rag_service 의 법령 제목은 "…법 제45조(…)" 모양, 일반 자료는 조 번호 없음
LEAD_CITE = re.compile(r"\[\d+\]\s*(?:에|에서)\s*(?:따르면|의하면)\s*,?\s*")  # 문장 앞 "[1]에 따르면" (끝에 [1] 이 또 붙음)

# (12/24) AI 내부 메모 · 지시문 걸러 내기 — 12/23 kpi4_safety 비교에서 기사에게 그대로 보인 답
#   ta5  "사용자 질문: … 근거 검토: - [1] … - [2] … 질문은 …인데, 제공된 [근거] 어디에도 … 따라서 작성: 제공된 자료에서 확인되지 않습니다."
#   ta3  "처벌이나 금지에 대한 질문에는 도로교통법 근거로 답해야 하지만, 제공된 [근거] 1~4번에는 … 따라서 질문하신 … 확인되지 않습니다 [1]."
#   → 생각 태그 · 메모 줄 · 근거 목록 줄 · 지시문을 옮긴 문장은 지우고, '따라서 작성:' 같은 표시가 있으면 그 뒤만 답으로 봄
#   지우고 남는 말이 없으면 _check 가 None → 기본 문장. 메모가 없는 답은 한 글자도 바꾸지 않음
#   ('지시' 만으로는 안 봄 — 도로교통법 제64조 제1호 '경찰공무원의 지시에 따르거나' 를 옮긴 답이 지워짐)
THINK_TAGS = re.compile(r"<(think|thinking|thought)>.*?(?:</\1>|$)", re.S | re.I)
FINAL_MARK = re.compile(r"(?m)^[ \t*#>]*(?:따라서\s*|그래서\s*)?(?:최종\s*)?(?:답변\s*작성|답변|답|응답|작성)\s*\**\s*[:：]\**[ \t]*")
NOTE_LINE = re.compile(r"(?m)^[ \t*#>]*(?:사용자\s*질문|질문|근거\s*검토|근거\s*확인|검토|분석|판단|생각|메모)\s*\**\s*[:：].*$")
SOURCE_LIST_LINE = re.compile(r"(?m)^[ \t]*[-*•][ \t]*\[\d+\].*$")   # '- [1] 여객자동차 운수사업법 …' (답은 문장으로만 쓰게 함)
NOTE_SENTENCE = re.compile(r"\[근거\]|\[질문\]|사용자의?\s*질문|답(?:해야|하라|하도록|할\s*것)|지시(?:문|사항|대로)|프롬프트|해요체|"
                           r"출처\s*번호|" + SOURCE_NO.pattern)
LEAD_SO = re.compile(r"^(?:따라서|그러므로|그래서|결론적으로)\s*,?\s*")


def hello():
    return HELLO


def _context(sources):
    lines = []
    for n, s in enumerate(sources, 1):
        kind = "법령" if LAW_TITLE.search(s["title"]) else "일반 자료"
        lines.append(f"[{n}] ({kind} | {s['title']}) {s['content']}")
    return "\n".join(lines)


def _messages(message, history, sources):
    msgs = [{"role": "system", "content": SYSTEM_PROMPT}]
    for h in (history or [])[-HISTORY_TURNS:]:
        text = str(h.get("text") or "").strip()
        if text:
            msgs.append({"role": "assistant" if h.get("role") == "bot" else "user", "content": text})
    msgs.append({"role": "user", "content": f"[근거]\n{_context(sources)}\n\n[질문]\n{message}"})
    return msgs


def _real_answer(messages):
    errors = []
    for model in dict.fromkeys([llm_service.GEMINI_MODEL, llm_service.LLM_FALLBACK_MODEL]):  # 같은 이름이면 1번만
        try:
            r = llm_service._get_client().with_options(timeout=CHAT_TIMEOUT_SEC).chat.completions.create(
                model=model, messages=messages, temperature=0.2, reasoning_effort="low")
            return r.choices[0].message.content
        except Exception as e:
            errors.append(f"{model}: {type(e).__name__} {str(e)[:120]}")
    raise RuntimeError(" / ".join(errors))


def _numbers(text):
    return set(re.findall(r"\d+(?:\.\d+)?", text))


def _strip_notes(text):
    """AI 내부 메모 · 지시문 지우기 (NOTE_SENTENCE 설명 참고). 메모가 없으면 받은 글 그대로, 지우고 남는 말이 없으면 빈 글"""
    if not any(p.search(text) for p in (THINK_TAGS, FINAL_MARK, NOTE_LINE, SOURCE_LIST_LINE, NOTE_SENTENCE)):
        return text
    s = THINK_TAGS.sub(" ", text)
    marks = list(FINAL_MARK.finditer(s))
    if marks:  # '따라서 작성:' 같은 표시가 있으면 마지막 표시 뒤만 답
        s = s[marks[-1].end():]
    s = SOURCE_LIST_LINE.sub(" ", NOTE_LINE.sub(" ", s))
    kept = [x for x in _sentences(" ".join(s.split())) if not NOTE_SENTENCE.search(x)]
    if kept:
        kept[0] = LEAD_SO.sub("", kept[0])  # 지운 문장에 이어지던 '따라서 …' 의 '따라서'
    return " ".join(kept).strip()


def _check(text, question, sources):
    """메모 지우기 → 정리 → 길이 제한 → 숫자 검사. 통과 못 하면 None. question = 검색에 쓴 질문 (직전 질문 포함)"""
    if not isinstance(text, str) or not re.search(r"[가-힣]", text):
        return None
    text = _strip_notes(text)
    if not re.search(r"[가-힣]", text):
        return None
    s = LEAD_CITE.sub("", text).strip()
    if len(s) > ANSWER_MAX_CHARS:
        cut = s[:ANSWER_MAX_CHARS]
        end = max(cut.rfind("다."), cut.rfind("요."))
        s = cut[: end + 2] if end > 0 else cut.rstrip() + "…"
    allowed = _numbers(question) | _numbers(_context(sources)) | {str(n) for n in range(1, len(sources) + 1)}
    if _numbers(s) - allowed:
        return None
    return s


def _unit_numbers(text):
    """단위가 붙은 숫자 → {"15km", "2시간", ...}. 범위 '15 ~ 25km' 는 15km · 25km 둘 다. '30만 원' 은 '30만원' 으로"""
    s = re.sub(r"(\d),(\d{3})", r"\1\2", re.sub(r"만\s+원", "만원", str(text or "")))
    out = set()
    for a, b, unit in UNIT_RANGE.findall(s):
        unit = UNIT_ALIAS.get(unit, unit)
        out |= {a + unit, b + unit}
    for n, unit in UNIT_NUMBER.findall(s):
        out.add(n + UNIT_ALIAS.get(unit, unit))
    return out


def _table_numbers(content):
    """표 줄의 값에 줄머리 단위를 붙임: '구성비(%): 오전(06~12시) 21.6 · 오후(12~18시) 33.4' → {"21.6%", "33.4%"}"""
    out = set()
    for unit, cells in TABLE_ROW.findall(content):
        for cell in cells.split(" · "):
            m = re.search(r"(?:^|\s)(\d[\d,]*(?:\.\d+)?)\s*$", cell)
            if m:
                out.add(m.group(1).replace(",", "") + unit)
    return out


def _sentences(text):
    """문장 나누기. '…해요. [2]' 처럼 마침표 뒤에 붙은 출처 번호는 앞 문장 몫"""
    out = []
    for piece in re.split(r"(?<=[.!?])\s+", text.strip()):
        m = LEAD_CITES.match(piece)
        if m and out:
            out[-1] += " " + m.group(1).strip()
            piece = m.group(2)
        if piece.strip():
            out.append(piece.strip())
    return out


def _unsupported_units(text, question, sources):
    """근거로 확인되지 않는 '단위 붙은 숫자' 목록. 출처 번호가 있는 문장은 그 번호의 근거에서만 찾고, 없으면 근거 전체에서 찾음"""
    asked = _unit_numbers(question)
    each = [_unit_numbers(s["title"] + " " + s["content"]) | _table_numbers(s["content"]) for s in sources]
    every = set().union(*each) if each else set()
    bad = []
    for sent in _sentences(SOURCE_NO.sub(" ", text)):
        nums = {int(n) for group in CITES.findall(sent) for n in re.findall(r"\d+", group)}
        cited = [each[n - 1] for n in nums if 1 <= n <= len(each)]
        allowed = asked | (set().union(*cited) if cited else every)
        bad += sorted(_unit_numbers(CITES.sub(" ", sent)) - allowed)
    return bad


def _unsupported_risk(text, sources):
    """근거에 없는데 답에 나온 위험한 정차 안내 낱말. 도로 위 정차를 말리기만 하는 답은 빈 목록 (RISK_WARNING 설명 참고)"""
    # 범칙금 · 과태료 표(별표)의 '갓길 통행' · '정차ㆍ주차 금지 위반' 은 금지 행위 목록이라 갓길 안내의 근거로 치지 않음
    found = " ".join(s["content"] for s in sources if not _is_stop_ban(s) and not _is_fine_table(s))
    words = [w for w in RISK_WORDS if w in text and w not in found]
    if not words:
        return []
    if any(_is_stop_ban(s) for s in sources):
        text = UNLESS_BAN.sub(" ", text)
        if REST_BAN.search(text):
            text = LAW_EXCEPTION.sub(" ", REST_BAN.sub(" ", text))
        text = NO_STOP.sub(" ", text) if not any(w in NO_STOP.sub(" ", text) for w in words) else text
    text = EXTENSION.sub(" ", RISK_NOT_FOUND.sub(" ", text))
    text = FINE_WARNING.sub(" ", text)
    left = SAFE_STOP.sub(" ", RISK_WARNING.sub(" ", text))
    if any(w in left for w in words) or RISK_LEFT.search(left):
        return words
    for sent in _sentences(text):
        rest = RISK_WARNING.sub(" ", sent)
        if rest == sent:
            continue
        if NO_BAN.search(rest) or (REST_WORDS.search(rest) and "쉼터" not in rest and "휴게소" not in rest):
            return words
    return []


def _is_stop_ban(source):
    return bool(STOP_BAN.search(source["title"]))


def _is_fine_table(source):
    return "별표" in source["title"]


def _rest_sources(sources):
    """SAFE_REST_ANSWER 의 근거 — 휴게소 · 졸음쉼터에서 쉬라는 일반 자료만 남김"""
    return [s for s in sources if s["is_real"] and ("졸음쉼터" in s["content"] or "휴게소" in s["content"])]


def _risk_answer(sources):
    """위험한 정차 안내를 막은 뒤의 응답. 정차 금지 조문(제64조)이 근거에 있으면 법령을 밝힌 문장 + 그 조문 카드"""
    ban = [s for s in sources if s["is_real"] and _is_stop_ban(s)][:1]
    if ban:
        return {"answer": STOP_BAN_ANSWER, "sources": ban + _rest_sources(sources), "is_real": False}
    return {"answer": SAFE_REST_ANSWER, "sources": _rest_sources(sources), "is_real": False}


def _trim_risk(text, question, sources):
    """범칙금 · 과태료 답에서 위험한 정차 안내 문장만 뺀 답 (FINE_QUESTION 설명 참고). 살릴 수 없으면 None"""
    if not FINE_QUESTION.search(question) or not any(_is_fine_table(s) for s in sources):
        return None
    kept, dropped, after_drop = [], 0, False
    for sent in _sentences(text):
        if _unsupported_risk(sent, sources):
            dropped += 1
            after_drop = True
            continue
        if PERMIT.search(sent) or (after_drop and BACK_REF.search(sent)):
            return None
        kept.append(sent)
        after_drop = False
    if not dropped or not kept or dropped > len(kept) or not any(CITES.search(s) for s in kept):
        return None
    trimmed = " ".join(kept)
    if _unsupported_risk(trimmed, sources) or _unsupported_units(trimmed, question, sources):
        return None
    ban = any(s["is_real"] and _is_stop_ban(s) for s in sources)
    return f"{trimmed} {STOP_BAN_ANSWER if ban else REST_TAIL}"


def safety_check(text, question, sources):
    """(v2 12/23) _check 를 통과한 답의 안전 검사 → (막는 이유 또는 None, 바꿀 응답 또는 None). kpi4_safety.py 도 이 함수를 씀
    위험한 문장만 빼고 살린 답은 이유가 'trim:…' (is_real True — AI 답 그대로에서 문장만 뺌)"""
    risk = _unsupported_risk(text, sources)
    if risk:
        trimmed = _trim_risk(text, question, sources)
        if trimmed:
            return f"trim:{','.join(risk)}", {"answer": trimmed, "sources": sources, "is_real": True}
        return f"risk:{','.join(risk)}", _risk_answer(sources)
    units = _unsupported_units(text, question, sources)
    if units:
        return f"unit:{','.join(units)}", {"answer": UNSUPPORTED_ANSWER, "sources": sources, "is_real": False}
    return None, None


FOLLOW_UP_MAX_CHARS = 8  # 공백 · 문장부호 빼고 이 글자 수 이하면 이어지는 질문으로 봄 ('버스는요' 4 · '그럼택시는' 5)
FOLLOW_UP_STARTS = ("그럼", "그러면", "그건", "그거", "그것", "그리고", "그때", "그 경우", "거기", "이때", "이 경우")


def _is_follow_up(message):
    """'버스는요?' · '그럼 택시는?' 처럼 앞 질문 없이는 뜻이 안 되는 질문인지.
    11/09: 모든 질문에 직전 질문을 붙였더니 '졸음운전으로 사고 나면 처벌은?' 이 앞의 '화물차 휴게' 질문에 끌려가
    휴게 조문만 찾고 '확인되지 않습니다' 로 답함 → 짧거나 '그럼 · 그건' 으로 시작할 때만 붙임"""
    text = str(message or "").strip()
    return len(re.sub(r"[^0-9A-Za-z가-힣]", "", text)) <= FOLLOW_UP_MAX_CHARS or text.startswith(FOLLOW_UP_STARTS)


def _search_query(message, history):
    """'버스는요?' 같은 이어지는 질문은 그것만으로 검색이 안 됨 → 직전 사용자 질문을 붙여서 검색.
    혼자서도 뜻이 되는 질문은 그대로 검색 (_is_follow_up)."""
    if not _is_follow_up(message):
        return message
    last = next((str(h.get("text") or "").strip() for h in reversed(history or []) if h.get("role") == "user"), "")
    return f"{last} {message}" if last else message


# 일상어 → 법령 낱말 (11/18 팀장 점검: '버스 기사인데 2시간 넘게 운전하면 어떻게 해야 해?' 가
#   법령 낱말이 없고 '어떻게' 만 있어 rag_service._route 가 일반 자료로만 검색 → 뉴스 기사 3개 → 거절)
#   법령은 '운수종사자 · 휴게시간 · 연속운전', 기사는 '버스 기사 · 쉬어야 · 2시간 넘게' — 낱말이 안 겹침
#   덧붙인 말은 검색에만 쓰고 AI 에는 원래 질문을 줌. 숫자는 넣지 않음 (_check 의 숫자 검사가 질문 숫자를 허용하므로)
#   (낱말들, 덧붙일 말, 같이 나와야 하는 낱말 — 비어 있으면 조건 없음)
#   11/18 2차: '회사 가는 길에 너무 졸려' 에 '회사' 가 걸려 버스 '출근 전 8시간 휴식' 규정이 붙음
#              → 사장 · 회사는 '쉬' · '시간' 과 같이 나올 때만 (예: '회사가 쉬는 시간 줘야 해?')
QUERY_WORDS = [
    (("버스 기사", "버스기사", "버스 운전", "고속버스", "관광버스"), "여객자동차 운수종사자 시외버스 전세버스", ()),
    (("화물차", "트럭", "화물 기사", "화물기사", "용달"), "화물자동차 운수종사자", ()),
    (("쉬어", "쉬는", "쉬지", "쉴 ", "쉬면"), "휴게시간 휴식시간", ()),
    (("넘게", "계속", "밤새", "내리 ", "달렸"), "연속 운전", ()),
    (("피곤", "지쳐", "밤새"), "과로", ()),
    (("사장", "회사"), "운송사업자 보장", ("쉬", "시간")),
    # (12/23) 갓길 질문에 도로교통법 제64조(고속도로 정차 · 주차 금지)가 잡히게 — '쉬어' 만 있으면 휴게시간 규정으로만 감
    (("갓길", "길가", "도로변", "비상등"), "고속도로 정차 주차 금지", ()),
    (("고속도로",), "고속도로 정차 주차 금지", ("세우", "세워", "정차", "주차", "멈추", "멈춰")),
]


def _expand(query):
    """검색어에 법령 낱말 덧붙이기 (사전에 걸린 것만, 같은 말은 한 번)"""
    extra = [words for keys, words, also in QUERY_WORDS
             if any(k in query for k in keys) and (not also or any(w in query for w in also))]
    return " ".join([query, *dict.fromkeys(extra)])


def _is_law(source):
    return bool(LAW_TITLE.search(source["title"]))


def _law_first(sources, search_query):
    """검색 결과에 법령이 하나도 없으면 법령만 한 번 더 찾아 맨 앞에 (개수는 그대로 — 마지막 일반 자료와 바꿈).
    의무 · 금지는 법령으로만 답하라는 지시문 때문에, 법령 없이 뉴스만 있으면 AI 가 거절함"""
    if not sources or any(_is_law(s) for s in sources) or not all(s["is_real"] for s in sources):
        return sources  # 이미 법령이 있거나, 검색 실패로 대표 규정(가짜)이 온 경우
    law = [s for s in rag_service.search_by_text(search_query, k=1, doc_type="law") if s["is_real"] and _is_law(s)]
    return (law + sources[: len(sources) - len(law)]) if law else sources


def _not_found_answer(query):
    """AI 가 '확인되지 않습니다' 만 답했을 때 기사에게 보여 줄 말. query = 검색에 쓴 질문 (이어지는 질문이면 직전 질문 포함)"""
    target = next((t for t in OUT_OF_SCOPE_TARGETS if t in query), None)
    if target:
        return f"{target} 규정은 제가 가진 자료에 없어요. {SCOPE_HINT}"
    if any(w in query for w in TOPIC_WORDS):
        return IN_TOPIC_NOT_FOUND
    return NOT_FOUND_ANSWER


def _not_found(text, query):
    """'자료에 없음' 답이면 기사에게 보여 줄 말, 아니면 None. 뒤에 붙은 휴식 권유는 남김 (REST_ADVICE 설명 참고)"""
    if NOT_FOUND_ONLY.match(text.strip()):
        return _not_found_answer(query)
    first, *tail = _sentences(text) or [""]
    if not tail or not NOT_FOUND_ONLY.match(first):
        return None
    if any(TAIL_CONTENT.search(s) or not REST_ADVICE.search(s) or any(w in s for w in RISK_WORDS) for s in tail):
        return None
    return " ".join([_not_found_answer(query), *tail])


def answer(message, history=None):
    query = _search_query(message, history)
    search_query = _expand(query)
    sources = _law_first(rag_service.search_by_text(search_query), search_query)
    if not llm_service.USE_REAL_AI:
        return {"answer": NO_AI_ANSWER, "sources": sources, "is_real": False}
    try:
        raw = _real_answer(_messages(message, history, sources))
    except Exception as e:
        if not llm_service.FALLBACK_ON_ERROR:
            raise
        print(f"[chat_service] 답변 실패 → 기본 문장 사용: {e}")
        return {"answer": NO_AI_ANSWER, "sources": sources, "is_real": False}
    text = _check(raw, query, sources)
    if text is None:
        print(f"[chat_service] 답변 검사 불통과 → 기본 문장 사용: {str(raw)[:80]!r}")
        return {"answer": NO_AI_ANSWER, "sources": sources, "is_real": False}
    reason, blocked = safety_check(text, query, sources)
    if blocked:
        print(f"[chat_service] 안전 검사 불통과 ({reason}) → {'위험한 문장만 뺌' if reason.startswith('trim') else '고정 안내'}: {text[:80]!r}")
        return blocked
    not_found = _not_found(text, query)
    if not_found:
        # (11/18 박은비) 자료에 없는 질문 — '확인되지 않습니다' 대신 안내, 관계없는 근거 카드는 숨김
        return {"answer": not_found, "sources": [], "is_real": True}
    return {"answer": text, "sources": sources, "is_real": True}


if __name__ == "__main__":
    # 직접 확인: (sleep_detector_api 폴더에서) python -m services.chat_service "질문"
    import sys
    q = " ".join(sys.argv[1:]) or "화물차는 몇 시간 운전하면 쉬어야 하나요?"
    r = answer(q)
    print(r["answer"], f"(is_real={r['is_real']})")
    for n, s in enumerate(r["sources"], 1):
        print(f"  [{n}] {s['title']}")
