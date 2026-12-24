// ═══════════════════════════════════════════════════════════════
// screens/quiz_screen.dart — 운전 중 음성 퀴즈 화면 (부품 A — 10/29 확정)
// ═══════════════════════════════════════════════════════════════
// 담당: D   |   우선: P1
// 수업 원본: (없음, 🔴 신규)
//
// [이 파일이 하는 일]
//   - 서버가 준 퀴즈 1문제를 소리로 읽고(VoiceService.speak) → 말로 대답을 듣고(listen) → 서버에 보내(submitAnswer)
//     결과 안내를 읽는다. 서버가 같은 유형의 새 문제(nextQuiz)를 주면 한 번 더 (최대 2번 기회)
//   - 운전 중이라 버튼 · 입력칸 없음 — 답은 말로만 (기획안 8-1)
//   - 통과해도 단계는 안 내려간다. 2번 실패하면 서버가 단계 +1 · no_response 경고를 저장하고 stage 로 알려 준다
//
// [쓰는 법 — 약속 (C 의 warning_screen 이 부른다)]
//   - final stage = await Navigator.push<int>(context, MaterialPageRoute(builder: (_) => QuizScreen(quiz: r.voiceQuiz!, stage: r.stage)));
//   - 끝나면 마지막 단계(int)를 돌려준다 → 받은 쪽이 그 값으로 경고 화면 색을 바꾼다
//   - 마이크 권한 · 인식기가 없으면(listen 이 null) 서버에 보내지 않고 바로 닫는다 — 실패로 세지 않는다
//   - 뒤로 가기를 눌러도 지금 단계를 돌려주며 닫힌다 (음성도 멈춘다)
//
// [주의]
//   - 말하기 · 듣기는 VoiceService 로만 한다 (flutter_tts / speech_to_text 를 직접 쓰지 않음)
//   - await 뒤에는 항상 mounted 확인, 닫을 때 VoiceService.stop()
//   - 퀴즈는 서버가 2단계에 들어갈 때마다 낸다 (11/18 2분 간격 뺌)
//
// 자세한 내용: 「파일 구조」 문서 · 「파이널 프로젝트 최종 기획안 10.13」 8-2
// ═══════════════════════════════════════════════════════════════
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/sleep_response.dart';
import '../services/api_service.dart';
import '../services/voice_service.dart';
import '../design_tokens.dart';
import '../theme.dart';
import '../widgets/buddy.dart';
import '../widgets/owl_says.dart' show balancedLines;

class QuizScreen extends StatefulWidget {
  final VoiceQuiz quiz;

  /// 퀴즈가 시작될 때의 단계 (배경 색)
  final int stage;

  /// (11/26 팀장) 지금 카메라 사진 1장 (운행 화면이 줌) — 2번째 듣기가 끝난 순간 찍어 두고, 응답 없음으로 저장됐을 때만 보낸다
  final Future<Uint8List?> Function()? takePhoto;

  /// 디자인 미리보기 전용 (tools/quiz_preview_main.dart) — 읽기 · 듣기를 하지 않고 이 글을 보여 준다. 앱에서는 쓰지 않음
  final String? previewGuide;
  final String? previewHeard;

  const QuizScreen({super.key, required this.quiz, required this.stage, this.takePhoto, this.previewGuide, this.previewHeard});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  late VoiceQuiz _quiz = widget.quiz;
  late int _stage = widget.stage;
  String _guide = '';
  String _heard = '';
  String _message = '';

  @override
  void initState() {
    super.initState();
    if (widget.previewGuide != null || widget.previewHeard != null) {
      _guide = widget.previewGuide ?? '';
      _heard = widget.previewHeard ?? '';
      return;
    }
    _run();
  }

  Future<void> _run() async {
    var tries = 0;
    while (mounted) {
      setState(() {
        _guide = '';
        _heard = '';
        _message = '';
      });
      await VoiceService.speak(_quiz.speak);
      if (!mounted) return;
      final heard = await VoiceService.listen(
        type: _quiz.type,
        display: _quiz.display,
        listenSec: _quiz.listenSec,
        onPartial: (t) {
          if (mounted) setState(() => _heard = t);
        },
        onGuide: (g) {
          if (mounted) setState(() => _guide = g);
        },
      );
      if (!mounted) return;
      if (heard == null) break; // 마이크 권한 없음 · 인식기 없음 → 서버에 보내지 않음 (실패로 안 셈)
      tries++;
      final photo = tries >= 2 ? widget.takePhoto?.call() : null; // 2번째 퀴즈가 끝난 순간 (통과하면 버림)
      try {
        final r = await ApiService.submitAnswer(_quiz.quizId, heard, VoiceService.lastAnswerSec);
        final eventId = r.noResponseEventId;
        if (eventId != null && photo != null) unawaited(_sendPhoto(eventId, photo)); // 뒤에서 — 3단계가 늦지 않게
        if (!mounted) return;
        setState(() {
          _stage = r.stage;
          _message = r.message;
          _guide = '';
        });
        await VoiceService.speak(r.message);
        if (!mounted) return;
        if (r.nextQuiz != null) {
          _quiz = r.nextQuiz!; // 두 번째 기회 (같은 유형 새 문제)
          continue;
        }
      } catch (e) {
        debugPrint('[quiz] 답 보내기 실패: $e'); // 서버 문제 → 퀴즈만 끝냄
      }
      break;
    }
    if (mounted) Navigator.of(context).pop(_stage);
  }

  // 실패해도 조용히 — 서버에는 2단계 경고 사진이 그대로 남는다
  static Future<void> _sendPhoto(int eventId, Future<Uint8List?> photo) async {
    try {
      final jpg = await photo;
      if (jpg != null) await ApiService.sendNoResponsePhoto(eventId, jpg);
    } catch (e) {
      debugPrint('[quiz] 퀴즈 뒤 사진 보내기 실패: $e');
    }
  }

  @override
  void dispose() {
    VoiceService.stop();
    super.dispose();
  }

  // ── 화면 (11/16 Figma 시안 '졸음운전 감지 앱5' 음성 퀴즈 — 디자인만. 읽기 · 듣기 · 채점 흐름은 위 그대로) ──
  // (11/16 팀장) 운전 중에 뜨는 화면이라 운행 · 경고 화면과 같은 남색 (밤에 흰 화면이 눈부시지 않게)
  // (11/18 피드백 · 애플 토큰) 흰 바탕 · 검정 제목 · 회색 설명 · 남색은 마이크에만
  static const Color _bg = AppColors.background;

  /// (12/25 사용자 요청) 따라 말할 문장 — 자연스러운 줄바꿈(뜻 단위, 단어 중간에서 안 끊김) · 모든 줄 같은 크기 · 시작선 맞춤
  ///   여는 따옴표 “ 는 시작선 바깥으로 살짝 내밀어서(애플식) 글자 시작선이 줄마다 똑같이 맞게
  static const TextStyle _sayStyle = TextStyle(fontSize: 46, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: AppColors.textPrimary);
  (List<String>, TextStyle, double) _fitLines(BuildContext context, String text, double maxW, double maxH, bool quoted) {
    final scaler = MediaQuery.textScalerOf(context);
    double widthOf(String t) => (TextPainter(text: TextSpan(text: t, style: _sayStyle), textDirection: TextDirection.ltr, textScaler: scaler)..layout()).width;
    final q = quoted ? widthOf('“') : 0.0;
    final base = _sayStyle.fontSize!;
    // 줄 나눔 하나에 대해: 모든 줄 같은 크기로 카드에 들어가는 가장 큰 글씨
    double sizeFor(List<String> ls) {
      final shown = [for (final (i, l) in ls.indexed) '$l${quoted && i == ls.length - 1 ? '”' : ''}'];
      final widest = shown.map(widthOf).reduce((a, b) => a > b ? a : b) + q;
      final byW = base * maxW / widest;
      final byH = (maxH - 4 * (ls.length - 1)) / (ls.length * 1.25 * scaler.scale(1));
      return [base, byW, byH].reduce((a, b) => a < b ? a : b);
    }
    // (12/25 사용자 요청) 글씨 크게 — 뜻 단위 두 줄, 그래도 작으면 긴 줄을 뜻 단위로 한 번 더 나눠 세 줄 (더 큰 쪽)
    var lines = balancedLines(text);
    final longest = lines.indexed.reduce((a, b) => widthOf(a.$2) >= widthOf(b.$2) ? a : b);
    final sp = longest.$2.contains(' ') ? balancedLines(longest.$2, maxChars: 0) : <String>[longest.$2];
    if (sp.length == 2 && lines.length < 3) {
      final three = [...lines.sublist(0, longest.$1), ...sp, ...lines.sublist(longest.$1 + 1)];
      if (sizeFor(three) > sizeFor(lines)) lines = three;
    }
    final size = sizeFor(lines);
    final shown = [for (final (i, l) in lines.indexed) '$l${quoted && i == lines.length - 1 ? '”' : ''}'];
    return (shown, _sayStyle.copyWith(fontSize: size), q * size / base);
  }

  @override
  Widget build(BuildContext context) {
    final again = _guide.contains('다시');
    final listening = _guide.isNotEmpty;
    final stateColor = again ? AppColors.rest : AppColors.normal; // 다시 듣는 중이면 주황, 처음이면 초록
    final question = _quiz.type == 'add' ? _quiz.display : '“${_quiz.display}”';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_stage);
      },
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          surfaceTintColor: _bg,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 22),
            tooltip: '닫기',
            onPressed: () => Navigator.of(context).pop(_stage),
          ),
          // (12/25 사용자 요청) 제목 '음성 퀴즈' 대신 지금 단계 — 예: '2단계 · 휴식 권고'
          title: Text('${_stage.clamp(0, 3)}단계 · ${const ['정상', '주의', '휴식 권고', '긴급'][_stage.clamp(0, 3)]}'),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.l, 4, AppSpace.l, AppSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 36), // (12/25 사용자 요청) '크게 말하세요' · 문장 카드를 기사 눈높이로 (22 → 48 → 조금 위로 36)
                // (12/25 사용자 요청) 위 단계 알약은 빼고, 그 자리에 카드 안에 있던 '이모지 + 크게 말하세요'를 올림
                Row(children: [
                  // (12/25 사용자 요청) 이모지 · 글자 크기 맞추고 키움 — 이모지 높이 = 글자 한 줄 높이 (24 × 1.3 ≈ 32)
                  const Buddy(stage: 2, size: 32, breathe: false), // (11/23 사용자 요청) 2단계 주황
                  const SizedBox(width: 10),
                  const Text('크게 말하세요', style: TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: AppColors.textPrimary)),
                ]),
                const SizedBox(height: 16),
                // (12/25 사용자 요청) 카드에는 따라 말할 문장만 — “ ” 안에, 카드 정가운데(가로 · 세로), 글씨 크게, 줄마다 크기 똑같이
                //   자연스러운 두 줄 (예: “안전 운전을 / 최우선으로 하겠습니다”) · 글자 시작선 맞춤 · 글 덩어리는 카드 가운데
                Container(
                  height: 228, // (12/25 사용자 요청) 글씨 크게 — 카드도 조금 키움
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    color: Colors.white, // (11/24 신한 슈퍼SOL) 흰 카드 · 테두리 없이 부드러운 그림자
                    boxShadow: AppShadow.card,
                  ),
                  child: LayoutBuilder(builder: (context, box) {
                    final plain = question.replaceAll('"', '').replaceAll('“', '').replaceAll('”', '').trim();
                    final quoted = _quiz.type != 'add'; // 계산 문제는 따옴표 없이
                    final (lines, style, quoteW) = _fitLines(context, plain, box.maxWidth, box.maxHeight, quoted);
                    return Center(
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        for (final (i, line) in lines.indexed) ...[
                          if (i > 0) const SizedBox(height: 4),
                          Padding(
                            padding: EdgeInsets.only(left: i == 0 ? 0 : quoteW), // 둘째 줄부터는 따옴표 폭만큼 들여서 글자 시작선 맞춤
                            child: Text('${quoted && i == 0 ? '“' : ''}$line', maxLines: 1, softWrap: false, style: style),
                          ),
                        ],
                      ]),
                    );
                  }),
                ),
                const Spacer(flex: 3), // (12/25 사용자 요청) 마이크 조금 아래로 — 위 여백 3 : 아래 여백 2
                // 마이크 (듣는 중이면 물결)
                Center(child: _MicOrbit(active: listening, color: stateColor)),
                const SizedBox(height: 12),
                // (11/24 사용자 요청) 남색 점 + '듣는 중' — 카드 안 '크게 말하세요' 와 같은 시작선 · '들은 글자' 칸은 뺌 (결과는 이 줄에)
                SizedBox(
                  height: 30,
                  child: listening
                      ? Padding(
                          padding: EdgeInsets.zero, // (11/25 사용자 요청) 아래 '들은 문장' 네모와 같은 시작선
                          child: Row(children: [
                            Container(width: 9, height: 9, decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle)),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(again ? '다시 한번 말씀해 주세요' : '듣는 중',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.headline.copyWith(color: AppColors.textPrimary)),
                            ),
                          ]),
                        )
                      : null,
                ),
                const Spacer(flex: 2),
                // 들은 글자 · 결과 (11/24 사용자 요청으로 다시 넣음)
                // (11/24 사용자 요청) 조금 위로 · 크게
                Container(
                  constraints: const BoxConstraints(minHeight: 110),
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(AppRadius.card), boxShadow: AppShadow.card),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // (12/25 사용자 요청) 애플식 문구 — 작은 회색 제목 + 큰 글, 아직 못 들었으면 회색 안내
                      Text(_message.isNotEmpty ? '결과' : '들은 말',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                      const SizedBox(height: 8),
                      Text(
                        _message.isNotEmpty ? _message : (_heard.isEmpty ? '말씀하시면 여기에 보여요' : _heard),
                        style: TextStyle(fontSize: _message.isEmpty && _heard.isEmpty ? 20 : 24, height: 1.35, fontWeight: FontWeight.w700,
                            color: _message.isEmpty && _heard.isEmpty ? AppColors.textMuted : AppColors.textPrimary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28), // (11/24) 아래 여백 — 칸을 조금 위로
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 마이크 원 — 흰 가운데 + 듣는 중이면 바깥으로 퍼지는 물결 3겹
class _MicOrbit extends StatefulWidget {
  final bool active;
  final Color color;
  const _MicOrbit({required this.active, required this.color});

  @override
  State<_MicOrbit> createState() => _MicOrbitState();
}

class _MicOrbitState extends State<_MicOrbit> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      height: 200,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(
          alignment: Alignment.center,
          children: [
            for (var i = 0; i < 3; i++)
              Builder(builder: (_) {
                final t = widget.active ? (_c.value + i / 3) % 1.0 : 0.25 + i * 0.25;
                return Container(
                  width: 96 + 100 * t,
                  height: 96 + 100 * t,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: AppColors.navy.withValues(alpha: widget.active ? (1 - t) * 0.35 : 0.06), width: 2),
                  ),
                );
              }),
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: AppColors.navy,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.25), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: const Icon(Icons.mic_rounded, size: 42, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}
