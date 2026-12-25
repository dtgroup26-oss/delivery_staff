import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/version.dart';
import 'state/auth_state.dart';
import 'state/live_state.dart';
import 'theme.dart';
import 'widgets/ui.dart';
import 'widgets/update.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  FlutterForegroundTask.initCommunicationPort(); // messages from the location service
  await loadAppVersion();
  runApp(const RiderApp());
}

/// Lets a screen know when the rider comes back to it.
final routeObserver = RouteObserver<ModalRoute<void>>();

class RiderApp extends StatefulWidget {
  const RiderApp({super.key});

  @override
  State<RiderApp> createState() => _RiderAppState();
}

class _RiderAppState extends State<RiderApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final _auth = AuthState();
  late final _live = LiveState(_auth, _navigator);

  @override
  void dispose() {
    _live.dispose();
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: _auth),
      ChangeNotifierProvider.value(value: _live),
    ],
    child: MaterialApp(
      title: 'Fresh & Safe Rider',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      navigatorKey: _navigator,
      navigatorObservers: [routeObserver],
      builder: (context, child) => Stack(children: [child!, const _UpdateGate(), const _Toast()]),
      home: const _Root(),
    ),
  );
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) => switch (context.watch<AuthState>().status) {
    AuthStatus.loading => const Scaffold(body: Loading()),
    AuthStatus.signedOut => const LoginScreen(),
    AuthStatus.signedIn => const HomeScreen(),
  };
}

class _UpdateGate extends StatelessWidget {
  const _UpdateGate();

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AuthState>().profile;
    return p != null && updateStateOf(p) == UpdateState.required
        ? Positioned.fill(child: UpdateRequired(p))
        : const SizedBox.shrink();
  }
}

class _Toast extends StatelessWidget {
  const _Toast();

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveState>();
    if (live.toast == null) return const SizedBox.shrink();
    return Positioned(
      left: Space.lg,
      right: Space.lg,
      bottom: MediaQuery.viewPaddingOf(context).bottom + MediaQuery.viewInsetsOf(context).bottom + Space.xl,
      child: Material(
        color: AppColors.text,
        elevation: 8,
        borderRadius: BorderRadius.circular(Corner.md),
        child: InkWell(
          onTap: live.hideToast,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: Space.lg),
            child: Text(
              live.toast!,
              textAlign: TextAlign.center,
              style: textStyle(FontSize.md, weight: FontWeight.w600, color: AppColors.white),
            ),
          ),
        ),
      ),
    );
  }
}
