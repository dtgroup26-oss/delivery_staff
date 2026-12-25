import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/links.dart';
import '../services/version.dart';
import '../state/auth_state.dart';
import '../theme.dart';
import 'ui.dart';

/// Only a secure https link is opened: riders install whatever it points to.
String? _apkUrl(Profile p) => (p.apkUrl?.toLowerCase().startsWith('https://') ?? false) ? p.apkUrl : null;

UpdateState updateStateOf(Profile? p) =>
    p == null ? UpdateState.ok : updateState(appVersion(), latest: p.latestVersion, min: p.minVersion);

/// Covers the whole app when this version is older than the admin's minimum version.
class UpdateRequired extends StatelessWidget {
  const UpdateRequired(this.profile, {super.key});
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final url = _apkUrl(profile);
    final latest = profile.latestVersion == null ? '' : ' (${profile.latestVersion})';
    final body = textStyle(FontSize.lg);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.lg,
            children: [
              Text(
                'Update required',
                textAlign: TextAlign.center,
                style: textStyle(FontSize.xxl, weight: FontWeight.w900),
              ),
              Text(
                'This version (${appVersion()}) is too old. Please install the new version$latest '
                'to keep receiving orders.',
                textAlign: TextAlign.center,
                style: body,
              ),
              if (url != null)
                AppButton('Download update', size: ButtonSize.big, onPressed: () => openLink(url))
              else
                Text('Ask your admin for the new app file.', textAlign: TextAlign.center, style: body),
              Text(
                'After downloading, open the file and tap Install. If asked, allow installing from this source.',
                textAlign: TextAlign.center,
                style: textStyle(FontSize.sm, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tells the rider about a newer version. Can be dismissed until the app restarts.
class UpdateBanner extends StatefulWidget {
  const UpdateBanner({super.key});

  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> {
  static String? _dismissed;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AuthState>().profile;
    if (p == null || updateStateOf(p) != UpdateState.optional || _dismissed == p.latestVersion) {
      return const SizedBox.shrink();
    }
    final url = _apkUrl(p);
    return AppBanner(
      'New app version ${p.latestVersion} is available.',
      tone: BannerTone.info,
      action: 'Download',
      onAction: url == null ? null : () => openLink(url),
      onClose: () => setState(() => _dismissed = p.latestVersion),
    );
  }
}
