import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../services/links.dart';
import '../services/location.dart';
import '../services/location_queue.dart';
import '../services/storage.dart';
import '../services/version.dart';
import '../state/auth_state.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import '../widgets/update.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with WidgetsBindingObserver {
  static const _always = 'Allowed all the time';
  String _location = '', _server = '';
  int _waiting = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _read();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _read(); // back from the phone's settings
  }

  Future<void> _read() async {
    final location = await Location.allowedAlways
        ? _always
        : await Location.allowed
        ? 'Only while using the app'
        : 'Not allowed';
    final waiting = await LocationQueue.count();
    final server = await Storage.server();
    if (!mounted) return;
    setState(() {
      _location = location;
      _waiting = waiting;
      _server = server;
    });
  }

  Future<void> _logout() async {
    final auth = context.read<AuthState>();
    final yes = await ask(
      context,
      title: 'Log out?',
      text: 'You will go offline and stop getting orders.',
      yes: 'Log out',
      danger: true,
    );
    if (!yes || !mounted) return;
    setState(() => _busy = true);
    await auth.logout();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AuthState>().profile;
    final vehicle = [p?.vehicleType, p?.vehicleNumber].nonNulls.join(' · ');
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: PageList(
        children: [
          if (updateStateOf(p) == UpdateState.optional) const UpdateBanner(),
          AppCard(
            children: [
              Text(p?.name ?? '–', style: textStyle(FontSize.xxl, weight: FontWeight.w900)),
              Text(p?.phone ?? '', style: textStyle(FontSize.lg)),
              DetailRow('Vehicle', vehicle.isEmpty ? '–' : vehicle),
              DetailRow('Store', p?.outlet?.name ?? '–'),
              DetailRow('Status', p?.isOnline ?? false ? 'Online' : 'Offline'),
            ],
          ),
          if (p != null && p.documents.isNotEmpty)
            AppCard(
              children: [
                const SectionLabel('DOCUMENTS'),
                for (final d in p.documents)
                  DetailRow(
                    d.document,
                    d.expired ? 'Expired ${d.expiry}' : '${d.expiry} (${d.daysLeft} days)',
                    danger: d.needsAttention,
                  ),
              ],
            ),
          AppCard(
            children: [
              const SectionLabel('PHONE SETTINGS'),
              DetailRow('Location', _location, danger: _location != _always),
              if (_waiting > 0) DetailRow('Location points waiting', '$_waiting'),
              const AppButton(
                'App settings (location, notifications)',
                look: ButtonLook.outline,
                size: ButtonSize.small,
                onPressed: openAppSettings,
              ),
              const AppButton(
                'Battery optimisation',
                look: ButtonLook.outline,
                size: ButtonSize.small,
                onPressed: openBatterySettings,
              ),
              Text(
                'For orders to ring with the screen off: Location → “Allow all the time”, Notifications → on, '
                'Battery → “Don’t optimise” / “Unrestricted”.',
                style: textStyle(FontSize.sm, color: AppColors.textMuted),
              ),
            ],
          ),
          AppCard(
            children: [
              const SectionLabel('APP'),
              DetailRow('Version', appVersion()),
              if (p?.latestVersion != null) DetailRow('Latest', p!.latestVersion!),
              if (kDebugMode) DetailRow('Server', _server),
            ],
          ),
          AppButton('Log out', look: ButtonLook.danger, busy: _busy, onPressed: _logout),
        ],
      ),
    );
  }
}
