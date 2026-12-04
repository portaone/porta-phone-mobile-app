import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

export 'login_signup_verify_screen_style.dart';
export 'login_signup_verify_screen_styles.dart';

class LoginSignupVerifyScreen extends StatelessWidget {
  const LoginSignupVerifyScreen({super.key, required this.bodySafeAreaSides});

  final Set<SafeAreaSide> bodySafeAreaSides;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final ElevatedButtonStyles? elevatedButtonStyles = themeData.extension<ElevatedButtonStyles>();
    final OutlinedButtonStyles? outlinedButtonStyles = themeData.extension<OutlinedButtonStyles>();

    final LoginSignupVerifyScreenStyles? style = themeData.extension<LoginSignupVerifyScreenStyles>();
    final countdownRepeatIntervalSeconds =
        style?.primary?.countdownRepeatInterval ?? kDefaultCountdownRepeatIntervalSeconds;

    return BlocBuilder<LoginCubit, LoginState>(
      buildWhen: (previous, current) => whenLoginSignupVerifyScreenPageActive(current),
      builder: (context, state) {
        final otpProvisional = state.signupSessionOtpProvisionalWithDateTime!.$1;
        final otpFromEmail = otpProvisional.fromEmail;

        // Sign-up sends the code to the email the user typed: no adapter sends it another way, so the line
        // above the field names that address whatever the channel. An adapter that sends sign-up codes by SMS
        // needs its own wording here, as the OTP sign-in screen has.
        final signupVerifyPreDescriptionText = context.l10n.login_Text_signupVerifyPreDescriptionEmail(
          state.signupEmailInput.value,
        );
        final signupVerifyPostDescriptionText = switch (otpProvisional.deliveryChannel) {
          OtpDeliveryChannel.email =>
            otpFromEmail == null
                ? context.l10n.login_Text_signupVerifyPostDescriptionGeneral
                : context.l10n.login_Text_signupVerifyPostDescriptionFromEmail(otpFromEmail),
          OtpDeliveryChannel.sms || null => '',
        };

        return SemanticId(
          identifier: loginSignupVerifyScreenId,
          child: LoginFormLayout(
            wrapHandsetColumn: (column) => SafeArea(
              top: bodySafeAreaSides.contains(SafeAreaSide.top),
              bottom: bodySafeAreaSides.contains(SafeAreaSide.bottom),
              left: bodySafeAreaSides.contains(SafeAreaSide.left),
              right: bodySafeAreaSides.contains(SafeAreaSide.right),
              child: column,
            ),
            content: [
              if (signupVerifyPreDescriptionText.isNotEmpty) ...[
                Description(text: signupVerifyPreDescriptionText),
                const SizedBox(height: kInset / 2),
              ],
              SemanticId(
                identifier: signupVerifyInputId,
                child: TextFormField(
                  key: signupVerifyInputKey,
                  enabled: !state.processing,
                  initialValue: state.signupCodeInput.value,
                  decoration: InputDecoration(
                    labelText: context.l10n.login_TextFieldLabelText_signupCode,
                    helperText: '', // reserve space for validator message
                    errorText: state.signupCodeInput.displayError?.l10n(context),
                    errorMaxLines: 3,
                  ),
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode, AutofillHints.password],
                  onChanged: context.read<LoginCubit>().signupCodeInputChanged,
                  onFieldSubmitted: !state.signupCodeInput.isValid ? null : (_) => _onSubmitted(context),
                ),
              ),
              if (signupVerifyPostDescriptionText.isNotEmpty) ...[
                const SizedBox(height: kInset / 8),
                Description(text: signupVerifyPostDescriptionText),
              ],
            ],
            secondary: CountDownBuilder(
              start: state.signupSessionOtpProvisionalWithDateTime!.$2,
              interval: countdownRepeatIntervalSeconds,
              builder: (context, seconds) {
                final waiting = seconds > 0;

                return SemanticAction(
                  identifier: signupVerifyResendButtonId,
                  child: OutlinedButton(
                    onPressed: waiting || state.processing ? null : () => _onRepeat(context),
                    style: outlinedButtonStyles?.neutral,
                    child: Text(
                      waiting
                          ? context.l10n.login_Button_signupVerifyRepeatInterval(seconds)
                          : context.l10n.login_Button_signupVerifyRepeat,
                    ),
                  ),
                );
              },
            ),
            buttonStyle: elevatedButtonStyles?.primary,
            primary: (style) => LoginActionButton(
              identifier: signupVerifyButtonId,
              buttonKey: signupVerifyButtonKey,
              title: context.l10n.login_Button_signupVerifyProceed,
              processing: state.processing,
              onPressed: !state.signupCodeInput.isValid ? null : () => _onSubmitted(context),
              style: style,
            ),
          ),
        );
      },
    );
  }

  void _onRepeat(BuildContext context) {
    context.read<LoginCubit>().loginSignupVerifyRepeat();
  }

  void _onSubmitted(BuildContext context) {
    context.read<LoginCubit>().loginSignupVerifySubmitted();
  }
}
