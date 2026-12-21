import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:audio_decoder/audio_decoder.dart';

import 'package:webtrit_phone/features/messaging/models/attachment_shrinking.dart';
import 'package:webtrit_phone/features/messaging/services/attachment_preparer.dart';
import 'package:webtrit_phone/features/messaging/services/audio_compressor.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  late Directory root;
  late File source;
  late File target;

  setUp(() {
    root = Directory.systemTemp.createTempSync('audio_compressor_test_');
    source = File('${root.path}/song.mp3')..writeAsBytesSync([1, 2, 3]);
    target = File('${root.path}/prepared.m4a');
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('asks for AAC of one channel at the step\'s bitrate and sample rate, always both', () async {
    final asked = <Object?>[];
    final compressor = AudioCompressor(
      convert: (input, output, {required format, sampleRate, channels, options, onProgress, cancelToken}) async {
        asked.addAll([input, output, format, sampleRate, channels, (options as M4aOptions).bitRate]);
        onProgress?.call(1.4);
        File(output).writeAsBytesSync([9]);
        return output;
      },
    );
    final progress = <double>[];

    final file = await compressor.compress(
      source,
      target,
      const AudioEncoding(bitrate: 24000, sampleRate: 16000),
      onProgress: progress.add,
    );

    expect(file.path, target.path);
    expect(asked, [source.path, target.path, AudioFormat.m4a, 16000, 1, 24000]);
    expect(progress, [1.0]);
  });

  test('a file the platform cannot convert is one that cannot be prepared', () async {
    final compressor = AudioCompressor(
      convert: (input, output, {required format, sampleRate, channels, options, onProgress, cancelToken}) async {
        throw const AudioDecoderException('Failed to instantiate extractor', code: 'DECODE_ERROR');
      },
    );

    await expectLater(
      compressor.compress(source, target, AudioEncoding.steps.first),
      throwsA(
        isA<AttachmentNotPrepared>().having((e) => e.rowFailure, 'rowFailure', OutboxAttachment.notConvertedFailure),
      ),
    );
  });

  test('says whether it reads a file as a sound, which is asked when one is picked', () async {
    var asked = '';
    final reads = AudioCompressor(
      readInfo: (path) async {
        asked = path;
        return const AudioInfo(
          duration: Duration(seconds: 60),
          sampleRate: 44100,
          channels: 2,
          bitRate: 128000,
          format: 'mp3',
        );
      },
    );
    final doesNot = AudioCompressor(
      readInfo: (path) async => throw const AudioDecoderException('Failed to instantiate extractor'),
    );

    expect(await reads.reads(source), isTrue);
    expect(asked, source.path);
    expect(await doesNot.reads(source), isFalse);
  });

  test('a cancel reaches the plugin, and its answer is a cancelled preparing', () async {
    final cancel = Completer<void>();
    final compressor = AudioCompressor(
      convert: (input, output, {required format, sampleRate, channels, options, onProgress, cancelToken}) async {
        await cancelToken!.whenCancelled;
        throw const AudioDecoderException('cancelled', code: AudioDecoderException.cancelledCode);
      },
    );

    final running = compressor.compress(source, target, AudioEncoding.steps.first, cancel: cancel.future);
    cancel.complete();

    await expectLater(running, throwsA(isA<AttachmentPreparingCancelled>()));
  });
}
