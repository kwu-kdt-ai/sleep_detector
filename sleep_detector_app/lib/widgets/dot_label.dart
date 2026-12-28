// ═══════════════════════════════════════════════════════════════
// widgets/dot_label.dart — 점 + 단계 문구 ('● 정상' · '● 측정 전' · '● 듣는 중' …) 앱 전체 하나
// ═══════════════════════════════════════════════════════════════
// (사용자 요청 · 앱 전체 규칙)
//   - 점 지름 = 글자 크기의 45% · 점과 글자 사이 = 글자 크기의 40%
//   - 점의 세로 가운데 = 글자(한글) 세로 가운데에 고정
//     줄 높이 설정이 화면마다 달라도 어긋나지 않게, 글자 기준선(바닥선)에서 위로 재서 놓는다
//     (스포카 한 산스 Neo 한글 몸통 가운데 = 기준선 위 0.375 x 글자 크기 — 글꼴 파일에서 잰 값)
// ═══════════════════════════════════════════════════════════════
import 'dart:math' show max;

import 'package:flutter/material.dart';

class DotLabel extends StatelessWidget {
  final String text;
  final Color dot;
  final TextStyle style;
  const DotLabel(this.text, {super.key, required this.dot, required this.style});

  /// 한글 몸통 가운데 높이 (기준선 위, 글자 크기 대비)
  static const double inkCenter = 0.375;

  /// 점 지름 — 글자의 45% (20 → 9 · 17 → 8 · 15 → 7 · 14 → 6 · 12.5 → 6 · 12 → 5)
  static double dotOf(double fontSize) => (fontSize * 0.45).roundToDouble();

  /// 점과 글자 사이 — 글자의 40% (20 → 8 · 17 → 7 · 15 → 6 · 14 → 6 · 12.5 → 5 · 12 → 5)
  static double gapOf(double fontSize) => (fontSize * 0.4).roundToDouble();

  @override
  Widget build(BuildContext context) {
    final fs = style.fontSize ?? DefaultTextStyle.of(context).style.fontSize ?? 14;
    final d = dotOf(fs);
    return Text.rich(
      TextSpan(children: [
        // 점 아래 끝을 기준선에 붙이고, 그 아래를 (한글 가운데 높이 - 점 반지름) 만큼 띄움 → 점 가운데 = 한글 가운데
        WidgetSpan(
          alignment: PlaceholderAlignment.aboveBaseline,
          baseline: TextBaseline.alphabetic,
          child: Padding(
            padding: EdgeInsets.only(right: gapOf(fs), bottom: max(0, fs * inkCenter - d / 2)),
            child: Container(width: d, height: d, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          ),
        ),
        TextSpan(text: text),
      ]),
      style: style,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
  }
}
