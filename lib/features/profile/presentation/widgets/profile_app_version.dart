import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Displays the version reported by the installed package, not by app content.
class ProfileAppVersion extends StatefulWidget {
  const ProfileAppVersion({super.key, this.style});

  final TextStyle? style;

  @override
  State<ProfileAppVersion> createState() => _ProfileAppVersionState();
}

class _ProfileAppVersionState extends State<ProfileAppVersion> {
  static const _channel = MethodChannel('tmjapp/app_version');
  late final Future<String?> _label = _readPackageVersion();

  Future<String?> _readPackageVersion() async {
    try {
      final info =
          await _channel.invokeMapMethod<String, String>('readVersion');
      final version = info?['version']?.trim() ?? '';
      final build = info?['buildNumber']?.trim() ?? '';
      if (version.isEmpty) return null;
      return build.isEmpty
          ? 'v$version (build indisponível)'
          : 'v$version (build $build)';
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: _label,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox.shrink();
          }
          return Text(snapshot.data ?? 'Versão indisponível',
              style: widget.style);
        },
      );
}
