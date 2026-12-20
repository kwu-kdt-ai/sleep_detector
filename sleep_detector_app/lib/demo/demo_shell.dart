// demo/demo_shell.dart — 웹 시연판의 휴대폰 틀과 조작판
import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/buddy.dart';
import 'demo_device.dart';
import 'demo_driver.dart';
import 'demo_server.dart';

const demoTitle = '졸음 가드 | 웹 시연판'; // 브라우저 탭 이름

class DemoShell extends StatelessWidget {
  final Widget app;
  final VoidCallback onRestart;
  const DemoShell({super.key, required this.app, required this.onRestart});

  static const Size _phone = Size(390, 844);
  static final _phoneKey = GlobalKey(); // 화면을 돌려 배치가 바뀌어도 앱이 다시 시작되지 않게

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: demoTitle,
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        // home 이 아니라 builder: 바깥에 Navigator 를 만들지 않아야 앱의 알림창이 휴대폰 틀 안에 뜬다
        builder: (_, _) => Scaffold(
          backgroundColor: const Color(0xFFEDF1F7),
          body: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth >= 760;
            final phone = Container(
              key: _phoneKey,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.textPrimary, borderRadius: BorderRadius.circular(48)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(36),
                child: MediaQuery(
                  data: const MediaQueryData(size: _phone, padding: EdgeInsets.only(top: 24)),
                  child: SizedBox.fromSize(size: _phone, child: app),
                ),
              ),
            );
            if (!wide) {
              return SafeArea(
                child: Column(children: [
                  Expanded(
                    child: Padding(padding: const EdgeInsets.all(12), child: FittedBox(child: phone)),
                  ),
                  _Panel(wide: false, onRestart: onRestart),
                ]),
              );
            }
            return Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: FittedBox(
                    child: phone,
                  ),
                ),
                const SizedBox(width: 28),
                SizedBox(width: 300, child: SingleChildScrollView(child: _Panel(wide: true, onRestart: onRestart))),
                const SizedBox(width: 20),
              ]),
            );
          }),
        ),
      );
}

class _Panel extends StatelessWidget {
  final bool wide;
  final VoidCallback onRestart;
  const _Panel({required this.wide, required this.onRestart});

  /// 지금 할 일 (제목 · 설명)
  static (String, String) _guide(DemoDriver d) {
    if (d.quizSentence != null) return ('퀴즈에 답해 보세요', '두 번 답하지 않으면 3단계로 올라가요.');
    if (d.stage == 3) return ('관리자 확인을 기다려요', '관리자가 조치완료를 누르면 경고가 풀려요.');
    if (!d.cameraOn) return ('자유롭게 둘러보세요', '실제 휴대폰처럼 화면을 눌러 볼 수 있어요.');
    if (d.eyesClosed || d.headDown) return ('졸고 있어요', d.stage == 0 ? '2~3초 뒤 앱이 알아차려요.' : '경고 직후에는 알아차리는 데 10초쯤 걸려요.');
    return switch (d.stage) {
      0 => ('졸음을 흉내 내 보세요', '10분 안에 반복하면 단계가 올라가요.'),
      1 => ('한 번 더 졸면 2단계예요', '음성 퀴즈가 시작돼요.'),
      _ => ('또 졸면 3단계예요', '쉬려면 앱에서 [정차했어요]를 누르세요. 휴식 15분은 10초로 줄였어요.'),
    };
  }

  /// 지금 누를 수 있는 것만 (첫 번째가 강조 버튼)
  static List<(String, VoidCallback)> _actions(DemoDriver d) {
    if (d.quizSentence != null) return [('문장 말하기', DemoMic.instance.say)];
    if (d.stage == 3) return [('관리자 조치완료', DemoServer.instance.adminRelease)];
    if (!d.cameraOn || d.eyesClosed || d.headDown) return const [];
    return [
      ('눈 감기', d.doze),
      ('고개 숙이기', () => d.doze(head: true)),
      if (d.stage == 0) ('2시간 운전 알림 (30초 안에 떠요)', DemoServer.instance.driveTwoHours),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: DemoDriver.instance,
        builder: (context, _) {
          final d = DemoDriver.instance;
          final (title, detail) = _guide(d);
          final actions = _actions(d);
          final tools = Row(mainAxisSize: MainAxisSize.min, children: [
            _Tool(d.voiceOn ? '음성 끄기' : '음성 켜기', () => d.update(() => d.voiceOn = !d.voiceOn)),
            _Tool('처음부터', onRestart),
          ]);
          if (!wide) {
            return Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(child: Text('시연용 · 실제 감지 아님', style: _note)),
                  tools,
                ]),
                Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 44,
                  child: Row(children: [
                    if (!d.cameraOn && d.stage == 0)
                      const Text('졸음 경고를 보려면 [운행 시작]을 눌러 보세요.', style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
                    for (final (i, a) in actions.take(2).indexed)
                      Expanded(child: Padding(padding: const EdgeInsets.only(right: 8), child: _Action(a.$1, a.$2, main: i == 0))),
                  ]),
                ),
              ]),
            );
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Stages(d.stage),
            const SizedBox(height: 36),
            Text(title, style: const TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            const SizedBox(height: 8),
            SizedBox(height: 48, child: Text(detail, style: const TextStyle(fontSize: 15, height: 1.55, color: AppColors.textSecondary))),
            const SizedBox(height: 16),
            // 버튼 수가 바뀌어도 아래가 움직이지 않게 세 개 높이를 비워 둔다
            SizedBox(
              height: 164,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (!d.cameraOn && d.stage == 0) ...[
                  const Text('졸음 경고를 보려면', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                  const SizedBox(height: 14),
                  for (final (i, step) in const ['[운행 시작]', '[측정 시작] 후 5초 기다리기', '[운행 시작] 한 번 더'].indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Row(children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: Colors.white,
                          child: Text('${i + 1}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.navy)),
                        ),
                        const SizedBox(width: 12),
                        Text(step, style: const TextStyle(fontSize: 15, color: AppColors.textPrimary)),
                      ]),
                    ),
                ],
                for (final (i, a) in actions.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SizedBox(width: double.infinity, height: 46, child: _Action(a.$1, a.$2, main: i == 0)),
                  ),
              ]),
            ),
            const SizedBox(height: 20),
            const Divider(height: 1, color: Color(0xFFD3DAE6)),
            const SizedBox(height: 12),
            Row(children: [const Expanded(child: Text('시연용 · 실제 감지 아님', style: _note)), tools]),
          ]);
        },
      );
}

const _note = TextStyle(fontSize: 13, color: AppColors.textSecondary);

/// 단계 4개를 앱의 얼굴로 보여 준다 (지금 단계만 진하게)
class _Stages extends StatelessWidget {
  final int stage;
  const _Stages(this.stage);

  static const _names = ['정상', '주의', '휴식 권고', '긴급'];

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < 4; i++)
          Expanded(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: i == stage ? 1 : .35,
              child: Column(children: [
                Buddy(stage: i, size: 48, breathe: false),
                const SizedBox(height: 8),
                Text(_names[i],
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: i == stage ? FontWeight.w700 : FontWeight.w400,
                        color: i == stage ? AppColors.stageInk(i) : AppColors.textPrimary)),
              ]),
            ),
          ),
      ]);
}

class _Action extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool main;
  const _Action(this.label, this.onTap, {required this.main});

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: main ? AppColors.navy : Colors.white,
          foregroundColor: main ? Colors.white : AppColors.textPrimary,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          side: main ? BorderSide.none : const BorderSide(color: Color(0xFFD3DAE6)),
          elevation: 0,
          textStyle: const TextStyle(fontFamily: 'SpoqaHanSansNeo', fontSize: 15, fontWeight: FontWeight.w500),
        ),
        child: Text(label),
      );
}

class _Tool extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Tool(this.label, this.onTap);

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 40),
          textStyle: const TextStyle(fontFamily: 'SpoqaHanSansNeo', fontSize: 13, fontWeight: FontWeight.w500),
        ),
        child: Text(label),
      );
}
