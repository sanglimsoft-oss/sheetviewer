import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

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
          AboutTiles(
            appName: name,
            sourceUrl: AppInfo.sourceUrl,
            organizationUrl: AppInfo.organizationUrl,
            supportEmail: AppInfo.supportEmail,
          ),
        ],
      ),
    );
  }
}
