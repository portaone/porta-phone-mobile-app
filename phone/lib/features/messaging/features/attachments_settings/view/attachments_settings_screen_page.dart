import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/repositories/repositories.dart';

import '../cubit/attachments_settings_cubit.dart';
import 'attachments_settings_screen.dart';

/// The settings of the attachments of messages, opened from the settings list.
@RoutePage()
class AttachmentsSettingsScreenPage extends StatelessWidget {
  // ignore: use_key_in_widget_constructors
  const AttachmentsSettingsScreenPage();

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => AttachmentsSettingsCubit(
        settingsRepository: context.read<AttachmentsSettingsRepository>(),
        attachmentsRepository: context.read<AttachmentsRepository>(),
      ),
      child: const AttachmentsSettingsScreen(),
    );
  }
}
