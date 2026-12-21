import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/models/attachment_checks.dart';
import 'package:webtrit_phone/features/messaging/models/notifications.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

void main() {
  late BuildContext context;

  Future<void> pumpContext(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (inner) {
            context = inner;
            return const SizedBox();
          },
        ),
      ),
    );
  }

  testWidgets('a file too long to send is said apart from a recording too long to send', (tester) async {
    await pumpContext(tester);

    expect(
      const AttachmentRefusedNotification(AttachmentRefusal.tooLong).l10n(context),
      'The file is too long to send',
    );
    expect(
      const AttachmentRefusedNotification(AttachmentRefusal.tooLong, recorded: true).l10n(context),
      'The recording is too long to send',
    );
    // Other reasons read the same whatever the file is.
    expect(
      const AttachmentRefusedNotification(AttachmentRefusal.tooLarge, recorded: true).l10n(context),
      const AttachmentRefusedNotification(AttachmentRefusal.tooLarge).l10n(context),
    );
  });
}
