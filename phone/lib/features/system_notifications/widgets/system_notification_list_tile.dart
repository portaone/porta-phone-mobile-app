import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';

import 'package:webtrit_phone/data/app_time.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/system_notification.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'system_notification_type_icon.dart';

class SystemNotificationListTile extends StatefulWidget {
  const SystemNotificationListTile(
    this.notification, {
    required this.timeOrDateFormat,
    this.seenPending = false,
    this.onSeen,
    this.onDelete,
    super.key,
  });

  final SystemNotification notification;
  final TimeOrDateFormat timeOrDateFormat;
  final bool seenPending;
  final VoidCallback? onSeen;

  /// Deletes the notification and answers whether it is gone. A swipe waits
  /// for the answer, so a refused delete springs back instead of leaving.
  final Future<bool> Function()? onDelete;

  @override
  State<SystemNotificationListTile> createState() => _SystemNotificationListTileState();
}

class _SystemNotificationListTileState extends State<SystemNotificationListTile> with TickerProviderStateMixin {
  late final controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 800), value: 1);
  late final animation = CurvedAnimation(parent: controller, curve: Curves.elasticOut);

  bool get seen => widget.notification.seen || widget.seenPending;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || seen) return;
      controller.value = 0;
      controller.forward();
      widget.onSeen?.call();
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final card = AnimatedContainer(
      duration: _readFade,
      curve: _readCurve,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        borderRadius: _cardRadius,
        color: seen ? _readSurface(colorScheme) : colorScheme.primaryContainer,
        border: Border(left: BorderSide(color: seen ? colorScheme.primary : colorScheme.tertiary, width: 4)),
      ),
      // Everything drawn on the card takes the role paired with the card's
      // surface and fades with it when the card is read. The colour reaches
      // the text and icons through the inherited styles, so the card body is
      // built once and only what draws in that colour repaints.
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: seen ? colorScheme.onSurface : colorScheme.onPrimaryContainer),
        duration: _readFade,
        curve: _readCurve,
        builder: (context, onCard, body) => IconTheme.merge(
          data: IconThemeData(color: onCard),
          child: DefaultTextStyle.merge(
            style: theme.textTheme.bodyMedium?.copyWith(color: onCard),
            child: body!,
          ),
        ),
        child: Column(
          children: [
            content(theme),
            LinkPreviewBuilder(
              text: widget.notification.content,
              builder: (context, preview, url) =>
                  LinkPreviewReveal(preview: preview, card: (preview) => linkPreview(preview, url, colorScheme)),
            ),
          ],
        ),
      ),
    );

    final onDelete = widget.onDelete;

    return SlideTransition(
      position: Tween<Offset>(begin: const Offset(0.05, -0.05), end: Offset.zero).animate(animation),
      child: FadeTransition(
        opacity: animation,
        child: Column(
          children: [
            const SizedBox(height: 8),
            // The margin sits outside the swipe so the area behind the card is
            // exactly the card: the delete background takes its shape, and the
            // date below stays where it is while the card moves.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: onDelete == null
                  ? card
                  : _SwipeToDelete(id: widget.notification.id, onDelete: onDelete, child: card),
            ),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: time(theme)),
          ],
        ),
      ),
    );
  }

  /// The date is drawn under the card, on the screen, so it keeps onSurface.
  Widget time(ThemeData theme) {
    return SizedBox(
      width: double.infinity,
      child: Text(
        widget.timeOrDateFormat.format(widget.notification.createdAt),
        style: theme.textTheme.labelSmall?.copyWith(fontSize: 10, color: theme.colorScheme.onSurface),
        textAlign: TextAlign.right,
      ),
    );
  }

  /// The title, the kind icon and the body, in the card's colour. A quote is
  /// marked by its edge alone: a fill under it would be a surface of its own
  /// with a text role of its own.
  Widget content(ThemeData theme) {
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(widget.notification.title, style: _bold)),
            Icon(widget.notification.type.icon, size: 20),
          ],
        ),
        Divider(height: 12, color: colorScheme.outlineVariant),
        FormattedText(
          text: widget.notification.content,
          style: _inherited,
          quoteDecoration: BoxDecoration(
            border: Border(left: BorderSide(color: colorScheme.outline, width: 2)),
          ),
          textWidthBasis: TextWidthBasis.longestLine,
        ),
      ],
    );
  }

  /// The preview is outlined rather than filled, for the same reason as a
  /// quote: its text stays on the card's surface and in the card's colour.
  Widget linkPreview(LinkPreview preview, Uri? url, ColorScheme colorScheme) {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (preview.image != null) ...[
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(4)),
              child: LinkPreviewImage(preview.image!),
            ),
            const SizedBox(height: 8),
          ],
          if (preview.title != null)
            Row(
              children: [
                Expanded(
                  child: Text(preview.title!, style: _bold, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.link_sharp, size: 16),
              ],
            ),
          if (preview.description != null) ...[Text(preview.description!)],
          if (preview.image != null && preview.title == null && preview.description == null)
            Row(
              children: [
                Expanded(
                  child: Text(url.toString(), style: _bold, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.link_sharp, size: 16),
              ],
            ),
        ],
      ),
    );
  }
}

final _cardRadius = BorderRadius.circular(8);

/// How long a card takes to turn from unread to read; its surface and its
/// colour fade together.
const _readFade = Duration(seconds: 5);
const _readCurve = Curves.easeOut;

/// Text on the card adds only its weight; the colour, size and family come
/// from the card's inherited style.
const _inherited = TextStyle();
const _bold = TextStyle(fontWeight: FontWeight.bold);

/// Swiping a notification card away deletes it.
///
/// The swipe waits for [onDelete]: a delete that did not happen springs the
/// card back. What the card uncovers has its shape and is not clipped, so the
/// card leaves past the screen edge. A swipe is out of reach of a screen
/// reader, so the same delete is offered as an action of the card.
class _SwipeToDelete extends StatelessWidget {
  const _SwipeToDelete({required this.id, required this.onDelete, required this.child});

  final int id;
  final Future<bool> Function() onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: context.l10n.system_notifications_SemanticsAction_delete): onDelete,
      },
      child: Dismissible(
        key: ValueKey(id),
        direction: DismissDirection.endToStart,
        // The error container is laid over the card's own surface rather than
        // shown as it is: on its own it is a saturated red that shouts in a
        // list a person is tidying up.
        background: DecoratedBox(
          decoration: BoxDecoration(
            color: Color.alphaBlend(colorScheme.errorContainer.withValues(alpha: 0.45), _readSurface(colorScheme)),
            borderRadius: _cardRadius,
          ),
          child: Padding(
            padding: const EdgeInsets.only(right: 24),
            child: Align(
              alignment: Alignment.centerRight,
              child: Icon(Icons.delete_outline, color: colorScheme.onErrorContainer),
            ),
          ),
        ),
        confirmDismiss: (_) => onDelete(),
        child: child,
      ),
    );
  }
}

/// A read card, a shade lighter than the screen behind it.
///
/// In the stock dark theme the screen behind the list is as light as
/// `surfaceBright`, the lightest surface role, so a card in any surface role
/// melts into it or reads as a hole. A little of `onSurface` laid over
/// `surfaceBright` lifts it instead, stays neutral, and follows the brand's
/// scheme.
Color _readSurface(ColorScheme colorScheme) =>
    Color.alphaBlend(colorScheme.onSurface.withValues(alpha: 0.06), colorScheme.surfaceBright);
