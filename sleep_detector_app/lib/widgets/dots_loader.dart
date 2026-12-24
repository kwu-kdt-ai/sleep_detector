// ═══════════════════════════════════════════════════════════════
// dots_loader.dart — 불러오는 중 표시: 스플래시처럼 단계 얼굴 4개 파도타기 (12/25 C)
// ═══════════════════════════════════════════════════════════════
// [무엇] (12/25 사용자 요청) 빙글빙글 도는 원 대신, 스플래시 화면처럼
//   정상 · 주의 · 휴식 권고 · 긴급 얼굴 4개가 차례로 통통 뛰었다 내려옴 (스플래시와 같은 움직임)
//   (12/25 사용자 요청) 얼굴 아래 가는 막대가 왼쪽에서 오른쪽으로 차오름 (글자 '불러오는 중' 대신)
// [쓰는 법] const Center(child: DotsLoader())   (작게: DotsLoader(face: 20))
// ═══════════════════════════════════════════════════════════════
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'buddy.dart';

class DotsLoader extends StatefulWidget {
  final double face; // 얼굴 하나 크기
  const DotsLoader({super.key, this.face = 30});

  @override
  State<DotsLoader> createState() => _DotsLoaderState();
}

class _DotsLoaderState extends State<DotsLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// 스플래시와 같은 파도: 얼굴마다 0.15 씩 늦게 뜀, 뛰지 않는 동안은 바닥에
  double _hop(double t, int i) {
    final x = (t - i * 0.15) % 1.0;
    return x < 0.4 ? math.sin(x / 0.4 * math.pi) : 0;
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.face;
    final jump = f * 0.32; // 스플래시 56 → 18 과 같은 비율
    final faceRowW = f * 4 + f * 0.07 * 8;
    return Semantics(
      label: '불러오는 중',
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: f + jump,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 4; i++)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: f * 0.07),
                    child: Transform.translate(
                      offset: Offset(0, -jump * _hop(_c.value, i)),
                      child: Buddy(stage: i, size: f, breathe: false),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: f * 0.28),
          // 가는 막대 — 왼쪽에서 오른쪽으로 차오르고 다시 처음부터
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: SizedBox(
              width: faceRowW,
              height: 4,
              child: Stack(children: [
                const Positioned.fill(child: ColoredBox(color: Color(0xFFE4E6EE))),
                FractionallySizedBox(
                  widthFactor: Curves.easeInOut.transform(_c.value),
                  heightFactor: 1,
                  alignment: Alignment.centerLeft,
                  child: const ColoredBox(color: AppColors.navy),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
