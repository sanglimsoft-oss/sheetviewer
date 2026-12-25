import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../data/recent.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    String t(String en, String ko) => korean ? ko : en;
    final name = t(AppInfo.nameEn, AppInfo.nameKo);
    return Scaffold(
      appBar: AppBar(title: Text(t('Settings', '설정'))),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.phone_android),
            title: Text(
              t('Your files stay on this device', '파일은 기기 밖으로 나가지 않습니다'),
            ),
            subtitle: Text(
              t(
                'No account, no upload, no tracking. The recent list keeps only '
                    'file names and positions, not their contents.',
                '계정, 업로드, 추적이 없습니다. 최근 목록에는 파일 이름과 위치만 남고 내용은 저장하지 않습니다.',
              ),
            ),
          ),
          ListTile(
            title: Text(t('Clear recent files', '최근 파일 목록 지우기')),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final done = t('Cleared.', '지웠습니다.');
              await ref.read(recentProvider.notifier).clear();
              messenger.showSnackBar(SnackBar(content: Text(done)));
            },
          ),
          const Divider(),
          ListTile(
            title: Text(t('Source code', '소스 코드')),
            subtitle: const Text(AppInfo.sourceUrl),
            onTap: () => _open(context, Uri.parse(AppInfo.sourceUrl)),
          ),
          ListTile(
            title: Text(t('More open-source apps', '다른 오픈소스 앱')),
            subtitle: const Text(AppInfo.organizationUrl),
            onTap: () => _open(context, Uri.parse(AppInfo.organizationUrl)),
          ),
          ListTile(
            title: Text(t('Contact', '문의')),
            subtitle: const Text(AppInfo.supportEmail),
            onTap: () => _open(
              context,
              Uri(
                scheme: 'mailto',
                path: AppInfo.supportEmail,
                query: 'subject=${Uri.encodeComponent(name)}',
              ),
            ),
          ),
          ListTile(
            title: Text(t('Open-source licenses', '오픈소스 라이선스')),
            onTap: () =>
                showLicensePage(context: context, applicationName: name),
          ),
        ],
      ),
    );
  }

  Future<void> _open(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      opened = false;
    }
    if (!opened) {
      messenger.showSnackBar(
        SnackBar(content: Text(uri.scheme == 'mailto' ? uri.path : '$uri')),
      );
    }
  }
}
