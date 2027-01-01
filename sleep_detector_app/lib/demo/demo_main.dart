// demo/demo_main.dart — 웹 시연판 시작점 (시연 폰이 없을 때 브라우저로 앱을 보는 용도)
//   flutter build web --release -t lib/demo/demo_main.dart --dart-define=KAKAO_JS_KEY=demo
//   실제 서버 · Firebase · 카카오 키를 쓰지 않는다. KAKAO_JS_KEY=demo 는 지도 자리에 약도를 띄우는 표시일 뿐 키가 아니다.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../main.dart' show SleepDetectorApp;
import '../services/auth_service.dart';
import 'demo_device.dart';
import 'demo_driver.dart';
import 'demo_server.dart';
import 'demo_shell.dart';

void main() => http.runWithClient(() async {
      WidgetsFlutterBinding.ensureInitialized();
      installDemoDevice();
      WakelockPlus.enable(); // (12/29 사용자 요청) 앱처럼 시연판도 켜져 있는 동안 화면이 꺼지지 않게
      await _reset();
      runApp(const _DemoApp());
    }, DemoServer.instance.client);

Future<void> _reset() async {
  DemoDriver.instance.wake();
  DemoDriver.instance.update(() => DemoDriver.instance.quizSentence = null);
  DemoMic.instance.reset();
  DemoServer.instance.reset();
  await const FlutterSecureStorage().deleteAll();
  await AuthService.saveToken(DemoServer.token); // 로그인한 상태로 시작
}

class _DemoApp extends StatefulWidget {
  const _DemoApp();
  @override
  State<_DemoApp> createState() => _DemoAppState();
}

class _DemoAppState extends State<_DemoApp> {
  Key _run = UniqueKey();

  Future<void> _restart() async {
    await _reset();
    if (mounted) setState(() => _run = UniqueKey());
  }

  @override
  Widget build(BuildContext context) => DemoShell(
        onRestart: _restart,
        app: KeyedSubtree(key: _run, child: const SleepDetectorApp(title: demoTitle)),
      );
}
