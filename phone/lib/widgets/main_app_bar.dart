// ignore_for_file: prefer_const_constructors

import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

class MainAppBar extends StatelessWidget implements PreferredSizeWidget {
  const MainAppBar({
    super.key,
    this.title,
    this.bottom,
    this.actions = const [],
    required this.context,
    this.backgroundColor,
    this.flexibleSpace,
    this.elevation,
  });

  final BuildContext context;
  final Widget? title;
  final PreferredSizeWidget? bottom;

  /// Controls of one screen, shown before the ones every screen carries.
  ///
  /// A screen whose header is a single short line has nowhere else to put a
  /// control that belongs to the whole screen rather than to what the line
  /// below is about.
  ///
  /// Shown while the session is still being established, unlike the bar's own
  /// controls: those need a session to mean anything, while a screen's control
  /// works on what is already on screen.
  final List<Widget> actions;
  final Color? backgroundColor;
  final Widget? flexibleSpace;
  final double? elevation;

  @override
  Size get preferredSize {
    final bottomHeight = bottom?.preferredSize.height ?? 0;
    return Size.fromHeight(kMinInteractiveDimension + bottomHeight);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final leading = theme.extension<AppBarLeadingStyle>();
    final leadingStyle = leading?.picture == null ? null : leading;
    // A title the brand hides stays in the tree, unseen and on one line: the
    // bar's title is the node a screen reader announces a newly opened tab
    // by, so taking it out would leave every tab nameless. It keeps a real
    // size, because a node with none is dropped from what a reader sees.
    final hideTitle = leadingStyle != null && !leadingStyle.showTitle && this.title != null;
    final title = hideTitle
        ? Opacity(
            opacity: 0,
            alwaysIncludeSemantics: true,
            child: DefaultTextStyle.merge(
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              child: this.title!,
            ),
          )
        : this.title;

    // The smoothing of transient signaling states lives in SessionStatusCubit,
    // so the status is consumed directly: a second debouncer here would stack
    // an identical window on top and lag the app bar behind the rest of the UI.
    return RepaintBoundary(
      child: BlocBuilder<SessionStatusCubit, SessionStatusState>(
        buildWhen: (previous, current) => previous.status != current.status,
        builder: (context, sessionStatusState) {
          final status = sessionStatusState.status;
          return AppBar(
            leading: leadingStyle == null
                ? null
                : AppBarLeadingSlot(
                    style: leadingStyle,
                    barHeight: kMinInteractiveDimension,
                    barWidth: MediaQuery.sizeOf(context).width,
                  ),
            leadingWidth: leadingStyle == null
                ? null
                : AppBarLeadingSlot.widthFor(
                    leadingStyle,
                    barHeight: kMinInteractiveDimension,
                    barWidth: MediaQuery.sizeOf(context).width,
                  ),
            // With a picture in the corner, the gap to the title is the
            // picture's own right margin: one place to set it, and a title
            // spacing tuned for bars without a picture does not move it.
            titleSpacing: leadingStyle == null ? null : 0,
            title: Builder(
              builder: (context) {
                Widget? widgetToShow;
                if (status.isEstablishing) {
                  widgetToShow = Row(
                    key: status.key,
                    mainAxisSize: MainAxisSize.max,
                    children: [
                      SizedBox(width: 16, height: 16, child: CircularProgressIndicator()),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          status.appBarl10n(context),
                          // Colored as a title: the status line replaces the title, so it has
                          // to follow the app bar's configured title color, not the typography.
                          style: theme.textTheme.bodyMedium!.copyWith(
                            fontWeight: FontWeight.w700,
                            color: DefaultTextStyle.of(context).style.color,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  );
                }
                widgetToShow ??= Row(
                  mainAxisSize: MainAxisSize.max,
                  children: [hideTitle ? Flexible(child: title!) : title ?? SizedBox.shrink()],
                );

                // The session state rides on an empty node laid under the
                // title: it carries the state as its id and nothing else, so a
                // screen reader passes it by and the title keeps the node that
                // names the screen to itself. Keyed by the id, so a new state
                // is a new node: on Android the accessibility tree was seen to
                // keep the old id of this node for minutes when only its id
                // changed (connecting to service unavailable, the title the same
                // spinner row).
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Semantics(
                        key: ValueKey(status.connectionStatusId),
                        container: true,
                        identifier: status.connectionStatusId,
                        child: const SizedBox.expand(),
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 500),
                      transitionBuilder: (child, animation) {
                        final r = animation.status == AnimationStatus.reverse;
                        return FadeTransition(
                          opacity: animation.drive(CurveTween(curve: Curves.easeInOut)),
                          child: SlideTransition(
                            position: animation.drive(
                              Tween<Offset>(
                                begin: Offset(0, r ? -1 : 1),
                                end: Offset.zero,
                              ).chain(CurveTween(curve: Curves.easeOut)),
                            ),
                            child: child,
                          ),
                        );
                      },
                      switchInCurve: Curves.easeInExpo,
                      switchOutCurve: Curves.easeOutExpo,
                      child: widgetToShow,
                    ),
                  ],
                );
              },
            ),
            bottom: bottom,
            backgroundColor: backgroundColor,
            flexibleSpace: flexibleSpace,
            elevation: elevation,
            centerTitle: false,
            actions: [
              ...actions,
              if (status.isReady) ...[
                if (AppBarParams.of(context).pullableCallDialogs.isNotEmpty)
                  CallPullBadge(pullableCallDialogs: AppBarParams.of(context).pullableCallDialogs),
                if (AppBarParams.of(context).systemNotificationsEnabled) SystemNotificationsBadge(),
              ],
              BlocBuilder<UserInfoCubit, UserInfoState>(
                builder: (context, userinfoState) {
                  final info = userinfoState.userInfo;
                  final displayName = info?.name ?? info?.numbers.main;
                  final myAccount = context.l10n.settings_AppBarTitle_myAccount;
                  return SemanticAction(
                    label: displayName == null ? myAccount : '$myAccount, $displayName',
                    identifier: mainAppBarId,
                    child: IconButton(
                      key: mainAppBarKey,
                      constraints: const BoxConstraints.tightFor(
                        width: kMinInteractiveDimension,
                        height: kMinInteractiveDimension,
                      ),
                      padding: const EdgeInsets.all(2),
                      // The status ring is the button's own outline. Drawn by a
                      // decoration around the button, its border became padding,
                      // and in a bar exactly one touch target tall the button
                      // lost that much of its height.
                      style: IconButton.styleFrom(
                        shape: const CircleBorder(),
                        side: BorderSide(color: status.color(context)),
                      ),
                      // The avatar's initials and status badges are visual-only here; the
                      // button announces itself with a fixed name instead.
                      icon: ExcludeSemantics(
                        // The avatar keeps its own palette: without this reset the app bar
                        // pushes its foreground color into the subtree and tints it.
                        child: IconTheme(
                          data: theme.iconTheme,
                          child: DefaultTextStyle(
                            style: theme.textTheme.bodyMedium!,
                            // The box the button hands down is not square, and an avatar
                            // takes the shape of the box it is given - so it is sized from
                            // the shorter side and centred, which keeps it a circle sitting
                            // evenly inside the status ring.
                            child: LayoutBuilder(
                              builder: (context, constraints) => Center(
                                child: SizedBox.square(
                                  dimension: constraints.biggest.shortestSide,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: <Widget>[
                                      LeadingAvatar(
                                        username: info?.name ?? info?.numbers.main,
                                        thumbnailUrl: GravatarUrl.forEmail(info?.email),
                                        radius: constraints.biggest.shortestSide / 2,
                                        showLoading: true,
                                      ),
                                      BlocBuilder<SessionStatusCubit, SessionStatusState>(
                                        buildWhen: (previous, current) => previous.topIssue != current.topIssue,
                                        builder: (context, sessionState) {
                                          final topIssue = sessionState.topIssue;
                                          if (topIssue == null) return const SizedBox.shrink();
                                          return Positioned(
                                            right: -2,
                                            bottom: -2,
                                            child: SessionIssueBadge(color: topIssue.color(context), size: 12),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      onPressed: () {
                        FocusScope.of(context).unfocus();
                        context.router.navigate(const SettingsRouterPageRoute());
                      },
                    ),
                  );
                },
              ),
              const SizedBox(width: NavigationToolbar.kMiddleSpacing),
            ],
          );
        },
      ),
    );
  }
}
