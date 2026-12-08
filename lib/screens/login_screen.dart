import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sat_core/sat_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'legal_screen.dart';

/// Phone number + SMS OTP sign-in (Stitch "7. Login", Kirana Modern).
/// Step 1 asks for the number, step 2 for the 6-digit code and an optional
/// name. Pops with `true` on success.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  /// Shows the login screen if needed. Returns true when the user is signed in.
  static Future<bool> ensureSignedIn(BuildContext context) async {
    if (supa.auth.currentUser != null) return true;
    final ok = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => const LoginScreen()));
    return ok == true;
  }

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _resendAfter = 30;

  final _phone = TextEditingController();
  final _otp = TextEditingController();
  final _otpFocus = FocusNode();
  final _name = TextEditingController();
  bool _otpSent = false;
  bool _busy = false;
  String? _error;
  int _resendIn = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _otp.dispose();
    _otpFocus.dispose();
    _name.dispose();
    super.dispose();
  }

  String get _digits => _phone.text.replaceAll(RegExp(r'\D'), '');
  String get _e164 {
    final d = _digits;
    return '+91${d.length > 10 ? d.substring(d.length - 10) : d}';
  }

  String get _pretty {
    final d = _e164.substring(3);
    return d.length == 10
        ? '+91 ${d.substring(0, 5)} ${d.substring(5)}'
        : _e164;
  }

  void _startResendTimer() {
    _timer?.cancel();
    setState(() => _resendIn = _resendAfter);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  Future<void> _sendOtp() async {
    if (_e164.length != 13) {
      setState(() => _error = 'Enter a valid 10-digit mobile number');
      return;
    }
    await _run(() async {
      await supa.auth.signInWithOtp(phone: _e164);
      _otp.clear();
      setState(() => _otpSent = true);
      _startResendTimer();
      _otpFocus.requestFocus();
    });
  }

  Future<void> _verify() async {
    if (_otp.text.trim().length != 6) {
      setState(() => _error = 'Enter the 6-digit code');
      return;
    }
    await _run(() async {
      await supa.auth
          .verifyOTP(phone: _e164, token: _otp.text.trim(), type: OtpType.sms);
      final name = _name.text.trim();
      if (name.isNotEmpty) {
        // Signed in already; a name that could not be saved can be set
        // later under Account.
        await CatalogApi.saveMyName(name)
            .then<void>((_) {})
            .catchError((Object e) => logError(e, null, 'save name'));
      }
      if (mounted) Navigator.pop(context, true);
    });
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
          backgroundColor: SatColors.pearl, title: const Text('Sign in')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Center(
                child: Image.asset(SatBrand.lockupVertical,
                    height: 170, semanticLabel: AppConfig.storeName)),
            const SizedBox(height: 24),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _otpSent ? _otpCard(t) : _phoneCard(t),
            ),
            const SizedBox(height: 24),
            _AgreeText(),
          ],
        ),
      ),
    );
  }

  Widget _errorText() => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(_error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        );

  Widget _button(String label, IconData icon, VoidCallback onPressed) =>
      SizedBox(
        width: double.infinity,
        height: 52,
        child: FilledButton(
          onPressed: _busy ? null : onPressed,
          child: _busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5))
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label),
                    const SizedBox(width: 8),
                    Icon(icon, size: 20)
                  ],
                ),
        ),
      );

  Widget _phoneCard(TextTheme t) => Card(
        key: const ValueKey('phone'),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sign in with your mobile number', style: t.titleLarge),
              const SizedBox(height: 4),
              Text("We'll send a 6-digit OTP to verify your number",
                  style: t.bodyMedium?.copyWith(color: SatColors.muted)),
              const SizedBox(height: 18),
              Text('Mobile number', style: t.labelMedium),
              const SizedBox(height: 6),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10)
                ],
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1),
                onSubmitted: (_) => _sendOtp(),
                decoration: const InputDecoration(
                  hintText: '98765 43210',
                  prefixIcon: Padding(
                    padding: EdgeInsets.only(left: 16, right: 10),
                    child: Text('+91',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: SatColors.evergreen)),
                  ),
                  prefixIconConstraints:
                      BoxConstraints(minWidth: 0, minHeight: 0),
                  contentPadding:
                      EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                ),
              ),
              _errorText(),
              const SizedBox(height: 18),
              _button('Send OTP', Icons.arrow_forward, _sendOtp),
            ],
          ),
        ),
      );

  Widget _otpCard(TextTheme t) => Card(
        key: const ValueKey('otp'),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Verify OTP', style: t.titleLarge)),
                  TextButton(
                    onPressed: _busy || _resendIn > 0 ? null : _sendOtp,
                    style: TextButton.styleFrom(
                      backgroundColor:
                          _resendIn > 0 ? null : const Color(0xFFD1FAE5),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                        _resendIn > 0 ? 'Resend in ${_resendIn}s' : 'Resend'),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Enter the 6-digit code sent to ',
                      style: t.bodyMedium?.copyWith(color: SatColors.muted)),
                  Text(_pretty,
                      style: t.bodyMedium?.copyWith(
                          color: SatColors.evergreen,
                          fontWeight: FontWeight.w700)),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _otpSent = false;
                            _error = null;
                          }),
                  style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact),
                  child: const Text('Change number'),
                ),
              ),
              const SizedBox(height: 8),
              _OtpBoxes(
                  controller: _otp, focusNode: _otpFocus, onCompleted: _verify),
              const SizedBox(height: 18),
              Text.rich(TextSpan(children: [
                TextSpan(text: 'Your name ', style: t.labelMedium),
                TextSpan(
                    text: '(optional)',
                    style: t.labelMedium?.copyWith(color: SatColors.faint)),
              ])),
              const SizedBox(height: 6),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  hintText: 'e.g. Aarav Sharma',
                  prefixIcon: Icon(Icons.person_outline, color: SatColors.teal),
                  contentPadding:
                      EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                ),
              ),
              _errorText(),
              const SizedBox(height: 18),
              _button('Verify & continue', Icons.check_circle_outline, _verify),
            ],
          ),
        ),
      );
}

/// Six code boxes backed by one hidden TextField, so paste and SMS
/// autofill (one-time-code) both work.
class _OtpBoxes extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onCompleted;
  const _OtpBoxes(
      {required this.controller,
      required this.focusNode,
      required this.onCompleted});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Invisible input that receives the keyboard / autofill.
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6)
              ],
              showCursor: false,
              enableInteractiveSelection: false,
              onChanged: (v) {
                if (v.length == 6) onCompleted();
              },
            ),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: focusNode.requestFocus,
          child: ListenableBuilder(
            listenable: Listenable.merge([controller, focusNode]),
            builder: (context, _) {
              final code = controller.text;
              return Row(
                children: [
                  for (var i = 0; i < 6; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color:
                              i < code.length ? SatColors.mint : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: focusNode.hasFocus &&
                                    i == code.length.clamp(0, 5)
                                ? SatColors.teal
                                : (i < code.length
                                    ? SatColors.mintBorder
                                    : SatColors.line),
                            width: focusNode.hasFocus &&
                                    i == code.length.clamp(0, 5)
                                ? 1.8
                                : 1,
                          ),
                        ),
                        child: Text(
                          i < code.length ? code[i] : '',
                          style: const TextStyle(
                              fontFamily: SatFonts.display,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: SatColors.evergreen),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AgreeText extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final link = t.bodySmall
        ?.copyWith(color: SatColors.teal, fontWeight: FontWeight.w700);
    void open(LegalDoc d) => Navigator.push(
        context, MaterialPageRoute(builder: (_) => LegalScreen(d)));
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text("By continuing, you agree to ${AppConfig.storeName}'s ",
            style: t.bodySmall),
        InkWell(
            onTap: () => open(LegalDoc.terms),
            child: Text('Terms', style: link)),
        Text(' & ', style: t.bodySmall),
        InkWell(
            onTap: () => open(LegalDoc.privacy),
            child: Text('Privacy Policy', style: link)),
        Text('.', style: t.bodySmall),
      ],
    );
  }
}
