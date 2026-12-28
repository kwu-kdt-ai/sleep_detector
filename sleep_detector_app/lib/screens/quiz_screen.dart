// ═══════════════════════════════════════════════════════════════
// screens/quiz_screen.dart — 운전 중 음성 퀴즈 화면 (부품 A — 10/29 확정)
// ═══════════════════════════════════════════════════════════════
// 담당: 권덕윤   |   우선: P1
// 수업 원본: (없음, 🔴 신규)
//
// [이 파일이 하는 일]
//   - 서버가 준 퀴즈 1문제를 소리로 읽고(VoiceService.speak) → 말로 대답을 듣고(listen) → 서버에 보내(submitAnswer)
//     결과 안내를 읽는다. 서버가 같은 유형의 새 문제(nextQuiz)를 주면 한 번 더 (최대 2번 기회)
//   - 운전 중이라 버튼 · 입력칸 없음 — 답은 말로만 (기획안 8-1)
//   - 통과해도 단계는 안 내려간다. 2번 실패하면 서버가 단계 +1 · no_response 경고를 저장하고 stage 로 알려 준다
//
// [쓰는 법 — 약속 (전지혜의 warning_screen 이 부른다)]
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
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/sleep_response.dart';
import '../quiz_line_breaks.dart';
import '../services/api_service.dart';
import '../services/voice_service.dart';
import '../design_tokens.dart';
import '../theme.dart';
import '../widgets/buddy.dart';

class QuizScreen extends StatefulWidget {
  final VoiceQuiz quiz;

  /// 퀴즈가 시작될 때의 단계 (배경 색)
  final int stage;

  /// (11/26 박은비) 지금 카메라 사진 1장 (운행 화면이 줌) — 2번째 듣기가 끝난 순간 찍어 두고, 응답 없음으로 저장됐을 때만 보낸다
  final Future<Uint8List?> Function()? takePhoto;

  /// 디자인 미리보기 전용 (tools/quiz_preview_main.dart) — 읽기 · 듣기를 하지 않고 이 글을 보여 준다. 앱에서는 쓰지 않음
  final String? previewGuide;
  final String? previewHeard;

  /// (사용자 요청) 2단계로 넘어갈 때 운행 화면에서 알람 · 음성을 다 듣고 나서 퀴즈가 뜨면 그 몇 초가 어색함 →
  ///   퀴즈를 바로 띄우고, 그 알람 · 음성은 퀴즈 화면이 처음에 한 번 들려준다 (없으면 바로 퀴즈)
  final Future<void> Function()? intro;

  const QuizScreen({super.key, required this.quiz, required this.stage, this.takePhoto, this.intro, this.previewGuide, this.previewHeard});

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
    if (widget.intro != null) {
      await widget.intro!();
      if (!mounted) return;
    }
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
  // (11/16 박은비) 운전 중에 뜨는 화면이라 운행 · 경고 화면과 같은 남색 (밤에 흰 화면이 눈부시지 않게)
  // (11/18 피드백 · 애플 토큰) 흰 바탕 · 검정 제목 · 회색 설명 · 남색은 마이크에만
  static const Color _bg = AppColors.background;

  /// (사용자 요청) 따라 말할 문장 — 4~5글자씩 끊기 · 모든 줄 같은 크기 · 줄 시작선 맞춤 · 글 덩어리는 카드 가운데
  ///   여는 따옴표 “ 는 시작선 바깥으로 살짝 내밀어서(애플식) 글자 시작선이 줄마다 똑같이 맞게
  static const TextStyle _sayStyle = TextStyle(fontSize: 44, height: 1.3, fontWeight: FontWeight.w800, letterSpacing: -1.2, color: AppColors.textPrimary); // (사용자 요청) 크게 · 어떤 문장이든 같은 크기 (모든 문장이 44 그대로 들어가게 줄을 나눔)
  /// (사용자 요청) 결과는 정보 위계로 — (해야 할 일: 굵고 크게, 이유: 아래 작게). 서버가 보내는 결과 문장은 아래처럼 정해 둠
  ///   여기 없는 문장은 마지막 문장을 크게, 그 앞 문장들을 작게 (마침표는 뺌 · 읽어 주는 음성은 그대로)
  static const Map<String, (String, String?)> _resultBreaks = {
    '확인했어요. 안전 운행하세요.': ('안전 운행하세요', '확인했어요'),
    '확인했어요. 쉼터까지 조심히 가세요.': ('쉼터까지 조심히 가세요', '확인했어요'),
    '확인했어요. 안전한 곳에 정차해 주세요.': ('안전한 곳에\n정차해 주세요', '확인했어요'),
    '다시 한 번 말씀해 주세요.': ('다시 한 번 말씀해 주세요', null),
    '응답이 없어 관리자에게 알렸어요. 안전한 곳에 정차해 주세요.': ('안전한 곳에\n정차해 주세요', '응답이 없어 관리자에게 알렸어요'),
  };
  static (String, String?) _resultParts(String m) {
    final known = _resultBreaks[m.trim()];
    if (known != null) return known;
    final parts = m.trim().split(RegExp(r'\.\s*')).where((p) => p.trim().isNotEmpty).toList();
    if (parts.isEmpty) return (m.trim(), null);
    return (parts.last.trim(), parts.length > 1 ? parts.sublist(0, parts.length - 1).join(' ') : null);
  }

  /// (사용자 요청) 따라 말할 문장은 4 ~ 6글자씩 짧게(글씨 크게) + 뜻이 이어지게 끊기 — 문장 100개는 quiz_line_breaks.dart 에 나눠 둔 대로.
  ///   거기 없는 문장만 띄어쓰기 자리에서 알아서 ('참지 말고' 같은 말은 안 끊음)
  static List<String> _meaningLines(String text) {
    if (text.contains('\n')) return text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList(); // 문장에 줄바꿈이 있으면 그대로
    final w = text.split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    final fixed = quizLineBreaks[w.join(' ')]; // 문장 100개는 사람이 직접 나눠 둔 대로
    if (fixed != null) return fixed;
    if (w.length <= 1) return w;
    int len(int a, int b) => w.sublist(a, b).join().length;
    bool glued(int i) => w[i - 1].endsWith('지') && RegExp(r'^(말|않|못)').hasMatch(w[i]); // i 앞에서 끊으면 어색한 곳
    // 한 줄 6글자 안(띄어쓰기 빼고, 한 단어가 더 길면 그 단어만 한 줄)으로 가장 적은 줄 수 · 어색한 자리는 피함 · 줄 길이는 고르게
    List<String>? best;
    var bestScore = double.infinity;
    void tryCuts(List<int> cuts) {
      final b = [0, ...cuts, w.length];
      final segs = [for (var i = 0; i < b.length - 1; i++) (b[i], b[i + 1])];
      if (segs.any((s) => len(s.$1, s.$2) > 6 && s.$2 - s.$1 > 1)) return;
      final lens = segs.map((s) => len(s.$1, s.$2));
      final score = segs.length * 10 + cuts.where(glued).length * 9 + (lens.reduce(max) - lens.reduce(min)) * 0.2;
      if (score < bestScore) {
        bestScore = score;
        best = [for (final s in segs) w.sublist(s.$1, s.$2).join(' ')];
      }
    }
    void pick(List<int> cuts, int from, int left) {
      if (left == 0) {
        tryCuts(cuts);
        return;
      }
      for (var i = from; i < w.length; i++) {
        pick([...cuts, i], i + 1, left - 1);
      }
    }
    for (var n = 1; n <= w.length; n++) {
      pick([], 1, n - 1);
      if (best != null) break;
    }
    return best ?? [text.trim()];
  }

  /// (사용자 요청) 들은 문장 · 결과가 '하겠습 / 니다' 처럼 낱말 가운데서 끊기지 않게 — 띄어쓰기에서만 줄이 넘어가도록 글자 사이를 붙여 둠
  static String _keepWords(String t) => t.split('\n').map((l) => l.split(' ').map((w) => w.split('').join('\u2060')).join(' ')).join('\n');

  (List<String>, TextStyle, double) _fitLines(BuildContext context, String text, double maxW, double maxH, bool quoted) {
    final scaler = MediaQuery.textScalerOf(context);
    double widthOf(String t, TextStyle st) => (TextPainter(text: TextSpan(text: t, style: st), textDirection: TextDirection.ltr, textScaler: scaler)..layout()).width;
    final lines = quoted ? _meaningLines(text) : [text.trim()]; // 계산 문제(23 + 14 = ?)는 한 줄 그대로
    final shown = [for (final (i, l) in lines.indexed) '$l${quoted && i == lines.length - 1 ? '”' : ''}'];
    final q = quoted ? widthOf('“', _sayStyle) : 0.0;
    final widest = shown.map((l) => widthOf(l, _sayStyle)).reduce((a, b) => a > b ? a : b) + q;
    final base = _sayStyle.fontSize!;
    final byW = base * maxW / widest;
    final byH = (maxH - 12 * (lines.length - 1)) / (lines.length * 1.3 * scaler.scale(1));
    final size = [base, byW, byH].reduce((a, b) => a < b ? a : b);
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
          // (사용자 요청) 제목 '음성 퀴즈' 대신 지금 단계 — 예: '2단계 · 휴식 권고'
          title: Text('${_stage.clamp(0, 3)}단계 · ${const ['정상', '주의', '휴식 권고', '긴급'][_stage.clamp(0, 3)]}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.textPrimary)), // (사용자 요청) 운행 중 읽기 — 17 → 22
        ),
        // (사용자 요청) 어떤 폰에서든 이 화면 비율 그대로 — 폭 390 기준으로 그린 화면을 폰 크기에 맞게 통째로 키우거나 줄임
        //   (키 작은 폰이라 세로가 모자라면 세로 기준으로 줄임 → 글자 · 카드 · 마이크가 같은 비율로 같이 작아져서 넘치지 않음)
        body: SafeArea(
          child: LayoutBuilder(builder: (context, box) {
            const designW = 390.0, minH = 720.0;
            var k = box.maxWidth / designW;
            if (box.maxHeight / k < minH) k = box.maxHeight / minH;
            return FittedBox(
              fit: BoxFit.contain,
              alignment: Alignment.topCenter,
              child: SizedBox(width: box.maxWidth / k, height: box.maxHeight / k, child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.l, 4, AppSpace.l, AppSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 22), // (사용자 요청) '크게 말하세요' 조금 위로 (34 → 22)

                // (사용자 요청) 위 단계 알약은 빼고, 그 자리에 카드 안에 있던 '이모지 + 크게 말하세요'를 올림
                Row(children: [
                  // (사용자 요청) 이모지 · 글자 크기 맞추고 키움 — 이모지 높이 = 글자 한 줄 높이 (24 × 1.3 ≈ 32)
                  const Buddy(stage: 2, size: 32, breathe: false), // (사용자 요청) 2단계 주황
                  const SizedBox(width: 8), // (사용자 요청) 이모지와 글자 사이 (10 → 6 → 아주 조금 띄워 8)
                  const Text('크게 말하세요', style: TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: AppColors.textPrimary)),
                ]),
                const SizedBox(height: 28), // '크게 말하세요'만 올리고 문장 카드는 그 자리 그대로 (16 → 28)
                // (사용자 요청) 카드에는 따라 말할 문장만 — “ ” 안에, 글씨 크게, 줄마다 크기 똑같이
                //   모든 문장 왼쪽 정렬로 고정 (세로는 카드 가운데) · 글자 시작선 맞춤
                Container(
                  height: 250, // (사용자 요청) 세 줄이 되어도 글씨 크게 들어가게 (212 → 250)
                  padding: const EdgeInsets.fromLTRB(14, 18, 6, 18), // (사용자 요청) 모든 문장 왼쪽 정렬로 고정
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    color: Colors.white, // (신한 슈퍼SOL) 흰 카드 · 테두리 없이 부드러운 그림자
                    boxShadow: AppShadow.card,
                  ),
                  child: LayoutBuilder(builder: (context, box) {
                    final plain = question.replaceAll('"', '').replaceAll('“', '').replaceAll('”', '').trim();
                    final quoted = _quiz.type != 'add'; // 계산 문제는 따옴표 없이
                    final (lines, style, quoteW) = _fitLines(context, plain, box.maxWidth, box.maxHeight, quoted);
                    // (사용자 요청) 글 덩어리는 카드 왼쪽에 붙임(세로만 가운데) · 줄끼리는 시작선 맞춤 (여는 따옴표만 바깥으로)
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        for (final (i, line) in lines.indexed) ...[
                          if (i > 0) const SizedBox(height: 12), // (사용자 요청) 줄 사이 숨 쉴 틈 · 모든 줄 같은 글씨 크기
                          Padding(
                            padding: EdgeInsets.only(left: i == 0 ? 0 : quoteW), // 둘째 줄부터는 따옴표 폭만큼 들여서 글자 시작선 맞춤
                            // (사용자 요청) 글자 더 두껍게 — 같은 글꼴(가장 굵은 Bold) 위에 같은 색 얇은 테두리를 한 번 더 그려서 굵게
                            child: Stack(children: [
                              Text('${quoted && i == 0 ? '“' : ''}$line', maxLines: 1, softWrap: false,
                                  style: TextStyle(fontSize: style.fontSize, height: style.height, fontWeight: style.fontWeight, letterSpacing: style.letterSpacing,
                                      foreground: Paint()
                                        ..style = PaintingStyle.stroke
                                        ..strokeWidth = 1.6
                                        ..strokeJoin = StrokeJoin.round
                                        ..color = AppColors.textPrimary)),
                              Text('${quoted && i == 0 ? '“' : ''}$line', maxLines: 1, softWrap: false, style: style),
                            ]),
                          ),
                        ],
                      ]),
                    );
                  }),
                ),
                const Spacer(), // (사용자 요청) 마이크는 위 문장 카드와 아래 '듣는 중' 칸 사이 정가운데 (위 · 아래 여백 같게)
                // 마이크 (듣는 중이면 물결)
                // (사용자 요청) 결과가 나오면 마이크는 숨겨서 결과 글이 잘리지 않게 (결과는 최대 네 줄)
                if (_message.isEmpty) Center(child: _MicOrbit(active: listening, color: stateColor)),
                const Spacer(),
                // 들은 글자 · 결과 (11/24 사용자 요청으로 다시 넣음)
                // (11/24 사용자 요청) 조금 위로 · 크게
                Container(
                  constraints: const BoxConstraints(minHeight: 110),
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(AppRadius.card), boxShadow: AppShadow.card),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // (사용자 요청) '들은 문장' 대신 남색 점 + '듣는 중' (마이크 밑에 따로 있던 '듣는 중' 줄은 이 칸으로 합침)
                      // (사용자 요청) 머리말은 '듣는 중' · '결과' 둘 다 같은 모양(점 + 이름) — 큰 글보다 한 단계 약하게(회색 · 조금 작게) 해서 정보 위계
                      Row(children: [
                        Container(width: 9, height: 9, decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(_message.isNotEmpty ? '결과' : (again ? '다시 한번 말씀해 주세요' : '듣는 중'),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: AppColors.textSecondary)),
                        ),
                      ]),
                      // (사용자 요청) 결과는 애플처럼 정보 위계 — 해야 할 일은 굵고 크게, 왜 그런지는 그 아래 작게 회색
                      if (_message.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(_keepWords(_resultParts(_message).$1),
                            style: const TextStyle(fontSize: 30, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: AppColors.textPrimary)),
                        if (_resultParts(_message).$2 != null) ...[
                          const SizedBox(height: 8),
                          Text(_keepWords(_resultParts(_message).$2!),
                              style: const TextStyle(fontSize: 20, height: 1.3, fontWeight: FontWeight.w500, letterSpacing: -0.3, color: AppColors.textSecondary)),
                        ],
                      ] else ...[
                        const SizedBox(height: 12), // (사용자 요청) '…' 만 조금 아래로 (8 → 18 → 글씨 키우며 12)
                        Text(
                          _heard.isEmpty ? '…' : _keepWords(_heard),
                          // (사용자 요청) 아직 못 들었을 때 '…' 는 회색 · 운행 중 읽기 — 들은 문장은 24 → 30 (거치대 70cm에서 글자가 시각 20분 넘게)
                          style: TextStyle(fontSize: 30, height: 1.3, fontWeight: FontWeight.w700,
                              color: _heard.isEmpty ? AppColors.textMuted : AppColors.textPrimary),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 28), // (11/24) 아래 여백 — 칸을 조금 위로
              ],
            ),
          )),
            );
          }),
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
