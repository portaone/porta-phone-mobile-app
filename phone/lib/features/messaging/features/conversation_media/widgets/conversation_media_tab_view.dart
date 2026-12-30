import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/widgets/attachments/attachments.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../cubit/conversation_media_cubit.dart';

/// One tab of the media of a conversation: the first page on its way, what
/// the core gave, or why there is nothing. The next page is asked for as the
/// end of the list comes near.
class ConversationMediaTabView extends StatefulWidget {
  const ConversationMediaTabView({required this.tab, super.key});

  final ConversationAttachmentsTab tab;

  @override
  State<ConversationMediaTabView> createState() => _ConversationMediaTabViewState();
}

class _ConversationMediaTabViewState extends State<ConversationMediaTabView> {
  /// How near the end of the list the next page is asked for, as in the list
  /// of a number's calls.
  static const _fetchThreshold = 500.0;

  late final _cubit = context.read<ConversationMediaCubit>();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeFetchMore);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _maybeFetchMore() {
    if (!_scroll.hasClients) return;
    // A page that failed is asked for again by Retry alone. The failure
    // builds this view again, with the list still at its end: asked from
    // here, the page would be asked for at every frame while it fails.
    if (_cubit.state.of(widget.tab).moreFailed) return;
    if (_scroll.position.extentAfter < _fetchThreshold) _cubit.fetchMore(widget.tab);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return BlocBuilder<ConversationMediaCubit, ConversationMediaState>(
      buildWhen: (previous, current) => previous.of(widget.tab) != current.of(widget.tab),
      builder: (context, state) {
        final page = state.of(widget.tab);
        switch (page.status) {
          case ConversationMediaStatus.loading:
            return const Center(child: CircularProgressIndicator());
          case ConversationMediaStatus.error:
            return NoDataPlaceholder(
              content: Text(l10n.messaging_ConversationMedia_failure),
              actions: [_RetryButton(onPressed: () => _cubit.retry(widget.tab))],
            );
          case ConversationMediaStatus.ready:
            if (page.items.isEmpty) {
              return NoDataPlaceholder(
                content: Text(switch (widget.tab) {
                  ConversationAttachmentsTab.media => l10n.messaging_ConversationMedia_emptyMedia,
                  ConversationAttachmentsTab.files => l10n.messaging_ConversationMedia_emptyFiles,
                }),
              );
            }
            // A first page too short to scroll gives no scroll to ask for
            // the next one by.
            WidgetsBinding.instance.addPostFrameCallback((_) => _maybeFetchMore());
            final locale = Localizations.localeOf(context);
            final monthFormat = context.read<AppTime>().monthYearFormat(locale);
            return CustomScrollView(
              controller: _scroll,
              slivers: [
                for (final month in monthsOf(page.items)) ...[
                  SliverToBoxAdapter(child: _MonthHeading(monthFormat.format(month.first.createdAt.toLocal()))),
                  switch (widget.tab) {
                    // The viewer pages over everything loaded, not over the month alone.
                    ConversationAttachmentsTab.media => _MediaGrid(items: month, all: page.items),
                    ConversationAttachmentsTab.files => _FilesList(items: month),
                  },
                ],
                SliverToBoxAdapter(
                  child: _PageEnd(page: page, onRetry: () => _cubit.retry(widget.tab)),
                ),
              ],
            );
        }
      },
    );
  }
}

/// The items, which come newest first, cut into runs of one month of the
/// device's own calendar: a month is a heading and what was sent in it.
@visibleForTesting
List<List<ConversationAttachment>> monthsOf(List<ConversationAttachment> items) {
  final months = <List<ConversationAttachment>>[];
  DateTime? current;
  for (final item in items) {
    final at = item.createdAt.toLocal();
    if (current == null || at.year != current.year || at.month != current.month) {
      months.add([]);
      current = at;
    }
    months.last.add(item);
  }
  return months;
}

/// The name of a month over what was sent in it.
class _MonthHeading extends StatelessWidget {
  const _MonthHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Text(text, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ),
    );
  }
}

/// The pictures and videos of a month as square tiles, as many to a row as
/// the width takes; a tap opens the viewer on the tile, paging over all that
/// is loaded.
class _MediaGrid extends StatelessWidget {
  const _MediaGrid({required this.items, required this.all});

  final List<ConversationAttachment> items;
  final List<ConversationAttachment> all;

  void _open(BuildContext context, MessageAttachment opened) {
    AttachmentViewer.show(context, [for (final item in all) item.attachment], opened);
  }

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 128,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return AttachmentOnScreenMark(
            key: ValueKey(item.attachment.id),
            entry: AttachmentOnScreen(
              attachment: item.attachment,
              conversation: context.read<ConversationMediaCubit>().kind,
              sentAt: item.createdAt,
            ),
            child: AttachmentTile(
              attachment: item.attachment,
              onOpen: (opened) => _open(context, opened),
              // A grid of many small tiles: thumbnails, and nothing moves.
              drawsFile: false,
            ),
          );
        },
      ),
    );
  }
}

/// The other files of a month, each drawn as in a bubble, with the day and
/// the time of its message beside it.
class _FilesList extends StatelessWidget {
  const _FilesList({required this.items});

  final List<ConversationAttachment> items;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final appTime = context.read<AppTime>();
    final dayFormat = appTime.dayMonthFormat(locale);
    // Hours and minutes, as a message of the conversation shows its time.
    final timeFormat = appTime.hourMinuteFormat(locale);
    final theme = Theme.of(context);
    final dateStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.separated(
        itemCount: items.length,
        // The line starts where the text of a row does, past its round mark.
        separatorBuilder: (context, index) => const Divider(height: 1, indent: 56),
        itemBuilder: (context, index) {
          final item = items[index];
          final at = item.createdAt.toLocal();
          return Padding(
            key: ValueKey(item.attachment.id),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => AttachmentsWidthScope(
                      width: constraints.maxWidth,
                      child: AttachmentOnScreenMark(
                        entry: AttachmentOnScreen(
                          attachment: item.attachment,
                          conversation: context.read<ConversationMediaCubit>().kind,
                          sentAt: item.createdAt,
                        ),
                        child: MessageAttachmentFile(attachment: item.attachment),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(dayFormat.format(at), style: dateStyle),
                      Text(timeFormat.format(at), style: dateStyle),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The end of a list: the next page on its way, or the retry of one that was
/// not read.
class _PageEnd extends StatelessWidget {
  const _PageEnd({required this.page, required this.onRetry});

  final ConversationMediaTabState page;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (page.moreFailed) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Text(context.l10n.messaging_ConversationMedia_moreFailed, textAlign: TextAlign.center),
            _RetryButton(onPressed: onRetry),
          ],
        ),
      );
    }
    return HistoryFetchIndicator(page.fetchingMore);
  }
}

class _RetryButton extends StatelessWidget {
  const _RetryButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SemanticAction(
      identifier: conversationMediaRetryId,
      child: TextButton(onPressed: onPressed, child: Text(context.l10n.messaging_ActionBtn_retry)),
    );
  }
}
