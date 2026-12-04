import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/login/login.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

import 'login_harness.dart';

class _MockLoginCubit extends MockCubit<LoginState> implements LoginCubit {}

// The code screens tell the user where to look for the code by the channel Core reports:
// an SMS has no spam folder, and an email may land in one.
void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  Future<void> pump(WidgetTester tester, LoginState state, Widget screen) async {
    final cubit = _MockLoginCubit();
    whenListen(cubit, const Stream<LoginState>.empty(), initialState: state);
    when(() => cubit.isDemoModeEnabled).thenReturn(false);
    await tester.pumpWidget(LoginHarness.wrapCubit(cubit, Scaffold(body: screen)));
    await tester.pump();
  }

  group('OTP sign-in', () {
    const userRef = '551152839636';

    Future<void> pumpVerify(WidgetTester tester, OtpProvisional otp) => pump(
      tester,
      LoginState(
        otpSigninUserRefInput: const UserRefInput.dirty(userRef),
        otpSigninSessionOtpProvisionalWithDateTime: (otp, DateTime.now()),
      ),
      const LoginOtpSigninVerifyScreen(),
    );

    testWidgets('a code sent by SMS says so and mentions no spam folder', (tester) async {
      await pumpVerify(tester, const OtpProvisional(otpId: 'otp', deliveryChannel: OtpDeliveryChannel.sms));

      expect(find.text(en.login_Text_otpSigninVerifyPreDescriptionSms), findsOneWidget);
      expect(find.text(en.login_Text_otpSigninVerifyPreDescriptionUserRef(userRef)), findsNothing);
      expect(find.text(en.login_Text_otpSigninVerifyPostDescriptionGeneral), findsNothing);
    });

    testWidgets('a code sent by email names the sender and the spam folder', (tester) async {
      await pumpVerify(
        tester,
        const OtpProvisional(otpId: 'otp', deliveryChannel: OtpDeliveryChannel.email, fromEmail: 'pbx@example.com'),
      );

      expect(find.text(en.login_Text_otpSigninVerifyPreDescriptionUserRef(userRef)), findsOneWidget);
      expect(find.text(en.login_Text_otpSigninVerifyPostDescriptionFromEmail('pbx@example.com')), findsOneWidget);
      expect(find.text(en.login_Text_otpSigninVerifyPreDescriptionSms), findsNothing);
    });

    testWidgets('a code without a channel keeps the email wording', (tester) async {
      await pumpVerify(tester, const OtpProvisional(otpId: 'otp'));

      expect(find.text(en.login_Text_otpSigninVerifyPreDescriptionUserRef(userRef)), findsOneWidget);
      expect(find.text(en.login_Text_otpSigninVerifyPreDescriptionSms), findsNothing);
    });
  });

  group('sign-up', () {
    const email = 'john@example.com';

    Future<void> pumpVerify(WidgetTester tester, OtpProvisional otp) => pump(
      tester,
      LoginState(
        signupEmailInput: const EmailInput.dirty(email),
        signupSessionOtpProvisionalWithDateTime: (otp, DateTime.now()),
      ),
      const LoginSignupVerifyScreen(bodySafeAreaSides: {}),
    );

    testWidgets('a code sent by email names the sender and the spam folder', (tester) async {
      await pumpVerify(
        tester,
        const OtpProvisional(otpId: 'otp', deliveryChannel: OtpDeliveryChannel.email, fromEmail: 'pbx@example.com'),
      );

      expect(find.text(en.login_Text_signupVerifyPreDescriptionEmail(email)), findsOneWidget);
      expect(find.text(en.login_Text_signupVerifyPostDescriptionFromEmail('pbx@example.com')), findsOneWidget);
    });

    testWidgets('a code sent by email without a sender still names the spam folder', (tester) async {
      await pumpVerify(tester, const OtpProvisional(otpId: 'otp', deliveryChannel: OtpDeliveryChannel.email));

      expect(find.text(en.login_Text_signupVerifyPostDescriptionGeneral), findsOneWidget);
    });

    for (final channel in [OtpDeliveryChannel.sms, null]) {
      testWidgets('a code by ${channel?.name ?? 'an unnamed channel'} mentions no spam folder', (tester) async {
        await pumpVerify(tester, OtpProvisional(otpId: 'otp', deliveryChannel: channel, fromEmail: 'pbx@example.com'));

        expect(find.text(en.login_Text_signupVerifyPostDescriptionGeneral), findsNothing);
        expect(find.text(en.login_Text_signupVerifyPostDescriptionFromEmail('pbx@example.com')), findsNothing);
      });
    }
  });
}
