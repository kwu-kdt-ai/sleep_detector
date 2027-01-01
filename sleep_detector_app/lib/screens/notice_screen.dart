// ═══════════════════════════════════════════════════════════════
// screens/notice_screen.dart — 알림 (홈 오른쪽 위 종 버튼) (11/17 전지혜 · 11/18 정리)
// ═══════════════════════════════════════════════════════════════
// [이 화면이 하는 일] (11/18 사용자 요청 — 알림이 많으면 지저분해서)
//   - 관리자가 조치를 완료한 경고만 알림으로: '관리자가 조치를 완료했어요'
//   - 아직 안 본 알림 = 흰 카드(그림자) + 굵은 제목 · 본 알림 = 회색 카드 (화면을 열면 모두 '봄' 으로 저장)
//   - 누르면 경고 상세 (event_detail_screen)
// [모양] 아이콘 없이, 알림마다 카드 한 장 · 날짜별 묶음 (12/30 아이폰 알림센터 느낌)
// ═══════════════════════════════════════════════════════════════
import 'package:flutter/material.dart';

import '../models/sleep_event.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../design_tokens.dart';
import '../theme.dart';
import '../widgets/web_ui.dart';
import 'event_detail_screen.dart';
import '../widgets/dots_loader.dart';
import '../widgets/dot_label.dart';

/// (11/18 피드백) 알림은 두 가지만 — 3단계 경고(관리자에게 알림 · 빨간 점) · 그 경고를 관리자가 조치완료(초록 점)
///   1 · 2단계 경고는 알림으로 안 보냄 (너무 많으면 정신없음). 홈 종 숫자도 같은 기준
List<SleepEvent> noticeEvents(List<SleepEvent> events) =>
    events.where((e) => e.stage >= 3).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

class NoticeScreen extends StatefulWidget {
  const NoticeScreen({super.key});

  @override
  State<NoticeScreen> createState() => _NoticeScreenState();
}

class _NoticeScreenState extends State<NoticeScreen> {
  late final Future<(List<SleepEvent>, Set<int>)> _data = _load();

  Future<(List<SleepEvent>, Set<int>)> _load() async {
    final seen = await AuthService.getNoticeSeenIds(); // 열기 전에 본 것 (새 알림 표시용)
    final list = noticeEvents(await ApiService.fetchMyEvents()).take(50).toList();
    await AuthService.saveNoticeSeenIds({...seen, for (final e in list) e.id}); // 이제 다 봤음
    return (list, seen);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('알림'), centerTitle: true),
      body: FutureBuilder<(List<SleepEvent>, Set<int>)>(
        future: _data,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: DotsLoader());
          }
          if (snap.hasError) return const _Empty(text: '알림을 불러오지 못했어요');
          final (events, seen) = snap.data!;
          if (events.isEmpty) return const _Empty(text: '새로운 알림이 없어요');
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), // (12/30 정합성) 좌우 16 = 홈 · 운행 기록 · 경고 상세와 같은 화면 여백
            // (12/30 사용자 요청 · 아이폰 알림센터 느낌) 한 장짜리 목록 → 알림마다 카드 한 장 · 날짜별 묶음 (오늘 · 어제 · 12/24)
            //   새 알림 = 흰 카드(그림자) · 읽은 알림 = 회색 카드(채팅 · 졸음쉼터 바탕과 같은 #F2F2F2, 그림자 없음)
            children: [
              for (final (label, group) in _sections(events)) ...[
                _SectionLabel(label),
                for (final e in group)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8), // (12/30 애플식) 카드 사이 8
                    child: _NoticeCard(event: e, isNew: !seen.contains(e.id)),
                  ),
                const SizedBox(height: 16), // 묶음 사이
              ],
            ],
          );
        },
      ),
    );
  }
}

/// (12/30 사용자 요청) 날짜별로 묶기 — '오늘' · '어제' · 그 전은 '12/24' (최신 날짜가 위)
List<(String, List<SleepEvent>)> _sections(List<SleepEvent> events) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  String label(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return '오늘';
    if (diff == 1) return '어제';
    return d.year == now.year ? '${d.month}/${d.day}' : '${d.year}/${d.month}/${d.day}'; // (12/30 사용자 요청) 12/24 모양
  }
  final out = <(String, List<SleepEvent>)>[];
  for (final e in events) { // 이미 최신순
    final l = label(e.createdAt.toLocal());
    if (out.isEmpty || out.last.$1 != l) out.add((l, []));
    out.last.$2.add(e);
  }
  return out;
}

String _time(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.hour)}:${two(l.minute)}';
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8), // (12/30 정합성) MY 묶음 제목과 같은 글씨 · 같은 시작선(카드 왼쪽 끝)
        child: Text(text, style: AppType.footnote.copyWith(fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
      );
}

/// 알림 한 장 — 새 알림은 흰 카드(앱 카드와 같은 모양), 읽은 알림은 회색 카드
class _NoticeCard extends StatelessWidget {
  final SleepEvent event;
  final bool isNew;
  const _NoticeCard({required this.event, required this.isNew});

  @override
  Widget build(BuildContext context) {
    final row = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: _NoticeRow(event: event, isNew: isNew),
    );
    if (isNew) return WebCard(padding: EdgeInsets.zero, child: row);
    return DecoratedBox(
      decoration: BoxDecoration(color: const Color(0xFFF2F2F2), borderRadius: BorderRadius.circular(AppRadius.card)),
      child: row,
    );
  }
}

class _NoticeRow extends StatelessWidget {
  final SleepEvent event;
  final bool isNew;
  const _NoticeRow({required this.event, required this.isNew});

  @override
  Widget build(BuildContext context) {
    final titleStyle = TextStyle(fontSize: 15, fontWeight: isNew ? FontWeight.w700 : FontWeight.w600, color: AppColors.textPrimary);
    final done = event.status == '조치완료';
    // 조치완료 = 초록 점 '조치완료되었습니다' · 아직 = 빨간 점 '3단계 경고 · 관리자에게 알렸어요'
    final dot = done ? AppColors.navy : AppColors.urgent; // (11/24 사용자 요청) 조치완료 = 남색 점
    final title = done ? '조치완료되었습니다' : '3단계 경고 · 관리자에게 알렸어요';
    final what = done ? '관리자가 3단계 경고를 확인하고 해제했어요' : event.reasonLabel;
    return Material(
      color: Colors.transparent, // (12/30) 새 알림 · 읽은 알림 구분은 카드 색(흰 · 회색)이 함
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => EventDetailScreen(event: event))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), // (12/30 애플식 정돈) 좌우 16 = 화면 여백 · 위아래 12 로 촘촘하게 (알림센터처럼)
          // (11/24 사용자 요청) 색 점은 제목 '조' 줄 가운데에 딱 맞게 (같은 줄 안에)
          child: Padding(
            padding: EdgeInsets.zero,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [ // (사용자 요청 · 앱 전체 규칙) 점 가운데 = 글자 가운데 (제목이 두 줄이어도 첫 줄)
                  DotMark(style: titleStyle, size: 7, color: dot), // (12/30 정합성 · 앱 전체 규칙) 점 = 글자의 45% (15 → 7)
                  const SizedBox(width: 6), //                                         사이 = 글자의 40% (15 → 6)
                  Expanded(child: Text(title, style: titleStyle)),
                  const SizedBox(width: 8),
                  Text(_time(event.createdAt), style: const TextStyle(fontSize: 12, color: AppColors.textMuted)), // (12/30) 날짜는 묶음 제목에 있으니 시각만
                ]),
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.only(left: 13), // (12/30 정합성) 설명 시작선 = 제목 시작선 (점 7 + 사이 6)
                  child: Text(what, style: AppType.footnote.copyWith(color: AppColors.textSecondary)), // 13 = 애플 글자 단계
                ),
              ]),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final String text;
  const _Empty({required this.text});
  @override
  Widget build(BuildContext context) => Center(
        child: Text(text, style: const TextStyle(fontSize: 15, color: AppColors.textMuted)),
      );
}
