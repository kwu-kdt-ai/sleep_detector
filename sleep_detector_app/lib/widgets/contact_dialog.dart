// ═══════════════════════════════════════════════════════════════
// widgets/contact_dialog.dart — 전화번호 · 차량번호 (· 사번) 입력 창 (내 정보 [수정] · 로그인 직후 필수 입력 공통)
//   (11/25 팀장) 구글로 처음 들어온 기사는 사번도 받음 — 회사 명단에 있고 아직 안 쓰인 사번만 (서버 PATCH /users/me emp_no)
// ═══════════════════════════════════════════════════════════════
// 담당: 팀장   |   우선: P0 (11/12 D 요청 — 관리자 웹 [전화 걸기]로 긴급 기사에게 바로 연락)
//
// [이 파일이 하는 일]
//   - ContactRules : 가입 화면(signup_screen)과 같은 검사 규칙 (전화 9 ~ 11자리 · 차량번호 형식)
//   - ContactDialog : 입력 창. required 면 로그인 직후 필수 입력 — [나중에] 없이 저장해야 진행, 막히면 [로그아웃]만
//       · 내 정보 [수정] 에서도 빈 칸 저장을 막는다 (전화번호 미등록이면 긴급 때 관리자가 연락할 수 없음)
//   - 저장은 AuthService.updateProfile → PATCH /users/me (서버 변경 없음)
//
// [돌려주는 값]
//   - 저장 성공: 바뀐 내 정보 Map  ·  [취소]: null  ·  [로그아웃](required 일 때): ContactDialog.logout
// ═══════════════════════════════════════════════════════════════
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme.dart';
import '../utils/phone_format.dart';
import 'auth_ui.dart';
import '../design_tokens.dart';

class ContactRules {
  ContactRules._();

  // 서버(schema/request.py) · 가입 화면과 같은 규칙
  static final RegExp vehicleRule = RegExp(r'^(?:[가-힣]{2,4}\s*)?\d{2,3}\s*[가-힣]\s*\d{4}$');

  static String? checkPhone(String? v) {
    final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
    return digits.length >= 9 && digits.length <= 11 ? null : '전화번호 형식이 올바르지 않아요';
  }

  static String? checkVehicle(String? v) =>
      vehicleRule.hasMatch((v ?? '').trim()) ? null : '차량번호 형식이 올바르지 않아요';

  // (11/25) 사번 — 빈칸만 막고, 명단에 있는지는 서버가 확인 (등록되지 않은 사번 · 이미 가입된 사번 문구를 그대로 보여 줌)
  static String? checkEmpNo(String? v) =>
      RegExp(r'^[0-9A-Za-z]{4,20}$').hasMatch((v ?? '').trim()) ? null : '사번을 입력해 주세요';

  /// 구글 기사 계정인데 사번이 비어 있는지 (사번으로 가입한 계정은 이미 있음)
  static bool missingEmpNo(Map<String, dynamic>? user) =>
      user != null && user['role'] != 'admin' && (user['provider'] ?? '').toString() == 'google' &&
      (user['emp_no'] ?? '').toString().trim().isEmpty;

  /// 구글로 로그인한 기사 계정인데 전화번호나 차량번호가 비어 있는지 (관리자 계정은 묻지 않음)
  ///   (11/17 사용자 요청) 이메일 가입은 회원가입 때 이미 받았으므로 구글 로그인 때만 묻는다
  static bool missing(Map<String, dynamic>? user) {
    if (user == null || user['role'] == 'admin') return false;
    if ((user['provider'] ?? '').toString() != 'google') return false;
    String text(String k) => (user[k] ?? '').toString().trim();
    return text('phone').isEmpty || text('vehicle_no').isEmpty || text('emp_no').isEmpty; // (11/25) 사번도
  }
}

class ContactDialog extends StatefulWidget {
  /// required 창에서 [로그아웃]을 누르면 돌려주는 값
  static const String logout = 'logout';

  final String phone;
  final String vehicleNo;
  final bool required; // 로그인 직후 필수 입력 (닫기 · 뒤로 가기 없음)
  final bool askEmpNo; // (11/25) 구글로 처음 들어온 기사 — 사번 칸도 보여 줌
  final Future<Map<String, dynamic>> Function({String? phone, String? vehicleNo, String? empNo}) save;

  const ContactDialog({
    super.key,
    required this.phone,
    required this.vehicleNo,
    this.required = false,
    this.askEmpNo = false,
    this.save = AuthService.updateProfile,
  });

  @override
  State<ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<ContactDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _phone = TextEditingController(text: widget.phone);
  late final TextEditingController _vehicle = TextEditingController(text: widget.vehicleNo);
  final TextEditingController _empNo = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _vehicle.dispose();
    _empNo.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return; // 빈 칸 · 형식 틀림은 저장하지 않음 (지우기 막음, 11/12)
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await widget.save(
          phone: _phone.text.trim(), vehicleNo: _vehicle.text.trim(), empNo: widget.askEmpNo ? _empNo.text.trim() : null);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '저장하지 못했어요\n잠시 뒤 다시 시도해 주세요';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.required;
    // (11/17 사용자 요청) 애플 · 관리자 웹 팝업 느낌 — 흰 바탕 · 큰 둥근 모서리 · 가운데 제목 · 회색 입력칸 · 알약 버튼 두 개
    return PopScope(
      canPop: !req, // 필수 입력은 뒤로 가기로 닫히지 않음
      child: Dialog(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(req ? '추가 정보 입력' : '연락처 · 차량번호 수정',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                if (req) ...[
                  const SizedBox(height: 8),
                  // (11/17 사용자 요청) 두 줄로 나뉘지 않게 짧은 한 줄로
                  const Text('졸음 경고 시 관리자 연락에 사용돼요',
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13.5, height: 1.5, color: AppColors.textSecondary)),
                ],
                const SizedBox(height: 20),
                if (widget.askEmpNo) ...[
                  // (11/25 팀장) 구글 기사 — 회사에서 받은 사번 (가입 화면의 사번과 같음)
                  AuthField(
                    label: '사번',
                    controller: _empNo,
                    hint: '회사에서 받은 사번',
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                    valid: _tri(_empNo.text, ContactRules.checkEmpNo(_empNo.text) == null),
                    invalidNote: '사번을 입력해 주세요',
                    validator: ContactRules.checkEmpNo,
                  ),
                  const SizedBox(height: 13),
                ],
                AuthField(
                  label: '전화번호',
                  controller: _phone,
                  hint: '010-1234-5678',
                  enabled: !_saving,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [PhoneHyphenFormatter()], // 숫자만 쳐도 '-' 자동
                  onChanged: (_) => setState(() {}),
                  valid: _tri(_phone.text, ContactRules.checkPhone(_phone.text) == null),
                  invalidNote: '전화번호 형식이 올바르지 않아요',
                  validator: ContactRules.checkPhone,
                ),
                const SizedBox(height: 13),
                AuthField(
                  label: '차량번호',
                  controller: _vehicle,
                  hint: '12가 3456',
                  enabled: !_saving,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onFieldSubmitted: (_) => _submit(),
                  valid: _tri(_vehicle.text, ContactRules.checkVehicle(_vehicle.text) == null),
                  invalidNote: '차량번호 형식이 올바르지 않아요',
                  validator: ContactRules.checkVehicle,
                ),
                if (_error != null) AuthNote(_error!, error: true),
                const SizedBox(height: 22),
                Row(children: [
                  Expanded(
                    child: _pill(
                      text: req ? '로그아웃' : '취소',
                      primary: false,
                      onTap: _saving
                          ? null
                          : () => req ? Navigator.of(context).pop(ContactDialog.logout) : Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: _pill(text: '저장', primary: true, onTap: _saving ? null : _submit, busy: _saving)),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static bool? _tri(String text, bool ok) => text.trim().isEmpty ? null : ok;

  // 관리자 웹 팝업 아래 버튼과 같은 알약 — 저장 = 남색, 로그아웃 · 취소 = 흰 바탕 + 회색 테두리
  Widget _pill({required String text, required bool primary, VoidCallback? onTap, bool busy = false}) {
    return SizedBox(
      height: 48,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: primary ? AppColors.navy : AppColors.card,
          foregroundColor: primary ? Colors.white : AppColors.textPrimary,
          disabledBackgroundColor: primary ? AppColors.navy.withValues(alpha: 0.5) : AppColors.card,
          disabledForegroundColor: primary ? Colors.white : AppColors.textMuted,
          shape: RoundedRectangleBorder(borderRadius: const BorderRadius.all(Radius.circular(10)), side: primary ? BorderSide.none : const BorderSide(color: AppColors.fill)),
          textStyle: TextStyle(fontSize: 15, fontWeight: primary ? FontWeight.w600 : FontWeight.w500),
        ),
        child: busy
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Text(text),
      ),
    );
  }
}
