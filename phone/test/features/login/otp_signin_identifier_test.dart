import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pub_semver/pub_semver.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/features/login/login.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

LoginState _stateWithCustom(Map<String, dynamic>? custom) {
  return LoginState(
    systemInfo: WebtritSystemInfo(
      core: CoreInfo(version: Version(0, 15, 3)),
      postgres: PostgresInfo(),
      adapter: AdapterInfo(custom: custom),
    ),
  );
}

void main() {
  test('OtpSigninIdentifier.fromValues drops unrecognised values', () {
    expect(OtpSigninIdentifier.fromValues(['phone_number', 'fax', 'email']), [
      OtpSigninIdentifier.phoneNumber,
      OtpSigninIdentifier.email,
    ]);
  });

  group('AdapterInfo.otpLoginIdentifiers', () {
    test('reads string values from custom', () {
      final adapter = AdapterInfo(
        custom: const {
          kOtpLoginIdentifiersCustomKey: ['phone_number'],
        },
      );
      expect(adapter.otpLoginIdentifiers, ['phone_number']);
    });

    test('returns empty list when key is absent or the value is not a list', () {
      expect(AdapterInfo(custom: const {}).otpLoginIdentifiers, isEmpty);
      expect(AdapterInfo().otpLoginIdentifiers, isEmpty);
      expect(AdapterInfo(custom: const {kOtpLoginIdentifiersCustomKey: 'phone_number'}).otpLoginIdentifiers, isEmpty);
    });
  });

  group('LoginState.otpSigninIdentifiers', () {
    test('falls back to all identifiers when system info is missing or the backend does not advertise the field', () {
      expect(const LoginState().otpSigninIdentifiers, OtpSigninIdentifier.values);
      expect(_stateWithCustom(const {}).otpSigninIdentifiers, OtpSigninIdentifier.values);
    });

    test('returns only the identifier the backend advertises alone', () {
      final phone = _stateWithCustom(const {
        kOtpLoginIdentifiersCustomKey: ['phone_number'],
      });
      expect(phone.otpSigninIdentifiers, [OtpSigninIdentifier.phoneNumber]);
      final email = _stateWithCustom(const {
        kOtpLoginIdentifiersCustomKey: ['email'],
      });
      expect(email.otpSigninIdentifiers, [OtpSigninIdentifier.email]);
    });
  });

  test('OtpSigninIdentifiersInput.userRefKeyboardType follows the advertised identifiers', () {
    final cases = <List<OtpSigninIdentifier>, TextInputType>{
      // Letters allowed for phone-only identifiers (alphanumeric accounts).
      [OtpSigninIdentifier.phoneNumber]: TextInputType.text,
      [OtpSigninIdentifier.email]: TextInputType.emailAddress,
      [OtpSigninIdentifier.phoneNumber, OtpSigninIdentifier.email]: TextInputType.emailAddress,
      <OtpSigninIdentifier>[]: TextInputType.text,
    };
    for (final MapEntry(key: identifiers, value: keyboard) in cases.entries) {
      expect(identifiers.userRefKeyboardType, keyboard, reason: '$identifiers');
    }
  });

  group('OtpSigninIdentifiersInput.deliveryChannelUnspecifiedMessage', () {
    Future<BuildContext> pumpL10nContext(WidgetTester tester) async {
      late BuildContext capturedContext;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              capturedContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return capturedContext;
    }

    testWidgets('names the only advertised identifier and stays generic for both or none', (tester) async {
      final context = await pumpL10nContext(tester);
      final l10n = context.l10n;
      final cases = <List<OtpSigninIdentifier>, String>{
        [OtpSigninIdentifier.phoneNumber]: l10n.login_RequestFailureDeliveryChannelUnspecifiedPhoneError,
        [OtpSigninIdentifier.email]: l10n.login_RequestFailureDeliveryChannelUnspecifiedEmailError,
        OtpSigninIdentifier.values: l10n.login_RequestFailureDeliveryChannelUnspecifiedError,
        <OtpSigninIdentifier>[]: l10n.login_RequestFailureDeliveryChannelUnspecifiedError,
      };
      for (final MapEntry(key: identifiers, value: message) in cases.entries) {
        expect(identifiers.deliveryChannelUnspecifiedMessage(context), message, reason: '$identifiers');
      }
    });
  });
}
