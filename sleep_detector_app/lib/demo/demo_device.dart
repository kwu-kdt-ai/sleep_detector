// demo/demo_device.dart — 웹 시연판의 가상 휴대폰 (카메라 · 얼굴 분석 · 권한 · 위치 · 지도 · 마이크 · 음성)
//   앱 화면 코드는 그대로 두고, 플러그인이 휴대폰 기능을 부르는 자리만 바꿔 끼운다.
//   실제 카메라 · 마이크 · 위치는 쓰지 않는다 (브라우저 권한 창도 뜨지 않음).
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart' hide ServiceStatus;
import 'package:permission_handler_platform_interface/permission_handler_platform_interface.dart';
import 'package:speech_to_text_platform_interface/speech_to_text_platform_interface.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';
import 'package:web/web.dart' as web;
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../theme.dart';
import 'demo_driver.dart';

void installDemoDevice() {
  CameraPlatform.instance = _DemoCamera();
  GeolocatorPlatform.instance = _DemoLocation();
  PermissionHandlerPlatform.instance = _DemoPermission();
  SpeechToTextPlatform.instance = DemoMic.instance;
  WebViewPlatform.instance = _DemoWebView();
  WakelockPlusPlatformInterface.instance = _DemoWakelock();
  MethodChannel('google_mlkit_face_detector', const StandardMethodCodec(), webPluginRegistrar)
      .setMethodCallHandler(_faceDetector);
  MethodChannel('flutter_tts', const StandardMethodCodec(), webPluginRegistrar).setMethodCallHandler(_DemoVoice().handle);
}

// ── 카메라 ────────────────────────────────────────────────────
const int _frameW = 320, _frameH = 240; // 센서는 가로로 누워 있음 (화면에는 240 × 320 으로 섬)

class _DemoCamera extends CameraPlatform {
  final _initialized = StreamController<CameraInitializedEvent>.broadcast();
  final _errors = StreamController<CameraErrorEvent>.broadcast();
  final _closing = StreamController<CameraClosingEvent>.broadcast();
  final _orientation = StreamController<DeviceOrientationChangedEvent>.broadcast();
  final Map<int, Timer> _frames = {}; // 영상을 보내는 중인 카메라
  int _lastId = 0;

  // 회색 한 장을 계속 보낸다. 눈 상태는 사진이 아니라 _faceDetector 가 DemoDriver 에서 읽는다.
  static final CameraImageData _frame = CameraImageData(
    format: const CameraImageFormat(ImageFormatGroup.nv21, raw: 17),
    width: _frameW,
    height: _frameH,
    planes: [
      CameraImagePlane(
        bytes: Uint8List(_frameW * _frameH * 3 ~/ 2)..fillRange(0, _frameW * _frameH * 3 ~/ 2, 128),
        bytesPerRow: _frameW,
        bytesPerPixel: 1,
      ),
    ],
  );

  @override
  Future<List<CameraDescription>> availableCameras() async =>
      const [CameraDescription(name: 'demo', lensDirection: CameraLensDirection.front, sensorOrientation: 270)];

  @override
  Future<int> createCamera(CameraDescription cameraDescription, ResolutionPreset? resolutionPreset, {bool enableAudio = false}) async =>
      ++_lastId;

  @override
  Future<void> initializeCamera(int cameraId, {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {
    _initialized.add(CameraInitializedEvent(
        cameraId, _frameW.toDouble(), _frameH.toDouble(), ExposureMode.auto, false, FocusMode.auto, false));
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) => _initialized.stream.where((e) => e.cameraId == cameraId);

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => _errors.stream.where((e) => e.cameraId == cameraId);

  @override
  Stream<CameraClosingEvent> onCameraClosing(int cameraId) => _closing.stream.where((e) => e.cameraId == cameraId);

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() => _orientation.stream;

  @override
  bool supportsImageStreaming() => true;

  @override
  Stream<CameraImageData> onStreamedFrameAvailable(int cameraId, {CameraImageStreamOptions? options}) =>
      Stream.multi((out) {
        _stop(cameraId);
        _frames[cameraId] = Timer.periodic(const Duration(milliseconds: 100), (_) => out.add(_frame));
        _watching();
        out.onCancel = () => _stop(cameraId);
      });

  void _stop(int cameraId) {
    _frames.remove(cameraId)?.cancel();
    _watching();
  }

  // 화면이 그려지는 도중에 불릴 수 있어 한 박자 늦춘다
  void _watching() => Timer.run(() => DemoDriver.instance.update(() => DemoDriver.instance.cameraOn = _frames.isNotEmpty));

  @override
  Future<XFile> takePicture(int cameraId) async =>
      XFile.fromData(await DemoDriver.instance.snapshot(), mimeType: 'image/png', name: 'demo.png');

  @override
  Widget buildPreview(int cameraId) => const DemoFace();

  @override
  Future<void> pausePreview(int cameraId) async {}

  @override
  Future<void> resumePreview(int cameraId) async {}

  @override
  Future<void> dispose(int cameraId) async => _stop(cameraId); // 앱은 영상 구독을 끊지 않고 카메라만 닫는다
}

// ── 얼굴 분석 (ML Kit 자리) ─────────────────────────────────────
Future<dynamic> _faceDetector(MethodCall call) async {
  if (call.method != 'vision#startFaceDetector') return null;
  final d = DemoDriver.instance;
  final open = d.eyesClosed ? 0.01 : 0.99;
  return [
    {
      'rect': {'left': _frameH * .29, 'top': _frameW * .27, 'right': _frameH * .71, 'bottom': _frameW * .67},
      'headEulerAngleX': d.headDown ? -20.0 : 0.5, // 앱 기준: 평소보다 6도 넘게 숙이면 고개 숙임
      'headEulerAngleY': 0.5,
      'headEulerAngleZ': 0.5,
      'leftEyeOpenProbability': open,
      'rightEyeOpenProbability': open,
      'smilingProbability': 0.01,
      'trackingId': null,
      'landmarks': <String, dynamic>{},
      'contours': <String, dynamic>{},
    },
  ];
}

// ── 권한 · 위치 ────────────────────────────────────────────────
class _DemoPermission extends PermissionHandlerPlatform {
  @override
  Future<PermissionStatus> checkPermissionStatus(Permission permission) async => PermissionStatus.granted;
  @override
  Future<ServiceStatus> checkServiceStatus(Permission permission) async => ServiceStatus.enabled;
  @override
  Future<Map<Permission, PermissionStatus>> requestPermissions(List<Permission> permissions) async =>
      {for (final p in permissions) p: PermissionStatus.granted};
  @override
  Future<bool> shouldShowRequestPermissionRationale(Permission permission) async => false;
  @override
  Future<bool> openAppSettings() async => false;
}

class _DemoLocation extends GeolocatorPlatform {
  Position get _here => Position(
        latitude: 37.4021, longitude: 127.1088, // 판교 부근 (가상)
        timestamp: DateTime.now(), accuracy: 5, altitude: 0, altitudeAccuracy: 0, heading: 0, headingAccuracy: 0, speed: 0, speedAccuracy: 0,
      );
  @override
  Future<LocationPermission> checkPermission() async => LocationPermission.whileInUse;
  @override
  Future<LocationPermission> requestPermission() async => LocationPermission.whileInUse;
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) async => _here;
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async => _here;
}

// ── 화면 꺼짐 방지 ────────────────────────────────────────────
// (12/29 사용자 요청) 앱처럼 시연판도 켜져 있는 동안 화면이 꺼지지 않게 — 브라우저의 Screen Wake Lock 사용
//   · 지원 안 하는 브라우저 / 거절되면 조용히 넘어감 (오류 안 냄)
//   · 다른 탭에 갔다 오면 브라우저가 풀어버리므로, 돌아왔을 때 · 화면을 눌렀을 때 다시 켬
//   · 저전력 모드처럼 이 기능이 무시될 때를 위해 무음 영상 보조 수단도 같이 씀 (아래 _tinyVideo)
@JS('navigator.wakeLock')
external _WakeLockApi? get _wakeLockApi;
@JS('document.visibilityState')
external String get _visibility;
@JS('document.addEventListener')
external void _docListen(String type, JSFunction fn);

extension type _WakeLockApi(JSObject _) implements JSObject {
  external JSPromise<_WakeSentinel> request(String type);
}

@JS('document.createElement')
external _Video _createVideo(String tag);
@JS('document.body.appendChild')
external void _appendToBody(JSObject el);

extension type _Video(JSObject _) implements JSObject {
  external void setAttribute(String name, String value);
  external set src(String v);
  external set muted(bool v);
  external set loop(bool v);
  external bool get paused;
  external JSPromise<JSAny?> play();
  external void pause();
}

// 저전력 모드 등으로 브라우저가 '화면 켜두기'를 무시할 때를 위한 보조 수단 —
// 눈에 안 보이는 아주 작은 무음 영상을 계속 틀어 두면 휴대폰이 '영상 보는 중'으로 여겨 화면을 안 끈다 (NoSleep 방식)
const _tinyVideo = 'data:video/mp4;base64,AAAAIGZ0eXBpc29tAAACAGlzb21pc28yYXZjMW1wNDEAAAMpbW9vdgAAAGxtdmhkAAAAAAAAAAAAAAAAAAAD6AAAB9AAAQAAAQAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAlN0cmFrAAAAXHRraGQAAAADAAAAAAAAAAAAAAABAAAAAAAAB9AAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAABAAAAAQAAAAAAAkZWR0cwAAABxlbHN0AAAAAAAAAAEAAAfQAAAAAAABAAAAAAHLbWRpYQAAACBtZGhkAAAAAAAAAAAAAAAAAABAAAAAgABVxAAAAAAALWhkbHIAAAAAAAAAAHZpZGUAAAAAAAAAAAAAAABWaWRlb0hhbmRsZXIAAAABdm1pbmYAAAAUdm1oZAAAAAEAAAAAAAAAAAAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAATZzdGJsAAAAtnN0c2QAAAAAAAAAAQAAAKZhdmMxAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAABAAEABIAAAASAAAAAAAAAABFUxhdmM2MC4zMS4xMDIgbGlieDI2NAAAAAAAAAAAAAAAGP//AAAALGF2Y0MBQsAK/+EAFWdCwAraewEQAAADABAAAAMAIPEiagEABGjOPIAAAAAQcGFzcAAAAAEAAAABAAAAFGJ0cnQAAAAAAAAKZAAACmQAAAAYc3R0cwAAAAAAAAABAAAAAgAAQAAAAAAUc3RzcwAAAAAAAAABAAAAAQAAABxzdHNjAAAAAAAAAAEAAAABAAAAAgAAAAEAAAAcc3RzegAAAAAAAAAAAAAAAgAAApAAAAAJAAAAFHN0Y28AAAAAAAAAAQAAA1kAAABidWR0YQAAAFptZXRhAAAAAAAAACFoZGxyAAAAAAAAAABtZGlyYXBwbAAAAAAAAAAAAAAAAC1pbHN0AAAAJal0b28AAAAdZGF0YQAAAAEAAAAATGF2ZjYwLjE2LjEwMAAAAAhmcmVlAAACoW1kYXQAAAJ6BgX//3bcRem95tlIt5Ys2CDZI+7veDI2NCAtIGNvcmUgMTY0IHIzMTA4IDMxZTE5ZjkgLSBILjI2NC9NUEVHLTQgQVZDIGNvZGVjIC0gQ29weWxlZnQgMjAwMy0yMDIzIC0gaHR0cDovL3d3dy52aWRlb2xhbi5vcmcveDI2NC5odG1sIC0gb3B0aW9uczogY2FiYWM9MCByZWY9MSBkZWJsb2NrPTE6MDowIGFuYWx5c2U9MHgxOjB4MSBtZT1oZXggc3VibWU9MiBwc3k9MSBwc3lfcmQ9MS4wMDowLjAwIG1peGVkX3JlZj0wIG1lX3JhbmdlPTE2IGNocm9tYV9tZT0xIHRyZWxsaXM9MCA4eDhkY3Q9MCBjcW09MCBkZWFkem9uZT0yMSwxMSBmYXN0X3Bza2lwPTEgY2hyb21hX3FwX29mZnNldD0wIHRocmVhZHM9MSBsb29rYWhlYWRfdGhyZWFkcz0xIHNsaWNlZF90aHJlYWRzPTAgbnI9MCBkZWNpbWF0ZT0xIGludGVybGFjZWQ9MCBibHVyYXlfY29tcGF0PTAgc3RpdGNoYWJsZT0xIGNvbnN0cmFpbmVkX2ludHJhPTAgYmZyYW1lcz0wIHdlaWdodHA9MCBrZXlpbnQ9MjUwIGtleWludF9taW49MSBzY2VuZWN1dD00MCBpbnRyYV9yZWZyZXNoPTAgcmNfbG9va2FoZWFkPTEwIHJjPWNyZiBtYnRyZWU9MSBjcmY9MjMuMCBxY29tcD0wLjYwIHFwbWluPTAgcXBtYXg9NjkgcXBzdGVwPTQgaXBfcmF0aW89MS40MCBhcT0xOjEuMDAAgAAAAA5liIQGf///D0UAAU9/gAAAAAVBmiAY9Q==';

extension type _WakeSentinel(JSObject _) implements JSObject {
  external JSPromise<JSAny?> release();
  external bool get released;
}

class _DemoWakelock extends WakelockPlusPlatformInterface {
  bool _want = false;
  bool _hooked = false;
  _WakeSentinel? _lock;
  _Video? _video;

  // 화면을 눌렀을 때만 재생이 허용되므로 pointerdown 에서 호출됨
  Future<void> _playVideo() async {
    if (!_want) return;
    try {
      var v = _video;
      if (v == null) {
        v = _createVideo('video');
        v.setAttribute('playsinline', '');
        v.setAttribute('muted', '');
        v.setAttribute('style', 'position:fixed;left:0;top:0;width:1px;height:1px;opacity:0.01;pointer-events:none');
        v.muted = true;
        v.loop = true;
        v.src = _tinyVideo;
        _appendToBody(v);
        _video = v;
      }
      if (v.paused) await v.play().toDart;
    } catch (_) {}
  }

  bool get _held => _lock != null && !_lock!.released;

  Future<void> _acquire() async {
    if (!_want || _held || _visibility != 'visible') return;
    final api = _wakeLockApi;
    if (api == null) return;
    try {
      _lock = await api.request('screen').toDart;
    } catch (_) {}
  }

  @override
  Future<void> toggle({required bool enable}) async {
    _want = enable;
    if (!_hooked) {
      _hooked = true;
      _docListen('visibilitychange', ((JSAny? _) { _acquire(); }).toJS);
      _docListen('pointerdown', ((JSAny? _) { _acquire(); _playVideo(); }).toJS);
    }
    if (enable) {
      await _acquire();
      await _playVideo();
    } else {
      try {
        _video?.pause();
      } catch (_) {}
    }
    if (!enable && _held) {
      try {
        await _lock!.release().toDart;
      } catch (_) {}
      _lock = null;
    }
  }

  @override
  Future<bool> get enabled async => _held;
}

// ── 마이크 ─────────────────────────────────────────────────────
class DemoMic extends SpeechToTextPlatform {
  DemoMic._();
  static final DemoMic instance = DemoMic._();

  bool _on = false;
  bool _queued = false; // 앱이 아직 질문을 읽는 중에 누르면 듣기가 시작될 때 말한다

  /// 조작판 [문장 말하기]
  void say() {
    if (DemoDriver.instance.quizSentence == null) return;
    _queued = true;
    _flush();
  }

  Future<void> _flush() async {
    if (!_on || !_queued) return;
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final words = DemoDriver.instance.quizSentence;
    if (!_on || !_queued || words == null) return;
    _queued = false;
    onTextRecognition?.call(jsonEncode({
      'alternates': [
        {'recognizedWords': words, 'confidence': 0.95},
      ],
      'resultType': 2, // 최종 결과
    }));
  }

  void _set(bool on) {
    if (_on == on) return;
    _on = on;
    DemoDriver.instance.update(() => DemoDriver.instance.listening = on);
  }

  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> initialize({debugLogging = false, List<SpeechConfigOption>? options}) async => true;
  @override
  Future<List<dynamic>> locales() async => ['ko_KR:한국어'];
  @override
  Future<bool> listen(
      {String? localeId, partialResults = true, onDevice = false, int listenMode = 0, sampleRate = 0, SpeechListenOptions? options}) async {
    _set(true);
    onStatus?.call('listening');
    unawaited(_flush());
    return true;
  }

  @override
  Future<void> stop() async {
    _set(false);
    onStatus?.call('notListening');
  }

  @override
  Future<void> cancel() => stop();

  void reset() => _queued = false;
}

// ── 음성 안내 (브라우저 음성합성) ─────────────────────────────────
class _DemoVoice {
  Completer<void>? _done;
  double _pitch = 1;

  Future<dynamic> handle(MethodCall call) async {
    switch (call.method) {
      case 'speak':
        await _speak('${call.arguments}');
      case 'stop':
        _stop();
      case 'setPitch':
        _pitch = (call.arguments as num).toDouble();
    }
    return 1;
  }

  void _stop() {
    web.window.speechSynthesis.cancel();
    _finish(_done);
  }

  void _finish(Completer<void>? c) {
    if (c != null && !c.isCompleted) c.complete();
  }

  Future<void> _speak(String text) async {
    _stop();
    final done = _done = Completer<void>();
    if (DemoDriver.instance.voiceOn) {
      final u = web.SpeechSynthesisUtterance(text)
        ..lang = 'ko-KR'
        ..pitch = _pitch
        ..onend = ((web.Event _) => _finish(done)).toJS
        ..onerror = ((web.Event _) => _finish(done)).toJS;
      web.window.speechSynthesis.speak(u);
      // 한국어 목소리가 없는 브라우저는 끝났다는 신호가 오지 않는다 → 읽을 시간이 지나면 다음으로
      await done.future.timeout(Duration(milliseconds: 2500 + text.length * 220), onTimeout: () => web.window.speechSynthesis.cancel());
    } else {
      await done.future.timeout(Duration(milliseconds: 600 + text.length * 60), onTimeout: () {});
    }
  }
}

// ── 지도 (카카오맵 자리) ─────────────────────────────────────────
class _DemoWebView extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) => _DemoWebController(params);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) => _DemoWebWidget(params);
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) => _DemoNavigation(params);
}

class _DemoNavigation extends PlatformNavigationDelegate {
  _DemoNavigation(super.params) : super.implementation();
  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback onNavigationRequest) async {}
}

class _DemoWebController extends PlatformWebViewController {
  _DemoWebController(super.params) : super.implementation();

  final ValueNotifier<Map<String, dynamic>?> map = ValueNotifier(null); // map_screen 이 지도 HTML 에 넣은 좌표
  final ValueNotifier<int> selected = ValueNotifier(-1);
  final ValueNotifier<Uri?> page = ValueNotifier(null);

  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {
    final data = RegExp(r'var DATA = (.*);\n').firstMatch(html)?.group(1);
    if (data != null) map.value = jsonDecode(data) as Map<String, dynamic>;
  }

  @override
  Future<void> runJavaScript(String javaScript) async {
    final i = RegExp(r'focusArea\((\d+)\)').firstMatch(javaScript)?.group(1);
    if (i != null) selected.value = int.parse(i);
  }

  @override
  Future<void> loadRequest(LoadRequestParams params) async => page.value = params.uri;
  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}
}

class _DemoWebWidget extends PlatformWebViewWidget {
  _DemoWebWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) {
    final c = params.controller as _DemoWebController;
    return ListenableBuilder(
      listenable: Listenable.merge([c.map, c.selected, c.page]),
      builder: (_, _) {
        final page = c.page.value;
        if (page != null) return _RouteNotice(url: page);
        final map = c.map.value;
        if (map == null) return const SizedBox.expand();
        return CustomPaint(size: Size.infinite, painter: _MapPainter(map, c.selected.value));
      },
    );
  }
}

class _RouteNotice extends StatelessWidget {
  final Uri url;
  const _RouteNotice({required this.url});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('휴대폰 앱에서는 여기에 카카오맵 길찾기가 열려요',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.5, color: AppColors.textPrimary)),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
              child: const Text('카카오맵을 새 창으로 열기'),
            ),
          ]),
        ),
      );
}

/// 카카오 지도 대신 그리는 약도: 실제 좌표의 방향과 거리 비율만 맞춘다.
class _MapPainter extends CustomPainter {
  final Map<String, dynamic> data;
  final int selected;
  const _MapPainter(this.data, this.selected);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFE9EEF3));
    final me = data['me'] as Map<String, dynamic>;
    final areas = (data['areas'] as List).cast<Map<String, dynamic>>();
    final lat0 = (me['lat'] as num).toDouble(), lng0 = (me['lng'] as num).toDouble();
    final k = math.cos(lat0 * math.pi / 180);
    final points = [
      for (final a in areas) Offset(((a['lng'] as num) - lng0) * k, -((a['lat'] as num) - lat0).toDouble()),
    ];
    final minX = points.fold(0.0, (m, p) => math.min(m, p.dx)), maxX = points.fold(0.0, (m, p) => math.max(m, p.dx));
    final minY = points.fold(0.0, (m, p) => math.min(m, p.dy)), maxY = points.fold(0.0, (m, p) => math.max(m, p.dy));
    const pad = 44.0;
    final scale = math.min((size.width - pad * 2) / math.max(maxX - minX, .01), (size.height - pad * 2) / math.max(maxY - minY, .01));
    final shift = size.center(Offset.zero) - Offset((minX + maxX) / 2, (minY + maxY) / 2) * scale;
    final here = shift;

    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final at = [for (final p in points) p * scale + shift];
    for (final p in at) {
      canvas.drawLine(here, p, road);
    }
    for (var i = at.length - 1; i >= 0; i--) {
      final on = i == selected;
      canvas.drawCircle(at[i], on ? 16 : 13, Paint()..color = Colors.white);
      canvas.drawCircle(at[i], on ? 14 : 11, Paint()..color = on ? AppColors.rest : AppColors.navy);
      _text(canvas, '${i + 1}', at[i], size, color: Colors.white, weight: FontWeight.w700);
    }
    canvas.drawCircle(here, 10, Paint()..color = Colors.white);
    canvas.drawCircle(here, 7, Paint()..color = const Color(0xFF1F6FEB));
    if (selected >= 0 && selected < at.length) {
      _text(canvas, '${areas[selected]['name']}', at[selected] - const Offset(0, 30), size, color: AppColors.textPrimary, box: true);
    }
    _text(canvas, '시연용 약도', const Offset(44, 16), size, color: AppColors.textSecondary);
  }

  void _text(Canvas canvas, String s, Offset center, Size size, {required Color color, FontWeight? weight, bool box = false}) {
    final p = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'SpoqaHanSansNeo', fontSize: 12, color: color, fontWeight: weight)),
      textDirection: TextDirection.ltr,
    )..layout();
    final half = p.width / 2 + 8;
    final x = size.width > half * 2 ? center.dx.clamp(half, size.width - half) : center.dx;
    final c = Offset(x, math.max(center.dy, 14));
    if (box) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: p.width + 16, height: 24), const Radius.circular(6)),
          Paint()..color = Colors.white);
    }
    p.paint(canvas, c - Offset(p.width / 2, p.height / 2));
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.data != data || old.selected != selected;
}
