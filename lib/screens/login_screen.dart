import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/api.dart';
import '../services/storage.dart';
import '../services/version.dart';
import '../state/auth_state.dart';
import '../theme.dart';
import '../widgets/ui.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _server = TextEditingController(text: Storage.defaultServer);
  bool _showPassword = false, _advanced = false, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Storage.server().then((s) {
      if (mounted) _server.text = s;
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final auth = context.read<AuthState>()..clearLoginMessage();
    if (_phone.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your phone number and password.');
      return;
    }
    if (_server.text.trim().isEmpty) {
      setState(() {
        _error = 'Enter the server address under Advanced.';
        _advanced = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await auth.login(_server.text, _phone.text, _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final label = textStyle(FontSize.md, weight: FontWeight.w700);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.xl),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.sm,
              children: [
                Container(
                  margin: const EdgeInsets.symmetric(vertical: Space.lg),
                  padding: const EdgeInsets.symmetric(vertical: Space.xl),
                  decoration: BoxDecoration(
                    color: AppColors.brand,
                    borderRadius: BorderRadius.circular(Corner.lg),
                  ),
                  child: Column(
                    children: [
                      Text('Fresh & Safe', style: textStyle(32, weight: FontWeight.w900)),
                      Text(
                        'Rider',
                        style: textStyle(FontSize.xl, weight: FontWeight.w700).copyWith(letterSpacing: 4),
                      ),
                    ],
                  ),
                ),
                if (auth.loginMessage != null)
                  AppBanner(auth.loginMessage!, tone: BannerTone.danger, onClose: auth.clearLoginMessage),
                Text('Phone number', style: label),
                TextField(
                  key: const Key('phone'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  textInputAction: TextInputAction.next,
                  maxLength: 15,
                  style: textStyle(FontSize.lg),
                  decoration: const InputDecoration(hintText: '10-digit mobile number', counterText: ''),
                ),
                const SizedBox.shrink(),
                Text('Password', style: label),
                TextField(
                  key: const Key('password'),
                  controller: _password,
                  obscureText: !_showPassword,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _busy ? null : _submit(),
                  style: textStyle(FontSize.lg),
                  decoration: InputDecoration(
                    hintText: 'Password from your admin',
                    suffixIcon: TextButton(
                      onPressed: () => setState(() => _showPassword = !_showPassword),
                      child: Text(
                        _showPassword ? 'Hide' : 'Show',
                        style: textStyle(FontSize.md, weight: FontWeight.w800, color: AppColors.brandDark),
                      ),
                    ),
                  ),
                ),
                if (_error != null) ErrorText(_error),
                const SizedBox(height: Space.xs),
                AppButton('Log in', size: ButtonSize.big, busy: _busy, onPressed: _submit),
                // Only development builds may use another server
                if (kDebugMode) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() => _advanced = !_advanced),
                      child: Text(_advanced ? '▾ Advanced' : '▸ Advanced'),
                    ),
                  ),
                  if (_advanced) ...[
                    Text('Server address', style: label),
                    TextField(controller: _server, keyboardType: TextInputType.url, autocorrect: false),
                    TextButton(
                      onPressed: () => _server.text = Storage.defaultServer,
                      child: Text('Reset to default (${Storage.defaultServer})'),
                    ),
                  ],
                ],
                const SizedBox(height: Space.sm),
                Text(
                  'Forgot your password? Ask your admin to reset it.\nVersion ${appVersion()}',
                  textAlign: TextAlign.center,
                  style: textStyle(FontSize.sm, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
