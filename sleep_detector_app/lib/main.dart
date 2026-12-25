// ═══════════════════════════════════════════════════════════════
// main.dart — 앱 시작 (Firebase 초기화 · 첫 화면 splash)
// ═══════════════════════════════════════════════════════════════
// 담당: 권덕윤   |   우선: P0
//
// [이 파일이 하는 일]
//   - Firebase 초기화 후 MaterialApp → splash_screen
//   - theme.dart 의 색 사용
//
// [주의]
//   - 이 파일에 main() 을 쓰기 전까지는 flutter run 이 되지 않습니다 (지금은 설명만 있음)
//   - Firebase 초기화는 android/app/google-services.json 이 있어야 된다 (GitHub 에 없음 — 팀장에게 받기)
//
// [연결] screens/splash_screen.dart 의 SplashScreen (전지혜) — 저장된 토큰을 보고 메인 / 로그인으로 보낸다
//
// 자세한 내용: 「파일 구조」 문서 · 「파이널 프로젝트 최종 기획안 10.13」
// ═══════════════════════════════════════════════════════════════
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/splash_screen.dart';
import 'theme.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // 🔴 화면 세로 모드 완전 고정
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  WakelockPlus.enable(); // (11/24 사용자 요청) 앱이 켜져 있는 동안 화면이 어두워지거나 꺼지지 않게

  // (11/17) 맨 위 상태 표시줄 — 회색 띠 없이 화면 색이 그대로 보이게 (투명 + 어두운 아이콘)
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  ));

  runApp(const SleepDetectorApp());
}

class SleepDetectorApp extends StatelessWidget {
  final String title; // 웹 시연판은 브라우저 탭 이름을 따로 쓴다
  const SleepDetectorApp({super.key, this.title = '졸음 가드'});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: title,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // (11/17 사용자 요청) 화면 끝에서 더 당기면 세로로 늘어나는 효과(안드로이드 stretch) 끄기 — 앱 전체
      scrollBehavior: const MaterialScrollBehavior().copyWith(overscroll: false),
      // 🔴 에러를 일으키던 const 제거 완료
      home: SplashScreen(),
    );
  }
}