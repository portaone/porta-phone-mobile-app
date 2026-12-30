import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/recents/view/recents_screen_style.dart';
import 'package:webtrit_phone/features/recents/view/recents_screen_styles.dart';
import 'package:webtrit_phone/features/recents/widgets/recents_actions.dart';
import 'package:webtrit_phone/features/recents/widgets/recents_unified_header.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../cubit/cdrs_history_clear_cubit.dart';
import '../cubit/full_recent_cdrs_cubit.dart';
import '../cubit/missed_recent_cdrs_cubit.dart';
import '../cubit/recorded_recent_cdrs_cubit.dart';
import '../widgets/cdrs_refresh_indicator.dart';
import '../widgets/recent_cdrs_list.dart';
import 'recent_cdrs_screen_watch.dart';

class RecentCdrsScreen extends StatefulWidget {
  const RecentCdrsScreen({
    this.title,
    required this.watchTitle,
    required this.transferEnabled,
    required this.videoEnabled,
    required this.chatsEnabled,
    required this.smssEnabled,
    this.recordingsEnabled = false,
    this.smsSenderRules = SmsSenderRules.any,
    this.layout = RecentsLayout.tabbed,
    super.key,
  });

  /// Where the filter and the list's actions sit.
  final RecentsLayout layout;

  final bool transferEnabled;
  final bool videoEnabled;
  final bool chatsEnabled;
  final bool smssEnabled;

  /// Whether recorded calls show that they were, with their player.
  final bool recordingsEnabled;

  /// Which of the user's numbers a new SMS may go from; one that may not is
  /// offered disabled, never taken by itself.
  final SmsSenderRules smsSenderRules;

  /// The title of the bar outside a watch: the name of the app, the same in
  /// every section of the bottom menu.
  final Widget? title;

  /// The heading of the screen on a watch, which has no bar: the section's own
  /// name, as the hub shows it.
  final String watchTitle;

  @override
  State<RecentCdrsScreen> createState() => _RecentCdrsScreenState();
}

class _RecentCdrsScreenState extends State<RecentCdrsScreen> with TickerProviderStateMixin {
  /// Filters this screen offers, in the order their tabs and their lists are
  /// built - one source for both, so a tab cannot end up naming a list it
  /// does not open. All and Missed are the ones the local-recents screen
  /// offers too, hence the same tab ids; Recorded only where the server keeps
  /// recordings.
  late final List<RecentsVisibilityFilter> _filters = [
    RecentsVisibilityFilter.all,
    RecentsVisibilityFilter.missed,
    if (widget.recordingsEnabled) RecentsVisibilityFilter.recorded,
  ];

  late final TabController _tabController = TabController(length: _filters.length, vsync: this);

  /// A watch has no player for a recording, so it offers no Recorded filter.
  List<RecentsVisibilityFilter> get _watchFilters =>
      _filters.where((filter) => filter != RecentsVisibilityFilter.recorded).toList();

  bool scrolledAway = false;

  @override
  void initState() {
    super.initState();
    // The unified header names the filter shown, so it is redrawn when the
    // controller moves.
    _tabController.addListener(_onTabChanged);
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onTabChanged() => setState(() {});

  void _showFilter(RecentsVisibilityFilter filter) => _tabController.animateTo(_filters.indexOf(filter));

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = Theme.of(context).extension<RecentsScreenStyles>()?.primary;
    final selected = _filters[_tabController.index];

    return AdaptiveLayout(
      handset: (context) => _handset(context, effectiveStyle),
      watch: (context) => RecentCdrsScreenWatch(
        title: widget.watchTitle,
        filters: _watchFilters,
        selected: _watchFilters.contains(selected) ? selected : RecentsVisibilityFilter.all,
        onSelected: (filter) => _tabController.index = _filters.indexOf(filter),
        style: effectiveStyle,
      ),
    );
  }

  Widget _handset(BuildContext context, RecentsScreenStyle? effectiveStyle) {
    final mediaQueryData = MediaQuery.of(context);
    final themeData = Theme.of(context);

    final unified = widget.layout == RecentsLayout.unified;

    // The bar states its own height; deriving the inset from anything else is
    // how the body ends up sitting eight points below where the bar ends.
    final appBar = TabAppBar(
      title: widget.title,
      flexibleSpace: BlurredSurface.fromStyle(effectiveStyle?.appBarBlurredSurface),
      rows: [
        unified
            ? _CdrsActionsBuilder(
                builder: (context, actions) => RecentsUnifiedHeader(
                  filters: _filters,
                  selected: _filters[_tabController.index],
                  onSelected: _showFilter,
                  actions: actions,
                  inset: themeData.appBarTheme.titleSpacing ?? NavigationToolbar.kMiddleSpacing,
                ),
              )
            : ExtTabBar(
                width: mediaQueryData.size.width * 0.75,
                height: SessionAppBar.rowHeight,
                tabs: [
                  for (final filter in _filters)
                    ExtTab(key: filter.tabKey, identifier: filter.tabId, text: filter.l10n(context)),
                ],
                controller: _tabController,
              ),
      ],
    );

    return ThemedScaffold(
      background: effectiveStyle?.background,
      contentThemeOverride: effectiveStyle?.contentThemeOverride ?? ThemeMode.system,
      applyToAppBar: effectiveStyle?.applyToAppBar ?? true,
      appBarTheme: effectiveStyle?.appBarTheme,
      appBarLeading: effectiveStyle?.appBarLeading,
      extendBodyBehindAppBar: true,
      appBar: appBar,
      // The tabbed header has no room for the actions; the unified one carries
      // them at the end of its line.
      floatingActionButton: unified
          ? null
          : _CdrsActionsBuilder(
              builder: (context, actions) =>
                  RecentsActionsFab(actions: actions, bottomPadding: mediaQueryData.padding.bottom),
            ),
      // No inset of its own: the body runs behind the bar, and Scaffold
      // already hands it a MediaQuery whose top padding is the bar plus the
      // status bar. A list with no padding of its own takes that figure, and
      // so does the refresh indicator. Computing it here a second time is
      // what let the two disagree - it read kToolbarHeight where TabAppBar
      // is built from kMinInteractiveDimension, eight points apart.
      // Without tabs there is nothing to say that a swipe changes the filter,
      // so the unified arrangement changes it from the chooser only.
      body: unified
          ? TabBarView(
              controller: _tabController,
              physics: const NeverScrollableScrollPhysics(),
              children: [for (final filter in _filters) _listOf(filter)],
            )
          : RecentsActionsFabClearance(
              child: TabBarView(controller: _tabController, children: [for (final filter in _filters) _listOf(filter)]),
            ),
    );
  }

  /// The list a filter's tab opens. Built from the same [_filters] the tabs
  /// are, so the pairing is by value rather than by position.
  Widget _listOf(RecentsVisibilityFilter filter) {
    final list = switch (filter) {
      RecentsVisibilityFilter.recorded => RecentCdrsList<RecordedRecentCdrsCubit>(
        emptyMessage: context.l10n.cdrs_noRecordedCalls_message,
        transferEnabled: widget.transferEnabled,
        videoEnabled: widget.videoEnabled,
        chatsEnabled: widget.chatsEnabled,
        smssEnabled: widget.smssEnabled,
        recordingsEnabled: widget.recordingsEnabled,
        smsSenderRules: widget.smsSenderRules,
      ),
      RecentsVisibilityFilter.missed => RecentCdrsList<MissedRecentCdrsCubit>(
        emptyMessage: context.l10n.cdrs_noMissedCalls_message,
        transferEnabled: widget.transferEnabled,
        videoEnabled: widget.videoEnabled,
        chatsEnabled: widget.chatsEnabled,
        smssEnabled: widget.smssEnabled,
        recordingsEnabled: widget.recordingsEnabled,
        smsSenderRules: widget.smsSenderRules,
      ),
      // The server answers one list of call records; only the missed and the
      // recorded filter have a narrowed variant, the rest show them all.
      _ => RecentCdrsList<FullRecentCdrsCubit>(
        emptyMessage: context.l10n.cdrs_noRecentCalls_message,
        transferEnabled: widget.transferEnabled,
        videoEnabled: widget.videoEnabled,
        chatsEnabled: widget.chatsEnabled,
        smssEnabled: widget.smssEnabled,
        recordingsEnabled: widget.recordingsEnabled,
        smsSenderRules: widget.smsSenderRules,
      ),
    };

    final refresh = switch (filter) {
      RecentsVisibilityFilter.missed => context.read<MissedRecentCdrsCubit>().refresh,
      RecentsVisibilityFilter.recorded => context.read<RecordedRecentCdrsCubit>().refresh,
      _ => context.read<FullRecentCdrsCubit>().refresh,
    };

    return CdrsRefreshIndicator(onRefresh: refresh, child: list);
  }
}

/// The recents actions of the server history, handed to whichever control the
/// arrangement opens them from, and what the screen says about how a clear
/// went.
///
/// Clearing is offered while the full list holds anything: the Missed list is
/// a part of it, so an empty full list leaves nothing to clear on either tab.
class _CdrsActionsBuilder extends StatelessWidget {
  const _CdrsActionsBuilder({required this.builder});

  final Widget Function(BuildContext context, RecentsActions actions) builder;

  @override
  Widget build(BuildContext context) {
    final hasRecords = context.select<FullRecentCdrsCubit, bool>((cubit) => cubit.state.records.isNotEmpty);

    return BlocConsumer<CdrsHistoryClearCubit, CdrsHistoryClearState>(
      listener: _onClearStateChanged,
      builder: (context, state) {
        return builder(
          context,
          RecentsActions(
            canClear: hasRecords && state != CdrsHistoryClearState.clearing,
            clearDescription: context.l10n.recents_ClearHistoryDialog_contentAccount,
            onClearConfirmed: context.read<CdrsHistoryClearCubit>().clear,
          ),
        );
      },
    );
  }

  void _onClearStateChanged(BuildContext context, CdrsHistoryClearState state) {
    switch (state) {
      case CdrsHistoryClearState.cleared:
        context.showSnackBar(context.l10n.recents_snackBar_historyCleared);
      case CdrsHistoryClearState.unsupported:
        context.showErrorSnackBar(context.l10n.recents_snackBar_historyClearUnsupported);
      case CdrsHistoryClearState.failed:
        context.showErrorSnackBar(context.l10n.recents_snackBar_historyClearFailed);
      case CdrsHistoryClearState.idle || CdrsHistoryClearState.clearing:
        break;
    }
  }
}
