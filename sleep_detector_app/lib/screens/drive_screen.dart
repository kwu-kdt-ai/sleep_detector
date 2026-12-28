// ═══════════════════════════════════════════════════════════════
// screens/drive_screen.dart — 운행 화면 (카메라 · 눈 판정 · 의심 전송 · ping)  ⭐ 핵심
// ═══════════════════════════════════════════════════════════════
// 담당: 전지혜   |   우선: P0
//
// [이 파일이 하는 일]
//   - 전면 카메라 미리보기 + startImageStream → eye_monitor.processFrame
//   - onSuspect → camera_image_utils.toJpg → api_service.sendDetect (위도 · 경도 포함)
//   -   → 응답 isSleep 이면 warning_screen 을 이 화면 위에 띄움 (이 화면은 살아 있어 카메라 · 판정은 계속)
//   -   → 서버 답을 못 받으면 알람 (연결 실패는 바로, 답이 없으면 10초 뒤, 단계는 안 올림, 401 제외)
//   - 인터넷 연결 끊김 (ping · 졸음 전송 실패) → "인터넷 연결이 끊겼어요" [다시 시도] 창 + 음성 한 번 (반복 안 함), 따로 다시 확인하지 않고 평소 30초 ping 이 성공하면 창 닫힘 (11/10 박은비)
//   - 30초마다 sendPing → stage 로 화면 색 (1단계 자동 해제 · 조치완료 반영), restDue 면 휴게 배너 + 🔊 1번
//   - onHalfCheck (김세호, 11/10, 기본 꺼짐) → sendDetect(reason: 'half') → 피로 확정일 때만 경고, 아니면 아무것도 안 함
//   - onCheckCamera → '카메라를 확인하세요' 배너 (얼굴이 다시 잡힐 때까지) + 🔊 10초마다
//   - 화면 꺼짐 방지 (wakelock_plus)
//   - 기사님 화면에는 숫자(눈 기준 · 눈 뜸 확률 · 감은 비율)를 보여 주지 않음 (11/09 팀장 — 관리자 웹에서 확인). "서버 확인: 취소"는 유지
//   - 나갈 때 스트림 정지 · eye_monitor.close()
//
// [주의]
//   - 경고 알람 · 음성 · 휴식 중에는 졸음 판정을 쉰다 (pauseDetect, 11/03 팀장 확인)
//     2단계 퀴즈 중에는 판정을 계속한다 (11/26 박은비) — 졸음이 확정되면 퀴즈를 닫고 바로 3단계
//   - 위치(geolocator)는 경고 기록용만 — 속도 · 정차 판단에 쓰지 않음
//
// 자세한 내용: 「파일 구조」 문서 · 「파이널 프로젝트 최종 기획안 10.13」
// ═══════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../config.dart';
import '../models/drive_status.dart';
import '../models/sleep_response.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/eye_monitor.dart';
import '../services/rest_area_service.dart' show NearRestArea;
import '../services/voice_service.dart';
import '../stage_texts.dart';
import '../theme.dart';
import '../utils/camera_image_utils.dart';
import '../widgets/stage_layout.dart';
import 'drive_report_screen.dart';
import 'rest_screen.dart';
import 'warning_screen.dart';
import '../services/drive_log.dart';
import 'quiz_screen.dart';
import '../widgets/system_status.dart';
import '../design_tokens.dart';
import 'package:flutter/services.dart';

class DriveScreen extends StatefulWidget {
  /// 측정 화면(권덕윤)이 돌려준 "내 눈 기준값". 측정을 건너뛰었으면 null → 기본 기준을 쓴다.
  /// 홈 화면에서 이렇게 연다:  DriveScreen(threshold: t)
  final double? threshold;

  /// 앱을 껐다 켠 뒤 [이어서 운행]으로 들어왔을 때 서버가 알려 준 상태 (홈 화면 배너). 새 운행이면 null.
  /// 있으면 단계 색을 바로 맞추고, 2 · 3단계면 경고 화면을, 쉬던 중이면 휴식 화면을 이어 연다.
  final DriveState? resume;

  const DriveScreen({super.key, this.threshold, this.resume});

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen> with WidgetsBindingObserver {
  late final EyeMonitor _eye; // 눈 감시 도구 (김세호)
  CameraController? _controller; // 앞 카메라

  int _stage = 0; // 지금 단계 (0 정상 ~ 3 긴급)
  // 지금 단계를 경고 화면에도 알려 주는 스피커 (ping 으로 해제되면 경고 화면이 반복 음성을 멈추고 닫힘)
  final ValueNotifier<int> _liveStage = ValueNotifier<int>(0);
  // 퀴즈 · 휴식 화면이 떠 있는 동안 true — 그동안은 졸음 의심을 서버로 보내지 않는다
  //   (퀴즈 문제를 읽으려고 화면을 내려다보면 눈 감음으로 잡혀서 단계가 올라가는 문제 · 기획안 "휴식 중 눈 판정 멈춤")
  final ValueNotifier<bool> _pauseDetect = ValueNotifier<bool>(false);
  // 지금 카메라 — 경고 화면도 같은 카메라 화면(내 얼굴)을 보여 줄 수 있게 (카메라를 다시 켜면 바뀜)
  final ValueNotifier<CameraController?> _cameraNote = ValueNotifier<CameraController?>(null);
  String _notice = ''; // 화면에 보여 줄 안내 글
  // 마지막 경고의 규정 — 앱을 껐다 켜서 이어진 경고에도 보여 주려고 폰에 저장 (서버 /drive/state 에는 규정이 없음)
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _regsKey = 'last_regulations';
  List<Regulation> _lastRegs = const [];
  bool _sending = false; // 서버에 보내는 중인지 (같은 졸음을 두 번 보내지 않게)
  static const int _serverWaitSec = 10; // 서버 답이 이만큼 안 오면 알람부터 울린다
  MaterialPageRoute<int>? _warningRoute; // 지금 떠 있는 경고 화면 (없으면 null). 휴식이 끝나 닫히면 새 단계를 돌려줌

  // 카메라 지킴이: 사진(프레임)이 마지막으로 들어온 시각을 기억했다가, 오래 안 들어오면 카메라를 다시 켠다
  Timer? _watchdog;
  DateTime _lastFrameAt = DateTime.now();
  // 얼굴(눈 뜸 확률)이 마지막으로 잡힌 시각 · "카메라를 확인하세요" 배너를 띄웠는지 · 마지막으로 말한 시각
  static const int _cameraRepeatSec = 10; // 얼굴이 안 잡히는 동안 이 간격으로 다시 말함
  DateTime _lastFaceAt = DateTime.now();
  DateTime? _cameraSpokeAt;
  // 배너 "카메라를 확인하세요" · 글자 "서버 확인: 취소" — 경고 화면도 같이 보여 준다
  final ValueNotifier<bool> _faceLostNote = ValueNotifier<bool>(false);
  // (11/15 박은비) 단계가 바뀌면 카메라 테두리가 3초 깜빡임 · 1단계 음성에 기사님 이름
  // ignore: unused_field
  bool _flashOn = true; // (11/18) 카메라 테두리를 빼서 지금은 화면에 안 쓰임 (깜빡임 타이머만 남음)
  Timer? _flashTimer;
  String _driverName = '';
  final ValueNotifier<bool> _cancelNote = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _checkingNote = ValueNotifier<bool>(false); // 서버 답을 기다리는 중 → "확인하고 있어요" 띠 (11/12 팀장 UX)
  // 얼굴 위치 (카메라 칸이 따라감) — 세워서 거울처럼 본 화면 기준 0~1 비율
  final ValueNotifier<Rect?> _faceBoxNote = ValueNotifier<Rect?>(null);  static const int _cancelKeepSec = 5; // 얼굴이 계속 보이는 중에 취소되면 이 시간 뒤 글자를 지운다
  DateTime? _cancelledAt;
  Timer? _cancelClear; // 얼굴이 다시 잡혀 배너가 내려간 1초 뒤 취소 글자를 지운다
  Timer? _stillAsleep; // (11/16) 2단계 경고 뒤에도 계속 감고 있는지 보는 시계 → 다시 보내 3단계
  bool _restarting = false; // 다시 켜는 중인지 (두 번 겹쳐 켜지 않게)

  // 30초마다 서버에 "운전 중이에요" 알리기 (ping) → 지금 단계 · 휴게 알림 받기
  Timer? _pingTimer;
  Timer? _releaseTimer; // (11/26) 3단계 동안만 2초마다 관리자 해제 확인
  bool _releaseBusy = false;
  String _restMessage = ''; // 휴게 배너 글 (비어 있으면 배너 없음)
  Future<String?>? _restVoice; // 휴게 배너 — 가까운 졸음쉼터 안내 문장 (못 찾으면 null)
  String? _restLine; // (11/23 시나리오) 2단계 — 화면에 쉼터 한 줄

  // 인터넷 연결 끊김 (와이파이 · 데이터 꺼짐, 터널 등) — ping · 졸음 전송이 실패하면 true, 다시 성공하면 false
  //   끊기면 [다시 시도] 창 + 음성 한 번 (반복 안 함). 따로 자주 확인하지 않음 — 평소 30초 ping 이 성공하면 창이 저절로 닫힘
  bool _offline = false;
  final ValueNotifier<bool> _retryingNote = ValueNotifier<bool>(false); // [다시 시도]를 누르고 답을 기다리는 중
  BuildContext? _offlineDialogCtx; // 떠 있는 연결 끊김 창 (없으면 null)

  // 위치 (경고 기록용만 — 속도 · 정차 판단에는 안 씀). ping 때마다 미리 받아 두고, 졸음 전송 때 바로 붙인다
  double? _lat;
  double? _lng;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); // 앱이 뒤로 가거나 화면이 잠기는 것을 알기 위해 (11/12)
    _loadName();

    // 눈 감시 도구를 만들고, 알림이 오면 받을 함수를 연결한다
    _eye = EyeMonitor(
      onSuspect: _onSuspect,
      onCheckCamera: _onCheckCamera,
      onFrameResult: _onFrameResult,
      onHalfCheck: _onHalfCheck, // 반쯤 감은 눈 확인 (김세호, 11/10 — 기본 꺼짐: AppConfig.halfCheckOn, 꺼져 있으면 안 불림)
    );

    // ⭐ 측정 화면이 돌려준 기준값을 눈 감시 도구에 넣는다 (없으면 기본값 그대로)
    final t = widget.threshold;
    if (t != null) _eye.threshold = t;

    WakelockPlus.enable(); // 운행 중에는 화면이 꺼지지 않게 (꺼지면 카메라 · 눈 판정도 멈춤)
    _startCamera(); // 카메라 켜기
    _pauseDetect.addListener(_onPauseChanged);

    // 2초마다 카메라가 살아 있는지 확인한다
    _watchdog = Timer.periodic(const Duration(seconds: 2), (_) {
      _checkCamera();
      _checkFace();
    });

    // 30초마다 ping
    _pingTimer = Timer.periodic(const Duration(seconds: AppConfig.pingSec), (_) => _ping());

    _initLocation(); // 위치 권한 묻고 첫 위치 받기
    // 첫 프레임이 그려진 뒤에 — initState 안에서 경고 화면을 바로 push 하면 'setState() called during build' 가 남
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _begin(); // 서버가 기억하는 단계 · 휴식을 바로 이어받고 첫 ping (30초 기다리지 않음)
    });
  }

  // 운행 화면을 열자마자 — 서버가 기억하는 상태(단계 · 휴식 중)를 받아 화면에 이어 준다.
  //   앱을 껐다 켜도 3단계가 끊기지 않게: 30초 뒤 첫 ping 까지 "정상"으로 보이던 문제 + 경고 화면 · 휴식 화면이 사라지던 문제
  Future<void> _begin() async {
    await _loadRegs();
    if (!mounted) return;
    var state = widget.resume;
    if (state == null) {
      try {
        state = await ApiService.fetchDriveState();
      } catch (_) {
        // 못 받아도 운행은 계속 (다음 ping 에서 단계를 받음)
      }
    }
    if (!mounted) return;
    if (state != null) {
      _setStage(state.stage);
      DriveClock.minutes.value = state.driveMin; // (11/18) 맨 위 '○분 운전 중'
      // 2 · 3단계이거나 쉬던 중이면 경고 화면을 이어 연다 (3단계는 10초 반복 음성도 다시, 쉬던 중이면 남은 시간으로 휴식 화면)
      // (11/28 박은비) 2단계를 이어 열 때는 경고음 · 음성 없이 화면만 (이미 들은 경고 · 퀴즈 없음). 3단계는 안전상 그대로 다시 울림
      if (state.resting || state.stage >= 2) {
        _showWarning(_restoredResponse(state), resumeRest: state.resting, silent: state.stage == 2 && !state.resting);
      }
    }
    _ping();
  }

  // 저장해 둔 마지막 규정 읽기 / 저장 — 실패해도 경고는 그대로 (규정 창만 비어 있음)
  Future<void> _loadRegs() async {
    try {
      final saved = await _storage.read(key: _regsKey);
      if (saved == null) return;
      _lastRegs = (jsonDecode(saved) as List<dynamic>)
          .map((r) => Regulation.fromJson(r as Map<String, dynamic>))
          .toList();
    } catch (_) {}
  }

  void _saveRegs(List<Regulation> regs) {
    if (regs.isEmpty) return;
    _lastRegs = regs;
    _storage
        .write(key: _regsKey, value: jsonEncode(regs.map((r) => r.toJson()).toList()))
        .catchError((_) {});
  }

  // 서버가 기억하는 상태로 경고 화면에 넣을 응답을 만든다 (졸음을 새로 감지한 것이 아니라서 퀴즈 · 음성 보고는 없음)
  SleepResponse _restoredResponse(DriveState s) => SleepResponse(
        isSleep: true,
        stage: s.stage,
        status: s.status,
        reason: '',
        method: 'mlkit',
        summary: s.summary,
        guidance: s.guidance,
        driverVoice: '',
        sleepCount10min: 0,
        regulations: _lastRegs,
      );

  // 단계를 바꾸고 경고 화면에도 알린다
  void _setStage(int stage) {
    if (stage < 2) _stage2Announced = false; // (11/19)
    final changed = stage != _stage;
    setState(() {
      _stage = stage;
      if (stage != 2) _restLine = null;
      if (stage < 2) _quizDone = true;
    });
    // (11/23 시나리오) 2단계 — 가까운 졸음쉼터 한 줄을 찾아 화면에 (자동으로 읽지는 않음)
    if (stage == 2 && _restLine == null) {
      (_restVoice ??= nearRestVoice(_lat, _lng)).then((v) {
        if (mounted && v != null && _stage == 2) setState(() => _restLine = v);
      });
    }
    _liveStage.value = stage;
    if (changed && stage >= 1) _flash();
    _watchRelease();
  }

  // (11/26 박은비) 관리자 [조치완료] 를 바로 알아채기 — 전에는 다음 ping(최대 30초)까지 3단계로 남음
  //   ping 은 연속 운전 시간 · 휴게 알림까지 다루므로 그대로 두고, 3단계 동안만 GET /drive/state (읽기만) 를 2초마다
  void _watchRelease() {
    if (_stage < 3) {
      _releaseTimer?.cancel();
      _releaseTimer = null;
      return;
    }
    _releaseTimer ??= Timer.periodic(const Duration(seconds: 2), (_) => _checkRelease());
  }

  Future<void> _checkRelease() async {
    if (!mounted || _releaseBusy || _sending) return; // 졸음 의심을 보내는 중이면 그 답이 우선 (ping 과 같음)
    _releaseBusy = true;
    try {
      final state = await ApiService.fetchDriveState();
      if (!mounted || _sending || _stage < 3) return;
      if (state.stage < 3) _setStage(state.stage); // 내려간 것만 반영 (올리는 것은 /detect · 퀴즈 · ping 이 함)
    } catch (_) {
      // 실패하면 다음 2초 · ping 에 맡김 (연결 끊김 안내는 ping 이 함)
    } finally {
      _releaseBusy = false;
    }
  }

  // (11/15) 단계가 바뀌면 카메라 테두리를 3초 깜빡인다 (0.4초마다 켜고 끔)
  void _flash() {
    _flashTimer?.cancel();
    var ticks = 0;
    _flashTimer = Timer.periodic(const Duration(milliseconds: 400), (t) {
      if (!mounted) return t.cancel();
      ticks++;
      setState(() => _flashOn = ticks.isEven);
      if (ticks >= 8) {
        t.cancel();
        setState(() => _flashOn = true);
      }
    });
  }

  // (11/15) 1단계 음성에 부를 이름 — 못 받으면 '기사님'
  Future<void> _loadName() async {
    try {
      final me = await AuthService.me();
      final name = (me?['name'] as String? ?? '').trim();
      if (mounted) setState(() => _driverName = name);
    } catch (_) {}
  }

  String get _callName { // (11/17 박은비) 음성은 '이름 + 님' (이름이 없으면 '기사님')
    final n = AuthService.driverName(_driverName);
    return n.isEmpty ? '기사님' : '$n님';
  }

  // (11/15 박은비) 1단계 음성 — 이름 부르기 + 다음에 일어날 일
  String get _stage1Voice => '$_callName, 졸음이 감지됐어요. 정신 차려 주세요'; // (11/16) 말풍선과 같은 말 + 이름

  // 출발할 때 위치 권한을 한 번 묻는다 (졸음 전송 때 묻으면 경고가 늦어지므로)
  Future<void> _initLocation() async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) await Geolocator.requestPermission();
    } catch (_) {}
    await _updateLocation();
  }

  // 지금 위치를 받아 둔다. 권한이 없거나 못 잡으면 예전 값 그대로 (위치 없이도 졸음 전송은 됨)
  Future<void> _updateLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;
      // ① 마지막으로 알던 위치를 먼저 바로 넣어 둔다 (새 위치를 잡는 데 몇 초 걸려서, 그 사이에 졸아도 위치가 붙게)
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        _lat = last.latitude;
        _lng = last.longitude;
      }
      // ② 새 위치로 바꾼다 (터널 · 실내 등에서 10초 안에 못 잡으면 ①의 값 그대로)
      final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)));
      _lat = p.latitude;
      _lng = p.longitude;
    } catch (_) {}
  }

  // ping: 최근 30초 감은 비율을 보내고, 서버가 알려 준 단계로 화면 색을 맞춘다
  //   (1단계 자동 해제 · 관리자 조치완료도 여기서 반영됨)
  Future<void> _ping() async {
    _updateLocation(); // 위치도 30초마다 새로 받아 둠 (기다리지 않음)
    try {
      final status = await ApiService.sendPing(_eye.currentPerclos);
      DriveClock.minutes.value = status.driveMin; // (11/18) 맨 위 '○분 운전 중' 을 30초마다 새로
      if (!mounted) return;
      _markOnline();
      if (status.restDue) _restMessage = status.restMessage; // 연속 운전 2시간 → 휴게 배너
      // 졸음 의심을 보내고 답을 기다리는 중이면 단계는 그 답으로 바꾼다 — ping 이 먼저 올린 단계로 떠 있던 경고 화면이
      //   잠깐 새 단계 모양으로 바뀌었다가 새 경고로 다시 바뀌던 것 (11/16 박은비)
      if (!_sending) _setStage(status.stage);
      // 휴게 알림은 서버가 한 번만 true 로 보내 줌 → 한 번만 읽기
      // (경고 음성 · 퀴즈 · 휴식 중이면 배너만 띄우고 소리는 내지 않음)
      if (status.restDue) {
        final near = nearRestArea(_lat, _lng);
        _restVoice = near.then((r) => r?.voice); // 가까운 졸음쉼터 문장 (휴게 띠 [가까운 졸음쉼터 안내] 도 이걸 씀)
        _announceRestDue(status.restMessage, near);
      }
      // 경고 화면 없이 2 · 3단계 (앱을 껐다 켬) → 경고 화면을 다시 띄운다. 그래야 2단계는 쉴 수 있고 3단계는 반복 음성이 나옴
      if (status.stage >= 2 && _warningRoute == null && !_sending && !_pauseDetect.value && !_quizOpen) {
        _showWarning(SleepResponse(
          isSleep: true,
          stage: status.stage,
          status: status.status,
          reason: '',
          method: '',
          summary: '',
          guidance: '',
          driverVoice: '',
          sleepCount10min: 0,
          regulations: _lastRegs,
        ));
      }
    } on UnauthorizedException {
      // 로그인 만료 → ApiService 가 로그인 화면으로 보낸다 (연결 끊김이 아님)
    } catch (_) {
      _markOffline(speak: true); // [다시 시도] 창 + 음성 한 번
    }
  }

  // 연결이 끊겼을 때 — 끊긴 순간 한 번만 창을 띄우고 말한다 (경고 음성 · 퀴즈 · 휴식 중이면 창 · 음성 없이 넘어감)
  void _markOffline({required bool speak}) {
    if (!mounted || _offline) return;
    _offline = true;
    if (_pauseDetect.value || _quizOpen) return;
    if (speak) VoiceService.speak('인터넷 연결이 끊겼어요. 와이파이나 데이터를 확인해 주세요');
    _showOfflineDialog();
  }

  // [다시 시도] 창 — "정차하셨나요?" 창과 같은 모양. [닫기]로 닫으면 다시 띄우지 않는다 (연결되면 저절로도 닫힘)
  Future<void> _showOfflineDialog() async {
    if (_offlineDialogCtx != null) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        _offlineDialogCtx = ctx;
        return AlertDialog(
          title: const Text('인터넷 연결이 끊겼어요'),
          content: const Text('와이파이나 데이터를 확인해 주세요', style: TextStyle(fontSize: 15, height: 1.4)),
          actions: [
            TextButton(onPressed: () => SystemNavigator.pop(), child: const Text('닫기')), // (11/23 사용자 요청) 닫기 = 앱 닫기
            ValueListenableBuilder<bool>(
              valueListenable: _retryingNote,
              builder: (_, busy, _) => TextButton(
                onPressed: busy ? null : _retryNow,
                child: Text(busy ? '확인 중…' : '다시 시도'),
              ),
            ),
          ],
        );
      },
    );
    _offlineDialogCtx = null;
  }

  // 연결 끊김 창이 떠 있으면 닫는다 — 위에 경고 화면이 떠 있어도 이 창만 빼낸다
  void _closeOfflineDialog() {
    final ctx = _offlineDialogCtx;
    _offlineDialogCtx = null;
    if (ctx == null || !ctx.mounted) return;
    final route = ModalRoute.of(ctx);
    if (route == null) return;
    if (route.isCurrent) {
      Navigator.of(ctx).pop();
    } else {
      Navigator.of(ctx).removeRoute(route);
    }
  }

  // 다시 연결됐을 때 — 창을 닫는다
  void _markOnline() {
    if (!_offline) return;
    _offline = false;
    _closeOfflineDialog();
  }

  // 창의 [다시 시도] — 기다리지 않고 바로 ping (연결되면 _markOnline 이 창을 닫음)
  Future<void> _retryNow() async {
    if (_retryingNote.value) return;
    _retryingNote.value = true;
    await _ping();
    if (mounted) _retryingNote.value = false;
  }

  // 측정 화면(권덕윤)이 카메라를 늦게 정리하면, 막 켠 운행 화면 카메라까지 같이 꺼질 때가 있다.
  // 이때는 오류 없이 사진만 안 들어오므로, 3초 넘게 사진이 없으면 카메라를 다시 켠다.
  Future<void> _checkCamera() async {
    if (!mounted || _restarting || _controller == null) return;
    if (DateTime.now().difference(_lastFrameAt).inSeconds < 3) return;
    _restarting = true;
    final old = _controller;
    _cameraNote.value = null; // 경고 화면도 끄기 전 카메라를 놓게
    setState(() => _controller = null);
    try {
      await old?.dispose();
    } catch (_) {}
    await _startCamera();
    _restarting = false;
  }

  // 앞 카메라를 켠다.
  // 측정 화면(권덕윤)이 막 닫힌 직후에는 카메라가 아직 정리되는 중이라 첫 시도가 실패할 수 있다.
  // 그래서 잠깐 기다렸다가 켜고, 안 켜지면 1초 쉬고 최대 3번까지 다시 시도한다.
  Future<void> _startCamera() async {
    await Future.delayed(const Duration(milliseconds: 500)); // 이전 화면이 카메라를 놓을 시간
    for (var attempt = 1; attempt <= 3; attempt++) {
      if (!mounted) return;
      try {
        await _openCamera();
        return; // 켜졌으면 끝
      } catch (e) {
        if (attempt == 3) {
          if (mounted) setState(() => _notice = '카메라를 켤 수 없어요\n앱을 다시 켜 주세요');
          return;
        }
        await Future.delayed(const Duration(seconds: 1));
      }
    }
  }

  // 카메라를 한 번 켜 본다 (실패하면 오류를 위로 던진다)
  Future<void> _openCamera() async {
    final cameras = await availableCameras();
    final front = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );
    final controller = CameraController(
      front,
      ResolutionPreset.medium, // 11/09 팀장: max → medium 으로 되돌림 (max 는 1440x1080 · 약 7프레임/초로 무거움)
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.nv21, // ⭐ 꼭 (김세호 님 camera_image_utils 약속)
    );
    try {
      await controller.initialize();
    } catch (e) {
      await controller.dispose(); // 실패한 카메라는 정리하고 오류를 위로 던진다
      rethrow;
    }
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() => _controller = controller);
    _cameraNote.value = controller; // 경고 화면에도 새 카메라를 알려 줌
    _lastFrameAt = DateTime.now(); // 지킴이 시계를 새로 시작
    try {
      // 프레임이 올 때마다 김세호 님 눈 감시 도구에 넘긴다 (바쁘면 김세호 님 코드가 알아서 버림)
      await controller.startImageStream((image) {
        _lastFrameAt = DateTime.now(); // 사진이 들어왔다고 지킴이에게 알림
        final snap = _snap;
        if (snap != null) {
          _snap = null;
          snap.complete(CameraImageUtils.toJpg(image, rotation: front.sensorOrientation));
        }
        _eye.processFrame(image, front);
      });
    } catch (e) {
      _cameraNote.value = null; // 화면들이 카메라를 놓은 뒤에 끈다
      if (mounted) setState(() => _controller = null);
      await controller.dispose();
      rethrow;
    }
  }

  @override
  void dispose() {
    DriveClock.minutes.value = null; // 운행이 끝나면 운전 시간 알약을 숨김
    WidgetsBinding.instance.removeObserver(this);
    VoiceService.stop(); // 말하기 멈춤
    // (11/24 사용자 요청) 앱이 켜져 있는 동안은 늘 화면 켜 두기 — 운행이 끝나도 끄지 않음
    WakelockPlus.enable();
    _pingTimer?.cancel(); // ping 끄기
    _releaseTimer?.cancel();
    _stillAsleep?.cancel();
    _flashTimer?.cancel();
    _retryingNote.dispose();
    _watchdog?.cancel(); // 카메라 지킴이 끄기
    _liveStage.dispose();
    _pauseDetect.removeListener(_onPauseChanged);
    _pauseDetect.dispose();
    _cameraNote.dispose();
    _cancelClear?.cancel();
    _faceLostNote.dispose();
    _cancelNote.dispose();
    _checkingNote.dispose();
    _faceBoxNote.dispose();
    _controller?.dispose(); // 카메라 끄기
    _eye.close(); // 눈 감시 도구 끄기
    super.dispose();
  }

  // (11/26 박은비) 다음 카메라 프레임 1장 → JPG (2번째 퀴즈가 끝난 순간의 사진). 카메라가 꺼져 2초 안에 못 받으면 null
  Completer<Uint8List?>? _snap;
  Future<Uint8List?> _takePhoto() {
    final snap = _snap ??= Completer<Uint8List?>();
    return snap.future.timeout(const Duration(seconds: 2), onTimeout: () {
      if (identical(_snap, snap)) _snap = null;
      return null;
    });
  }

  // 졸음 의심 (눈을 오래 감음 / 최근 30초 중 많이 감음) → 서버에 보내서 확인받기
  Future<void> _onSuspect(String reason, double closedSec, double perclos,
      double eyeOpenProb, Uint8List? frame) async {
    if (!mounted || _pauseDetect.value) return;
    // (11/25 박은비) 앱 밖 감지('운행 중' 알림 서비스)는 뺌 — 쉼터 화면을 보는 동안만 경고음
    if (shelterOpen.value) {
      _backgroundAlarm(); // (11/24 사용자 요청) 가까운 쉼터 · 카카오맵 길찾기 — 단계에 맞는 경고음만 (서버 · 단계 올림 없음)
      return;
    }
    if (_sending) return;
    _sending = true;
    _checkingNote.value = true; // 답이 올 때까지 "졸음인지 확인하고 있어요…" (11/12)
    // 보내기 전 단계 — 서버 답을 기다리는 몇 초 사이에 ping 이 새 단계를 먼저 받아 와 _stage 가 바뀌면,
    //   "단계 그대로"로 잘못 보고 알람 · 경고를 건너뛸 수 있어서 보내기 전 값과 비교한다 (11/09 박은비)
    final stageBefore = _stage;
    // 감는 동안의 사진 (김세호 eye_monitor, 11/09) — 눈 감김 · 고개 숙임 · PERCLOS 1장 · 재전송 0장.
    //   (11/23 박은비) 눈 감김도 3장 → 1장으로 통일 (AppConfig.microsleepPhotos = 1). 여러 장 코드는 꺼 둔 채 남김
    //   다음 의심 때 덮어써지므로 바로 복사해 둔다. frame(대표 1장)은 이 목록의 마지막 장과 같음
    final frames = List<Uint8List>.of(_eye.lastSuspectJpgs);
    // 서버 답을 못 받아도 기사를 깨운다 — 연결 실패는 바로, 답이 늦으면 10초 뒤 (응답은 계속 기다림).
    //   서버가 졸음을 확인한 것이 아니라 단계는 올리지 않고, 의심 1건에 한 번만 울린다 (11/04 박은비)
    var alarmed = false;
    void ringOnce() {
      if (alarmed || !mounted || _pauseDetect.value) return;
      alarmed = true;
      VoiceService.alarm();
    }
    final slowAlarm = Timer(const Duration(seconds: _serverWaitSec), ringOnce);
    try {
      // frame 이 null 이어도 꼭 보낸다 (고개를 떨군 채 졸면 사진이 없음 → 서버가 앱 판단대로 처리)
      final res = await ApiService.sendDetect(
        frame,
        reason: reason,
        closedSec: closedSec,
        perclos: perclos,
        eyeOpenProb: eyeOpenProb,
        lat: _lat, // 미리 받아 둔 위치 (없으면 빈칸으로 보냄)
        lng: _lng,
        frames: frames,
      );
      slowAlarm.cancel();
      if (!mounted) return;
      _checkingNote.value = false;
      _markOnline();
      // (11/12 박은비) 예비 경고 — 운행 중 첫 졸음. 단계 · 경고 화면 · 퀴즈 없이 알람 + 음성 + 노란 띠 10초
      //   계속 감고 있으면 눈 감시 도구가 한 번 더 보내고 → 그때는 주의(1단계)
      if (res.preWarning) {
        _eye.serverCancelled(faceFound: res.faceFound);
        _sending = false;
        await _lightWarn(res.driverVoice);
        return;
      }
      // 서버가 취소하면 눈 감시 도구에 알린다 (고개 숙인 채 계속 자면 사진 없이 한 번 더 보내게, 김세호)
      if (!res.isSleep) {
        // 얼굴이 보였는데 취소 = 눈 뜬 채 숙임 → 재전송은 숙임 시작부터 10초 + 안내 음성 한 번 (11/11 팀장, 단계 변화 없음)
        _eye.serverCancelled(faceFound: res.faceFound);
        if (_eye.lastCancelHeadFace && !_pauseDetect.value && !_quizOpen) VoiceService.speak(StageTexts.headDownGuide);
      }
      _saveRegs(res.regulations);
      _cancelClear?.cancel();
      _cancelledAt = res.isSleep ? null : DateTime.now();
      _cancelNote.value = !res.isSleep; // "서버 확인: 취소" — 얼굴이 다시 잡히면 지운다 (_onFrameResult)
      // 경고 화면이 떠 있고 단계가 그대로면 알람 · 음성을 다시 내지 않는다 (단계가 올라갈 때만, 기획안 6-6)
      final sameStage = _warningRoute != null && res.stage == stageBefore;
      _setStage(res.stage);
      // 경고 화면이 떠 있는 동안에도 다음 졸음을 받을 수 있게 여기서 '보내는 중'을 푼다
      _sending = false;
      // (11/15 박은비) 1단계 = '정신 차리세요' — 경고 화면 없이 알림음 + 짧은 음성 + 노란 띠 (예비 경고와 같은 전달)
      if (res.isSleep && res.stage == 1 && _warningRoute == null) {
        // (11/16 김세호) 계속 자면 약 6초 뒤 한 번 더 → 2단계 · 눈을 뜨면 그때부터 10초 봐줌
        _eye.afterLightWarning(faceFound: res.faceFound);
        await _lightWarn(_stage1Voice);
        return;
      }
      // 2단계 이상이면 경고 화면을 띄운다. 같은 단계면 낼 퀴즈가 있을 때만 (퀴즈는 2단계에 들어갈 때마다 · 11/18 2분 간격 뺌)
      if (res.isSleep && res.stage >= 2 && (!sameStage || res.voiceQuiz != null)) {
        _showWarning(res, silent: sameStage);
      }
      // (11/16 박은비) 2단계 경고를 받고도 계속 감고 있으면 → 2단계 경고부터 10초 뒤 사진 없이 한 번 더 → 서버 '2단계에서 또 졸면 3단계'
      //   경고 음성 · 퀴즈를 기다리지 않는다 (판정 쉬기 중이어도 보냄). 눈을 뜨면 취소
      if (res.isSleep && res.stage == 2) _watchStillAsleep();
    } on UnauthorizedException {
      // 로그인 만료 → ApiService 가 로그인 화면으로 보낸다. 졸음과 상관없으니 알람은 울리지 않음
    } catch (e) {
      ringOnce(); // 서버 답이 없어도 알람으로 깨운다 (화면에 서버 오류 글은 띄우지 않음)
      _markOffline(speak: false); // 알람이 이미 울려서 음성은 생략, [다시 시도] 창만
    } finally {
      slowAlarm.cancel();
      _sending = false;
      if (mounted) _checkingNote.value = false;
    }
  }

  // (11/16 박은비) 2단계 뒤 계속 자는지 — 2단계 경고가 나간 뒤에도 같은 감김이 _stage2ResendSec(10초) 이어지면 다시 보낸다
  //   (1단계 → 2단계는 감기 시작부터 6초, 2단계 → 3단계는 2단계 경고부터 10초 → 계속 감으면 3단계까지 약 16초)
  static const int _stage2ResendSec = 10;
  void _watchStillAsleep() {
    _stillAsleep?.cancel();
    final since = _eye.closedSince;
    if (since == null) return; // 이미 눈을 뜸 → 경고 화면 흐름대로
    _stillAsleep = Timer(const Duration(seconds: _stage2ResendSec), () async {
      if (!mounted || _sending || _stage != 2 || _eye.closedSince != since) return; // 눈을 떴거나 이미 다른 단계
      _sending = true;
      try {
        final closed = DateTime.now().difference(since).inMilliseconds / 1000.0;
        final res = await ApiService.sendDetect(null,
            reason: 'microsleep', closedSec: closed, perclos: _eye.currentPerclos, lat: _lat, lng: _lng);
        if (!mounted) return;
        _markOnline();
        _setStage(res.stage);
        if (res.isSleep && res.stage >= 3) _showWarning(res); // 2단계 경고 화면을 3단계로 바로 바꿈 (퀴즈 전)
      } catch (_) {
        // 실패하면 다음 의심 · ping 에 맡긴다 (이미 2단계 경고 중)
      } finally {
        _sending = false;
      }
    });
  }

  // 반쯤 감은 눈 확인 사진 (김세호 eye_monitor, 11/10) — 눈을 뜬 상태에서 10초마다 1장, 기본 꺼짐 (AppConfig.halfCheckOn)
  //   서버가 피로 확정(isSleep)일 때만 지금 졸음 확정과 똑같이 경고를 띄운다.
  //   확정이 아니면 아무것도 안 한다 — '서버 확인: 취소' 글자 X, _eye.serverCancelled() X, 실패해도 알람 X (김세호 요청)
  Future<void> _onHalfCheck(Uint8List jpg) async {
    if (!mounted || _pauseDetect.value || _sending) return; // 11/10 팀장: 경고 화면이 떠 있어도 음성 · 퀴즈가 끝났으면 계속 (반쯤으로 1단계가 된 뒤 2 · 3단계로 오를 수 있게). 다른 의심 전송 중이면 건너뜀 // 경고 · 퀴즈 · 휴식 화면이 떠 있으면 보내지 않음
    final stageBefore = _stage; // _onSuspect 와 같은 이유 (서버 답을 기다리는 사이 ping 이 단계를 바꿀 수 있음)
    try {
      final res = await ApiService.sendDetect(jpg, reason: 'half', lat: _lat, lng: _lng);
      if (!mounted) return;
      _markOnline();
      if (!res.isSleep) return; // 확정 아님 → 아무것도 안 함
      _saveRegs(res.regulations);
      final sameStage = _warningRoute != null && res.stage == stageBefore;
      _setStage(res.stage);
      if (res.stage == 1 && _warningRoute == null) {
        _eye.afterLightWarning(faceFound: res.faceFound); // (11/16 김세호) 눈 뜬 상태 → 10초 봐주기만
        await _lightWarn(_stage1Voice); // (11/15) 1단계는 경고 화면 없이
      } else if (res.stage >= 2 && (!sameStage || res.voiceQuiz != null)) {
        _showWarning(res, silent: sameStage);
      }
    } catch (_) {
      // 반쯤 확인은 실패해도 조용히 넘어간다 (다음 10초에 다시 보냄)
    }
  }

  // (11/15 박은비) 1단계 '정신 차리세요': 경고 화면 없이 알림음 + 짧은 음성 한 문장 (카메라 테두리 노랑 깜빡임은 _setStage)
  Future<void> _lightWarn(String voice) async {
    await VoiceService.alarm();
    if (mounted && !_pauseDetect.value && voice.isNotEmpty) VoiceService.speak(voice);
  }

  // 경고 화면 띄우기 — 이미 떠 있으면 새 경고로 바로 바꾼다 (새 알람 · 음성 · 퀴즈)
  //   퀴즈 · 휴식 화면이 위에 떠 있으면 그대로 둔다 (대답하는 중 · 쉬는 중을 끊지 않게)
  Future<void> _showWarning(SleepResponse res, {bool silent = false, bool resumeRest = false}) async {
    // (11/24 사용자 요청) 쉼터 화면을 보는 중이면 화면은 그대로 · 단계는 바꾸고 그 단계 안내 음성만
    if (shelterOpen.value && !resumeRest) {
      _setStage(res.stage);
      if (!silent) _backgroundAlarm(); // (11/24 사용자 요청) 쉼터 화면에서는 경고음만 (음성 없음)
      return;
    }
    if (_quizOpen && res.stage < 3) return; // (11/23 사용자 요청) 퀴즈 동안은 2단계 경고를 다시 띄우지 않음 (판정은 계속, 11/26)
    // (11/19 사용자 요청) 2단계는 경고 화면을 띄우지 않음 — 운행 화면 카드 + 알람 + 한 문장 + 아래 버튼
    if (res.stage < 3 && !resumeRest) {
      _setStage(res.stage);
      if (res.stage == 2 && res.voiceQuiz != null && !_quizOpen) setState(() => _quizDone = false); // (11/24 시나리오) 알람 · 음성 동안에도 버튼 꺼짐
      final voice = res.driverVoice.isNotEmpty ? res.driverVoice : StageTexts.headline(2);
      // (사용자 요청) 퀴즈가 나올 때는 운행 화면에서 알람 · 음성을 기다리지 않고 퀴즈를 바로 띄움 — 알람 · 음성은 퀴즈 화면이 먼저 들려줌
      final quizNow = res.voiceQuiz != null && !_quizOpen && _warningRoute == null;
      Future<void> Function()? intro;
      if (!silent && (!_stage2Announced || res.voiceQuiz != null)) {
        _stage2Announced = true;
        if (quizNow) {
          intro = () async {
            await VoiceService.alarm();
            await VoiceService.speak(voice);
          };
        } else {
          await VoiceService.alarm();
          if (!mounted) return;
          await VoiceService.speak(voice);
          if (!mounted) return;
        }
      }
      // (11/19 사용자 요청) 2단계 음성 퀴즈는 다시 넣음 — 경고 화면 없이 운행 화면 위로 바로 (팀장 11/18: 2단계 퀴즈 필수)
      final quiz = res.voiceQuiz;
      // (11/26) 위 알람 · 음성 사이에 3단계가 됐으면 퀴즈를 내지 않음 (3단계 화면 위로 퀴즈가 뜨지 않게)
      if (quiz != null && !_quizOpen && _warningRoute == null) {
        _quizOpen = true;
        setState(() => _quizDone = false);
        // (11/26 박은비) 퀴즈 동안에도 졸음 판정을 계속한다 — 졸면 서버가 3단계로 올리고, 아래에서 퀴즈를 닫고 3단계 화면 (그때 newStage 는 null)
        // (사용자 요청) 퀴즈 화면은 살짝 커지며 튀어나오지 않고 부드럽게 겹쳐 나타나게 (0.25초 페이드)
        final quizRoute = PageRouteBuilder<int>(
          transitionDuration: const Duration(milliseconds: 250),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          pageBuilder: (_, __, ___) => QuizScreen(quiz: quiz, stage: 2, takePhoto: _takePhoto, intro: intro),
          transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut), child: child),
        );
        _quizRoute = quizRoute;
        final newStage = await Navigator.of(context).push<int>(quizRoute);
        _quizRoute = null;
        _quizOpen = false;
        if (!mounted) return;
        setState(() => _quizDone = true); // 퀴즈가 끝남 → 2단계 버튼 켜짐
        if (newStage != null && newStage >= 3) {
          // 2번 실패로 3단계 → 3단계 경고 화면
          _setStage(newStage); // (11/26) 운행 화면 단계도 3으로 (안 하면 다음 ping 까지 2단계로 남음)
          _showWarning(SleepResponse(
            isSleep: true,
            stage: newStage,
            status: '긴급',
            reason: '',
            method: '',
            summary: '',
            guidance: '',
            driverVoice: '',
            sleepCount10min: 0,
            regulations: _lastRegs,
          ));
        } else if (newStage != null) {
          _setStage(newStage);
        }
      }
      return;
    }
    final old = _warningRoute;
    if (old != null && !old.isCurrent) {
      // 퀴즈 · 휴식 화면이 위에 떠 있으면 그대로 둔다 — 단 3단계는 퀴즈 위라도 바로 (11/16: 2단계 뒤 계속 자면 퀴즈 없이 3단계)
      if (res.stage < 3) return;
      Navigator.of(context).popUntil((r) => r == old);
    }
    // (11/26 박은비) 퀴즈 중에 졸아서 3단계 → 경고 화면을 위에 띄운 뒤 아래 퀴즈를 없앤다 (두면 퀴즈 음성 · 듣기가 경고와 겹침)
    final closingQuiz = _quizRoute;
    final route = MaterialPageRoute<int>(
      builder: (_) => WarningScreen(
        response: res,
        liveStage: _liveStage,
        pauseDetect: _pauseDetect,
        camera: _cameraNote,
        faceLost: _faceLostNote,
        serverCancelled: _cancelNote,
        checking: _checkingNote,
        faceBox: _faceBoxNote,
        silent: silent,
        resumeRest: resumeRest,
        // 앞 경고 화면을 새 경고로 바꿀 때 — 앞 화면이 닫히며 부르는 VoiceService.stop() 이 새 알람을 끊지 않게 조금 늦게 말함
        startDelayMs: old != null || closingQuiz != null ? 500 : 0, // 퀴즈도 닫히며 stop() 을 부름
        lat: _lat, // 2단계 가까운 졸음쉼터 음성 안내용
        lng: _lng,
      ),
    );
    _warningRoute = route;
    // (11/16 박은비) 앞 경고 화면이 있으면 닫지 않고 새 경고로 바로 바꾼다 — 닫고 0.3초 뒤 띄우던 사이에 운행 화면이 번쩍 보였음
    final int? restedStage;
    if (old != null) {
      Navigator.of(context).replace(oldRoute: old, newRoute: route);
      restedStage = await route.popped;
    } else {
      final popped = Navigator.of(context).push(route);
      if (closingQuiz != null && closingQuiz.isActive) Navigator.of(context).removeRoute(closingQuiz);
      restedStage = await popped;
    }
    if (!mounted) return;
    if (restedStage == -1) {
      _warningRoute = null;
      return _endDrive(); // (11/23) 경고 화면 → 휴식 화면에서 [운행 종료]
    }
    if (_warningRoute == route) {
      _warningRoute = null; // 이 경고 화면이 닫혔으면 다시 띄울 수 있게
      _eye.reset(); // 경고 화면 동안 쌓인 눈 감김으로 돌아오자마자 의심이 나지 않게 (11/03 박은비)
      if (restedStage != null) _setStage(restedStage); // 휴식 뒤 단계로 화면 색을 바로 맞춤 (다음 ping 을 기다리지 않게)
    }
  }

  // 2시간 연속 운전 — 배너 · 음성 같은 문장 한 번 (11/24 박은비)
  //   "○○님, 2시간 연속 운전했어요. 15분 이상 쉬어 가세요. 태인 졸음쉼터 약 14킬로미터에 있습니다."
  //   앞 두 문장은 서버 rest_message, 쉼터 문장은 앱이 붙임 (최대 5초 찾고, 못 찾으면 서버 문장만)
  Future<void> _announceRestDue(String message, Future<NearRestArea?> near) async {
    final line = restDueLine(await near);
    if (!mounted || _restMessage.isEmpty) return; // 그 사이 기사가 배너를 닫음
    final full = line == null ? message : '$message $line';
    setState(() => _restMessage = full);
    // 경고 음성 · 퀴즈 · 휴식 중이면 배너만 띄우고 소리는 내지 않음
    if (!_pauseDetect.value && !_quizOpen) await VoiceService.speak(full);
  }

  // 휴게 배너의 [정차했어요] → 휴식 15분 → [운행 재개] (2시간 연속 운전 휴식 인정, 기획안 3-2)
  Future<void> _goRest() async {
    if (!await confirmRest(context) || !mounted) return;
    await VoiceService.stop();
    if (!mounted) return;
    _pauseDetect.value = true;
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => const RestScreen()),
    );
    if (!mounted) return;
    _pauseDetect.value = false;
    if (result == null) return; // 휴식 시작 실패 → 배너를 그대로 둠
    if (result['end'] == true) return _endDrive(); // (11/23) 휴식 화면에서 [운행 종료]
    setState(() => _restMessage = '');
    final s = result['stage'];
    final stage = s is num ? s.toInt() : int.tryParse('$s');
    if (stage != null) _setStage(stage);
  }

  // 판정을 쉬다가(경고 음성 · 퀴즈 · 휴식) 다시 켤 때 — 그동안 쌓인 눈 감김(쉬면서 감은 눈 등)은 세지 않음
  //   안 비우면 [운행 재개] 하자마자 PERCLOS 의심 → 1단계가 바로 2단계 (11/03 박은비)
  void _onPauseChanged() {
    if (!_pauseDetect.value) _eye.reset();
  }

  // 얼굴이 3초 이상 안 보임 (김세호 님 도구가 알려 줌) → 글 + 🔊
  void _onCheckCamera() => _warnCamera();

  // 2초마다: 얼굴이 3초 넘게 안 잡히면 안내한다.
  //   김세호 님 도구는 얼굴이 사라질 때 한 번만 알려 주는데, 그게 경고 음성 · 퀴즈 · 휴식 중(판정 쉬는 중)이면
  //   무시되고 다시 안 와서, 돌아와도 얼굴이 안 보이는데 조용한 문제가 있었다 → 운행 화면이 직접 확인
  void _checkFace() {
    if (_controller == null) return;
    if (DateTime.now().difference(_lastFaceAt).inMilliseconds >= AppConfig.unknownSec * 1000) _warnCamera();
  }

  // "카메라를 확인하세요" — 얼굴이 다시 잡힐 때까지 배너를 띄워 두고, 음성은 10초마다
  void _warnCamera() {
    // 경고 음성 · 퀴즈 · 휴식 중에는 안내하지 않는다 (쉬는 기사에게 "카메라를 확인하세요"가 나오지 않게)
    if (!mounted || _pauseDetect.value || _quizOpen) return;
    final now = DateTime.now();
    final spokeAt = _cameraSpokeAt;
    if (spokeAt != null && now.difference(spokeAt).inSeconds < _cameraRepeatSec) return;
    _cameraSpokeAt = now;
    _faceLostNote.value = true;
    VoiceService.speak('카메라를 확인하세요');
  }

  // ML Kit 얼굴 위치 → 세워서 거울처럼 본 화면 기준 0~1 비율. 얼굴을 놓치면 마지막 위치 그대로, 조금 움직인 건 무시 (화면이 안 떨리게)
  void _updateFaceBox() {
    final box = _eye.lastFaceBox;
    final size = _eye.lastImageSize;
    if (box == null || size == null) return;
    final w = size.shortestSide, h = size.longestSide; // 전면 카메라 사진은 누워 있어서 세우면 짧은 쪽이 가로
    final next = Rect.fromLTRB(1 - box.right / w, box.top / h, 1 - box.left / w, box.bottom / h);
    final old = _faceBoxNote.value;
    if (old != null &&
        (next.center - old.center).distance < 0.03 &&
        (next.height - old.height).abs() < 0.04) {
      return;
    }
    _faceBoxNote.value = next;
  }

  // 프레임마다 오는 눈 뜸 확률 · PERCLOS (0단계 화면 표시용)
  void _onFrameResult(double? eyeOpenProb, double perclos, double? ear) {
    if (!mounted) return;
    _updateFaceBox();
    if (eyeOpenProb != null) {
      final now = DateTime.now();
      final wasLost = _faceLostNote.value;
      _lastFaceAt = now;
      // 얼굴이 다시 잡히면 배너를 내리고, 다음에 또 안내할 수 있게 비운다
      //   취소 글자는 배너가 내려간 1초 뒤에 지운다. 얼굴이 계속 보이는 중에 취소됐으면 5초 보여 준 뒤 지운다
      _faceLostNote.value = false;
      _cameraSpokeAt = null;
      final cancelledAt = _cancelledAt;
      if (cancelledAt != null && wasLost) {
        _cancelledAt = null;
        _cancelClear?.cancel();
        _cancelClear = Timer(const Duration(seconds: 1), () {
          if (mounted) _cancelNote.value = false;
        });
      } else if (cancelledAt != null && now.difference(cancelledAt).inSeconds >= _cancelKeepSec) {
        _cancelledAt = null;
        _cancelNote.value = false;
      }
    }
  }

  // 운행 중 앱이 뒤로 가거나(다른 앱 · 홈 버튼) 화면이 잠기면 카메라가 멈춰 졸음을 못 본다 → 한 번 말해 준다 (11/12 박은비)
  //   안드로이드는 화면 밖 앱의 카메라를 막아서 계속 지켜볼 수는 없음 (발표 한계). 돌아오면 카메라 지킴이가 다시 켬
  bool _pausedSpoken = false;
  DateTime _bgAlarmAt = DateTime(2000);
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      // (11/25 박은비) 쉼터 화면에서 카카오맵 등으로 넘어갈 때는 말하지 않음 (쉬러 가는 중이라 안내가 방해)
      if (!_pausedSpoken && !shelterOpen.value) {
        _pausedSpoken = true;
        VoiceService.speak('졸음 감지가 멈췄어요. 졸음 가드 앱으로 돌아와 주세요'); // (11/25 박은비) 앱 밖 감지는 뺐으므로 예전 안내로
      }
    } else if (state == AppLifecycleState.resumed) {
      _pausedSpoken = false;
    }
  }

  // (11/24 사용자 요청) 쉼터 화면을 보는 중 졸음 의심 — 서버로 보내거나 단계를 올리지 않고, 지금 단계에 맞는 경고음만
  //   (1단계 이하 1번 · 2단계 2번 · 3단계 3번 울림 · 10초에 한 번만)
  Future<void> _backgroundAlarm() async {
    final now = DateTime.now();
    if (now.difference(_bgAlarmAt).inSeconds < 10) return;
    _bgAlarmAt = now;
    final times = _stage.clamp(1, 3);
    for (var i = 0; i < times; i++) {
      await VoiceService.alarm();
    }
  }

  // [운행 종료] · 뒤로 가기 — 운전 중 잘못 눌러 감지가 꺼지지 않게 한 번 묻는다 (11/12 박은비)
  Future<void> _confirmEnd() async {
    // (11/24 사용자 요청) '정차하셨나요?' 창과 같은 아이폰 알림창 — 가운데 제목 · 설명 · 아래 [계속 운행 | 운행 종료]
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Padding(
          padding: EdgeInsets.only(bottom: 4),
          child: Text('운행을 끝낼까요?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        ),
        content: const Text('운행을 끝내면 졸음 감지가 멈춰요', style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textSecondary)),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            textStyle: const TextStyle(fontSize: 18, color: AppColors.textSecondary),
            child: const Text('계속 운행'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.navy),
            child: const Text('운행 종료'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await _endDrive();
  }

  // (11/23) 운행 끝내기 (묻는 창 뒤) — 휴식 화면 [운행 종료] 도 여기로
  Future<void> _endDrive() async {
    if (!mounted) return;
    DriveLog.end().ignore(); // (11/19) 운행 한 번의 끝 — 홈 리포트 '운행 1 · 운행 2' 를 나누는 기준
    // 서버에 운행이 끝났다고 알림 (홈 배너가 안 뜨게, 2 · 3단계는 그대로)
    // (11/16 박은비) + 서버가 오늘 운행 AI 리포트를 돌려줌 → 리포트 화면. 못 받으면(연결 끊김 · 8초) 그냥 홈으로
    Map<String, dynamic>? report;
    try {
      final r = await ApiService.endDrive().timeout(const Duration(seconds: 8));
      if (r['report'] is Map) report = Map<String, dynamic>.from(r['report']);
    } catch (_) {}
    if (!mounted) return;
    if (report == null) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => DriveReportScreen(report: report!)));
  }

  @override
  Widget build(BuildContext context) {
    // (R안에서 변경) 바탕 = 지금 단계의 맑은 색 (유리창 명암), 글자는 검정.
    //   틀은 경고 화면과 같음 (StageLayout: 머리 → 카메라 → 글 → 버튼, 카메라 크기 · 위치 고정)
    const fg = AppColors.textPrimary;

    return PopScope(
      canPop: false, // 뒤로 가기도 [운행 종료]처럼 한 번 묻는다 (11/12)
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmEnd();
      },
      // (사용자 요청) 유리창 명암 바탕 — 단계 색 그대로, 아래로 살짝 깊게
      // (사용자 요청 · 애플 느낌) 단계가 바뀔 때 바탕색이 툭 바뀌지 않고 0.4초 동안 부드럽게 물듦
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
        decoration: BoxDecoration(gradient: AppColors.stageGlass(_stage)),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          bottomNavigationBar: ServerCancelText(cancelled: _cancelNote, color: AppColors.textPrimary),
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: fg,
            elevation: 0,
            toolbarHeight: 34, // (사용자 요청) 상태 줄을 더 위로
            // (사용자 요청) '운행 중' 은 맨 위 '<' 와 같은 줄 가운데
            centerTitle: true,
            title: const Text('운행 중', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          ),
          body: SafeArea(
            top: false,
            child: StageLayout(
              // (사용자 요청) '운행 중' 은 맨 위 줄로 옮기고 그 자리만큼 카메라를 크게 — 단계 · 운전 시간은 아래 카드에
              camRatio: 0.57, // (사용자 요청) 카메라 더 크게 · 모든 운행 · 경고 화면 같은 크기 · // (사용자 요청) 카메라는 예전처럼 크게 — 모든 단계 같은 크기
              actionsHeight: 76,
              header: DriveStatusStrip(online: !_offline, stage: _stage, faceLost: _faceLostNote), // 감지 · 단계 · 운전 시간 · 서버를 한 줄 격자로
              headerInset: 0,
              gap: 32, // (사용자 요청) 카드도 조금 아래로 (28 → 32) · // (사용자 요청) 카드 조금 더 아래로 · 모든 단계 같은 자리
              // 카메라 확인 · 확인 중 띠 — 카메라 위에 겹침
              cameraOverlay: Column(mainAxisSize: MainAxisSize.min, children: [
                CameraBanner(faceLost: _faceLostNote),
                CheckingBanner(checking: _checkingNote),
              ]),
              // 카메라 테두리 = 지금 단계 색 (정상은 얇게, 1 · 2 · 3단계는 두껍게 + 바뀔 때 깜빡임)
              camera: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                // (피드백) 진한 단계 색 테두리는 뺌 — 둥근 네모만 (단계는 위 '● 주의' 와 바탕색으로 알림)
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.sheet)),
                // (사용자 요청) 카메라 둘레 남색 선도 뺌 — 테두리 없이 둥근 칸만
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sheet), // (리디자인_2) 26 → 16
                  child: (_controller != null && _controller!.value.isInitialized)
                      ? FollowFacePreview(controller: _controller!, face: _faceBoxNote)
                      : Container(
                          color: const Color(0xFF1F2228),
                          child: const Icon(Icons.videocam_off_outlined, color: Colors.white54, size: 40),
                        ),
                ),
              ),
              message: [
                // (사용자 요청) 2단계 가까운 쉼터는 카드 안 한 줄 — 모든 단계 카드 크기 · 위치 같음 (스크롤 없음)
                // (사용자 요청 · 애플 느낌) 단계가 바뀌면 카드 안 글 · 캐릭터가 겹쳐 사라지고 나타남 (카드 자리는 위에 고정)
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topCenter, children: [...prev, ?cur]),
                  child: StageMessage(_stageTitle(_stage), key: ValueKey(_stage), stage: _stage, sub: _stage == 2 ? (shortRestLine(_restLine) ?? '') : null), // (사용자 요청) 쉼터 줄이 늦게 와도 카드 글이 위로 튀지 않게 자리를 먼저 잡음
                ),
                // 휴게 배너 (연속 운전 2시간) — [닫기]로 숨김, [가까운 졸음쉼터 듣기]로 지도, [정차했어요]로 휴식 시작
                if (_restMessage.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(AppRadius.card)),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.local_cafe, color: AppColors.textPrimary),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(_restMessage.replaceAll('.', '').replaceAll('킬로미터', 'km'), // 마침표 없음 (사용자 요청 6) · 글은 km
                                  style: const TextStyle(
                                      color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
                            ),
                            IconButton(
                              onPressed: () => setState(() => _restMessage = ''),
                              icon: const Icon(Icons.close, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 12, bottom: 8),
                          child: FilledButton.icon(
                            onPressed: () => listenRestMap(context, _restVoice ??= nearRestVoice(_lat, _lng), pause: _pauseDetect),
                            style: stageButton('white'), // 앱 버튼 규격 하나
                            icon: const Icon(Icons.location_on_rounded, size: 22), // 쉼터 = 위치 마커
                            label: const Text('가까운 졸음쉼터 안내'),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: FilledButton(
                            onPressed: _goRest,
                            style: stageButton('navy'), // 앱 버튼 규격 하나
                            child: const Text('정차했어요'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_notice.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(_notice, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: fg)),
                ],
              ],
              actions: [
                if (_stage == 2)
                  Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _quizDone ? () => listenRestMap(context, _restVoice ??= nearRestVoice(_lat, _lng), pause: _pauseDetect) : null, // (시나리오) 퀴즈가 끝나야 눌림
                        style: stageButtonBig('navy'), // (사용자 요청) 크게
                        icon: const Icon(Icons.location_on_rounded, size: 22),
                        label: const FittedBox(child: Text('쉼터 안내')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _quizDone ? _goRest : null, // (시나리오) 퀴즈가 끝나야 눌림
                        style: stageButtonBig('navy'), // 크게
                        icon: const Icon(Icons.local_parking_rounded, size: 22),
                        label: const FittedBox(child: Text('정차했어요')),
                      ),
                    ),
                  ])
                else
                  FilledButton(
                    onPressed: _confirmEnd, // 한 번 묻고 끝냄
                    // (사용자 요청) [운행 종료] 는 늘 남색 · 흰 글 · 2단계 버튼과 같은 높이 · 넓은 버튼이라 글자는 24 (휑하지 않게 — 2단계 반쪽 버튼 19 와 비율 맞춤)
                    style: stageButtonBig('navy').copyWith(textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 24, fontWeight: FontWeight.w700))),
                    child: const Text('운행 종료'),
                  ),
              ],
            ),
          ),
        ),
      ), // DecoratedBox (유리창 명암)
    );
  }

  bool _quizOpen = false; // (11/19) 2단계 퀴즈 화면이 떠 있는지
  PageRoute<int>? _quizRoute; // (11/26) 떠 있는 퀴즈 화면 — 퀴즈 중 3단계가 되면 닫으려고
  bool _quizDone = true; // (11/24 시나리오) 2단계 퀴즈가 끝나야 [쉼터 안내] · [정차했어요] 가 눌림
  bool _stage2Announced = false; // (11/19) 2단계 알람 · 문장을 이미 들려줬는지 (ping 마다 반복하지 않게)

  // 단계별 큰 글자 (0 정상 · 1 주의 · 2 휴식 권고 · 3 긴급) — 경고 화면 · 홈 화면 · 음성과 같은 문구 (stage_texts.dart, 11/11)
  String _stageTitle(int stage) => StageTexts.headline(stage);

}

