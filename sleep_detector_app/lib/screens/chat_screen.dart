// ═══════════════════════════════════════════════════════════════
// screens/chat_screen.dart — 규정 도우미 채팅
// ═══════════════════════════════════════════════════════════════
// 담당: 장수연   |   우선: P2
//
// [이 파일이 하는 일]
//   - 졸음운전 · 휴게 규정 Q&A — 첫 인사, 추천 질문, 질문 → 답 + 근거 규정
//
// [서버 약속 — sleep_detector_api/routers/chat.py]
//   - GET  /chat/hello → {"message"}
//   - POST /chat (로그인 필요) {message, history: [{role: 'user'|'bot', text}]}
//       → {"success", "answer", "sources": [{title, source, content, is_real}], "is_real"}
//
// [정한 것]
//   - 응답 키: message / answer · sources · is_real
//     추천 질문은 서버가 주지 않아서 _greetingSuggestions — 답이 올 때마다 아직 안 물어본 것만 다시 보여 줌
//   - 답 아래에 근거 규정(sources) — regulation_screen.dart 의 RegulationCard (collapsible), 누르면 원문
//   - is_real == false → "AI 답변 아님 — 규정 원문" 표시
//   - MainScreen(권덕윤) 의 '규정 도우미' 탭 안에 들어가므로 AppBar 없음 (제목은 MainScreen 이 보여 줌)
//   - 서버 호출: api_service.dart(전지혜) 에 chatHello · sendChat 이 아직 없어서 이 파일 아래 _chatHello · _sendChat.
//     전지혜가 api_service.dart 에 만들면 그쪽으로 바꾼다. 토큰은 AuthService.authHeaders() (권덕윤)
//
// 자세한 내용: 「파일 구조」 문서 · 「파이널 프로젝트 최종 기획안 10.13」
// ═══════════════════════════════════════════════════════════════
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/auth_service.dart';
import '../design_tokens.dart';
import '../theme.dart';
import '../widgets/press.dart';
import '../widgets/buddy.dart';
import 'guide_screen.dart';

const String _baseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000');
const Duration _timeout = Duration(seconds: 40); // RAG + Gemini 라 조금 길게
const List<String> _greetingSuggestions = [
  '연속 운전 기준은?',
  '얼마나 쉬어야 하나요?',
  '졸음운전 사고 처벌은?',
  '운전 중 휴대전화 써도 돼?',
];

// 메시지 한 줄
class ChatMessage {
  final String text;
  final bool isMine;
  final List<Map<String, dynamic>> sources; // 근거 규정 (봇 답만)
  final bool isReal; // false 면 AI 답변 아님 — 규정 원문만

  ChatMessage(this.text, {required this.isMine, this.sources = const [], this.isReal = true});

  Map<String, String> toJson() => {'role': isMine ? 'user' : 'bot', 'text': text};
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messages = <ChatMessage>[];
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();

  List<String> _suggestions = [];
  final _asked = <String>{}; // 답을 받은 질문 (추천 질문에서 뺄 것)
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _loadGreeting();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // 첫 인사 불러오기
  Future<void> _loadGreeting() async {
    try {
      final res = await _chatHello();
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(res['message'] as String, isMine: false));
        _suggestions = List<String>.from(_greetingSuggestions);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage('안녕하세요, 졸음 가드 규정 도우미예요\n졸음운전 · 연속 운전 휴게시간 규정을 물어보세요', isMine: false));
        _suggestions = List<String>.from(_greetingSuggestions);
      });
    }
    _scrollToBottom();
  }

  // 메시지 보내기 - 이전 대화를 함께
  Future<void> _send(String text) async {
    final message = text.trim();
    if (message.isEmpty || _isSending) return;

    final history = _messages.length > 6
        ? _messages.sublist(_messages.length - 6) // 이전 대화(최근 6개만)를 서버에 함께 보낸다 (맥락 유지)
        : List<ChatMessage>.from(_messages);

    setState(() {
      _messages.add(ChatMessage(message, isMine: true));
      _suggestions = [];
      _isSending = true;
    });
    _inputController.clear();
    _scrollToBottom();

    try {
      final res = await _sendChat(message: message, history: history.map((m) => m.toJson()).toList());
      if (!mounted) return;
      setState(() {
        _asked.add(message);
        _messages.add(
          ChatMessage(
            res['answer'] as String,
            isMine: false,
            sources: [for (final s in (res['sources'] as List? ?? const [])) Map<String, dynamic>.from(s as Map)],
            isReal: res['is_real'] == true,
          ),
        );
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e is TimeoutException
          ? '응답이 너무 늦어요\n잠시 뒤 다시 시도해 주세요'
          : e is _LoginRequired
          ? '로그인이 필요해요\n다시 로그인해 주세요'
          : '연결에 문제가 있어요\n네트워크를 확인해 주세요';
      setState(() {
        _messages.add(ChatMessage('⚠️ $msg', isMine: false));
      });
    } finally {
      // 답이 오면(실패해도) 추천 질문을 다시 — 이미 답을 받은 질문은 빼고
      if (mounted) {
        setState(() {
          _isSending = false;
          _suggestions = _greetingSuggestions.where((q) => !_asked.contains(q)).toList();
        });
      }
      _scrollToBottom();
    }
  }

  // 자동 스크롤 - 맨 아래로 스크롤
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  // ── 화면 (11/16 Figma 시안 '졸음운전 감지 앱5' 규정 도우미 — 디자인만. 서버 호출 · 대화 흐름은 위 그대로) ──
  static const Color _bg = Color(0xFFF2F2F2); // (12/29 사용자 요청) 크림 → 오호라 포폴과 같은 연한 회색

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // AppBar 는 MainScreen 것 (탭 안)
      backgroundColor: _bg,
      resizeToAvoidBottomInset: true, // 키보드가 올라올 때 화면을 밀어 올린다
      body: Column(
        children: [
          // (12/29 사용자 요청 · 애플식 첫 화면) 아직 아무것도 안 물어봤으면 캐릭터 · 인사를 빈 공간 가운데에 — 질문하면 보통 채팅으로
          if (_messages.length <= 1 && !_isSending)
            Expanded(child: _emptyHello())
          else
          Expanded(
            child: ListView(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                _greeting(),
                const SizedBox(height: 14),
                for (final m in _messages.skip(1)) _bubble(m),
                if (_isSending) _typingBubble(),
              ],
            ),
          ),
          // (11/18 사용자 요청) 빠른 질문은 처음부터 입력창 바로 위 한 줄 — 옆으로 밀어서 다 볼 수 있게
          if (!_isSending) _suggestionRow(), // (11/23) 사용 가이드 알약은 늘 보이게
          _inputBar(),
        ],
      ),
    );
  }

  // 첫 화면 가운데 인사 — 캐릭터 64 · 인사 20 굵게 · 한 줄 설명 15 회색 (가운데보다 살짝 위가 눈에 편함)
  Widget _emptyHello() => const Align(
        alignment: Alignment(0, -0.12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Buddy(stage: 0, size: 64),
          SizedBox(height: 16),
          Text('안녕하세요, 규정 도우미예요', style: TextStyle(fontSize: 20, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: AppColors.textPrimary)),
          SizedBox(height: 8),
          Text('궁금한 규정을 편하게 물어보세요', style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.textSecondary)),
        ]),
      );

  Widget _avatar() => const Buddy(stage: 0, size: 40, breathe: false); // (11/19) 작은 캐릭터 얼굴

  // 첫 인사 — (11/18 사용자 요청) 큰 굵은 제목 + 벽돌 같은 2×2 카드 대신, 보통 채팅앱처럼
  //   평범한 말풍선 한 개 + 그 아래 '빠른 질문' 알약 버튼 (GS · 카카오 상담 챗봇 느낌)
  Widget _greeting() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _avatar(),
        const SizedBox(width: 10),
        // (11/18 피드백) 첫 인사 말풍선은 오른쪽 끝까지 — 아래 보내기 버튼 끝과 같은 선
        Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: _botBox,
            // (12/29 사용자 요청 · 애플식) 제목 한 줄 + 본문 두 줄 — 뜻 덩어리에서 줄을 나눔 ('알려 / 드릴게요' 처럼 어색하게 안 끊기게)
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
              Text('안녕하세요, 규정 도우미예요', style: TextStyle(fontSize: 15, height: 1.5, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
              SizedBox(height: 2),
              Text('궁금한 규정을 편하게 물어보세요', style: TextStyle(fontSize: 15, height: 1.5, color: AppColors.textSecondary)),
            ]),
          ),
        ),
      ],
    );
  }

  // 봇 말풍선 — 흰 화면 위 연회색 (왼쪽 위만 덜 둥글게 = 말풍선 꼬리 느낌)
  static const BoxDecoration _botBox = BoxDecoration(
    color: Color(0x0F1F2A5C), // (11/24) 운행 기록 맨 위 바탕 파랑
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(6),
      topRight: Radius.circular(20),
      bottomLeft: Radius.circular(20),
      bottomRight: Radius.circular(20),
    ),
  );

  // 빠른 질문 알약 — 흰 바탕 · 옅은 회색 테두리 · 남색 글자
  // (11/18 피드백 · 애플 토큰) 테두리 · 남색 없이 연한 회색 칸(systemGray6) + 검정 글자 · 작게 (입력칸과 같은 톤)
  Widget _quickPill(String q, {VoidCallback? onTap}) => Press(child: Material(
        color: Color(0x0F1F2A5C), // (11/24) 운행 기록 맨 위 바탕 파랑
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap ?? () => _send(q),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            child: Text(q, style: AppType.footnote.copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary)), // (12/29) 인사 제목과 같은 색 · 굵기
          ),
        ),
      ));

  // 입력창 위 한 줄 — 옆으로 밀어서 넘김 (화면 끝에서 살짝 잘려 보여서 더 있다는 걸 알 수 있음)
  Widget _suggestionRow() {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        physics: const BouncingScrollPhysics(), // 애플처럼 끝에서 살짝 튕김
        children: [
          // (11/23 사용자 요청) 맨 앞 '사용 가이드는?' — 누르면 사용 가이드 화면 (질문으로 보내지 않음 · 늘 보임)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _quickPill('어떻게 쓰나요?', // (11/23 사용자 요청)
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuideScreen()))),
          ),
          for (final q in _suggestions) Padding(padding: const EdgeInsets.only(right: 8), child: _quickPill(q)),
        ],
      ),
    );
  }

  // '입력 중...' 표시
  Widget _typingBubble() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          _avatar(),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: _botBox,
            child: const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        ],
      ),
    );
  }

  // 말풍선 - 내 말은 오른쪽 남색, 부엉이 답은 왼쪽 흰색 (+ 근거 규정은 한 줄씩 접어서)
  Widget _bubble(ChatMessage m) {
    if (m.isMine) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Align(
          alignment: Alignment.centerRight,
          child: Container(
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20), // (1/2 정합성) 봇 말풍선과 같은 20
                topRight: Radius.circular(6),
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
              ),
            ),
            child: Text(m.text, style: const TextStyle(fontSize: 15, height: 1.45, color: Colors.white)),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _avatar(),
          const SizedBox(width: 10),
          Flexible(
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: _botBox,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // AI 가 답하지 못해 규정 원문만 보여 줄 때
                  // (11/18 피드백 · 애플 스타일) AI 대신 규정 원문으로 답할 때 — 주황 대신 흰 칸 + 회색 작은 글
                  if (!m.isReal)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.fromLTRB(7, 3, 9, 3),
                      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(4)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.menu_book_rounded, size: 13, color: AppColors.textSecondary),
                        const SizedBox(width: 4),
                        Text('규정 원문으로 안내해요',
                            style: AppType.caption.copyWith(fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                      ]),
                    ),
                  Text(m.text, style: AppType.callout.copyWith(height: 1.5, color: AppColors.textPrimary)),
                  if (m.sources.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text('참고한 규정', style: AppType.caption.copyWith(fontWeight: FontWeight.w600, color: AppColors.textMuted)),
                    const SizedBox(height: 4),
                    for (var k = 0; k < m.sources.length; k++) ...[
                      if (k > 0) const Divider(height: 1, thickness: 1, color: AppColors.fill),
                      _SourceLine(src: m.sources[k]),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 입력창 — 둥근 칸 + 남색 네모 보내기
  Widget _inputBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      color: _bg,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _inputController,
                enabled: !_isSending,
                textInputAction: TextInputAction.send,
                onSubmitted: _send,
                maxLength: 500, // 서버 ChatRequest.message 최대 500자
                style: const TextStyle(fontSize: 15),
                decoration: InputDecoration(
                  hintText: '규정에 대해 물어보세요',
                  counterText: '',
                  filled: true,
                  fillColor: const Color(0x0F1F2A5C), // (11/24) 운행 기록 맨 위 바탕 파랑
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999), borderSide: const BorderSide(color: AppColors.navy, width: 1.5)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Press(enabled: !_isSending, scale: 0.9, child: Material(
              color: _isSending ? AppColors.textMuted : AppColors.navy,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _isSending ? null : () => _send(_inputController.text),
                child: const SizedBox(width: 46, height: 46, child: Icon(Icons.arrow_upward_rounded, size: 24, color: Colors.white)),
              ),
            )),
          ],
        ),
      ),
    );
  }
}

/// 근거 규정 한 줄 — 제목만 보이고 누르면 원문 (주소 · 발행일 같은 글은 숨김)
class _SourceLine extends StatefulWidget {
  final Map<String, dynamic> src;
  const _SourceLine({required this.src});

  @override
  State<_SourceLine> createState() => _SourceLineState();
}

class _SourceLineState extends State<_SourceLine> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final title = '${widget.src['title'] ?? '규정'}'.split(' (').first;
    final content = '${widget.src['content'] ?? ''}'.trim();
    return InkWell(
      onTap: content.isEmpty ? null : () => setState(() => _open = !_open),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.description_outlined, size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.footnote.copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                ),
                if (content.isNotEmpty) ...[
                  Text(_open ? '접기' : '원문 보기', style: AppType.caption.copyWith(color: AppColors.textMuted)),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: AppMotion.normal,
                    child: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppleGray.chevron),
                  ),
                ],
              ],
            ),
            if (_open)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(10),
                constraints: const BoxConstraints(maxHeight: 220),
                decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppRadius.small)),
                child: SingleChildScrollView(
                  child: Text(content, style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.textSecondary)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── 서버 호출 (전지혜가 api_service 에 chatHello · sendChat 을 만들면 그쪽으로) ──
class _LoginRequired implements Exception {}

// 첫 인사 (GET /chat/hello)
Future<Map<String, dynamic>> _chatHello() async {
  final url = Uri.parse('$_baseUrl/chat/hello');
  final response = await http.get(url).timeout(const Duration(seconds: 10));
  if (response.statusCode == 200) {
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }
  throw Exception('서버 오류: ${response.statusCode}');
}

// 질문 (POST /chat) — 로그인 필요
Future<Map<String, dynamic>> _sendChat({required String message, required List<Map<String, String>> history}) async {
  final url = Uri.parse('$_baseUrl/chat');
  final response = await http
      .post(url, headers: await AuthService.authHeaders(), body: jsonEncode({'message': message, 'history': history}))
      .timeout(_timeout);
  if (response.statusCode == 200) {
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  } else if (response.statusCode == 401) {
    throw _LoginRequired();
  }
  throw Exception('서버 오류: ${response.statusCode}');
}
