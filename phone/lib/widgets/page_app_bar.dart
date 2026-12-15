import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';

import 'package:webtrit_phone/widgets/session_app_bar.dart';

/// The bar of a screen opened over a tab: settings, a contact, a
/// conversation, the call history of a number, a web page of
/// [WebViewToolbar].
class PageAppBar extends SessionAppBar {
  const PageAppBar({
    super.key,
    super.title,
    super.actions,
    super.rows,
    super.flexibleSpace,
    super.backgroundColor,
    super.elevation,
    this.leading,
    this.centerTitle,
    this.toolbarHeight,
  });

  /// The control before the title. Left out, it is the router's: a back
  /// button, or a close one on a full screen dialog, whenever there is a page
  /// to go back to.
  final Widget? leading;

  @override
  final bool? centerTitle;

  @override
  final double? toolbarHeight;

  @override
  Widget? buildLeading(BuildContext context) => leading ?? const AutoLeadingButton();
}
