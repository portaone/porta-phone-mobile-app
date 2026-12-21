import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/features/messaging/widgets/attachments/attachment_tile.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// A picture of one pixel, so that the tile has something it can draw.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// A cache that counts who asks it to make a thumbnail, and tells of one made elsewhere.
class _Cache extends AttachmentsRepository {
  _Cache(String root) : super.withLinks(root, AttachmentLinks((ids) async => {}));

  final asked = <String>[];
  final _made = StreamController<String>.broadcast();

  @override
  Stream<String> get thumbnails => _made.stream;

  @override
  Future<File?> ownThumbnail(String id, AttachmentKind kind) async {
    asked.add(id);
    return null;
  }

  /// A thumbnail of [id] comes onto the device, made by what fetches ahead.
  void make(String id) {
    File('$root/$id.thumb')
      ..createSync(recursive: true)
      ..writeAsBytesSync(_png);
    _made.add(id);
  }
}

void main() {
  late Directory root;
  late _Cache cache;

  setUp(() {
    root = Directory.systemTemp.createTempSync('attachment_tile_thumbnail_test_');
    cache = _Cache(root.path);
  });

  tearDown(() {
    cache.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Widget wrap(MessageAttachment attachment) => RepositoryProvider<AttachmentsRepository>.value(
    value: cache,
    child: MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SizedBox.square(
          dimension: 200,
          child: AttachmentTile(attachment: attachment, onOpen: (_) {}),
        ),
      ),
    ),
  );

  testWidgets('a video that came with no thumbnail does not have one made by its tile, and shows it once made', (
    tester,
  ) async {
    const video = MessageAttachment(id: 'v', position: 0, kindName: 'video', statusName: 'ready');

    await tester.pumpWidget(wrap(video));
    await tester.pump();

    // Its thumbnail costs the head of its file: a tile a scroll passes by must not start that.
    expect(cache.asked, isEmpty);
    expect(find.byType(Image), findsNothing);

    await tester.runAsync(() async => cache.make('v'));
    await tester.pump();

    expect(find.byType(Image), findsOneWidget);
    expect(cache.asked, isEmpty);
  });

  testWidgets('a picture that came with none still has one asked for by its tile: it is made of its file', (
    tester,
  ) async {
    const picture = MessageAttachment(id: 'p', position: 0, kindName: 'image', statusName: 'ready');

    await tester.pumpWidget(wrap(picture));
    await tester.pump();

    expect(cache.asked, ['p']);
  });
}
