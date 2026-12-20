// demo/demo_driver.dart — 웹 시연판의 가상 기사 (눈 · 고개 · 목소리 상태)
//   조작판(demo_shell)이 상태를 바꾸면 가상 카메라 · 얼굴 분석 · 마이크(demo_device)가 읽어 간다.
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class DemoDriver extends ChangeNotifier {
  DemoDriver._();
  static final DemoDriver instance = DemoDriver._();

  bool eyesClosed = false;
  bool headDown = false;
  bool cameraOn = false; // 운행 화면이 카메라로 눈을 보고 있는지
  String? quizSentence; // 지금 따라 말할 문장 (없으면 null)
  bool listening = false; // 앱이 마이크로 듣는 중인지
  int stage = 0;
  bool voiceOn = true;

  Timer? _limit;

  /// 눈을 감는다. 앱이 졸음을 서버로 보내면 [detected] 가 눈을 다시 뜨게 한다 (최대 20초).
  void doze({bool head = false}) {
    eyesClosed = !head;
    headDown = head;
    notifyListeners();
    _limit?.cancel();
    _limit = Timer(const Duration(seconds: 20), wake);
  }

  void wake() {
    _limit?.cancel();
    if (!eyesClosed && !headDown) return;
    eyesClosed = false;
    headDown = false;
    notifyListeners();
  }

  void detected() {
    _limit?.cancel();
    _limit = Timer(const Duration(milliseconds: 1200), wake);
  }

  void update(VoidCallback change) {
    change();
    notifyListeners();
  }

  /// 경고 기록에 붙는 '사진' — 실제 사진 대신 지금 그림을 PNG 로 만든다.
  Future<Uint8List> snapshot() async {
    const size = Size(360, 480);
    final recorder = ui.PictureRecorder();
    DemoFacePainter(closed: eyesClosed, down: headDown).paint(Canvas(recorder), size);
    final image = await recorder.endRecording().toImage(size.width.toInt(), size.height.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }
}

/// 카메라 화면 대신 보이는 가상 기사 그림
class DemoFace extends StatelessWidget {
  const DemoFace({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: DemoDriver.instance,
        builder: (_, _) => CustomPaint(
          size: Size.infinite,
          painter: DemoFacePainter(closed: DemoDriver.instance.eyesClosed, down: DemoDriver.instance.headDown),
        ),
      );
}

class DemoFacePainter extends CustomPainter {
  final bool closed;
  final bool down;
  const DemoFacePainter({required this.closed, required this.down});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..isAntiAlias = true;
    // 차 안: 뒤창 · 의자
    canvas.drawRect(Offset.zero & size, fill..color = const Color(0xFF39414F));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * .06, h * .08, w * .88, h * .34), Radius.circular(w * .06)),
        fill..color = const Color(0xFF9DB7CF));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * .22, h * .16, w * .56, h * .9), Radius.circular(w * .14)),
        fill..color = const Color(0xFF232936));
    // 몸
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * .12, h * .74, w * .76, h * .5), Radius.circular(w * .2)),
        fill..color = const Color(0xFF4F6D9C));
    canvas.drawRect(Rect.fromLTWH(w * .42, h * .62, w * .16, h * .16), fill..color = const Color(0xFFD9A583));

    canvas.save();
    canvas.translate(0, down ? h * .09 : 0);
    final face = Rect.fromCenter(center: Offset(w * .5, h * .47), width: w * .42, height: h * .40);
    canvas.drawOval(face.inflate(w * .025).translate(0, -h * .025), fill..color = const Color(0xFF2B2320));
    canvas.drawOval(face, fill..color = const Color(0xFFEBBB98));
    final hair = down ? .46 : .26; // 고개를 숙이면 머리카락이 더 보임
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, face.top + face.height * hair));
    canvas.drawOval(face.inflate(1), fill..color = const Color(0xFF2B2320));
    canvas.restore();

    final eyeY = face.top + face.height * (down ? .64 : .48);
    final line = Paint()
      ..color = const Color(0xFF2B2320)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * .013;
    for (final x in [w * .41, w * .59]) {
      final eye = Rect.fromCenter(center: Offset(x, eyeY), width: w * .095, height: h * .035);
      if (closed || down) {
        canvas.drawArc(eye, 0.15, 2.84, false, line);
      } else {
        canvas.drawOval(eye, fill..color = Colors.white);
        canvas.drawCircle(eye.center, h * .0155, fill..color = const Color(0xFF2B2320));
        canvas.drawArc(eye.inflate(w * .006), 3.3, 2.84, false, line);
      }
      canvas.drawLine(Offset(x - w * .05, eyeY - h * .042), Offset(x + w * .05, eyeY - h * .042), line);
    }
    final mouthY = face.top + face.height * (down ? .88 : .78);
    canvas.drawLine(Offset(w * .45, mouthY), Offset(w * .55, mouthY), line);
    canvas.restore();
  }

  @override
  bool shouldRepaint(DemoFacePainter old) => old.closed != closed || old.down != down;
}
