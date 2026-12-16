import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'outlined_text.dart';

/// The Notflix-style sign-in card: one identifier field, a red continue
/// button, and a quiet "open a new account" mode.
///
/// There is no account server behind this app, so the form validates the
/// identifier and hands it to [onSubmit]; the caller decides what signing in
/// means (remembering the name and entering the app).
class SignInForm extends StatefulWidget {
  const SignInForm({super.key, required this.onSubmit});

  final ValueChanged<String> onSubmit;

  @override
  State<SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends State<SignInForm> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _creating = false;
  String? _error;

  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _phoneChars = RegExp(r'^[\d+\-\s()]+$');

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// True for a plausible email or a phone number with enough digits.
  static bool isValidIdentifier(String value) {
    final v = value.trim();
    if (v.isEmpty) return false;
    if (v.contains('@')) return _email.hasMatch(v);
    final digits = v.replaceAll(RegExp(r'[^\d]'), '');
    return digits.length >= 7 && _phoneChars.hasMatch(v);
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'יש להזין אימייל או מספר נייד.');
      _focusNode.requestFocus();
      return;
    }
    if (!isValidIdentifier(value)) {
      setState(() => _error = 'יש להזין אימייל או מספר נייד תקין.');
      _focusNode.requestFocus();
      return;
    }
    setState(() => _error = null);
    widget.onSubmit(value);
  }

  void _toggleMode() {
    setState(() {
      _creating = !_creating;
      _error = null;
    });
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          OutlinedText(
            _creating
                ? 'פתיחת חשבון חדש'
                : 'יש להזין את הפרטים כדי להיכנס לחשבון',
            strokeWidth: 1.2,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _toggleMode,
            behavior: HitTestBehavior.opaque,
            child: OutlinedText(
              _creating ? 'או להתחבר לחשבון קיים.' : 'או לפתוח חשבון חדש.',
              strokeWidth: 1,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.72),
              ),
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _controller,
            focusNode: _focusNode,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.start,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
            ),
            cursorColor: Colors.white,
            decoration: InputDecoration(
              hintText: 'אימייל או מספר נייד',
              hintTextDirection: TextDirection.rtl,
              hintStyle: TextStyle(
                color: Colors.white.withValues(alpha: 0.42),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              filled: true,
              fillColor: Colors.black.withValues(alpha: 0.55),
              contentPadding: const EdgeInsetsDirectional.fromSTEB(
                14,
                17,
                14,
                17,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.55),
                ),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(
                color: Color(0xFFE87C03),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.red,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                textStyle: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(_creating ? 'צור חשבון' : 'המשך'),
            ),
          ),
        ],
      ),
    );
  }
}
