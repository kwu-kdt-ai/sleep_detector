// ═══════════════════════════════════════════════════════════════
// dots_loader.dart — 불러오는 중 표시: 단계 색 점 4개가 물결처럼 통통 (12/25 C)
// ═══════════════════════════════════════════════════════════════
// [무엇] (12/25 사용자 요청) 금융 앱 로딩처럼 — 빙글빙글 도는 원 대신
//   정상 초록 · 주의 노랑 · 휴식 권고 주황 · 긴급 빨강 점 4개가 차례로 위아래로 움직임
// [쓰는 법] const Center(child: DotsLoader())   (작게: DotsLoader(dot: 8))
// ═══════════════════════════════════════════════════════════════
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

class DotsLoader extends StatefulWidget {
  final double dot; // 점 지름
  const DotsLoader({super.key, this.dot = 12});

  @override
  State<DotsLoader> createState() => _DotsLoaderState();
}

class _DotsLoaderState extends State<DotsLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  // 우리 단계 색 (관리자 웹 · 디자인 시스템과 같은 색)
  static const _colors = [AppColors.normal, AppColors.caution, AppColors.rest, AppColors.urgent];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dot;
    final gap = d * 0.45;
    final jump = d * 0.7; // 위로 뛰는 높이
    return Semantics(
      label: '불러오는 중',
      child: SizedBox(
        width: d * 4 + gap * 3,
        height: d + jump,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Transform.translate(
                  // 점마다 조금씩 늦게 — 왼쪽에서 오른쪽으로 물결
                  offset: Offset(0, -jump * math.max(0, math.sin((_c.value - i * 0.12) * 2 * math.pi))),
                  child: Container(width: d, height: d, decoration: BoxDecoration(color: _colors[i], shape: BoxShape.circle)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
