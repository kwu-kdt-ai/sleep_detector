// widgets/glass_backdrop.dart — (12/25 사용자 요청) 운행 · 경고 화면 바탕 = 진짜 투명한 유리
//   맨 아래: 운전자 카메라 화면을 아주 뿌옇게 흐려서 화면 전체에 깐다 (움직이면 바탕도 같이 비쳐 움직임)
//   그 위: 단계 색을 투명하게 (위 80% → 아래 70%) 덮는다 → 뒤가 어두워서 선글라스 렌즈처럼 깊게 비쳐 보임
//   흰색 · 회색은 섞지 않는다. 가운데 카메라 창은 그대로 선명하게 (이 바탕과 상관없음)
//   카메라가 없거나 아직 안 켜졌으면 → 선글라스 렌즈 색(stageGlass)만 보인다
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';

class StageGlassBackdrop extends StatelessWidget {
  final int stage;
  final ValueListenable<CameraController?>? camera;
  final Widget child;

  const StageGlassBackdrop({super.key, required this.stage, required this.camera, required this.child});

  @override
  Widget build(BuildContext context) {
    final cam = camera;
    return Stack(
      fit: StackFit.expand,
      children: [
        // 카메라가 없을 때 보이는 바탕 (선글라스 렌즈 색)
        DecoratedBox(decoration: BoxDecoration(gradient: AppColors.stageGlass(stage))),
        if (cam != null)
          ValueListenableBuilder<CameraController?>(
            valueListenable: cam,
            builder: (_, c, _) {
              if (c == null || !c.value.isInitialized) return const SizedBox.shrink();
              return Stack(fit: StackFit.expand, children: [
                // 뒤에 비치는 것: 흐린 카메라 화면
                LayoutBuilder(builder: (_, box) {
                  final w = box.maxWidth;
                  return ClipRect(
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30, tileMode: TileMode.mirror),
                      child: SizedBox.expand(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          clipBehavior: Clip.hardEdge,
                          child: SizedBox(width: w, height: w * c.value.aspectRatio, child: c.buildPreview()),
                        ),
                      ),
                    ),
                  );
                }),
                // 유리 색: 단계 색을 투명하게
                DecoratedBox(decoration: BoxDecoration(gradient: AppColors.stageGlassTint(stage))),
              ]);
            },
          ),
        child,
      ],
    );
  }
}
