// ═══════════════════════════════════════════════════════════════
// services/api_service.dart — 서버 통신 함수 모음
// ═══════════════════════════════════════════════════════════════
// 담당: 전지혜   |   우선: P0
//
// [이 파일이 하는 일]
//   - 모든 요청에 로그인 토큰(JWT) 붙이기
//
// [만들 것 (이름 약속 — 다른 파일이 이 이름으로 부름)]
//   - sendDetect(jpgBytes, reason, closedSec, perclos, eyeOpenProb, lat, lng) → SleepResponse   POST /detect
//   - sendPing(perclos) → DriveStatus   POST /drive/ping
//   - fetchDriveState() → DriveState   GET /drive/state   (앱을 껐다 켰을 때 이어 가기)
//   - endDrive()    POST /drive/end
//   - startDrive()   POST /drive/start
//   - sendCalibration(사진 파일)   POST /drive/calibrate
//   - startRest() · resumeDrive()   POST /drive/rest · /drive/resume
//   - submitAnswer(quizId, answerText, answerSec) → passed · nextQuiz · stage · message   POST /quiz/answer
//   - fetchMyEvents() → List<SleepEvent>   GET /events/my
//   - sendChat(message)   POST /chat 
//
// 자세한 내용: 「파일 구조」 문서 · 「파이널 프로젝트 최종 기획안 10.13」
// ═══════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../config.dart';
import '../models/drive_status.dart';
import '../models/sleep_event.dart';
import '../models/sleep_response.dart';
import 'auth_service.dart';

/// 로그인 만료 (401) — 운행 화면이 서버 장애와 구분할 때 쓴다 (401 은 알람을 울리지 않음)
class UnauthorizedException implements Exception {
  @override
  String toString() => '로그인이 만료됐어요. 다시 로그인해 주세요';
}

class ApiService {
  // 서버 주소는 AppConfig.baseUrl 한 곳에서만 가져와요 (팀 규칙)
  static Uri _uri(String path) => Uri.parse('${AppConfig.baseUrl}$path');

  // ── 로그인 만료 (401) ─────────────────────────────────────────
  // 토큰이 만료(12시간)되면 서버가 401 로 거절한다. 그대로 두면 운행 · 측정 · 졸음 전송이 조용히 전부 실패하므로
  // 토큰을 지우고 이 함수를 불러 로그인 화면으로 보낸다. 실제 화면 이동은 splash_screen 이 넣어 둔다.
  static void Function()? onUnauthorized;
  static bool _sentToLogin = false; // 여러 요청이 동시에 401 이어도 로그인 화면은 한 번만

  static Future<void> _checkUnauthorized(http.Response res) async {
    if (res.statusCode != 401) return;
    await AuthService.clearToken();
    if (!_sentToLogin) {
      _sentToLogin = true;
      onUnauthorized?.call();
    }
    throw UnauthorizedException();
  }

  /// 다시 로그인했으면 부른다 (다음 만료 때 또 로그인 화면으로 보낼 수 있게)
  static void resetUnauthorized() => _sentToLogin = false;

  // ── 공통 도우미 (이 파일 안에서만 쓰는 것) ──────────────────────

  // 서버가 알려 준 실패 이유를 꺼내요. 못 꺼내면 기본 문구를 써요
  static String _errorMessage(http.Response res) {
    try {
      final err = jsonDecode(utf8.decode(res.bodyBytes));
      if (err is Map && err['detail'] is String) return err['detail'] as String;
    } catch (_) {}
    return '요청에 실패했습니다 (${res.statusCode})';
  }

  // 서버에 JSON 편지를 보내고 답장(Map)을 받아요
  static Future<Map<String, dynamic>> _postJson(String path, [Map<String, dynamic>? body]) async {
    final headers = await AuthService.authHeaders();
    final res = await http
        .post(_uri(path), headers: headers, body: body == null ? null : jsonEncode(body))
        .timeout(const Duration(seconds: 15));
    await _checkUnauthorized(res);
    if (res.statusCode != 200) {
      throw Exception(_errorMessage(res));
    }
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  // ── 함수들 (이름 약속 그대로) ───────────────────────────────────

  // 여러 장 사진을 보낼 칸 이름 — 서버(팀장 다수결 판정)와 맞춰 정할 것. 정해지면 이 한 줄만 바꾸면 됨 (11/10)
  //   (11/23 박은비) AppConfig.microsleepPhotos = 1 로 통일 → frames 가 1장이라 이 칸은 지금 보내지 않음
  //   지금 서버는 이 칸을 모르면 그냥 무시하고 'file' 1장으로 판정한다 → 서버가 바뀌기 전에도 앱은 그대로 돌아감
  static const String detectFramesField = 'files';

  // sendDetect (서버에 사진전송, 졸음판정 결과 서버에서 받아오기)
  //   jpgBytes = 대표 사진 1장 ('file', 지금까지와 같음 — 마지막 장)
  //   frames   = 눈 감김일 때 감는 동안의 사진 여러 장 (처음 · 가운데 · 마지막, 찍은 순서, 김세호 eye_monitor.lastSuspectJpgs)
  //              2장 이상일 때만 detectFramesField 로 같이 보냄 (고개 숙임 · PERCLOS 는 1장, 재전송은 0장)
  //              (11/23 박은비) 눈 감김도 1장으로 통일 → frames 는 늘 1장이라 지금은 보내지 않음
  static Future<SleepResponse> sendDetect(Uint8List? jpgBytes, {
    String reason = '',
    double? closedSec,
    double? perclos,
    double? eyeOpenProb,
    double? lat,
    double? lng,
    List<Uint8List> frames = const [],
  }) async {
    final headers = await AuthService.authHeaders();
    headers.remove('Content-Type');
    final request = http.MultipartRequest('POST', _uri('/detect'))
      ..headers.addAll(headers)
      ..fields['reason'] = reason
      ..fields['closed_sec'] = closedSec?.toString() ?? ''
      ..fields['perclos'] = perclos?.toString() ?? ''
      ..fields['eye_open_prob'] = eyeOpenProb?.toString() ?? ''
      ..fields['latitude'] = lat?.toString() ?? ''
      ..fields['longitude'] = lng?.toString() ?? '';
    // 사진이 있을 때만 붙인다 (고개를 떨궈 얼굴을 놓치면 jpg 가 null)
    if (jpgBytes != null) {
      request.files.add(http.MultipartFile.fromBytes(
        'file',
        jpgBytes,
        filename: 'frame.jpg',
        contentType: MediaType('image', 'jpeg'),
      ));
    }
    // 여러 장 (찍은 순서대로 frame_0 · frame_1 · frame_2)
    if (frames.length > 1) {
      for (var i = 0; i < frames.length; i++) {
        request.files.add(http.MultipartFile.fromBytes(
          detectFramesField,
          frames[i],
          filename: 'frame_$i.jpg',
          contentType: MediaType('image', 'jpeg'),
        ));
      }
    }
    final streamed = await request.send().timeout(const Duration(seconds: 30));
    final res = await http.Response.fromStream(streamed);
    await _checkUnauthorized(res);

    if (res.statusCode != 200) {
      throw Exception('요청에 실패했습니다 (${res.statusCode})');
    }

    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return SleepResponse.fromJson(data);
  }

  // fetchMyEvents (서버에서 내 졸음 경고 기록 목록 받아오기)
  static Future<List<SleepEvent>> fetchMyEvents() async {
    final headers = await AuthService.authHeaders();
    final res = await http.get(_uri('/events/my'), headers: headers).timeout(const Duration(seconds: 15));
    await _checkUnauthorized(res);

    if (res.statusCode != 200) {
      throw Exception('경고 목록을 불러오지 못했습니다 (${res.statusCode})');
    }

    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
    return list.map((e) => SleepEvent.fromJson(e as Map<String, dynamic>)).toList();
  }

  // sendPing (30초마다 "운전 중이에요, 눈 감긴 비율은 이만큼이에요" 알리고 현재 단계 받기)
  static Future<DriveStatus> sendPing([double? perclos]) async {
    final data = await _postJson('/drive/ping', {'perclos': perclos});
    // 토큰이 곧 끝나면 서버가 새 토큰을 같이 내려 준다 → 저장해 두면 하루 넘게 켜 둔 폰도 경고 · 퀴즈 도중에 로그인 화면으로 쫓겨나지 않는다
    final fresh = data['access_token'];
    if (fresh is String && fresh.isNotEmpty) await AuthService.saveToken(fresh);
    return DriveStatus.fromJson(data);
  }

  // fetchDriveState (앱을 껐다 켰을 때 서버가 기억하는 '진행 중인 운행' — 단계 · 휴식 중 · 최근 경고 글)
  static Future<DriveState> fetchDriveState() async {
    final headers = await AuthService.authHeaders();
    final res = await http.get(_uri('/drive/state'), headers: headers).timeout(const Duration(seconds: 15));
    await _checkUnauthorized(res);
    if (res.statusCode != 200) {
      throw Exception(_errorMessage(res));
    }
    return DriveState.fromJson(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
  }

  // endDrive (운행 종료 — 서버가 진행 중인 운행을 끝냄. 2 · 3단계는 그대로 이어짐)
  static Future<Map<String, dynamic>> endDrive() => _postJson('/drive/end');

  // (11/18 박은비) 운행 종료 리포트의 AI 문장 — /drive/end 가 준 report_id 로. {done, summary, advice, is_real}
  static Future<Map<String, dynamic>> fetchDriveReport(String reportId) async {
    final headers = await AuthService.authHeaders();
    final res = await http.get(_uri('/drive/report/$reportId'), headers: headers).timeout(const Duration(seconds: 10));
    await _checkUnauthorized(res);
    if (res.statusCode != 200) throw Exception(_errorMessage(res));
    return Map<String, dynamic>.from(jsonDecode(utf8.decode(res.bodyBytes)) as Map);
  }

  // startDrive (운전 시작했어요)
  static Future<Map<String, dynamic>> startDrive() => _postJson('/drive/start');

  // (11/15) 경고 사진 — GET /events/{id}/photo 는 로그인한 본인만 열림 → 토큰을 붙여 바이트로 받는다. 못 받으면 null
  static Future<Uint8List?> fetchEventPhoto(String path) async {
    try {
      final res = await http.get(_uri(path), headers: await AuthService.authHeaders()).timeout(const Duration(seconds: 15));
      return res.statusCode == 200 && res.bodyBytes.isNotEmpty ? res.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  // (11/15 박은비) 3단계 [깨어 있어요] 응답 — 눌렀는지 · 몇 초 걸렸는지. 서버가 최근 3단계 경고에 붙여 관리자 웹에 보여 줌
  static Future<Map<String, dynamic>> sendWake(bool pressed, double? sec) =>
      _postJson('/drive/wake', {'pressed': pressed, 'sec': sec});

  // sendCalibration (눈 뜬 사진으로 "내 눈 기준" 맞추기)
  static Future<Map<String, dynamic>> sendCalibration(Uint8List jpgBytes) async {
    final headers = await AuthService.authHeaders();
    headers.remove('Content-Type');
    final request = http.MultipartRequest('POST', _uri('/drive/calibrate'))
      ..headers.addAll(headers)
      ..files.add(http.MultipartFile.fromBytes(
        'file',
        jpgBytes,
        filename: 'calib.jpg',
        contentType: MediaType('image', 'jpeg'),
      ));
    final streamed = await request.send().timeout(const Duration(seconds: 30));
    final res = await http.Response.fromStream(streamed);
    await _checkUnauthorized(res);

    if (res.statusCode != 200) {
      throw Exception(_errorMessage(res));
    }

    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  // startRest (쉬는 중이에요)
  static Future<Map<String, dynamic>> startRest() => _postJson('/drive/rest');

  // resumeDrive (다시 출발해요)
  static Future<Map<String, dynamic>> resumeDrive() => _postJson('/drive/resume');

  // submitAnswer (음성 퀴즈 답을 보내고 통과 여부 받기)
  static Future<QuizAnswerResult> submitAnswer(String quizId, String answerText, [double? answerSec]) async {
    final data = await _postJson('/quiz/answer', {
      'quiz_id': quizId,
      'answer_text': answerText,
      'answer_sec': answerSec,
    });
    return QuizAnswerResult.fromJson(data);
  }

  // sendNoResponsePhoto (11/26 박은비) — 2번째 퀴즈가 끝난 순간의 사진을 '퀴즈 응답 없음' 경고에 붙이기
  static Future<void> sendNoResponsePhoto(int eventId, Uint8List jpgBytes) async {
    final headers = await AuthService.authHeaders();
    headers.remove('Content-Type');
    final request = http.MultipartRequest('POST', _uri('/quiz/no-response-photo'))
      ..headers.addAll(headers)
      ..fields['event_id'] = '$eventId'
      ..files.add(http.MultipartFile.fromBytes('file', jpgBytes,
          filename: 'quiz.jpg', contentType: MediaType('image', 'jpeg')));
    final streamed = await request.send().timeout(const Duration(seconds: 30));
    final res = await http.Response.fromStream(streamed);
    await _checkUnauthorized(res);
    if (res.statusCode != 200) throw Exception(_errorMessage(res));
  }

  // sendChat (AI 규정 도우미에게 질문 보내고 답 받기)
  static Future<Map<String, dynamic>> sendChat(String message) => _postJson('/chat', {'message': message});

  // fetchRoadDistances (장수연, 11/09 — 졸음쉼터까지 도로 거리 · 시간, 카카오 길찾기는 서버가 대신 물음)
  //   destinations: [{'key', 'lat', 'lng'}] → {key: {'distance_m', 'duration_s'}} (못 구한 쉼터는 없음)
  //   부르는 곳: rest_area_service.withRoadDistance — 실패하면 거기서 직선 거리로 넘어감
  static Future<Map<String, dynamic>> fetchRoadDistances(
      double lat, double lng, List<Map<String, dynamic>> destinations) async {
    final data = await _postJson('/rest-areas/road-distance', {'lat': lat, 'lng': lng, 'destinations': destinations});
    return Map<String, dynamic>.from(data['results'] as Map? ?? {});
  }
}

// submitAnswer 의 답장 (통과 여부 · 다음 문제 · 단계 · 안내 글)
class QuizAnswerResult {
  final bool passed;
  final VoiceQuiz? nextQuiz;
  final bool stageUp;
  final int stage;
  final String status;
  final String message;
  final int? noResponseEventId; // (11/26) 2번 실패로 저장된 '퀴즈 응답 없음' 경고 번호 — 사진을 붙일 곳

  QuizAnswerResult({
    required this.passed,
    this.nextQuiz,
    required this.stageUp,
    required this.stage,
    required this.status,
    required this.message,
    this.noResponseEventId,
  });

  factory QuizAnswerResult.fromJson(Map<String, dynamic> json) {
    return QuizAnswerResult(
      passed: json['passed'] as bool? ?? false,
      nextQuiz: json['next_quiz'] == null
          ? null
          : VoiceQuiz.fromJson(json['next_quiz'] as Map<String, dynamic>),
      stageUp: json['stage_up'] as bool? ?? false,
      stage: (json['stage'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? '',
      message: json['message'] as String? ?? '',
      noResponseEventId: (json['no_response_event_id'] as num?)?.toInt(),
    );
  }
}