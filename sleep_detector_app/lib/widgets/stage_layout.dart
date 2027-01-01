// ═══════════════════════════════════════════════════════════════
// widgets/stage_layout.dart — 운행 화면 · 경고 화면 공통 틀 (11/15 박은비)
// ═══════════════════════════════════════════════════════════════
// 모든 단계가 같은 자리 · 같은 크기:
//   ① (제목 줄은 AppBar — 가운데 제목 + 오른쪽 단계 배지 StageBadge)
//   ② 카메라: 화면 높이의 cameraRatio 로 고정 (단계가 바뀌어도 크기 · 위치 그대로, 테두리 색만 바뀜)
//   ③ 부엉이 말풍선 (남는 자리, 위쪽 정렬)
//   ④ 단계별 버튼 자리: 높이 actionsHeight 로 고정, 버튼은 아래에 붙음 (버튼이 적어도 카메라가 움직이지 않게)
// ═══════════════════════════════════════════════════════════════
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../design_tokens.dart';
import '../stage_texts.dart';
import '../theme.dart';
import 'buddy.dart';
import 'dot_label.dart';

class StageLayout extends StatelessWidget {
  final Widget camera;
  final Widget? cameraOverlay; // 카메라 위에 겹치는 띠 (카메라 확인 · 확인 중)
  final List<Widget> message; // 부엉이 말풍선 등
  final List<Widget> actions; // 단계별 버튼 (아래에 붙음)
  final Widget? header; // (11/16 R안) 카메라 위 — 단계 점 · 이름 + 큰 제목 (StageHeader)

  static const double cameraRatio = 0.40;
  // (11/19 사용자 요청) 화면마다 카메라 크기 · 버튼 칸 높이를 따로 — 운행 화면은 버튼이 하나라 카메라를 크게
  final double? camRatio; // 카메라 높이 = 화면 높이 x 이 값 (없으면 머리줄 있을 때 0.36 · 없을 때 0.40)
  final double actionsHeight; // 아래 버튼 칸 높이 (버튼 3개 경고 화면 196 · 버튼 1개 운행 화면 76)

  const StageLayout({
    super.key,
    required this.camera,
    this.cameraOverlay,
    required this.message,
    required this.actions,
    this.header,
    this.camRatio,
    this.actionsHeight = 196,
    this.headerInset = 12,
    this.gap = 26,
  });
  final double headerInset; // (11/23) 머리 칸 좌우 들여쓰기 — 상태 줄은 0 (카메라와 같은 폭)
  final double gap; // (11/23) 카메라와 카드 사이

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      // (12/29) 2단계 쉼터 줄을 큰 글 칸 안으로 옮겨 네 단계 카드 높이가 같아짐 → 카메라는 예전 크기 그대로
      final camH = (box.maxHeight * (camRatio ?? (header == null ? cameraRatio : 0.36))).clamp(180.0, 560.0);
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 0), // (11/24 사용자 요청) 상태 줄 더 위로 · 아래 버튼 조금 더 아래로 (모든 운행 화면 같은 자리) // (11/23 사용자 요청) 상태 줄은 위로 · 맨 아래 버튼은 조금 위로 (세 화면 같은 자리)
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // (11/18 피드백) 글은 카메라 둥근 모서리 안쪽에서 시작 (좌우 12 들여씀)
            // (사용자 요청) 상태 줄도 살짝 아래로 (위 6 띄움) — 카메라 자리는 그대로라 상태 줄 아래 간격 20 → 14
            if (header != null) ...[
              if (headerInset == 0) const SizedBox(height: 6),
              Padding(padding: EdgeInsets.symmetric(horizontal: headerInset), child: header!),
              SizedBox(height: headerInset == 0 ? 14 : 18), // (사용자 요청) 카메라 · 카드를 기사 눈높이에 맞게 조금 아래로
            ],
            SizedBox(
              height: camH,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  camera,
                  if (cameraOverlay != null)
                    Positioned(left: 12, right: 12, top: 12, child: cameraOverlay!),
                ],
              ),
            ),
            SizedBox(height: gap), // (11/19 사용자 요청) 카메라와 카드 사이 여백 넉넉히
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(), // 스크롤바는 안 보임 (사용자 요청 7)
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: message), // (11/19) 카드가 카메라와 같은 폭
              ),
            ),
            SizedBox(
              height: actionsHeight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: actions,
              ),
            ),
          ],
        ),
      );
    });
  }
}

/// (11/16 R안 · readdy) 운행 · 경고 화면 머리 — '● 주의' 작은 글 + 큰 제목 (단계 파스텔 바탕 위 검정 글자)
/// (11/18 피드백) 지금 운행 상태 — 몇 분째 운전 중인지. 운행 화면이 서버 ping(drive_min)을 받을 때마다 넣는다 (운행이 아니면 null)
class DriveClock {
  DriveClock._();
  static final ValueNotifier<int?> minutes = ValueNotifier<int?>(null);
  static String label(int m) => m >= 60 ? '${m ~/ 60}시간 ${m % 60}분' : '$m분';
}

/// (11/19 사용자 요청) 운행 · 경고 화면 맨 위 '운행 중' — 작고 차분하게 (단계 · 운전 시간은 아래 카드에)
class DriveTopTitle extends StatelessWidget {
  final String text;
  const DriveTopTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          DotLabel(text, dot: AppColors.live, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: AppleGray.label)),
        ]),
      );
}

class StageHeader extends StatelessWidget {
  final int stage;
  final String title;
  const StageHeader({super.key, required this.stage, required this.title});

  @override
  Widget build(BuildContext context) {
    final s = stage.clamp(0, 3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          DotLabel(StageBadge.labels[s], dot: AppColors.stage(s), // (사용자 요청) 점 = 글자의 45% · 사이 = 40% · 점 가운데 = 글자 가운데 (앱 전체 규칙)
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
          const Spacer(),
          // 오른쪽 위 작은 알약 — '🕒 1시간 20분 운전 중' (반투명 흰 바탕이라 단계 색 바탕 위에서도 잘 보임)
          ValueListenableBuilder<int?>(
            valueListenable: DriveClock.minutes,
            builder: (_, m, _) => m == null
                ? const SizedBox.shrink()
                : Container(
                    padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                    // (11/18 피드백) 글자색 통일 — 보조 정보('정상' · 운전 시간)는 회색, 제목 · 문장은 검정, 버튼만 남색
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.schedule_rounded, size: 14, color: AppColors.textSecondary),
                      const SizedBox(width: 5),
                      Text('${DriveClock.label(m)} 운전 중',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                    ]),
                  ),
          ),
        ]),
        const SizedBox(height: 8),
        // (11/18 피드백) 덜 굵게 · 진회색 — 눈 기준 측정 화면과 같은 톤
        Text(title,
            style: const TextStyle(
                fontSize: 28, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: AppleGray.softLabel)),
      ],
    );
  }
}

/// (11/19 사용자 요청 · Headspace '오늘의 명상' 카드) 운행 · 경고 화면 카메라 아래 카드
///   왼쪽: 큰 글(두 줄까지) · '● 휴식 권고' · '🕒 1시간 20분 운전 중'  /  오른쪽 가장자리: 경고 표정 캐릭터가 걸쳐 나옴
///   info=false 면 큰 글만 (경고 화면은 위 머리줄에 단계가 이미 있음)
/// 0 ~ 3단계 카드 큰 글의 모든 줄 — 글자 크기 · 캐릭터 자리를 정하는 기준
final List<String> _allStageLines = [for (var s = 0; s <= 3; s++) ...StageTexts.headline(s).split('\n')];

class StageMessage extends StatelessWidget {
  final String text;
  final int stage;
  final bool info;
  final String? sub; // (11/24 사용자 요청) 2단계 — 카드 안 아래 작은 한 줄 (가까운 졸음쉼터)
  final String? label; // 점 옆 이름 (없으면 단계 이름) — 눈 기준 측정 화면도 같은 카드
  final Color? titleColor; // 큰 글 색 (없으면 검정)
  final double labelSize; // (사용자 요청) 점 옆 이름 글자 크기 — 운행 · 퀴즈 20, 눈 기준 측정 17
  // (12/29 사용자 요청) 눈 기준 측정: 캐릭터를 글 바로 옆에 · 크기는 큰 글 두 줄 높이에 맞춤
  //   지금 보이는 글의 긴 줄 끝 + 16 에 캐릭터가 붙음 (홈 카드처럼 글과 한 덩어리)
  final bool besideText;
  final double buddySize; // (12/29 사용자 요청) 캐릭터 크기 — 운행 66, 눈 기준 측정은 홈과 같은 64
  final ValueListenable<bool>? checking; // (11/12 팀장 UX · 12/29) 서버 확인 중이면 이름 자리에 '졸음 확인 중'
  static final ValueNotifier<bool> _off = ValueNotifier<bool>(false);
  const StageMessage(this.text, {super.key, this.stage = 0, this.info = false, this.sub, this.label, this.titleColor, this.labelSize = 20, this.checking, this.buddySize = 66, this.besideText = false});

  @override
  Widget build(BuildContext context) {
    final s = stage.clamp(0, 3);
    final lines = titleLines(text).take(2).map((l) => l.replaceAll(RegExp(r'[.。]\s*$'), '')).toList(); // (11/24) 마침표 없음
    // (11/23 사용자 요청) 운행 화면 카드도 처음 홈 카드처럼 — 단색 카드는 캐릭터가 안 보여서
    //   흰색 → 아주 연한 단계 색 · 얇은 테두리 / 왼쪽 위 상태 알약 · 큰 글 / 오른쪽 캐릭터
    final c = AppIllust.stageSolid[s]; // (11/23 사용자 요청) 0단계는 초록 (3단계 빨강처럼)
    const names = ['정상', '주의', '휴식 권고', '긴급'];
    const title = TextStyle(fontSize: 26, height: 1.3, // (사용자 요청) 22 → 24 → 운행 중 읽기 쉽게 26
        fontWeight: FontWeight.w700, letterSpacing: -0.6, color: AppleGray.label);
    // (사용자 요청) 카드 높이는 내용에 맞춤 (애플 알림처럼) — 위 · 아래 여백 16 은 네 단계 모두 같고, 두 줄 문장 · 쉼터 줄이 있으면 그만큼만 길어짐
    //   위에서부터 '● 이름' → 8 → [큰 글 | 캐릭터] → (2단계만) 8 → 쉼터 줄
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        // (11/24) 흰 카드 · 테두리 없이 부드러운 그림자
        color: Colors.white,
        boxShadow: AppShadow.card,
      ),
      child: LayoutBuilder(builder: (context, box) {
        const size = 66.0; // (사용자 요청) 네 단계 모두 같은 캐릭터 크기
        double widthOf(String t) => (TextPainter(text: TextSpan(text: t, style: title), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))..layout()).width;
        // (사용자 요청) 캐릭터 가로 자리는 네 단계 모두 하나 — 가장 긴 줄 끝 + 12 보다 왼쪽으로는 안 감
        final longest = _allStageLines.map(widthOf).reduce(max);
        final twoLines = title.fontSize! * 1.3 * 2 + 4; // 큰 글 두 줄 높이
        final bSize = !besideText ? buddySize : twoLines;
        final ownLongest = !besideText ? 0.0 : lines.map(widthOf).reduce(max);
        final left = !besideText
            ? max(box.maxWidth * 2 / 3 - 33, longest + 12).clamp(0.0, box.maxWidth - 66)
            : (ownLongest + 16).clamp(0.0, box.maxWidth - bSize);
        // 좁은 폰이라 모자라면 네 단계가 같은 비율로 함께 줄어듦
        final k = !besideText ? min(1.0, max(0.0, left - 12) / longest) : min(1.0, max(0.0, left - 16) / ownLongest);
        final style = title.copyWith(fontSize: title.fontSize! * k, color: titleColor);
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          // (사용자 요청) 알약 배경 없이 점 + 이름만 — 애플처럼 깔끔하게 · 퀴즈 화면 '● 듣는 중 · 결과' 와 같은 모양 · 크기 (점 9 · 글 20)
          // (사용자 요청 · 앱 전체 규칙) 점 가운데 = 글자 가운데 (DotLabel)
          // (사용자 요청) 눈 기준 측정은 이름만 조금 작게(17) — 줄 자리는 20 그대로 둬서 큰 글 · 캐릭터 자리는 운행 화면과 똑같이
          // (12/29) 서버가 졸음인지 확인하는 1~2초 동안은 같은 자리 · 같은 크기 그대로 이름만 '● 졸음 확인 중' (점은 짙은 회색)
          //   새 글자 · 알약을 따로 얹지 않아서 카드 모습이 그대로 (11/12 팀장 UX)
          ValueListenableBuilder<bool>(
            valueListenable: checking ?? _off,
            builder: (_, on, _) => Stack(alignment: Alignment.centerLeft, children: [
              const Opacity(opacity: 0, child: Text(' ', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600))),
              DotLabel(on ? '졸음 확인 중' : (label ?? names[s]),
                  dot: on ? const Color(0xFF3A3A3C) : c,
                  style: TextStyle(fontSize: labelSize, fontWeight: FontWeight.w600, color: AppleGray.secondaryLabel)),
            ]),
          ),
          const SizedBox(height: 8),
          // 큰 글 | 캐릭터 — 캐릭터는 글 덩어리와 같은 세로 가운데, 가로 자리는 늘 같음 (66 칸의 가운데)
          // (사용자 요청) 네 단계 모두 큰 글 · 캐릭터 칸 같은 높이 (두 줄 높이) — 한 줄 문장도 그 칸 가운데 · 캐릭터 자리 · 크기 똑같이. 2단계는 그 아래 쉼터 줄만큼 길어짐
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: style.fontSize! * 1.3 * 2 + 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            SizedBox(
              width: left,
              child: Padding(
                padding: EdgeInsets.only(right: !besideText ? 12 : 16),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final (i, line) in lines.indexed) ...[
                    if (i > 0) const SizedBox(height: 4), // 줄 사이 한 칸
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(line, maxLines: 1, softWrap: false, style: style)),
                  ],
                  // (12/29 사용자 요청) 2단계 쉼터 줄은 큰 글 바로 아래 (작은 회색) — 큰 글 칸 안에 들어가서
                  //   네 단계 카드 높이가 모두 같음 (예전엔 카드 아래에 한 줄이 더 붙어 2단계만 길어져 버튼에 가려졌음)
                  if (sub != null) ...[
                    const SizedBox(height: 6),
                    AnimatedOpacity(
                      opacity: sub!.isEmpty ? 0 : 1, // 쉼터 줄이 아직 안 왔으면 자리만 잡고 안 보이게
                      duration: const Duration(milliseconds: 200),
                      child: Row(children: [
                        const Icon(Icons.location_on_rounded, size: 16, color: AppColors.navy),
                        const SizedBox(width: 4),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(sub!.isEmpty ? ' ' : sub!, maxLines: 1, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                          ),
                        ),
                      ]),
                    ),
                  ],
                ]),
              ),
            ),
            SizedBox(width: !besideText ? 66 : bSize, child: Center(child: Buddy(stage: s, size: bSize, breathe: s > 0, alert: true))),
          ])),
        ]);
      }),
    );
  }
}

/// (11/25 사용자 요청) 2 · 3단계 [쉼터 안내 | 정차했어요] — 남는 자리를 써서 더 크게
ButtonStyle stageButtonBig(String kind) => stageButton(kind).copyWith(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(68)),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
      iconSize: const WidgetStatePropertyAll(24),
    );

/// 운행 · 경고 화면 큰 버튼 (readdy) — kind: 'white'(흰 반투명 + 남색 글) · 'navy'(남색 꽉 참)
ButtonStyle stageButton(String kind, {double height = AppSize.button}) => FilledButton.styleFrom(
      backgroundColor: kind == 'navy' ? AppColors.navy : Colors.white,
      foregroundColor: kind == 'navy' ? Colors.white : AppColors.navy,
      disabledBackgroundColor: Colors.white.withValues(alpha: 0.4),
      disabledForegroundColor: AppColors.navy.withValues(alpha: 0.4),
      minimumSize: const Size.fromHeight(AppSize.button), // (11/23) 높이는 앱 전체 하나
      elevation: 0,
      side: kind == 'navy' ? null : const BorderSide(color: AppleGray.separator), // (v2) 흰 버튼은 얇은 테두리
      // (사용자 요청) 카카오 T 픽커처럼 알약 대신 모서리만 살짝 둥근 네모 버튼 (덜 장난감 같게)
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), // (1/2 정합성) 버튼 둥글기 앱 전체 12 (홈 · 길찾기와 같게)
      textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700), // (11/23) AuthButton 과 같은 글자
    );

/// 단계 배지 '● 주의' — 제목 줄 오른쪽 (모든 단계 같은 자리). 빨강 바탕(3단계) 위에서는 흰 배지
class StageBadge extends StatelessWidget {
  final int stage;
  const StageBadge({super.key, required this.stage});

  static const List<String> labels = ['정상', '주의', '휴식 권고', '긴급'];

  @override
  Widget build(BuildContext context) {
    final s = stage.clamp(0, 3);
    final c = AppColors.stage(s);
    final onRed = s >= 3;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: onRed ? Colors.white : c.withValues(alpha: 0.20),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: onRed ? Colors.white : c.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DotLabel(labels[s], dot: c, // (사용자 요청) 점 = 글자의 45% · 사이 = 40% · 점 가운데 = 글자 가운데 (앱 전체 규칙)
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: onRed ? c : Color.lerp(c, Colors.white, 0.55))),
        ],
      ),
    );
  }
}

/// (11/23 사용자 요청) 두 줄 제목 규칙 — 문장마다 한 줄 · 줄이 둘 이상이면 마지막 줄 끝에 마침표
///   관리자에게 알렸어요
///   지금 바로 정차하세요.
List<String> titleLines(String text) {
  final l = text.replaceAll('.', '\n').split('\n').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
  if (l.length > 1) l[l.length - 1] = '${l.last}.';
  return l;
}
