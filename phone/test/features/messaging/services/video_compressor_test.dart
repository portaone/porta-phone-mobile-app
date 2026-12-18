import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:v_video_compressor/v_video_compressor.dart';

import 'package:webtrit_phone/features/messaging/models/attachment_shrinking.dart';
import 'package:webtrit_phone/features/messaging/services/attachment_preparer.dart';
import 'package:webtrit_phone/features/messaging/services/video_compressor.dart';
import 'package:webtrit_phone/models/models.dart';

class _MockPlugin extends Mock implements VVideoCompressor {}

void main() {
  const encoding = VideoEncoding(maxSide: 1280, videoBitrate: 2000000, audioBitrate: 128000);

  late Directory root;
  late _MockPlugin plugin;
  late VideoCompressor compressor;
  late File source;
  late File target;

  VVideoInfo info(int width, int height, {int durationMs = 42000}) => VVideoInfo(
    path: source.path,
    name: 'source.mov',
    fileSizeBytes: 1000,
    durationMillis: durationMs,
    width: width,
    height: height,
  );

  setUpAll(() {
    registerFallbackValue(const VVideoCompressionConfig(quality: VVideoCompressQuality.medium));
    registerFallbackValue(const VVideoThumbnailConfig());
  });

  setUp(() {
    root = Directory.systemTemp.createTempSync('video_compressor_test_');
    source = File('${root.path}/source.mov')..writeAsBytesSync([1, 2, 3]);
    target = File('${root.path}/prepared.mp4');
    plugin = _MockPlugin();
    compressor = VideoCompressor(plugin: () => plugin);
    when(() => plugin.getVideoInfo(any())).thenAnswer((_) async => info(1080, 1920));
    when(() => plugin.cancelCompression()).thenAnswer((_) async {});
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// Stands for the plugin converting: it writes a file of its own name into
  /// the folder it was given, and answers [result] of it.
  void answerCompress(Future<VVideoCompressionResult?> Function(String outputFolder) result) {
    when(() => plugin.compressVideo(any(), any(), onProgress: any(named: 'onProgress'))).thenAnswer((invocation) {
      final config = invocation.positionalArguments[1] as VVideoCompressionConfig;
      return result(config.outputPath!);
    });
  }

  VVideoCompressionResult resultAt(String path) => VVideoCompressionResult(
    originalVideo: info(1080, 1920),
    compressedFilePath: path,
    originalSizeBytes: 1000,
    compressedSizeBytes: 100,
    compressionRatio: 0.1,
    timeTaken: 1,
    quality: VVideoCompressQuality.medium,
    originalResolution: '1080x1920',
    compressedResolution: '720x1280',
    spaceSaved: 900,
  );

  group('the size a video is converted to', () {
    test('has its longest side at the limit, the proportions kept', () {
      expect(VideoCompressor.targetSize(1920, 1080, 1280), (1280, 720));
      // Upright, as it is shown: the limit is of the longest side whichever it is.
      expect(VideoCompressor.targetSize(1080, 1920, 1280), (720, 1280));
      expect(VideoCompressor.targetSize(3840, 2160, 1280), (1280, 720));
    });

    test('is never larger than the video', () {
      expect(VideoCompressor.targetSize(640, 360, 1280), (640, 360));
      expect(VideoCompressor.targetSize(1280, 720, 1280), (1280, 720));
    });

    test('has even sides, as an encoder asks', () {
      expect(VideoCompressor.targetSize(1919, 1079, 1280), (1280, 720));
      expect(VideoCompressor.targetSize(641, 361, 1280), (642, 362));
      expect(VideoCompressor.targetSize(1000, 3, 100), (100, 2));
    });
  });

  group('what the platform tells of a video', () {
    test('is its display size and its length', () async {
      final facts = await compressor.inspect(source);

      expect((facts.width, facts.height, facts.durationMs), (1080, 1920, 42000));
    });

    test('a file it does not read as a video cannot be prepared', () async {
      when(() => plugin.getVideoInfo(any())).thenAnswer((_) async => null);
      await expectLater(compressor.inspect(source), throwsA(isA<AttachmentNotPrepared>()));

      when(() => plugin.getVideoInfo(any())).thenThrow(StateError('no codec'));
      await expectLater(compressor.inspect(source), throwsA(isA<AttachmentNotPrepared>()));
    });
  });

  group('converting', () {
    test('asks for the display size within the limit and the bitrates of the target', () async {
      answerCompress((folder) async {
        final written = File('$folder/VID_plugin_name.mp4')..writeAsBytesSync([9, 9]);
        return resultAt(written.path);
      });

      final file = await compressor.compress(source, target, encoding);

      expect(file.path, target.path);
      expect(target.readAsBytesSync(), [9, 9]);
      // Nothing of the plugin's is left beside it.
      expect(root.listSync().map((e) => e.uri.pathSegments.last).toSet(), {'source.mov', 'prepared.mp4'});

      final config =
          verify(() => plugin.compressVideo(source.path, captureAny(), onProgress: any(named: 'onProgress')))
                  .captured
                  .single
              as VVideoCompressionConfig;
      expect(config.fallbackToOriginalIfNotSmaller, isFalse);
      expect(config.advanced!.customWidth, 720);
      expect(config.advanced!.customHeight, 1280);
      expect(config.advanced!.videoBitrate, 2000000);
      expect(config.advanced!.audioBitrate, 128000);
      // H.264 by name: the plugin's own choice is H.265 where it can.
      expect(config.advanced!.videoCodec, VVideoCodec.h264);
      // The sound keeps its channels and sample rate where no small sound is asked.
      expect(config.advanced!.audioChannels, isNull);
      expect(config.advanced!.audioSampleRate, isNull);
      // A chat video keeps its index first, so a link to it plays at once.
      expect(config.useFastStart, isTrue);
    });

    test('with a small sound asks for one channel at its bitrate and sample rate', () async {
      answerCompress((folder) async => resultAt((File('$folder/out.mp4')..writeAsBytesSync([1])).path));

      await compressor.compress(
        source,
        target,
        const VideoEncoding(maxSide: 320, videoBitrate: 97000, audioBitrate: 16000),
        fastStart: false,
        sound: const AudioEncoding(bitrate: 16000, sampleRate: 16000),
      );

      final config =
          verify(() => plugin.compressVideo(source.path, captureAny(), onProgress: any(named: 'onProgress')))
                  .captured
                  .single
              as VVideoCompressionConfig;
      expect(config.useFastStart, isFalse);
      expect(config.advanced!.videoCodec, VVideoCodec.h264);
      expect(config.advanced!.videoBitrate, 97000);
      expect(
        (config.advanced!.audioBitrate, config.advanced!.audioSampleRate, config.advanced!.audioChannels),
        (16000, 16000, 1),
      );
    });

    test('without fast start asks for no space kept for the index', () async {
      answerCompress((folder) async => resultAt((File('$folder/out.mp4')..writeAsBytesSync([1])).path));

      await compressor.compress(source, target, encoding, fastStart: false);

      final config =
          verify(() => plugin.compressVideo(source.path, captureAny(), onProgress: any(named: 'onProgress')))
                  .captured
                  .single
              as VVideoCompressionConfig;
      expect(config.useFastStart, isFalse);
      // The rest of the request is as for a chat.
      expect(config.advanced!.customWidth, 720);
      expect(config.advanced!.videoBitrate, 2000000);
      expect(config.advanced!.audioBitrate, 128000);
    });

    test('no result from the plugin is a failure, not a file', () async {
      answerCompress((_) async => null);

      await expectLater(compressor.compress(source, target, encoding), throwsA(isA<AttachmentNotPrepared>()));
      expect(target.existsSync(), isFalse);
      expect(Directory('${root.path}/video_work').existsSync(), isFalse);
    });

    test('an error of the plugin is a failure of the file', () async {
      answerCompress((_) async => throw StateError('encoder'));

      await expectLater(compressor.compress(source, target, encoding), throwsA(isA<AttachmentNotPrepared>()));
    });

    test('a cancel ends the call though the plugin never answers, and removes what it wrote', () async {
      answerCompress((folder) {
        File('$folder/partial.mp4').writeAsBytesSync([1]);
        return Completer<VVideoCompressionResult?>().future;
      });
      final cancel = Completer<void>();

      final converting = compressor.compress(source, target, encoding, cancel: cancel.future);
      final outcome = expectLater(converting, throwsA(isA<AttachmentPreparingCancelled>()));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      cancel.complete();
      await outcome;

      verify(() => plugin.cancelCompression()).called(1);
      expect(Directory('${root.path}/video_work').existsSync(), isFalse);
      expect(target.existsSync(), isFalse);
    });

    test('progress is told within 0 and 1', () async {
      final told = <double>[];
      when(() => plugin.compressVideo(any(), any(), onProgress: any(named: 'onProgress')))
          .thenAnswer((invocation) async {
            final onProgress = invocation.namedArguments[#onProgress] as void Function(double);
            onProgress(0.5);
            onProgress(1.2);
            final config = invocation.positionalArguments[1] as VVideoCompressionConfig;
            return resultAt((File('${config.outputPath}/out.mp4')..writeAsBytesSync([1])).path);
          });

      await compressor.compress(source, target, encoding, onProgress: told.add);

      expect(told, [0.5, 1.0]);
    });
  });

  group('a frame for the thumbnail', () {
    test('is asked small and written where told', () async {
      when(() => plugin.getVideoThumbnail(any(), any())).thenAnswer((invocation) async {
        final config = invocation.positionalArguments[1] as VVideoThumbnailConfig;
        return VVideoThumbnailResult(
          thumbnailPath: '${config.outputPath}/thumb.jpg',
          width: 360,
          height: 640,
          fileSizeBytes: 10,
          format: VThumbnailFormat.jpeg,
          timeMs: 0,
        );
      });

      final frame = await compressor.frame(source, root);

      expect(frame.path, '${root.path}/thumb.jpg');
      final config =
          verify(() => plugin.getVideoThumbnail(source.path, captureAny())).captured.single as VVideoThumbnailConfig;
      expect((config.maxWidth, config.maxHeight), (640, 640));
    });

    test('none from the platform is a failure of the file', () async {
      when(() => plugin.getVideoThumbnail(any(), any())).thenAnswer((_) async => null);

      await expectLater(compressor.frame(source, root), throwsA(isA<AttachmentNotPrepared>()));
    });
  });

  group('a frame read by a link', () {
    final link = Uri.parse('https://core.example/api/v1/attachments/v?token=secret');

    test('hands the plugin the link whole, asks the frame small and written where told', () async {
      when(() => plugin.getVideoThumbnailFromUrl(any(), any())).thenAnswer((invocation) async {
        final config = invocation.positionalArguments[1] as VVideoThumbnailConfig;
        return VVideoThumbnailResult(
          thumbnailPath: '${config.outputPath}/thumb.jpg',
          width: 360,
          height: 640,
          fileSizeBytes: 10,
          format: VThumbnailFormat.jpeg,
          timeMs: 0,
        );
      });

      final frame = await compressor.frameFromLink(link, root);

      expect(frame.path, '${root.path}/thumb.jpg');
      final config =
          verify(() => plugin.getVideoThumbnailFromUrl(link.toString(), captureAny())).captured.single
              as VVideoThumbnailConfig;
      expect((config.maxWidth, config.maxHeight), (640, 640));
    });

    test('none from the platform is a failure, and its words carry no link', () async {
      when(() => plugin.getVideoThumbnailFromUrl(any(), any())).thenAnswer((_) async => null);
      await expectLater(compressor.frameFromLink(link, root), throwsA(isA<AttachmentNotPrepared>()));

      when(() => plugin.getVideoThumbnailFromUrl(any(), any())).thenThrow(ArgumentError(link.toString()));
      await expectLater(
        compressor.frameFromLink(link, root),
        throwsA(isA<AttachmentNotPrepared>().having((e) => e.reason, 'reason', isNot(contains('secret')))),
      );
    });
  });
}
