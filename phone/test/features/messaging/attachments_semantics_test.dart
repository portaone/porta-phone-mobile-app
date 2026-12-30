import 'dart:async';
import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:drift/native.dart';
import 'package:http/testing.dart';
import 'package:mime/mime.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/features/messaging/models/animated_picture.dart';
import 'package:webtrit_phone/features/messaging/widgets/attachments/zoomable_picture.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/compose_bar.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/compose_controller.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/utils.dart';

import '../../helpers/helpers.dart';
import 'attachments_fixtures.dart';

/// Stands for the system pickers: it hands over [files], and counts the asks.
class _FakePicker implements AttachmentPicker {
  List<PickedFile> files = [];
  int mediaAsked = 0;
  int forgotten = 0;

  /// What the gallery throws instead of opening, as one with its permission
  /// refused does.
  Object? mediaFailure;

  @override
  Future<List<PickedFile>> pickMedia() async {
    mediaAsked++;
    if (mediaFailure case final failure?) throw failure;
    return files;
  }

  @override
  Future<List<PickedFile>> pickFiles() async => files;

  int cameraAsked = 0;

  @override
  Future<PickedFile?> takePhoto() async {
    cameraAsked++;
    return files.firstOrNull;
  }

  @override
  Future<PickedFile?> recordVideo({Duration? maxDuration}) async {
    cameraAsked++;
    return files.firstOrNull;
  }

  @override
  Future<void> forget() async => forgotten++;
}

class _MockAppPermissions extends Mock implements AppPermissions {}

class _MockCallBloc extends MockBloc<CallEvent, CallState> implements CallBloc {}

class _MockFeatureAccess extends Mock implements FeatureAccess {}

class _MockContactsRepository extends Mock implements ContactsRepository {}

/// Stands for what the contacts section remembers: the address book it was
/// left on, and how many times something was written to it.
class _RememberedSourceType implements ActiveContactsListRepository {
  _RememberedSourceType(this._value);

  final ContactSourceType _value;
  int writes = 0;

  @override
  ContactSourceType getSourceType({ContactSourceType defaultValue = ContactSourceType.external}) => _value;

  @override
  Future<void> setSourceType(ContactSourceType value) async => writes++;

  @override
  bool getFavoritesPicked({bool defaultValue = false}) => false;

  @override
  Future<void> setFavoritesPicked(bool value) async => writes++;

  @override
  Future<void> clear() async => writes++;
}

/// Stands for the platform reading a picked file: it reads nothing, and
/// tells of a sound that it lasts a minute and of a video that it lasts
/// [videoMs].
class _FakePreparer implements AttachmentPreparer {
  /// Names of the sounds the device cannot convert.
  final unconvertible = <String>{};

  /// Names of the files the platform cannot read at all: the app's copies,
  /// `source.<ext>`.
  final unreadable = <String>{};

  int videoMs = 10000;

  @override
  Future<AttachmentFacts> inspect(AttachmentKind kind, File source) async {
    if (unreadable.contains(source.uri.pathSegments.last)) throw const AttachmentNotPrepared('not_decoded');
    return switch (kind) {
      AttachmentKind.audio => const AttachmentFacts(durationMs: 60000),
      AttachmentKind.video => AttachmentFacts(durationMs: videoMs),
      // Whether a picture moves is read from its bytes, as the platform's own does.
      AttachmentKind.image => AttachmentFacts(contentType: AnimatedPicture.contentTypeOf(source.readAsBytesSync())),
      _ => const AttachmentFacts(),
    };
  }

  @override
  Future<bool> canConvertSound(File source) async => !unconvertible.contains(source.uri.pathSegments.last);

  @override
  Future<File?> thumbnailOfPicture(File source, File target) async => null;

  @override
  Future<File?> thumbnailOfVideoLink(Uri link, File target) async => null;

  @override
  Future<File?> thumbnailOfVideo(File source, File target) async => null;

  @override
  Future<PreparedAttachment> prepare(
    AttachmentKind kind,
    File source,
    Directory folder, {
    required AttachmentTarget target,
    String? contentType,
    void Function(double progress)? onProgress,
    Future<void>? cancel,
  }) => throw UnimplementedError();
}

/// Stands for the other apps of the device: it notes what was opened, kept
/// in the gallery and handed over.
class _FakeActions implements AttachmentActions {
  final opened = <String>[];
  final saved = <String>[];
  final shared = <String>[];

  @override
  Future<bool> open(File file, MessageAttachment attachment) async {
    opened.add(attachment.id);
    return true;
  }

  @override
  Future<void> share(File file, MessageAttachment attachment) async => shared.add(attachment.id);

  @override
  Future<void> shareAll(List<(File, MessageAttachment)> files) async {}

  @override
  Future<void> shareReady(List<MessageAttachment> attachments, Future<File> Function(String id) fetch) async {}

  @override
  Future<bool> saveToGallery(File file, MessageAttachment attachment) async {
    saved.add(attachment.id);
    return true;
  }
}

/// Stands for the player of a video: its state is set by the test, and it
/// notes what it was asked to do.
class _FakePlayer extends AttachmentMediaPlayer {
  int opens = 0;
  final sought = <Duration>[];

  @override
  bool isReady = false;

  @override
  bool isPlaying = false;

  @override
  bool isBuffering = false;

  @override
  bool isEnded = false;

  @override
  Duration position = Duration.zero;

  @override
  Duration? duration;

  @override
  double? aspectRatio;

  @override
  bool hasPicture = true;

  @override
  Object? error;

  void change(void Function() to) {
    to();
    notifyListeners();
  }

  @override
  Future<void> open({bool autoPlay = true}) async {
    opens++;
    change(() {
      error = null;
      isReady = true;
      isPlaying = autoPlay;
      aspectRatio = 16 / 9;
      duration = const Duration(seconds: 42);
    });
  }

  @override
  Future<void> play() async => change(() => isPlaying = true);

  @override
  Future<void> pause() async => change(() => isPlaying = false);

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> seek(Duration position) async => sought.add(position);

  @override
  Widget buildView(BuildContext context) => const ColoredBox(color: Color(0xFF000000));
}

/// Waits, a bounded while, for [done]: what it waits for is real work - a
/// file written or removed, a download - which fake time does not move, so a
/// fixed pause would be too short on a slow run and long on every other one.
Future<void> waitFor(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

/// A cache whose own thumbnails are made at once, from a file that is here:
/// the making itself is the repository's, tested with it; here the tile is.
class _MadeThumbnails extends AttachmentsRepository {
  _MadeThumbnails(String root)
    : super.withLinks(
        root,
        (ids) async => {
          for (final id in ids)
            id: AttachmentLink(
              url: 'https://core.example/a/$id?token=t',
              thumbnailUrl: null,
              expiresAt: DateTime.now().add(const Duration(hours: 1)),
            ),
        },
        httpClient: MockClient((request) async => http.Response.bytes([1], 200)),
      );

  @override
  Future<File?> ownThumbnail(String id, AttachmentKind kind) {
    if (file(id) == null) return SynchronousFuture(null);
    return SynchronousFuture(File('$root/$id.thumb')..writeAsBytesSync([7]));
  }
}

void main() {
  setUpAll(() => registerFallbackValue(const CallControlEvent.started(video: false)));

  late Directory root;
  late AppDatabase db;
  late AttachmentsOutboxRepository storage;
  late AttachmentsRepository cache;
  late _FakePicker picker;
  late _FakeActions actions;
  late _MockAppPermissions permissions;

  const limits = AttachmentsInfo(kinds: ['image', 'video', 'contact']);

  /// A cache whose downloads are answered by [status]; links are always given.
  AttachmentsRepository cacheAnswering(int status) => AttachmentsRepository.withLinks(
    '${root.path}/cache',
    (ids) async => {
      for (final id in ids)
        id: AttachmentLink(
          url: 'https://core.example/a/$id?token=t',
          thumbnailUrl: 'https://core.example/a/$id/thumbnail?token=t',
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
        ),
    },
    httpClient: MockClient((request) async => http.Response('{}', status)),
  );

  setUp(() {
    root = Directory.systemTemp.createTempSync('attachments_semantics_test_');
    db = AppDatabase(NativeDatabase.memory());
    cache = cacheAnswering(404);
    storage = attachmentsOutboxRepositoryAt(db, '${root.path}/outbox', cache);
    picker = _FakePicker();
    actions = _FakeActions();
    permissions = _MockAppPermissions();
    when(() => permissions.requestCameraPermission()).thenAnswer((_) async => PermissionStatus.granted);
    when(() => permissions.requestMicrophonePermission()).thenAnswer((_) async => PermissionStatus.granted);
  });

  tearDown(() async {
    cache.dispose();
    await db.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  final preparer = _FakePreparer();

  Widget wrap(Widget child) => MultiRepositoryProvider(
    providers: [
      RepositoryProvider<AttachmentsOutboxRepository>.value(value: storage),
      RepositoryProvider<AttachmentsRepository>.value(value: cache),
      RepositoryProvider<AttachmentPicker>.value(value: picker),
      RepositoryProvider<AttachmentPreparer>.value(value: preparer),
      RepositoryProvider<AttachmentActions>.value(value: actions),
      RepositoryProvider<AppPermissions>.value(value: permissions),
    ],
    child: MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: child),
      ),
    ),
  );

  ComposeAttachment picked(String id) => ComposeAttachment(
    id: id,
    kind: AttachmentKind.image,
    fileName: '$id.jpg',
    sourcePath: '$id/source.jpg',
    file: File('${root.path}/outbox/$id/source.jpg'),
    size: 1,
  );

  MessageAttachment attachment(String id, {String kind = 'image', String status = 'ready'}) => MessageAttachment(
    id: id,
    position: 0,
    kindName: kind,
    statusName: status,
    fileName: 'report.pdf',
    thumbnailContentType: 'image/jpeg',
    thumbnailWidth: 320,
    thumbnailHeight: 240,
  );

  OutboxAttachment file({OutboxAttachmentStage? stage, double? progress, String? failure, String? attachmentId}) =>
      OutboxAttachment(
        id: 'f1',
        position: 0,
        kind: AttachmentKind.image,
        sourcePath: 'f1/source.jpg',
        stage: stage,
        progress: progress,
        failure: failure,
        attachmentId: attachmentId,
        createdAt: DateTime(2026, 12, 17),
      );

  group('the compose bar', () {
    testWidgets('has no attach control where the conversation carries no files', (tester) async {
      final compose = ComposeController();
      addTearDown(compose.dispose);

      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () {})));

      expect(find.bySemanticsIdentifier(messageAttachId), findsNothing);
      expect(find.bySemanticsIdentifier(messagePickedFilesId), findsNothing);
    });

    testWidgets('the attach control is a named button that offers the sources the conversation takes', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);

      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () {}, attachments: limits)));

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachId)),
        isSemantics(label: 'Attach a file', identifier: messageAttachId, isButton: true, hasTapAction: true),
      );
      expect(tester.getSize(find.byIcon(Icons.attach_file).hitTestable()).shortestSide, greaterThan(0));

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();

      expect(find.bySemanticsIdentifier(messageAttachMenuId), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachGalleryId)),
        isSemantics(label: 'Photos and videos', identifier: messageAttachGalleryId, hasTapAction: true),
      );
      expect(find.bySemanticsIdentifier(messageAttachCameraPhotoId), findsOneWidget);
      expect(find.bySemanticsIdentifier(messageAttachCameraVideoId), findsOneWidget);
      expect(find.bySemanticsIdentifier(messageAttachContactId), findsOneWidget);
      // No kind a file picked as it is could go as is taken here.
      expect(find.bySemanticsIdentifier(messageAttachFileId), findsNothing);

      handle.dispose();
    });

    group('a contact', () {
      Contact contact(int id, String name, ContactSourceType sourceType) => Contact(
        id: id,
        sourceType: sourceType,
        kind: ContactKind.visible,
        firstName: name,
        phones: [ContactPhone(id: id, number: '100$id', label: 'number', favorite: false)],
      );

      /// The bar in an installation whose contacts section offers
      /// [sourceTypes] (none: it has no such section) and was left on
      /// [remembered], with Alice in the phone and Bob in the directory.
      Widget barWithContacts(
        ComposeController compose, {
        required List<ContactSourceType> sourceTypes,
        required ActiveContactsListRepository remembered,
      }) {
        final featureAccess = _MockFeatureAccess();
        when(() => featureAccess.bottomMenuConfig).thenReturn(
          BottomMenuConfig(
            tabs: [
              if (sourceTypes.isNotEmpty)
                ContactsBottomMenuTab(
                  enabled: true,
                  initial: false,
                  titleL10n: 'main_BottomNavigationBarItemLabel_contacts',
                  icon: Icons.contacts,
                  contactSourceTypes: sourceTypes,
                  layout: const ContactsTabbedLayout(),
                ),
            ],
          ),
        );
        final contacts = _MockContactsRepository();
        when(() => contacts.watchContacts('', ContactSourceType.local))
            .thenAnswer((_) => Stream.value([contact(1, 'Alice', ContactSourceType.local)]));
        when(() => contacts.watchContacts('', ContactSourceType.external))
            .thenAnswer((_) => Stream.value([contact(2, 'Bob', ContactSourceType.external)]));

        return MultiRepositoryProvider(
          providers: [
            RepositoryProvider<FeatureAccess>.value(value: featureAccess),
            RepositoryProvider<ActiveContactsListRepository>.value(value: remembered),
            RepositoryProvider<ContactsRepository>.value(value: contacts),
          ],
          child: wrap(
            PresenceViewParams(
              hybridPresenceSupport: false,
              blfViaSipSupport: false,
              presenceViaSipSupport: false,
              child: ComposeBar(compose: compose, onSend: () {}, attachments: limits),
            ),
          ),
        );
      }

      Future<void> openContacts(WidgetTester tester) async {
        await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
        await tester.pumpAndSettle();
        await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachContactId));
        await tester.pumpAndSettle();
      }

      testWidgets('is chosen from one address book of the contacts section at a time, the one it was left on first', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final compose = ComposeController();
        addTearDown(compose.dispose);
        final remembered = _RememberedSourceType(ContactSourceType.local);

        await tester.pumpWidget(
          barWithContacts(
            compose,
            sourceTypes: const [ContactSourceType.external, ContactSourceType.local],
            remembered: remembered,
          ),
        );
        await openContacts(tester);

        expect(
          tester.getSemantics(find.bySemanticsIdentifier(contactsSourcePickerId)),
          isSemantics(
            label: 'Contact source\nYour phone',
            identifier: contactsSourcePickerId,
            isButton: true,
            hasTapAction: true,
          ),
        );
        expect(find.text('Alice'), findsOneWidget);
        expect(find.text('Bob'), findsNothing);

        await tapViaSemantics(tester, find.bySemanticsIdentifier(contactsSourcePickerId));
        await tester.pumpAndSettle();
        await tapViaSemantics(tester, find.text('Cloud PBX').last);
        await tester.pumpAndSettle();

        expect(find.text('Bob'), findsOneWidget);
        expect(find.text('Alice'), findsNothing);

        await tapViaSemantics(tester, find.text('Bob'));
        await waitFor(tester, () => picker.forgotten > 0);
        await tester.pumpAndSettle();

        expect(compose.attachments.single.kind, AttachmentKind.contact);
        expect(compose.attachments.single.fileName, 'Bob.vcf');
        // The switch of the dialog is for this one choice: the contacts
        // section opens where it was left.
        expect(remembered.writes, 0);

        handle.dispose();
      });

      testWidgets('is chosen with no switch where there is one address book, or no contacts section at all', (
        tester,
      ) async {
        for (final (sourceTypes, listed, absent) in [
          (const [ContactSourceType.local], 'Alice', 'Bob'),
          // Without a contacts section the directory is listed, as the other
          // choosers of a contact do.
          (const <ContactSourceType>[], 'Bob', 'Alice'),
        ]) {
          final compose = ComposeController();
          addTearDown(compose.dispose);

          await tester.pumpWidget(
            barWithContacts(
              compose,
              sourceTypes: sourceTypes,
              // What was remembered is not on offer here.
              remembered: _RememberedSourceType(
                sourceTypes.isEmpty ? ContactSourceType.local : ContactSourceType.external,
              ),
            ),
          );
          final handle = tester.ensureSemantics();
          await openContacts(tester);

          expect(find.bySemanticsIdentifier(contactsSourcePickerId), findsNothing, reason: '$sourceTypes');
          expect(find.text(listed), findsOneWidget, reason: '$sourceTypes');
          expect(find.text(absent), findsNothing, reason: '$sourceTypes');

          await tapViaSemantics(tester, find.text('Cancel'));
          await tester.pumpAndSettle();
          handle.dispose();

          expect(compose.attachments, isEmpty, reason: '$sourceTypes');
        }
      });
    });

    testWidgets('taking a photo asks for the camera alone, and without it opens nothing and says so', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      final notices = <MessagingNotification>[];
      Future<void> takePhoto() async {
        await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
        await tester.pumpAndSettle();
        await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachCameraPhotoId));
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        wrap(ComposeBar(compose: compose, onSend: () {}, attachments: limits, onNotify: notices.add)),
      );
      await takePhoto();

      expect(picker.cameraAsked, 1);
      verify(() => permissions.requestCameraPermission()).called(1);
      verifyNever(() => permissions.requestMicrophonePermission());
      verifyNever(() => permissions.request());

      when(() => permissions.requestCameraPermission()).thenAnswer((_) async => PermissionStatus.denied);
      await takePhoto();

      expect(picker.cameraAsked, 1);
      expect(notices.single, isA<CameraDeniedNotification>());

      handle.dispose();
    });

    testWidgets('recording a video asks for the camera and the microphone, and goes on without the microphone', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      when(() => permissions.requestMicrophonePermission()).thenAnswer((_) async => PermissionStatus.denied);

      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () {}, attachments: limits)));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachCameraVideoId));
      await tester.pumpAndSettle();

      verifyInOrder([() => permissions.requestCameraPermission(), () => permissions.requestMicrophonePermission()]);
      verifyNever(() => permissions.request());
      // The system camera records with its own microphone: the entry is not held back.
      expect(picker.cameraAsked, 1);

      handle.dispose();
    });

    testWidgets('a picture is taken as one that moves by its bytes, whatever its name says', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      const webpHead = [
        0x52,
        0x49,
        0x46,
        0x46,
        0x40,
        0,
        0,
        0,
        0x57,
        0x45,
        0x42,
        0x50,
        0x56,
        0x50,
        0x38,
        0x58,
        10,
        0,
        0,
        0,
      ];
      PickedFile named(String name, List<int> bytes) => PickedFile(
        name: name,
        read: () => Stream.value(bytes),
        kind: AttachmentKind.image,
        contentType: lookupMimeType(name),
      );
      picker.files = [
        // Named as a keyboard of GIFs names it, and a WebP that moves.
        named('party.gif', [...webpHead, 0x02]),
        // A WebP that does not: it will be made a JPEG, and is not counted as going as it came.
        named('photo.webp', [...webpHead, 0x00]),
        named('real.jpg', 'GIF89a'.codeUnits),
        named('plain.jpg', const [1]),
      ];

      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () {}, attachments: limits)));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachGalleryId));
      await waitFor(tester, () => picker.forgotten > 0);

      expect(
        {for (final attachment in compose.attachments) attachment.fileName: attachment.contentType},
        {'party.gif': 'image/webp', 'photo.webp': null, 'real.jpg': 'image/gif', 'plain.jpg': 'image/jpeg'},
      );

      handle.dispose();
    });

    testWidgets('a file the platform cannot read, and a video too long, are said and not kept', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      final notices = <MessagingNotification>[];
      const video = AttachmentsInfo(kinds: ['image', 'video'], maxVideoDurationMs: 60000);
      // The preparer reads the app's copy, which is named source.<ext>.
      preparer
        ..unreadable.add('source.jpg')
        ..videoMs = 60001;
      // The preparer is shared by every test of the file.
      addTearDown(() {
        preparer
          ..unreadable.clear()
          ..videoMs = 10000;
      });
      picker.files = [
        PickedFile(name: 'bad.jpg', read: () => Stream.value([1]), kind: AttachmentKind.image),
        PickedFile(name: 'clip.mp4', read: () => Stream.value([2]), kind: AttachmentKind.video),
      ];

      await tester.pumpWidget(
        wrap(ComposeBar(compose: compose, onSend: () {}, attachments: video, onNotify: notices.add)),
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachGalleryId));
      // The bar is through with the pick when it lets the picker's copies go.
      await waitFor(tester, () => picker.forgotten > 0);

      expect(notices, [
        isA<AttachmentRefusedNotification>().having((n) => n.refusal, 'refusal', AttachmentRefusal.tooLong),
        isA<AttachmentUnreadableNotification>(),
      ]);
      expect(compose.attachments, isEmpty);
      expect(find.bySemanticsIdentifier(messagePickedFilesId), findsNothing);
      // The app's copies of both went with them.
      final outbox = Directory('${root.path}/outbox');
      expect(outbox.existsSync() ? outbox.listSync() : const <FileSystemEntity>[], isEmpty);

      handle.dispose();
    });

    testWidgets('a gallery that cannot open is said as a file that cannot be read', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      final notices = <MessagingNotification>[];
      picker.mediaFailure = StateError('no access to the photos');

      await tester.pumpWidget(
        wrap(ComposeBar(compose: compose, onSend: () {}, attachments: limits, onNotify: notices.add)),
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachGalleryId));
      await waitFor(tester, () => notices.isNotEmpty);

      expect(notices, [isA<AttachmentUnreadableNotification>()]);
      expect(picker.mediaAsked, 1);
      // Nothing was handed over, so there is nothing of the picker's to let go.
      expect(picker.forgotten, 0);
      expect(compose.attachments, isEmpty);

      handle.dispose();
    });

    testWidgets('what is picked becomes the app\'s own copy in the message being written', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      final notices = <MessagingNotification>[];
      picker.files = [
        PickedFile(name: 'a.jpg', read: () => Stream.value([1, 2, 3]), kind: AttachmentKind.image),
        PickedFile(name: 'song.mp3', read: () => Stream.value([4]), kind: AttachmentKind.audio),
      ];

      await tester.pumpWidget(
        wrap(ComposeBar(compose: compose, onSend: () {}, attachments: limits, onNotify: notices.add)),
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachGalleryId));
      // Copying a file is real work, done in steps between which the bar goes
      // on. The bar is through with what was picked - the first file taken,
      // the second refused - when it lets the picker's copies go, which is
      // the last thing it does: waited for itself, not for a count of pumps.
      for (var i = 0; i < 200 && picker.forgotten == 0; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }

      expect(picker.mediaAsked, 1);
      // The picker's own copies are let go once the app has its own.
      expect(picker.forgotten, 1);
      final taken = compose.attachments.single;
      expect(taken.fileName, 'a.jpg');
      expect(taken.file.readAsBytesSync(), [1, 2, 3]);
      // The sound is of a kind this conversation does not take: said, and not copied.
      expect(notices, [isA<AttachmentRefusedNotification>()]);
      expect((notices.single as AttachmentRefusedNotification).refusal, AttachmentRefusal.kindNotAllowed);
      expect(Directory('${root.path}/outbox').listSync(), hasLength(1));

      handle.dispose();
    });

    testWidgets('a file whose copy fails is said as one that cannot be read, and the files after it are still taken', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      final notices = <MessagingNotification>[];
      picker.files = [
        PickedFile(name: 'a.jpg', read: () => Stream.value([1, 2, 3]), kind: AttachmentKind.image),
        PickedFile(
          name: 'b.jpg',
          // A part is written, and then the device has no room left.
          read: () async* {
            yield [4, 5];
            throw const FileSystemException('No space left on device');
          },
          kind: AttachmentKind.image,
        ),
        PickedFile(name: 'c.jpg', read: () => Stream.value([6]), kind: AttachmentKind.image),
      ];

      await tester.pumpWidget(
        wrap(ComposeBar(compose: compose, onSend: () {}, attachments: limits, onNotify: notices.add)),
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachGalleryId));
      for (var i = 0; i < 200 && picker.forgotten == 0; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }

      expect(picker.forgotten, 1);
      expect(compose.attachments.map((file) => file.fileName), ['a.jpg', 'c.jpg']);
      expect(notices, [isA<AttachmentUnreadableNotification>()]);
      // Nothing of the copy that failed is left.
      expect(Directory('${root.path}/outbox').listSync(), hasLength(2));

      handle.dispose();
    });

    testWidgets('nothing is sent while picked files are still being copied', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      final second = StreamController<List<int>>();
      var sent = 0;
      picker.files = [
        PickedFile(name: 'a.jpg', read: () => Stream.value([1, 2, 3]), kind: AttachmentKind.image),
        PickedFile(name: 'b.jpg', read: () => second.stream, kind: AttachmentKind.image),
      ];

      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () => sent++, attachments: limits)));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachGalleryId));
      // The first file is in the bar, the second is on its way.
      for (var i = 0; i < 200 && compose.attachments.isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(compose.attachments, hasLength(1));
      // The arrow comes in; not settled, since the mark of the copy runs on.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      // The arrow is there, since there is a file to send, and it is off.
      final arrow = find.bySemanticsIdentifier(messageSendId);
      expect(tester.getSemantics(arrow).getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      await tester.tap(find.byIcon(Icons.send), warnIfMissed: false);
      await tester.pump();
      expect(sent, 0);

      second.add(const [4]);
      unawaited(second.close());
      for (var i = 0; i < 200 && picker.forgotten == 0; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(compose.attachments, hasLength(2));

      await tapViaSemantics(tester, arrow);
      expect(sent, 1);

      handle.dispose();
    });

    // An SMS or a group: one MMS, bound by the size of the whole message.
    const mms = AttachmentsInfo(kinds: ['image', 'document'], maxCount: 2, maxMessageSize: 10);

    /// Picks from the gallery and waits for the bar to have said something:
    /// copying a file is real work, done in steps between which the bar goes on.
    Future<void> pickAndWait(WidgetTester tester, List<MessagingNotification> notices) async {
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachGalleryId));
      for (var i = 0; i < 60 && notices.isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    ComposeAttachment document(String id, int size) {
      final file = File('${root.path}/outbox/$id/source.pdf')
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(size, 1));
      return ComposeAttachment(
        id: id,
        kind: AttachmentKind.document,
        fileName: '$id.pdf',
        sourcePath: '$id/source.pdf',
        file: file,
        size: size,
      );
    }

    testWidgets('where a whole message has a size, a file that does not fit one alone is refused at the pick', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final notices = <MessagingNotification>[];
      final compose = ComposeController()..addAttachment(document('a', 6));
      addTearDown(compose.dispose);
      picker.files = [
        PickedFile(name: 'b.pdf', read: () => Stream.value(List.filled(11, 2)), kind: AttachmentKind.document),
      ];

      await tester.pumpWidget(
        wrap(ComposeBar(compose: compose, onSend: () {}, attachments: mms, onNotify: notices.add)),
      );
      await pickAndWait(tester, notices);

      expect((notices.single as AttachmentRefusedNotification).refusal, AttachmentRefusal.tooLarge);
      expect(compose.attachments.map((a) => a.id), ['a']);
      // The refused file is not kept on the device.
      expect(Directory('${root.path}/outbox').listSync().map((e) => e.path.split('/').last), ['a']);

      handle.dispose();
    });

    testWidgets('where a whole message has a size, files that fit it only apart are taken all the same', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final notices = <MessagingNotification>[];
      final compose = ComposeController()..addAttachment(document('a', 6));
      addTearDown(compose.dispose);
      // Alone it fits; with the six bytes picked before, only a second message would hold it.
      picker.files = [
        PickedFile(name: 'b.pdf', read: () => Stream.value(List.filled(5, 2)), kind: AttachmentKind.document),
      ];

      await tester.pumpWidget(
        wrap(ComposeBar(compose: compose, onSend: () {}, attachments: mms, onNotify: notices.add)),
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachGalleryId));
      for (var i = 0; i < 60 && compose.attachments.length < 2; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }

      expect(notices, isEmpty);
      expect(compose.attachments.map((a) => a.fileName), ['a.pdf', 'b.pdf']);
      expect(compose.attachments.last.size, 5);

      handle.dispose();
    });

    testWidgets('where a whole message has a size, a sound the device cannot convert is refused at the pick', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final notices = <MessagingNotification>[];
      final compose = ComposeController();
      addTearDown(compose.dispose);
      const sounds = AttachmentsInfo(kinds: ['audio'], maxCount: 10, maxMessageSize: 500000);
      // The app's copy of a picked file is named `source` with its extension.
      preparer.unconvertible.add('source.wma');
      addTearDown(preparer.unconvertible.clear);
      picker.files = [
        PickedFile(name: 'old.wma', read: () => Stream.value([1, 2]), kind: AttachmentKind.audio),
        PickedFile(name: 'song.mp3', read: () => Stream.value([3, 4]), kind: AttachmentKind.audio),
      ];

      await tester.pumpWidget(
        wrap(ComposeBar(compose: compose, onSend: () {}, attachments: sounds, onNotify: notices.add)),
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachFileId));
      for (var i = 0; i < 60 && (notices.isEmpty || compose.attachments.isEmpty); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }

      // Refused though its two bytes would fit as they are: such a message
      // carries sound only converted.
      expect((notices.single as AttachmentRefusedNotification).refusal, AttachmentRefusal.formatNotSupported);
      expect(notices.single.l10n(tester.element(find.byType(ComposeBar))), 'This audio format is not supported here');
      expect(compose.attachments.map((a) => a.fileName), ['song.mp3']);
      expect(Directory('${root.path}/outbox').listSync(), hasLength(1));

      // A chat takes the same file as it is, and asks nothing of the device.
      final inChat = ComposeController();
      addTearDown(inChat.dispose);
      notices.clear();
      picker.files = [
        PickedFile(name: 'old.wma', read: () => Stream.value([1, 2]), kind: AttachmentKind.audio),
      ];
      await tester.pumpWidget(
        wrap(
          ComposeBar(
            compose: inChat,
            onSend: () {},
            attachments: const AttachmentsInfo(kinds: ['audio'], maxCount: 10),
            onNotify: notices.add,
          ),
        ),
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachFileId));
      for (var i = 0; i < 60 && inChat.attachments.isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(inChat.attachments.map((a) => a.fileName), ['old.wma']);
      expect(notices, isEmpty);

      handle.dispose();
    });

    testWidgets('files that do not fit one message go as several only once the user has agreed', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController()
        ..addAttachment(document('a', 6))
        ..addAttachment(document('b', 6))
        ..addAttachment(document('c', 3));
      addTearDown(compose.dispose);
      var sent = 0;

      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () => sent++, attachments: mms)));
      await tester.pumpAndSettle();

      // Asked, not done: a and b do not fit ten bytes together.
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageSendId));
      await tester.pumpAndSettle();
      expect(sent, 0);
      expect(find.text('Send as 2 messages?'), findsOneWidget);
      expect(find.text('These files do not fit in one message.'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(confirmDialogYesButtonId)),
        isSemantics(label: 'Send', identifier: confirmDialogYesButtonId, isButton: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(confirmDialogNoButtonId)),
        isSemantics(label: 'Cancel', identifier: confirmDialogNoButtonId, isButton: true, hasTapAction: true),
      );

      // Refused: nothing is sent, and everything picked stays in the bar.
      await tapViaSemantics(tester, find.bySemanticsIdentifier(confirmDialogNoButtonId));
      await tester.pumpAndSettle();
      expect(sent, 0);
      expect(compose.attachments.map((a) => a.id), ['a', 'b', 'c']);
      expect(find.text('Send as 2 messages?'), findsNothing);

      // Agreed: the message goes on to who sends it.
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageSendId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(confirmDialogYesButtonId));
      await tester.pumpAndSettle();
      expect(sent, 1);

      handle.dispose();
    });

    testWidgets('files that fit one message are sent with no question, and so is a chat whatever their number', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController()
        ..addAttachment(document('a', 6))
        ..addAttachment(document('c', 3));
      addTearDown(compose.dispose);
      var sent = 0;

      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () => sent++, attachments: mms)));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageSendId));
      await tester.pumpAndSettle();
      expect(sent, 1);

      // A chat is bound by the count alone, and its files go on in further
      // messages without a word.
      const chat = AttachmentsInfo(kinds: ['image', 'document'], maxCount: 1);
      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () => sent++, attachments: chat)));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageSendId));
      await tester.pumpAndSettle();
      expect(sent, 2);
      expect(find.bySemanticsIdentifier(confirmDialogYesButtonId), findsNothing);

      handle.dispose();
    });

    testWidgets('each picked file is shown with a named control that takes it off the message', (tester) async {
      final handle = tester.ensureSemantics();
      for (final id in ['a', 'b']) {
        File('${root.path}/outbox/$id/source.jpg')
          ..createSync(recursive: true)
          ..writeAsBytesSync([1]);
      }
      final compose = ComposeController()
        ..addAttachment(picked('a'))
        ..addAttachment(picked('b'));
      addTearDown(compose.dispose);

      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () {}, attachments: limits)));
      await tester.pump();

      expect(find.bySemanticsIdentifier(messagePickedFilesId), findsOneWidget);
      final controls = find.bySemanticsIdentifier(messagePickedFileRemoveId);
      expect(controls, findsNWidgets(2));
      expect(
        tester.getSemantics(controls.first),
        isSemantics(label: 'Remove a.jpg', identifier: messagePickedFileRemoveId, isButton: true, hasTapAction: true),
      );
      expect(tester.getSize(controls.first), const Size(kMinInteractiveDimension, kMinInteractiveDimension));

      await tapViaSemantics(tester, controls.first);
      await waitFor(tester, () => compose.attachments.length == 1 && !Directory('${root.path}/outbox/a').existsSync());

      expect(compose.attachments.map((a) => a.id), ['b']);
      expect(find.bySemanticsIdentifier(messagePickedFileRemoveId), findsOneWidget);
      // A file taken off is removed from the device; one never sent, with the bar.
      expect(Directory('${root.path}/outbox/a').existsSync(), isFalse);
      await tester.pumpWidget(const SizedBox());
      await waitFor(tester, () => !Directory('${root.path}/outbox/b').existsSync());
      expect(Directory('${root.path}/outbox/b').existsSync(), isFalse);

      handle.dispose();
    });

    testWidgets('a file of a failed message taken back keeps its folder when taken off', (tester) async {
      for (final id in ['a', 'b']) {
        File('${root.path}/outbox/$id/source.jpg')
          ..createSync(recursive: true)
          ..writeAsBytesSync([1]);
      }
      final stored = ComposeAttachment(
        id: 'a',
        kind: AttachmentKind.image,
        fileName: 'a.jpg',
        sourcePath: 'a/source.jpg',
        file: File('${root.path}/outbox/a/source.jpg'),
        size: 1,
        hasOutboxRow: true,
        failed: true,
      );
      // A file picked now, taken off after it: its folder going is the sign
      // that the bar is through with both, so the kept folder is not a guess
      // made after a pause.
      final compose = ComposeController()
        ..addAttachment(stored)
        ..addAttachment(picked('b'));
      addTearDown(compose.dispose);

      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () {}, attachments: limits)));
      await tester.pump();
      expect(find.byIcon(Icons.error_outline), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier(messagePickedFileRemoveId).first);
      await tester.pump();
      await tester.tap(find.bySemanticsIdentifier(messagePickedFileRemoveId));
      await waitFor(tester, () => !Directory('${root.path}/outbox/b').existsSync());

      expect(compose.attachments, isEmpty);
      expect(Directory('${root.path}/outbox/b').existsSync(), isFalse);
      expect(Directory('${root.path}/outbox/a').existsSync(), isTrue);
    });

    testWidgets('a message of files alone can be sent: the arrow is offered with no text', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      var sent = 0;

      await tester.pumpWidget(wrap(ComposeBar(compose: compose, onSend: () => sent++, attachments: limits)));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.send).hitTestable(), findsNothing);

      compose.addAttachment(picked('a'));
      await tester.pumpAndSettle();

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageSendId));
      expect(sent, 1);
      expect(compose.hasSomething, isTrue);
      expect(compose.takeAttachments().map((a) => a.id), ['a']);
      expect(compose.hasSomething, isFalse);

      handle.dispose();
    });
  });

  group('a file of a stored message', () {
    testWidgets('a picture is a named button that opens it', (tester) async {
      final handle = tester.ensureSemantics();
      final opened = <String>[];
      // Its thumbnail is on the device already.
      File('${root.path}/cache/a.thumb')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);

      await tester.pumpWidget(
        wrap(MessageAttachmentsView(attachments: [attachment('a')], onOpenMedia: (a) => opened.add(a.id))),
      );

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentTileId)),
        isSemantics(label: 'Photo', identifier: messageAttachmentTileId, isButton: true, hasTapAction: true),
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachmentTileId));
      expect(opened, ['a']);

      handle.dispose();
    });

    testWidgets('a picture that came with no thumbnail is drawn from one made on the device once its file is here', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final opened = <String>[];
      cache.dispose();
      cache = _MadeThumbnails('${root.path}/cache');
      // As the media of an incoming MMS come: no thumbnail.
      const here = MessageAttachment(id: 'm', position: 0, kindName: 'image', statusName: 'ready', size: 300000);
      const away = MessageAttachment(id: 'far', position: 1, kindName: 'image', statusName: 'ready', size: 9000000);
      // The file of the first is on the device already.
      File('${root.path}/cache/m')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);

      await tester.pumpWidget(
        wrap(MessageAttachmentsView(attachments: const [here, away], onOpenMedia: (a) => opened.add(a.id))),
      );
      await tester.pump();

      List<String> drawn() => [
        for (final image in tester.widgetList<Image>(find.byType(Image)))
          // A thumbnail is decoded bounded in size, from its file.
          if (image.image case ResizeImage(imageProvider: final FileImage file)) file.file.path,
      ];
      // The first from the thumbnail made of its file; the second, whose file
      // is not here, stays a placeholder and is not downloaded for it.
      expect(drawn(), ['${root.path}/cache/m.thumb']);
      expect(File('${root.path}/cache/far').existsSync(), isFalse);

      // The user opens the second: its file comes, and its tile gets a thumbnail.
      await tester.runAsync(() => cache.fetchFile('far'));
      await tester.pump();
      await tester.pump();
      expect(drawn(), ['${root.path}/cache/m.thumb', '${root.path}/cache/far.thumb']);

      // Both are named and open all the same.
      final tiles = find.bySemanticsIdentifier(messageAttachmentTileId);
      expect(tiles, findsNWidgets(2));
      expect(
        tester.getSemantics(tiles.first),
        isSemantics(label: 'Photo', identifier: messageAttachmentTileId, isButton: true, hasTapAction: true),
      );
      await tapViaSemantics(tester, tiles.first);
      await tapViaSemantics(tester, tiles.last);
      expect(opened, ['m', 'far']);

      handle.dispose();
    });

    testWidgets('a video is named as one, with the play mark and its length', (tester) async {
      final handle = tester.ensureSemantics();
      const video = MessageAttachment(id: 'v', position: 0, kindName: 'video', statusName: 'ready', durationMs: 42000);

      await tester.pumpWidget(wrap(MessageAttachmentsView(attachments: const [video], onOpenMedia: (_) {})));

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentTileId)),
        isSemantics(label: 'Video', identifier: messageAttachmentTileId, isButton: true, hasTapAction: true),
      );
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.text('0:42'), findsOneWidget);

      handle.dispose();
    });

    testWidgets('one not ready, or of a status this build does not know, says so and offers nothing', (tester) async {
      final handle = tester.ensureSemantics();

      for (final status in ['importing', 'levitating']) {
        await tester.pumpWidget(
          wrap(
            MessageAttachmentsView(
              attachments: [attachment('a', status: status)],
              onOpenMedia: (_) {},
            ),
          ),
        );

        final node = tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentTileId));
        expect(node.label, 'The attachment is not available yet');
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      }

      // What is still being fetched comes as a file of no kind: a row that says so.
      await tester.pumpWidget(
        wrap(
          MessageAttachmentsView(
            attachments: [attachment('a', kind: 'file', status: 'importing')],
            onOpenMedia: (_) {},
          ),
        ),
      );
      expect(find.text('Getting the attachment'), findsOneWidget);
      expect(
        tester
            .getSemantics(find.bySemanticsIdentifier(messageAttachmentRowId))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isFalse,
      );

      handle.dispose();
    });

    testWidgets('one the core is still fetching is a row that says so, and its real kind once it is in', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      // Its thumbnail is on the device already: the tile asks for nothing.
      File('${root.path}/cache/a.thumb')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
      Widget view(MessageAttachment attachment) =>
          wrap(MessageAttachmentsView(attachments: [attachment], onOpenMedia: (_) {}));

      // Until the file is in, the core sends it as a file of no type.
      await tester.pumpWidget(view(attachment('a', kind: 'file', status: 'importing')));
      expect(find.text('Getting the attachment'), findsOneWidget);
      expect(find.bySemanticsIdentifier(messageAttachmentTileId), findsNothing);

      // The update that brings the file brings its kind: the same id is drawn
      // anew as what it is.
      await tester.pumpWidget(view(attachment('a')));
      expect(find.text('Getting the attachment'), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentTileId)),
        isSemantics(label: 'Photo', identifier: messageAttachmentTileId, isButton: true, hasTapAction: true),
      );

      await tester.pumpWidget(view(attachment('a', kind: 'file', status: 'importing')));
      await tester.pumpWidget(view(attachment('a', kind: 'document')));
      expect(find.bySemanticsIdentifier(messageAttachmentTileId), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentRowId)),
        isSemantics(label: 'Open report.pdf', identifier: messageAttachmentRowId, isButton: true, hasTapAction: true),
      );

      handle.dispose();
    });

    testWidgets('a document, and a kind this build does not know, is a row that opens the file', (tester) async {
      final handle = tester.ensureSemantics();
      // The file is on the device already.
      for (final id in ['d', 'h']) {
        File('${root.path}/cache/$id')
          ..createSync(recursive: true)
          ..writeAsBytesSync([1]);
      }

      await tester.pumpWidget(
        wrap(
          MessageAttachmentsView(
            attachments: [
              attachment('d', kind: 'document'),
              attachment('h', kind: 'hologram'),
            ],
            onOpenMedia: (_) {},
          ),
        ),
      );

      final rows = find.bySemanticsIdentifier(messageAttachmentRowId);
      expect(rows, findsNWidgets(2));
      expect(
        tester.getSemantics(rows.first),
        isSemantics(label: 'Open report.pdf', identifier: messageAttachmentRowId, isButton: true, hasTapAction: true),
      );

      await tapViaSemantics(tester, rows.last);
      await waitFor(tester, () => actions.opened.isNotEmpty);
      expect(actions.opened, ['h']);

      handle.dispose();
    });

    /// A card of a contact in a bubble, under a call controller over [callBloc],
    /// as the app gives the conversation screens.
    Future<void> pumpContact(WidgetTester tester, CallBloc callBloc) async {
      await tester.pumpWidget(
        wrap(
          CallControllerScope(
            controller: CallController(callBloc: callBloc),
            child: MessageAttachmentsView(
              attachments: [attachment('c', kind: 'contact')],
              onOpenMedia: (_) {},
            ),
          ),
        ),
      );
      // The card is read from its file, which is real work.
      await waitFor(tester, () => find.text('Ann Lee').evaluate().isNotEmpty);
    }

    testWidgets('a contact with several numbers is one named row; the number chosen from its list is called', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final callBloc = _MockCallBloc();
      File('${root.path}/cache/c')
        ..createSync(recursive: true)
        ..writeAsBytesSync(VCard.write(const VCardContact(name: 'Ann Lee', numbers: ['+12025550101', '1123'])));

      await pumpContact(tester, callBloc);

      expect(find.text('Ann Lee'), findsOneWidget);
      // The numbers stand under the name, not as a list of buttons.
      expect(find.text('+12025550101, 1123'), findsOneWidget);
      final row = find.bySemanticsIdentifier(messageAttachmentContactCallId);
      expect(row, findsOneWidget);
      expect(
        tester.getSemantics(row),
        isSemantics(
          label: 'Show numbers of Ann Lee',
          identifier: messageAttachmentContactCallId,
          isButton: true,
          hasTapAction: true,
        ),
      );

      await tapViaSemantics(tester, row);
      await tester.pumpAndSettle();
      verifyNever(() => callBloc.add(any()));

      // The list to choose from: each number an entry of the menu. The
      // entries have no id of their own, so they are found by their text.
      expect(find.widgetWithText(PopupMenuItem<String>, '+12025550101'), findsOneWidget);
      final entry = find.widgetWithText(PopupMenuItem<String>, '1123');
      expect(entry, findsOneWidget);
      await tester.tap(entry);
      await tester.pumpAndSettle();

      verify(() => callBloc.add(const CallControlEvent.started(number: '1123', displayName: 'Ann Lee', video: false)))
          .called(1);
      expect(find.byType(PopupMenuItem<String>), findsNothing);

      handle.dispose();
    });

    testWidgets('a contact with one number is a named row that lists it, and calls it only when it is chosen', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final callBloc = _MockCallBloc();
      File('${root.path}/cache/c')
        ..createSync(recursive: true)
        ..writeAsBytesSync(VCard.write(const VCardContact(name: 'Ann Lee', numbers: ['1123'])));

      await pumpContact(tester, callBloc);

      final row = find.bySemanticsIdentifier(messageAttachmentContactCallId);
      expect(
        tester.getSemantics(row),
        isSemantics(
          label: 'Show numbers of Ann Lee',
          identifier: messageAttachmentContactCallId,
          isButton: true,
          hasTapAction: true,
        ),
      );

      // The sender wrote the number: the first tap only shows it.
      await tapViaSemantics(tester, row);
      await tester.pumpAndSettle();
      verifyNever(() => callBloc.add(any()));

      final entry = find.widgetWithText(PopupMenuItem<String>, '1123');
      expect(entry, findsOneWidget);
      // The entry is what calls, and says so.
      expect(find.bySemanticsLabel('Call 1123'), findsOneWidget);
      await tester.tap(entry);
      await tester.pumpAndSettle();

      verify(() => callBloc.add(const CallControlEvent.started(number: '1123', displayName: 'Ann Lee', video: false)))
          .called(1);

      handle.dispose();
    });
  });

  group('a file of a message still being sent', () {
    testWidgets('says that it is being sent, with the icon of the stage that runs on it', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(wrap(OutboxAttachmentsView(files: [file()])));
      expect(tester.getSemantics(find.bySemanticsIdentifier(messageOutboxAttachmentTileId)).label, 'Photo, being sent');
      // Its turn has not come: no ring yet.
      expect(find.byIcon(Icons.schedule), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.pumpWidget(wrap(OutboxAttachmentsView(files: [file(stage: OutboxAttachmentStage.preparing)])));
      // The ring alone while the file is prepared.
      expect(find.byIcon(Icons.schedule), findsNothing);
      expect(find.byIcon(Icons.arrow_upward), findsNothing);
      // A stage that cannot say how far it is turns without an end.
      expect(tester.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).value, isNull);

      await tester.pumpWidget(
        wrap(OutboxAttachmentsView(files: [file(stage: OutboxAttachmentStage.uploading, progress: 0.4)])),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
      expect(
        tester.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).value,
        closeTo(0.4, 0.001),
      );

      // On the core, waiting for its message: nothing is drawn over it.
      await tester.pumpWidget(wrap(OutboxAttachmentsView(files: [file(attachmentId: 'core-1')])));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byIcon(Icons.schedule), findsNothing);

      handle.dispose();
    });

    testWidgets('one that is not a picture or a video is a row with its name', (tester) async {
      final handle = tester.ensureSemantics();
      final document = OutboxAttachment(
        id: 'f2',
        position: 0,
        kind: AttachmentKind.document,
        fileName: 'report.pdf',
        sourcePath: 'f2/source.pdf',
        createdAt: DateTime(2026, 12, 17),
      );

      await tester.pumpWidget(wrap(OutboxAttachmentsView(files: [document])));

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageOutboxAttachmentRowId)).label,
        contains('Document, being sent'),
      );
      expect(find.text('report.pdf'), findsOneWidget);

      handle.dispose();
    });

    testWidgets('one that failed for good is marked and named as the one that could not be sent', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(wrap(OutboxAttachmentsView(files: [file(failure: 'not_prepared')])));

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageOutboxAttachmentTileId)).label,
        'Photo, could not be sent',
      );
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      handle.dispose();
    });
  });

  group('the viewer', () {
    const video = MessageAttachment(id: 'v', position: 0, kindName: 'video', statusName: 'ready', durationMs: 42000);

    Future<void> open(
      WidgetTester tester,
      List<MessageAttachment> attachments,
      MessageAttachment opened, {
      AttachmentMediaPlayerFactory playerOf = AttachmentMediaPlayer.of,
    }) async {
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => AttachmentViewer.show(context, attachments, opened, playerOf: playerOf),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('shows a picture that is on the device, and closes by a named button', (tester) async {
      final handle = tester.ensureSemantics();
      File('${root.path}/cache/a')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);

      await open(tester, [attachment('doc', kind: 'document'), attachment('a')], attachment('a'));

      expect(find.bySemanticsIdentifier(attachmentViewerId), findsOneWidget);
      expect(find.byType(ZoomablePicture), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(attachmentViewerCloseId)),
        isSemantics(label: 'Close', identifier: attachmentViewerCloseId, isButton: true, hasTapAction: true),
      );

      await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentViewerCloseId));
      await tester.pumpAndSettle();

      expect(find.bySemanticsIdentifier(attachmentViewerId), findsNothing);

      handle.dispose();
    });

    testWidgets('opens in the navigator of the conversation, so what is pushed over that navigator covers it', (
      tester,
    ) async {
      File('${root.path}/cache/a')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
      // The conversation is a route of a navigator under the root one, as the
      // call screen is: the screen of a call must come over an open viewer.
      final nested = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        wrap(
          Navigator(
            key: nested,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (context) => TextButton(
                onPressed: () => AttachmentViewer.show(context, [attachment('a')], attachment('a')),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(Navigator.of(tester.element(find.byType(AttachmentViewer))), same(nested.currentState));

      nested.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('the call'))));
      await tester.pumpAndSettle();

      expect(find.text('the call').hitTestable(), findsOneWidget);
      expect(find.byType(AttachmentViewer).hitTestable(), findsNothing);
    });

    testWidgets('a picture that cannot be downloaded says so and offers to try again', (tester) async {
      final handle = tester.ensureSemantics();

      await open(tester, [attachment('a')], attachment('a'));
      // The download is real asynchronous work, answered 404 by the fake core.
      await waitFor(tester, () => find.text('The picture could not be loaded').evaluate().isNotEmpty);

      expect(find.text('The picture could not be loaded'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(attachmentViewerRetryId)),
        isSemantics(label: 'Retry', identifier: attachmentViewerRetryId, isButton: true, hasTapAction: true),
      );

      handle.dispose();
    });

    testWidgets('a video plays at once, with a named control that stops and starts it and a bar to seek', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final player = _FakePlayer();

      await open(tester, [attachment('a'), video], video, playerOf: (_, _) => player);
      await tester.pump();

      expect(find.bySemanticsIdentifier(attachmentViewerVideoId), findsOneWidget);
      expect(player.opens, 1);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentPlaybackId)),
        isSemantics(label: 'Pause', identifier: messageAttachmentPlaybackId, isButton: true, hasTapAction: true),
      );

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachmentPlaybackId));
      await tester.pump();
      expect(player.isPlaying, isFalse);
      expect(tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentPlaybackId)), isSemantics(label: 'Play'));

      // The bar is as long as the video, and a move on it is a seek.
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.max, 42000);
      slider.onChanged!(21000);
      expect(player.sought, [const Duration(seconds: 21)]);

      handle.dispose();
    });

    testWidgets('a video that turns out to be a sound alone is shown as a sound, with the same controls', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final player = _FakePlayer()..hasPicture = false;

      await open(tester, [video], video, playerOf: (_, _) => player);
      await tester.pump();

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(attachmentViewerSoundId)),
        isSemantics(label: 'Audio', identifier: attachmentViewerSoundId),
      );
      // It plays by the control of any recording, and can be sought.
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentPlaybackId)),
        isSemantics(label: 'Pause', identifier: messageAttachmentPlaybackId, isButton: true, hasTapAction: true),
      );

      // One with a picture shows no such mark.
      player.change(() => player.hasPicture = true);
      await tester.pump();
      expect(find.bySemanticsIdentifier(attachmentViewerSoundId), findsNothing);

      handle.dispose();
    });

    testWidgets('a video that cannot be played says so and offers to try again', (tester) async {
      final handle = tester.ensureSemantics();
      final player = _FakePlayer();

      await open(tester, [video], video, playerOf: (_, _) => player);
      player.change(() {
        player.isReady = false;
        player.error = StateError('refused');
      });
      await tester.pump();

      expect(find.text('The video could not be played'), findsOneWidget);
      // Nothing to play: no control that would do nothing.
      expect(find.bySemanticsIdentifier(messageAttachmentPlaybackId), findsNothing);

      await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentViewerRetryId));
      await tester.pump();

      expect(player.opens, 2);
      expect(find.text('The video could not be played'), findsNothing);

      handle.dispose();
    });

    testWidgets('a video stops when something else takes the sound, and when its page is left', (tester) async {
      final soundTaken = StreamController<bool>.broadcast();
      addTearDown(soundTaken.close);
      final players = <String, _FakePlayer>{};
      const second = MessageAttachment(id: 'w', position: 1, kindName: 'video', statusName: 'ready');

      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 400,
            height: 600,
            child: AttachmentViewer(
              attachments: const [video, second],
              initialIndex: 0,
              attachmentsRepository: cache,
              actions: actions,
              playerOf: (attachment, _) => players[attachment.id] = _FakePlayer(),
              soundTaken: soundTaken.stream,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(players['v']!.isPlaying, isTrue);

      soundTaken.add(true);
      await tester.pump();
      expect(players['v']!.isPlaying, isFalse);

      // The call is over: the sound is free again.
      soundTaken.add(false);
      await tester.pump();
      await players['v']!.play();
      // A swipe over the picture turns the page: no control lies over it.
      await tester.drag(find.byType(PageView), const Offset(-380, 0));
      await tester.pumpAndSettle();

      // The page in front plays; the one left behind, if it is still there, does not.
      expect(players['w']!.isPlaying, isTrue);
      expect(players['v']!.isPlaying, isFalse);
    });

    testWidgets('a video opened during a call does not start and offers no play until the call is over', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final soundTaken = StreamController<bool>.broadcast();
      addTearDown(soundTaken.close);
      late _FakePlayer player;

      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 400,
            height: 600,
            child: AttachmentViewer(
              attachments: const [video],
              initialIndex: 0,
              attachmentsRepository: cache,
              actions: actions,
              playerOf: (attachment, _) => player = _FakePlayer(),
              soundTaken: soundTaken.stream,
              soundTakenNow: true,
            ),
          ),
        ),
      );
      await tester.pump();

      // Got ready, to be seen, and still.
      expect((player.opens, player.isReady, player.isPlaying), (1, true, false));
      final control = find.bySemanticsIdentifier(messageAttachmentPlaybackId);
      // The control is off: there is nothing to press.
      expect(tester.getSemantics(control).getSemanticsData().hasAction(SemanticsAction.tap), isFalse);

      soundTaken.add(false);
      // Told, then drawn again.
      await tester.pump();
      await tester.pump();
      await tapViaSemantics(tester, control);
      await tester.pump();
      expect(player.isPlaying, isTrue);

      handle.dispose();
    });

    testWidgets('the menu is a named button; it keeps the file in the gallery and hands it to another app', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      // The file is on the device already: nothing to download.
      File('${root.path}/cache/a')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);

      await open(tester, [attachment('a')], attachment('a'));

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(attachmentViewerMenuId)),
        isSemantics(label: 'File actions', identifier: attachmentViewerMenuId, isButton: true, hasTapAction: true),
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentViewerMenuId));
      await tester.pumpAndSettle();

      expect(find.bySemanticsIdentifier(attachmentViewerDownloadId), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(attachmentViewerSaveToGalleryId)),
        isSemantics(label: 'Save to gallery', identifier: attachmentViewerSaveToGalleryId, hasTapAction: true),
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentViewerSaveToGalleryId));
      await tester.pumpAndSettle();

      expect(actions.saved, ['a']);
      // Said by every screen in sight: the viewer's own is the one over the rest.
      expect(find.text('Saved to gallery'), findsWidgets);

      await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentViewerMenuId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentViewerShareId));
      await tester.pumpAndSettle();

      expect(actions.shared, ['a']);

      handle.dispose();
    });

    testWidgets('the menu offers to download a file the device does not have, and says when that fails', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final player = _FakePlayer();

      await open(tester, [video], video, playerOf: (_, _) => player);
      await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentViewerMenuId));
      await tester.pumpAndSettle();

      expect(find.bySemanticsIdentifier(attachmentViewerDownloadId), findsOneWidget);
      // The download is real asynchronous work, answered 404 by the fake core.
      await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentViewerDownloadId));
      for (var i = 0; i < 20 && find.text('That could not be done. Try again').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }

      expect(find.text('That could not be done. Try again'), findsWidgets);

      handle.dispose();
    });

    testWidgets('does not open for what is not a ready picture', (tester) async {
      await open(tester, [attachment('a', status: 'processing')], attachment('a', status: 'processing'));

      expect(find.bySemanticsIdentifier(attachmentViewerId), findsNothing);
    });
  });
}
