// demo/demo_server.dart — 웹 시연판의 가상 서버 (실제 서버에 요청을 보내지 않음)
//   규칙 · 응답 모양은 sleep_detector_api/mock_server.py 와 같다: 10분 안 졸음 1번=1단계, 2번=2단계, 3번=3단계.
//   시연이 길어지지 않게 휴식만 15분 → 10초.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../rest_regulations.dart';
import 'demo_driver.dart';

class DemoServer {
  DemoServer._();
  static final DemoServer instance = DemoServer._();

  static const token = 'demo-token';
  static const _labels = ['정상', '주의', '휴식 권고', '긴급'];
  static const _restSec = 10;
  static const _window = Duration(minutes: 10);
  static const _guidance = {
    1: '창문을 열고 환기하며 주의해서 운전해 주세요.',
    2: '가까운 졸음쉼터에서 15분 이상 쉬어 주세요.',
    3: '관리자에게 알렸어요. 안전한 곳에 바로 정차해 주세요.',
  };
  static const _stageReason = {1: '10분 안 첫 졸음 감지', 2: '반복된 졸음으로 휴식 필요', 3: '졸음이 계속되어 긴급 조치 필요'};
  static const _recommended = {1: '기록 확인', 2: '기사에게 연락해 휴식 여부 확인', 3: '즉시 기사에게 연락하고 정차 여부 확인'};
  static const _reasonText = {'microsleep': '순간 졸음', 'perclos': '졸음 잦음', 'rest_overdue': '휴식 안 함', 'no_response': '퀴즈 응답 없음'};
  // knowledge/voice_quiz/repeat_sentences.txt 에서
  static const _sentences = ['졸리면 참지 말고 쉬어 가겠습니다', '안전 운전을 최우선으로 하겠습니다'];

  http.Client client() => MockClient(_handle);

  final _random = Random();
  late Map<String, dynamic> _user;
  final List<Map<String, dynamic>> _events = [];
  final Map<int, Uint8List> _photos = {};
  Uint8List? _profilePhoto;
  int _nextId = 1;

  int _stage = 0;
  final List<DateTime> _sleeps = [];
  DateTime? _driveStart;
  DateTime? _sessionStart;
  int _sessionFirstId = 0;
  int _extraMin = 0;
  bool _restDue = false;
  bool _ended = true;
  DateTime? _restStarted;
  Map<String, dynamic>? _restEvent;
  int _calib = 0;
  int _quizFail = 0;
  String _quizText = '';
  Map<String, dynamic>? _quizEvent;

  /// 처음 상태로 — 가상 기사와 지난 기록
  void reset() {
    _user = {
      'id': 1, 'email': 'demo@example.com', 'name': '김졸음', 'role': 'user', 'provider': 'email',
      'phone': '010-0000-0000', 'vehicle_no': '서울 00가 0000', 'emp_no': '20260001',
      'created_at': DateTime.now().subtract(const Duration(days: 30)).toIso8601String(), 'photo_url': null,
    };
    _events.clear();
    _photos.clear();
    _profilePhoto = null;
    _nextId = 1;
    _clearStage();
    _driveStart = _sessionStart = null;
    _extraMin = 0;
    _restDue = false;
    _ended = true;
    _seed();
  }

  /// 조작판: 관리자가 웹에서 [조치완료]를 누른 것과 같음
  void adminRelease() {
    for (final e in _events) {
      if (e['status'] == '미확인' || e['status'] == '확인') e['status'] = '조치완료';
    }
    _clearStage();
  }

  /// 조작판: 2시간 연속 운전한 것으로 만든다 (앱은 다음 ping 에서 휴게 알림을 받음)
  void driveTwoHours() {
    _extraMin = 120 - _driveMin + _extraMin;
    _restDue = true;
  }

  void _clearStage() {
    _stage = 0;
    _sleeps.clear();
    _restStarted = null;
    _restEvent = null;
    _quizFail = 0;
    _sync();
  }

  void _sync() => DemoDriver.instance.update(() => DemoDriver.instance.stage = _stage);

  int get _driveMin => _driveStart == null ? 0 : DateTime.now().difference(_driveStart!).inMinutes + _extraMin;

  static String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  void _refreshStage() {
    final cutoff = DateTime.now().subtract(_window);
    _sleeps.removeWhere((t) => t.isBefore(cutoff));
    if (_stage == 1 && _sleeps.isEmpty) _stage = 0;
  }

  Map<String, dynamic> _addEvent(int stage, String reason, String summary,
      {DateTime? at, String status = '미확인', double? closed, double? perclos, double? open, double? lat, double? lng}) {
    final event = <String, dynamic>{
      'id': _nextId++, 'user_id': 1, 'stage': stage, 'stage_label': _labels[stage], 'status': status, 'reason': reason,
      'ear': reason == 'microsleep' ? 0.16 : null, 'eye_closed_prob': open == null ? null : 1 - open, 'method': 'cnn', 'perclos': perclos,
      'summary': summary, 'guidance': _guidance[stage], 'photo_url': null, 'latitude': lat, 'longitude': lng,
      'created_at': (at ?? DateTime.now()).toIso8601String(),
      'report': <String, dynamic>{
        'situation': summary, 'stage_reason': _stageReason[stage], 'regulation': RestRegulations.list[1].title,
        'recommended_action': _recommended[stage], 'location': lat == null ? '' : '$lat, $lng',
        'eye': {'closed_sec': closed, 'perclos': perclos, 'eye_open_prob': open},
        'driving_quiz': <Map<String, dynamic>>[], 'rest': null,
        'is_real': {'llm': false, 'rag': false, 'agent': false, 'driver_voice': false},
      },
    };
    _events.add(event);
    return event;
  }

  void _seed() {
    const plan = [
      (12, 6, 40, 1, 'microsleep', '확인'), (9, 14, 5, 2, 'perclos', '휴식완료'), (6, 3, 22, 1, 'microsleep', '확인'),
      (4, 4, 10, 3, 'no_response', '조치완료'), (2, 13, 48, 1, 'rest_overdue', '확인'), (1, 2, 15, 2, 'perclos', '휴식완료'),
    ];
    final now = DateTime.now();
    for (final (days, h, m, stage, reason, status) in plan) {
      final t = DateTime(now.year, now.month, now.day - days, h, m);
      final summary = switch (reason) {
        'microsleep' => '약 2초간 눈을 감은 순간 졸음 상태로 보여요.',
        'perclos' => '최근 30초 중 28% 동안 눈을 감아 피로가 쌓인 상태로 보여요.',
        'rest_overdue' => '연속 2시간 15분 운전 · 휴게 알림 뒤 15분 동안 쉬지 않음',
        _ => '운전 중 음성 퀴즈에 2번 답하지 못했어요.',
      };
      final e = _addEvent(stage, reason, summary, at: t, status: status, closed: 2, perclos: .28, open: .1, lat: 37.4021, lng: 127.1088);
      if (status == '휴식완료') {
        (e['report'] as Map)['rest'] = {
          'started': _hm(t.add(const Duration(minutes: 5))), 'resumed': _hm(t.add(const Duration(minutes: 25))), 'minutes': 20,
        };
      }
    }
  }

  static http.Response _json(Object? body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json; charset=utf-8'});

  static http.Response _fail(int status, String detail) => _json({'detail': detail}, status);

  Future<http.Response> _handle(http.Request req) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final path = req.url.path;
    final multipart = (req.headers['content-type'] ?? '').startsWith('multipart/');
    final body = multipart ? _fields(req.bodyBytes) : _jsonBody(req);
    switch ('${req.method} $path') {
      case 'POST /users/login':
        return _json({'success': true, 'access_token': token, 'token_type': 'bearer', 'user': _user});
      case 'GET /users/me':
        return _json(_user);
      case 'PATCH /users/me':
        for (final k in ['name', 'phone', 'vehicle_no']) {
          if (body[k] != null) _user[k] = body[k];
        }
        return _json(_user);
      case 'POST /users/me/photo':
        _profilePhoto = await DemoDriver.instance.snapshot();
        _user['photo_url'] = '/users/me/photo';
        return _json(_user);
      case 'GET /users/me/photo':
        return _profilePhoto == null ? _fail(404, '사진이 없습니다') : http.Response.bytes(_profilePhoto!, 200, headers: {'content-type': 'image/png'});
      case 'DELETE /users/me/photo':
        _profilePhoto = null;
        _user['photo_url'] = null;
        return _json({'success': true});
      case 'POST /drive/start':
        return _start();
      case 'POST /drive/calibrate':
        _calib = _calib % 5 + 1;
        return _json({'success': true, 'face_found': true, 'count': _calib, 'needed': 5, 'done': _calib == 5, 'ear_threshold': _calib == 5 ? 0.21 : null});
      case 'POST /drive/ping':
        return _ping();
      case 'GET /drive/state':
        return _state();
      case 'POST /drive/end':
        return _end();
      case 'POST /drive/rest':
        return _rest();
      case 'POST /drive/resume':
        return _resume();
      case 'POST /drive/wake':
        return _json({'success': true, 'event_id': _events.lastOrNull?['id'], 'pressed': body['pressed'] == true});
      case 'POST /detect':
        return _detect(body);
      case 'POST /quiz/answer':
        return _answer('${body['answer_text'] ?? ''}', body['answer_sec']);
      case 'POST /quiz/no-response-photo':
        final id = int.tryParse('${body['event_id']}') ?? 0;
        await _attachPhoto(_events.where((e) => e['id'] == id).firstOrNull);
        return _json({'success': true, 'event_id': id});
      case 'GET /events/my':
        return _json(_events.reversed.toList());
      case 'GET /chat/hello':
        return _json({'message': '안녕하세요, 졸음 가드 규정 도우미예요. 웹 시연판에서는 AI 답변 대신 규정 원문을 보여 드려요.'});
      case 'POST /chat':
        return _json({
          'success': true, 'is_real': false,
          'answer': '웹 시연판은 AI 서버에 연결하지 않아요. 휴게시간과 관련된 규정 원문을 보여 드려요.',
          'sources': [for (final r in RestRegulations.list) {...r.toJson(), 'is_real': true}],
        });
      case 'POST /rest-areas/road-distance':
        return _roads(body);
    }
    final photo = RegExp(r'^/events/(\d+)/photo$').firstMatch(path);
    if (photo != null) {
      final bytes = _photos[int.parse(photo.group(1)!)];
      return bytes == null ? _fail(404, '사진이 없습니다') : http.Response.bytes(bytes, 200, headers: {'content-type': 'image/png'});
    }
    return _fail(400, '웹 시연판에서는 쓸 수 없는 기능이에요');
  }

  static Map<String, dynamic> _jsonBody(http.Request req) {
    try {
      final v = jsonDecode(utf8.decode(req.bodyBytes));
      return v is Map<String, dynamic> ? v : {};
    } catch (_) {
      return {};
    }
  }

  // 멀티파트에서 글자 칸만 꺼낸다 (사진은 쓰지 않음)
  static Map<String, dynamic> _fields(Uint8List bytes) => {
        for (final m in RegExp(r'name="([a-z_]+)"\r\n(?:content-[^\r]*\r\n)*\r\n([^\r]*)\r\n', caseSensitive: false).allMatches(latin1.decode(bytes)))
          m.group(1)!: m.group(2)!,
      };

  http.Response _start() {
    if (_stage < 2) _clearStage();
    _driveStart = _sessionStart = DateTime.now();
    _sessionFirstId = _nextId;
    _extraMin = 0;
    _restDue = false;
    _ended = false;
    return _json({'success': true, 'message': '운행을 시작합니다', 'stage': _stage, 'status': _labels[_stage]});
  }

  http.Response _ping() {
    _driveStart ??= DateTime.now();
    _sessionStart ??= DateTime.now();
    _ended = false;
    _refreshStage();
    final due = _restDue;
    _restDue = false;
    return _json({
      'stage': _stage, 'status': _labels[_stage], 'drive_min': _driveMin, 'rest_due': due,
      'rest_message': due ? '${_user['name']}님, 2시간 연속 운전했어요. 15분 이상 쉬어 가세요.' : '',
    });
  }

  http.Response _state() {
    _refreshStage();
    final resting = _restStarted != null;
    final open = _events.where((e) => e['status'] == '미확인' || e['status'] == '확인').lastOrNull;
    return _json({
      'active': _stage >= 2 || resting || !_ended, 'stage': _stage, 'status': _labels[_stage], 'resting': resting,
      'rest_left_sec': resting ? max(0, _restSec - DateTime.now().difference(_restStarted!).inSeconds) : 0,
      'drive_min': _driveMin, 'summary': _stage >= 1 ? (open?['summary'] ?? '') : '', 'guidance': _stage >= 1 ? (open?['guidance'] ?? '') : '',
    });
  }

  Future<http.Response> _detect(Map<String, dynamic> body) async {
    final reason = '${body['reason']}';
    Map<String, dynamic> reply(bool isSleep, String summary, String voice, int count, {int? eventId, Map<String, dynamic>? quiz}) => {
          'success': true, 'is_sleep': isSleep, 'face_found': true, 'reason': isSleep ? reason : '', 'stage': _stage, 'status': _labels[_stage],
          'ear': isSleep ? 0.16 : 0.31, 'eye_closed_prob': isSleep ? 0.97 : 0.03, 'method': 'cnn', 'ear_threshold': 0.21,
          'summary': summary, 'guidance': isSleep ? _guidance[_stage] : '', 'driver_voice': voice, 'sleep_count_10min': count,
          'voice_quiz': quiz, 'regulations': <Object>[], 'event_id': eventId,
        };
    _refreshStage();
    if (reason == 'half') return _json(reply(false, '', '', _sleeps.length)); // 반쯤 감은 눈은 시연하지 않음

    DemoDriver.instance.detected();
    _sleeps.add(DateTime.now());
    final count = _sleeps.length;
    _stage = max(_stage, min(count, 3));
    final closed = double.tryParse('${body['closed_sec']}') ?? 0, perclos = double.tryParse('${body['perclos']}') ?? 0;
    final summary = reason == 'perclos'
        ? '최근 30초 중 ${(perclos * 100).round()}% 동안 눈을 감아 피로가 쌓인 상태로 보여요. 10분 안에 $count번째 졸음이에요.'
        : '약 ${closed.round()}초간 눈을 감은 순간 졸음 상태로 보여요. 10분 안에 $count번째 졸음이에요.';
    final event = _addEvent(_stage, reason, summary,
        closed: closed, perclos: perclos, open: .03, lat: double.tryParse('${body['latitude']}'), lng: double.tryParse('${body['longitude']}'));
    await _attachPhoto(event);
    Map<String, dynamic>? quiz;
    if (_stage == 2) {
      _quizFail = 0;
      _quizEvent = event;
      quiz = _makeQuiz();
    }
    _sync();
    final voice = '${_user['name']}님, ${{1: '졸음이 감지됐어요. 정신 차려 주세요.', 2: '쉼터에서 쉬어 가세요.', 3: '지금 바로 정차하세요.'}[_stage]}';
    return _json(reply(true, summary, voice, count, eventId: event['id'] as int, quiz: quiz));
  }

  Future<void> _attachPhoto(Map<String, dynamic>? event) async {
    if (event == null) return;
    final id = event['id'] as int;
    _photos[id] = await DemoDriver.instance.snapshot();
    event['photo_url'] = '/events/$id/photo';
  }

  Map<String, dynamic> _makeQuiz() {
    _quizText = (_sentences.where((s) => s != _quizText).toList()..shuffle(_random)).first;
    DemoDriver.instance.update(() => DemoDriver.instance.quizSentence = _quizText);
    return {'quiz_id': 'q_$_nextId$_quizFail', 'type': 'repeat', 'speak': '크게 말하세요. $_quizText.', 'display': _quizText, 'listen_sec': 10};
  }

  // 시연판의 목소리는 문장을 그대로 말하거나(통과) 아무 말도 안 하거나(실패) 둘뿐이라 글자가 같은지만 본다
  http.Response _answer(String heard, Object? sec) {
    final passed = heard.replaceAll(' ', '') == _quizText.replaceAll(' ', '');
    final line = {'type': 'repeat', 'asked': _quizText, 'heard': heard, 'passed': passed, 'answer_sec': heard.isEmpty ? null : sec};
    ((_quizEvent?['report'] as Map?)?['driving_quiz'] as List?)?.add(line);
    DemoDriver.instance.update(() => DemoDriver.instance.quizSentence = null);
    Map<String, dynamic> reply(String message, {Map<String, dynamic>? next, bool up = false, int? eventId}) => {
          'success': true, 'passed': passed, 'next_quiz': next, 'stage_up': up, 'stage': _stage, 'status': _labels[_stage],
          'message': message, 'no_response_event_id': eventId,
        };
    if (passed) return _json(reply('확인했어요. 쉼터까지 조심히 가세요.'));
    if (++_quizFail < 2) return _json(reply('다시 한 번 말씀해 주세요.', next: _makeQuiz()));
    final up = _stage < 3;
    _stage = 3;
    final event = _addEvent(3, 'no_response', '운전 중 음성 퀴즈에 2번 답하지 못했습니다.',
        lat: _quizEvent?['latitude'] as double?, lng: _quizEvent?['longitude'] as double?);
    _sync();
    return _json(reply('응답이 없어 관리자에게 알렸어요. 안전한 곳에 정차해 주세요.', up: up, eventId: event['id'] as int));
  }

  http.Response _rest() {
    if (_restStarted == null) {
      _restStarted = DateTime.now();
      _restEvent = _events.where((e) => e['stage'] == 2 && (e['status'] == '미확인' || e['status'] == '확인')).lastOrNull;
    }
    final left = max(1, _restSec - DateTime.now().difference(_restStarted!).inSeconds);
    return _json({'success': true, 'message': '15분 쉬고 출발하세요', 'rest_sec': left, 'started': _restStarted!.toIso8601String()});
  }

  http.Response _resume() {
    final started = _restStarted;
    if (started == null) return _fail(400, '정차 기록이 없습니다. [정차했어요] 를 먼저 눌러 주세요');
    final elapsed = DateTime.now().difference(started).inSeconds;
    if (elapsed < _restSec) return _fail(409, '아직 휴식 시간이 지나지 않았습니다 (${_restSec - elapsed}초 남음)');
    if (_stage == 2) {
      _stage = 1;
      _sleeps
        ..clear()
        ..add(DateTime.now());
    }
    final event = _restEvent;
    if (event != null) {
      event['status'] = '휴식완료';
      (event['report'] as Map)['rest'] = {'started': _hm(started), 'resumed': _hm(DateTime.now()), 'minutes': 15};
    }
    _restStarted = null;
    _restEvent = null;
    _driveStart = DateTime.now();
    _extraMin = 0;
    _sync();
    return _json({'success': true, 'stage': _stage, 'status': _labels[_stage], 'message': _stage == 3 ? '긴급 단계는 관리자가 조치완료를 누르기 전까지 해제되지 않습니다' : '운행을 재개합니다'});
  }

  http.Response _end() {
    _ended = true;
    final started = _sessionStart, now = DateTime.now();
    final mine = started == null ? <Map<String, dynamic>>[] : _events.where((e) => (e['id'] as int) >= _sessionFirstId).toList();
    final rests = [for (final e in mine) if ((e['report'] as Map)['rest'] != null) (e['report'] as Map)['rest']];
    final top = mine.fold<int>(0, (a, e) => max(a, e['stage'] as int));
    final driven = started == null ? 0 : now.difference(started).inMinutes + _extraMin;
    _sessionStart = null;
    return _json({
      'success': true,
      'report': {
        'name': '${_user['name']} 기사님', 'started': started == null ? '' : _hm(started), 'ended': _hm(now), 'drive_min': driven,
        'sleep_count': mine.length, 'max_stage': top, 'rest_count': rests.length, 'rest_min': rests.length * 15,
        'timeline': [
          for (final e in mine)
            {
              'time': _hm(DateTime.parse('${e['created_at']}')), 'stage': e['stage'], 'reason': _reasonText[e['reason']] ?? '졸음', 'event_id': e['id'],
              if ((e['report'] as Map)['rest'] != null) 'rest': (e['report'] as Map)['rest'],
            },
        ],
        'summary': mine.isEmpty ? '오늘 졸음 없이 운행했어요.' : '오늘 운행 중 ${mine.length}번 졸음이 감지됐어요.${top >= 3 ? ' 긴급 단계까지 올라갔어요.' : ''}',
        'advice': mine.isEmpty ? '지금처럼 2시간마다 쉬어 가세요.' : '졸음이 오면 바로 쉼터에서 15분 쉬어 가세요.',
        'is_real': false,
      },
    });
  }

  // 도로 거리 어림값: 직선 × 1.3, 시속 60km (mock_server.py 와 같음)
  http.Response _roads(Map<String, dynamic> body) {
    double rad(num d) => d * pi / 180;
    final lat = body['lat'] as num, lng = body['lng'] as num;
    final results = <String, dynamic>{};
    for (final d in (body['destinations'] as List).cast<Map<String, dynamic>>()) {
      final dLat = rad((d['lat'] as num) - lat), dLng = rad((d['lng'] as num) - lng);
      final h = pow(sin(dLat / 2), 2) + cos(rad(lat)) * cos(rad(d['lat'] as num)) * pow(sin(dLng / 2), 2);
      final m = 2 * 6371000 * asin(sqrt(h)) * 1.3;
      results['${d['key']}'] = {'distance_m': m.round(), 'duration_s': (m / (60000 / 3600)).round()};
    }
    return _json({'available': true, 'results': results});
  }
}
