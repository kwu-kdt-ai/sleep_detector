// demo/demo_shell.dart — 웹 시연판의 휴대폰 틀과 조작판
import 'package:flutter/material.dart';

import '../theme.dart';
import 'demo_device.dart';
import 'demo_driver.dart';
import 'demo_server.dart';

class DemoShell extends StatelessWidget {
  final Widget app;
  final VoidCallback onRestart;
  const DemoShell({super.key, required this.app, required this.onRestart});

  static const Size _phone = Size(390, 844);

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '졸음 가드 웹 시연판',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        // home 이 아니라 builder: 바깥에 Navigator 를 만들지 않아야 앱의 알림창이 휴대폰 틀 안에 뜬다
        builder: (_, _) => Scaffold(
          backgroundColor: const Color(0xFFDDE3EC),
          body: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth >= 760;
            final phone = MediaQuery(
              data: const MediaQueryData(size: _phone, padding: EdgeInsets.only(top: 24)),
              child: SizedBox.fromSize(size: _phone, child: app),
            );
            if (!wide) {
              return SafeArea(
                child: Column(children: [
                  Expanded(
                    child: FittedBox(child: ClipRect(child: phone)),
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
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: AppColors.textPrimary, borderRadius: BorderRadius.circular(48)),
                      child: ClipRRect(borderRadius: BorderRadius.circular(36), child: phone),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(width: 320, child: SingleChildScrollView(child: _Panel(wide: true, onRestart: onRestart))),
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

  /// 지금 할 일 한 줄
  static String _hint(DemoDriver d) {
    if (d.quizSentence != null) return d.listening ? '앱이 듣고 있어요. [문장 말하기]를 누르거나 그대로 두세요.' : '앱이 문장을 읽고 있어요. 이어서 [문장 말하기]를 누르세요.';
    if (d.stage == 3) return '긴급 단계는 관리자가 조치완료를 눌러야 풀려요.';
    if (d.eyesClosed || d.headDown) return '졸고 있어요. 앱이 1.5초(고개는 3초) 뒤 알아차려요.';
    if (!d.cameraOn) return '앱에서 [운행 시작] → [측정 시작] → [운행 시작] 순서로 누르세요.';
    if (d.stage > 0) return '경고를 닫은 뒤 10초는 봐주는 시간이에요. 그다음 다시 졸면 단계가 올라가요.';
    return '운행 중이에요. [눈 감기]를 눌러 보세요.';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: DemoDriver.instance,
        builder: (context, _) {
          final d = DemoDriver.instance;
          final server = DemoServer.instance;
          final actions = [
            _Action('눈 감기', d.cameraOn ? () => d.doze() : null),
            _Action('고개 숙이기', d.cameraOn ? () => d.doze(head: true) : null),
            _Action('문장 말하기', d.quizSentence != null ? DemoMic.instance.say : null),
            _Action('관리자 조치완료', d.stage == 3 ? server.adminRelease : null),
            _Action('2시간 운전한 것으로', d.cameraOn ? server.driveTwoHours : null),
            _Action(d.voiceOn ? '음성 끄기' : '음성 켜기', () => d.update(() => d.voiceOn = !d.voiceOn)),
            _Action('처음부터', onRestart),
          ];
          final status = Text(
            '단계 ${d.stage} · ${const ['정상', '주의', '휴식 권고', '긴급'][d.stage]}',
            style: TextStyle(fontSize: wide ? 20 : 15, fontWeight: FontWeight.w700, color: AppColors.stageInk(d.stage)),
          );
          final hint = Text(_hint(d), style: TextStyle(fontSize: wide ? 15 : 13, height: 1.45, color: AppColors.textPrimary));
          if (!wide) {
            return Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  status,
                  const SizedBox(width: 8),
                  const Text('시연용 · 실제 감지 아님', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ]),
                const SizedBox(height: 4),
                SizedBox(height: 38, child: hint),
                const SizedBox(height: 4),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [for (final a in actions) Padding(padding: const EdgeInsets.only(right: 8), child: a)]),
                ),
              ]),
            );
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('졸음 가드 웹 시연판', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            const SizedBox(height: 8),
            const Text('앱 화면은 실제와 같고, 카메라 · 서버 · AI는 흉내 낸 것이에요. 실제 졸음을 감지하지 않아요.',
                style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.textSecondary)),
            const SizedBox(height: 24),
            status,
            const SizedBox(height: 6),
            SizedBox(height: 66, child: hint),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
            const SizedBox(height: 24),
            const Text('휴식 15분은 10초로 줄였어요. 2시간 운전 알림은 누르고 최대 30초 뒤에 떠요.', style: TextStyle(fontSize: 13, height: 1.5, color: AppColors.textSecondary)),
          ]);
        },
      );
}

class _Action extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _Action(this.label, this.onTap);

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontFamily: 'SpoqaHanSansNeo', fontSize: 14, fontWeight: FontWeight.w500),
        ),
        child: Text(label),
      );
}
