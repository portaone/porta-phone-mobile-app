import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/conference/conference.dart';
import 'package:webtrit_phone/models/enableble.dart';
import 'package:webtrit_phone/models/rtp_codec_profile.dart';

/// The conference codecs on their own: the offers and answers of calls in the
/// room, and the move of a call on another codec onto them - which calls are
/// awaited, which have the move's offer out, which were tried, which are off
/// hold on the far end, the requests waiting, and when the move is overdue.
void main() {
  const timeout = Duration(seconds: 20);
  const offer =
      'v=0\r\no=- 0 0 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n'
      'm=audio 9 UDP/TLS/RTP/SAVPF 111 9 0 126\r\nc=IN IP4 0.0.0.0\r\n'
      'a=rtpmap:111 opus/48000/2\r\na=rtpmap:9 G722/8000\r\na=rtpmap:0 PCMU/8000\r\n'
      'a=rtpmap:126 telephone-event/8000\r\n';

  late RoomCodecs codecs;
  late List<RoomCodecsCommand> commands;
  late List<String> asked;
  void Function() request(String name) =>
      () => asked.add(name);

  /// Carries the commands out the way the owner does: a request asked again.
  void onCommand(RoomCodecsCommand command) {
    commands.add(command);
    if (command is AskAgainCommand) command.request();
  }

  List<String> renegotiated() => [
    for (final c in commands)
      if (c is RenegotiateForRoomCommand) c.callId,
  ];
  List<String> heldAgain() => [
    for (final c in commands)
      if (c is HoldAgainCommand) c.callId,
  ];

  /// Starts moving [calls] - all on G.722 - for the request 'merge', with
  /// each offer out.
  void move(Map<String, bool> calls) {
    expect(
      codecs.check({for (final e in calls.entries) e.key: (codec: 'g722', held: e.value)}, request: request('merge')),
      RoomCodecsCheck.moving,
    );
    calls.keys.forEach(codecs.offerSent);
  }

  setUp(() {
    commands = [];
    asked = [];
    codecs = RoomCodecs(onCommand: onCommand, timeout: timeout);
  });
  tearDown(() => codecs.dispose());

  group('restrict', () {
    test('leaves only the conference codecs to a call in the room', () {
      final sdp = codecs.restrict('a', offer, inRoom: true)!;
      expect(sdp, contains('m=audio 9 UDP/TLS/RTP/SAVPF 111 0 126'));
    });

    test('take the far end\'s offer of a call in the room or being moved, when it names one of them', () {
      expect(codecs.takes('a', offer, inRoom: true), isTrue);
      expect(codecs.takes('a', offer, inRoom: false), isFalse);
      move({'a': false});
      expect(codecs.takes('a', offer, inRoom: false), isTrue);
      const g722Alone =
          'v=0\r\no=- 0 0 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n'
          'm=audio 9 UDP/TLS/RTP/SAVPF 9\r\na=rtpmap:9 G722/8000\r\n';
      expect(codecs.takes('a', g722Alone, inRoom: true), isFalse);
    });

    test('leaves a call outside the room alone, unless it is being moved', () {
      expect(codecs.restrict('a', offer, inRoom: false), isNull);
      move({'a': false});
      expect(codecs.restrict('a', offer, inRoom: false), isNotNull);
    });
  });

  group('the codecs and their order', () {
    List<Enableble<RTPCodecProfile>>? preferred;
    RoomCodecs withCodecs({Set<RTPCodec>? mixer}) => mixer == null
        ? RoomCodecs(onCommand: onCommand, preferred: () => preferred)
        : RoomCodecs(onCommand: onCommand, codecs: mixer, preferred: () => preferred);
    String? restricted(RoomCodecs codecs) =>
        RegExp(r'm=audio \S+ \S+ ([\d ]+)').firstMatch(codecs.restrict('a', offer, inRoom: true) ?? '')?.group(1);

    setUp(() => preferred = null);

    test('are offered in the person\'s order, the ones left out dropped', () {
      preferred = [
        (option: RTPCodecProfile.pcmu, enabled: true),
        (option: RTPCodecProfile.opus, enabled: false),
        (option: RTPCodecProfile.pcma, enabled: true),
      ];
      expect(restricted(withCodecs()), '0 126');

      preferred = [(option: RTPCodecProfile.pcmu, enabled: true), (option: RTPCodecProfile.opus, enabled: true)];
      expect(restricted(withCodecs()), '0 111 126');
    });

    test('keep the order of the offer in an answer, the ones left out still dropped', () {
      preferred = [(option: RTPCodecProfile.pcmu, enabled: true), (option: RTPCodecProfile.opus, enabled: true)];
      final answer = withCodecs().restrict('a', offer, inRoom: true, reorder: false);
      expect(answer, contains('m=audio 9 UDP/TLS/RTP/SAVPF 111 0 126'));
    });

    test('never take a codec the mixer does not speak, whatever the person enabled', () {
      preferred = [(option: RTPCodecProfile.g722, enabled: true), (option: RTPCodecProfile.pcmu, enabled: true)];
      expect(restricted(withCodecs()), '0 126');
    });

    test('are every codec the mixer speaks when none of the person\'s is offered', () {
      preferred = [(option: RTPCodecProfile.pcma, enabled: true)];
      expect(restricted(withCodecs()), '111 0 126');

      preferred = [(option: RTPCodecProfile.opus, enabled: false)];
      expect(restricted(withCodecs()), '111 0 126');
    });

    test('follow a mixer the build names', () {
      final codecs = withCodecs(mixer: {RTPCodec.g722, RTPCodec.pcmu});

      expect(restricted(codecs), '9 0 126');
      expect(codecs.check({'a': (codec: 'g722', held: false)}, request: request('merge')), RoomCodecsCheck.ready);
      expect(codecs.check({'a': (codec: 'opus', held: false)}, request: request('merge')), RoomCodecsCheck.moving);
      codecs.dispose();
    });

    test('a call on a codec the person left out is not moved: the mixer takes it', () {
      preferred = [(option: RTPCodecProfile.opus, enabled: false)];
      final codecs = withCodecs();

      expect(codecs.check({'a': (codec: 'opus', held: false)}, request: request('merge')), RoomCodecsCheck.ready);
    });
  });

  test('codecOf reads the voice codec an answer settled on', () {
    expect(RoomCodecs.codecOf('v=0\r\nm=audio 9 RTP/AVP 9 126\r\na=rtpmap:126 telephone-event/8000\r\n'), 'g722');
  });

  group('check', () {
    test('lets calls on the conference codecs, or on unknown ones, go ahead', () {
      final check = codecs.check({
        'a': (codec: 'pcmu', held: false),
        'b': (codec: 'opus', held: false),
        'c': (codec: null, held: false),
      }, request: request('merge'));

      expect(check, RoomCodecsCheck.ready);
      expect(commands, isEmpty);
    });

    test('moves the calls off them and asks the request again once every answer is applied', () {
      move({'a': false, 'b': false});
      expect(renegotiated(), ['a', 'b']);

      codecs.answerApplied('a');
      expect(asked, isEmpty);
      codecs.answerApplied('b');

      expect(asked, ['merge']);
      expect(codecs.isMoving, isFalse);
    });

    test('a call still off them after its move fails the request; settled, it may be moved again', () {
      move({'a': false});
      codecs.answerApplied('a');

      expect(codecs.check({'a': (codec: 'g722', held: false)}, request: request('merge')), RoomCodecsCheck.off);
      codecs.settled(['a'], roomTook: false);
      expect(codecs.check({'a': (codec: 'g722', held: false)}, request: request('merge')), RoomCodecsCheck.moving);
    });

    test('a request asked while a move is on waits, and is asked after the one that started it', () {
      move({'a': false});

      expect(codecs.check({'b': (codec: 'pcmu', held: false)}, request: request('join')), RoomCodecsCheck.moving);
      codecs.answerApplied('a');

      expect(asked, ['merge', 'join']);
    });
  });

  group('answers', () {
    test('an answer to an offer that is not the move\'s does not count', () {
      expect(codecs.check({'a': (codec: 'g722', held: false)}, request: request('merge')), RoomCodecsCheck.moving);

      codecs.answerApplied('a');

      expect(codecs.isMoving, isTrue, reason: 'the move\'s offer was never sent');
    });

    test('updated counts only once the connection is stable', () {
      move({'a': false});

      codecs.updated('a', stable: false);
      expect(asked, isEmpty);
      codecs.updated('a', stable: true);
      expect(asked, ['merge']);
    });

    test('a kept offer is withdrawn for the move\'s own, but not the move\'s own', () {
      expect(codecs.check({'a': (codec: 'g722', held: false)}, request: request('merge')), RoomCodecsCheck.moving);
      expect(codecs.withdrawsKeptOffer('a'), isTrue);
      codecs.offerSent('a');
      expect(codecs.withdrawsKeptOffer('a'), isFalse);
      expect(codecs.withdrawsKeptOffer('b'), isFalse);
    });
  });

  group('errors', () {
    for (final code in RoomCodecs.refusals) {
      test('$code rolls the move\'s offer back and gives the move up', () {
        move({'a': false, 'b': false});

        expect(codecs.offerFailed('a', code), RoomOfferError.rollBack);
        expect(asked, ['merge']);
        expect(codecs.isMoving, isFalse);
      });
    }

    test('another error while the move is on is retried as usual', () {
      move({'a': false});

      expect(codecs.offerFailed('a', 491), RoomOfferError.asUsual);
      expect(codecs.offerFailed('a', 503), RoomOfferError.asUsual);
      expect(codecs.isMoving, isTrue);
    });

    test('any error on a move\'s offer after the move is over rolls it back', () {
      move({'a': false, 'b': false});
      codecs.offerFailed('a', 488);

      expect(codecs.offerFailed('b', 500), RoomOfferError.rollBack);
    });

    test('an error on an offer that is not a move\'s is not touched', () {
      expect(codecs.offerFailed('a', 488), RoomOfferError.asUsual);
    });
  });

  group('the hold', () {
    test('a held call whose offer was answered is held again when no room takes it', () {
      move({'a': true, 'b': false});
      codecs.answerApplied('a');
      codecs.answerApplied('b');

      codecs.settled(['a', 'b'], roomTook: false);

      expect(heldAgain(), ['a']);
    });

    test('a held call the room took, or whose offer was refused, is not held again', () {
      move({'a': true});
      codecs.answerApplied('a');
      codecs.settled(['a'], roomTook: true);

      move({'b': true});
      codecs.offerFailed('b', 488);
      codecs.settled(['b'], roomTook: false);

      expect(heldAgain(), isEmpty);
    });
  });

  test('the last awaited call gone ends the move; another gone leaves it on', () {
    move({'a': false, 'b': false});

    codecs.callRemoved('c');
    codecs.callRemoved('a');
    expect(asked, isEmpty);
    codecs.callRemoved('b');

    expect(asked, ['merge']);
  });

  group('an acknowledged offer whose answer does not come', () {
    List<String> takenBack() => [
      for (final c in commands)
        if (c is TakeBackForRoomCommand) c.callId,
    ];

    test('is taken back when the move is given up, once', () {
      fakeAsync((async) {
        final codecs = RoomCodecs(onCommand: onCommand, timeout: timeout);
        codecs.check({'a': (codec: 'g722', held: false), 'b': (codec: 'g722', held: false)}, request: request('merge'));
        codecs.offerSent('a');
        codecs.offerSent('b');
        codecs.acknowledged('a');

        async.elapse(timeout);

        expect(takenBack(), ['a'], reason: 'b was never acknowledged: its error may still come');
        expect(codecs.takesBack('a'), isTrue);
        expect(codecs.takesBack('a'), isFalse);
        codecs.dispose();
      });
    });

    test('is taken back at once when it is acknowledged after the move was given up', () {
      fakeAsync((async) {
        final codecs = RoomCodecs(onCommand: onCommand, timeout: timeout);
        codecs.check({'a': (codec: 'g722', held: false)}, request: request('merge'));
        codecs.offerSent('a');
        async.elapse(timeout);
        expect(takenBack(), isEmpty);

        codecs.acknowledged('a');

        expect(takenBack(), ['a']);
        codecs.dispose();
      });
    });

    test('is still taken back when a refusal of another call gave the move up', () {
      fakeAsync((async) {
        final codecs = RoomCodecs(onCommand: onCommand, timeout: timeout);
        codecs.check({'a': (codec: 'g722', held: false), 'b': (codec: 'g722', held: false)}, request: request('merge'));
        codecs.offerSent('a');
        codecs.offerSent('b');
        codecs.acknowledged('a');
        expect(codecs.offerFailed('b', 488), RoomOfferError.rollBack);
        expect(takenBack(), isEmpty, reason: 'a may still be answered');

        async.elapse(timeout);

        expect(takenBack(), ['a']);
        codecs.dispose();
      });
    });

    test('a take-back an answer made needless is skipped, once', () {
      fakeAsync((async) {
        final codecs = RoomCodecs(onCommand: onCommand, timeout: timeout);
        codecs.check({'a': (codec: 'g722', held: false)}, request: request('merge'));
        codecs.offerSent('a');
        async.elapse(timeout);
        codecs.acknowledged('a');

        codecs.answerApplied('a');

        expect(codecs.takesBack('a'), isFalse);
        expect(codecs.takeBackSkipped('a'), isTrue);
        expect(codecs.takeBackSkipped('a'), isFalse);
        codecs.dispose();
      });
    });

    test('a held call taken back is held again once its resync is answered', () {
      codecs.holdAfterResync('a');
      expect(heldAgain(), isEmpty);

      codecs.answerApplied('a');

      expect(heldAgain(), ['a']);
    });

    test('a request failing for it says the answer was lost', () {
      fakeAsync((async) {
        final codecs = RoomCodecs(onCommand: onCommand, timeout: timeout);
        codecs.check({'a': (codec: 'g722', held: false), 'b': (codec: 'pcmu', held: false)}, request: request('merge'));
        codecs.offerSent('a');
        codecs.acknowledged('a');
        async.elapse(timeout);

        expect(codecs.offReason(['a', 'b']), RoomCodecs.notAnswered);
        expect(codecs.offReason(['b']), RoomCodecs.notMixable);
        codecs.dispose();
      });
    });

    test('refused by the far end gives the move up, and nothing is left to take back', () {
      fakeAsync((async) {
        final codecs = RoomCodecs(onCommand: onCommand, timeout: timeout);
        codecs.check({'a': (codec: 'g722', held: true)}, request: request('merge'));
        codecs.offerSent('a');
        codecs.acknowledged('a');

        codecs.declined('a', 500);

        expect(asked, ['merge'], reason: 'the request is asked again and finds the call still off the codecs');
        expect(codecs.isMoving, isFalse);
        expect(codecs.offReason(['a']), RoomCodecs.notMixable);
        async.elapse(timeout * 2);
        expect(takenBack(), isEmpty);
        expect(codecs.takesBack('a'), isFalse);
        expect(heldAgain(), isEmpty, reason: 'the refused offer changed nothing on the far end');
        codecs.dispose();
      });
    });

    test('refused with a code that is not about the codecs fails as a move not answered', () {
      fakeAsync((async) {
        final codecs = RoomCodecs(onCommand: onCommand, timeout: timeout);
        codecs.check({'a': (codec: 'g722', held: true)}, request: request('merge'));
        codecs.offerSent('a');
        codecs.acknowledged('a');

        codecs.declined('a', 503);

        expect(asked, ['merge']);
        expect(codecs.isMoving, isFalse);
        expect(codecs.offReason(['a']), RoomCodecs.notAnswered);
        async.elapse(timeout * 2);
        expect(takenBack(), isEmpty);
        codecs.dispose();
      });
    });

    test('a refusal of an offer that is not the move\'s is not touched', () {
      codecs.declined('a', 500);

      expect(asked, isEmpty);
      expect(commands, isEmpty);
    });

    test('is not taken back once its answer is applied', () {
      move({'a': false});
      codecs.acknowledged('a');
      codecs.answerApplied('a');

      expect(takenBack(), isEmpty);
      expect(codecs.takesBack('a'), isFalse);
    });
  });

  test('answers that do not come give the move up once, after the timeout', () {
    fakeAsync((async) {
      final codecs = RoomCodecs(onCommand: onCommand, timeout: timeout);
      codecs.check({'a': (codec: 'g722', held: false)}, request: request('merge'));

      async.elapse(timeout - const Duration(milliseconds: 1));
      expect(asked, isEmpty);
      async.elapse(const Duration(milliseconds: 1));
      expect(asked, ['merge']);
      async.elapse(timeout * 2);
      expect(asked, ['merge']);
      codecs.dispose();
    });
  });
}
