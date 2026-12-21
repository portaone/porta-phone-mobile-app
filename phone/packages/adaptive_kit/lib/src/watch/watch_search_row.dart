import 'package:material_ui/material_ui.dart';

import '../core/screen_shape.dart';
import '../core/semantic_action.dart';
import 'watch_keyboard_input.dart';
import 'watch_pill.dart';

/// The search of a list on a watch: an action button across the row, drawn
/// as the other pill buttons of a watch list (the list chooser, New chat) -
/// the search icon and its name; a tap opens the keyboard. Once a query is
/// typed the button shows it, with a cross to clear it, and a tap opens the
/// keyboard with the query in it.
///
/// It is a button, not a field ([WatchKeyboardInput]): a watch's keyboard
/// takes the whole face with a line of its own. What the field holds shows on
/// the button as it is typed, for a watch whose keyboard leaves the face in
/// view.
class WatchSearchRow extends StatefulWidget {
  const WatchSearchRow({
    super.key,
    required this.initialQuery,
    required this.onChanged,
    this.onSubmitted,
    required this.searchLabel,
    required this.clearLabel,
    this.fieldKey,
    this.searchIdentifier,
    this.clearKey,
    this.clearIdentifier,
  });

  /// The query the list is already narrowed by.
  final String initialQuery;

  final ValueChanged<String> onChanged;

  /// The keyboard's search key; the keyboard closes after it.
  final ValueChanged<String>? onSubmitted;

  /// The search's name for a screen reader, also on the button with no query.
  final String searchLabel;
  final String clearLabel;

  /// The phone's keys and ids of the search box, so automation finds it.
  final Key? fieldKey;
  final String? searchIdentifier;
  final Key? clearKey;
  final String? clearIdentifier;

  @override
  State<WatchSearchRow> createState() => _WatchSearchRowState();
}

class _WatchSearchRowState extends State<WatchSearchRow> {
  late final _controller = TextEditingController(text: widget.initialQuery);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    return WatchKeyboardInput(
      controller: _controller,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      textInputAction: TextInputAction.search,
      fieldKey: widget.fieldKey,
      builder: (context, open) => ValueListenableBuilder<TextEditingValue>(
        valueListenable: _controller,
        builder: (context, value, _) => _SearchButton(
          query: value.text,
          searchLabel: widget.searchLabel,
          clearLabel: widget.clearLabel,
          searchIdentifier: widget.searchIdentifier,
          clearKey: widget.clearKey,
          clearIdentifier: widget.clearIdentifier,
          onOpen: open,
          onClear: _clear,
        ),
      ),
    );
  }
}

/// The search as a pill button in the colours of the watch's pill buttons
/// (a tonal button): the icon and the search's name centred, or the icon and
/// the query with a cross to clear it.
class _SearchButton extends StatelessWidget {
  const _SearchButton({
    required this.query,
    required this.searchLabel,
    required this.clearLabel,
    required this.searchIdentifier,
    required this.clearKey,
    required this.clearIdentifier,
    required this.onOpen,
    required this.onClear,
  });

  final String query;
  final String searchLabel;
  final String clearLabel;
  final String? searchIdentifier;
  final Key? clearKey;
  final String? clearIdentifier;
  final VoidCallback onOpen;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final colorScheme = themeData.colorScheme;
    // The colours of a tonal button, as the list's other pill buttons.
    final foreground = colorScheme.onSecondaryContainer;
    final style = themeData.textTheme.labelLarge?.copyWith(color: foreground);
    final searching = query.isNotEmpty;

    return Material(
      color: colorScheme.secondaryContainer,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: SemanticAction(
              label: searching ? '$searchLabel: $query' : searchLabel,
              identifier: searchIdentifier,
              child: InkWell(
                onTap: onOpen,
                // The button's name is the label above; its words are for the eye.
                child: ExcludeSemantics(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: WatchPill.height),
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(start: 14, end: searching ? 0 : 14),
                      child: Row(
                        mainAxisAlignment: searching ? MainAxisAlignment.start : MainAxisAlignment.center,
                        spacing: 6,
                        children: [
                          // As on the other pill buttons: no icon where a small
                          // face needs the room for the words.
                          if (!context.isSmallWatch) Icon(Icons.search, size: 16, color: foreground),
                          Flexible(
                            child: Text(
                              searching ? query : searchLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: style,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (searching)
            SemanticAction(
              label: clearLabel,
              identifier: clearIdentifier,
              // Narrow, full height: the query needs the width more than
              // the cross does.
              child: IconButton(
                key: clearKey,
                icon: const Icon(Icons.close, size: 18),
                color: foreground,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 36, height: WatchPill.height),
                style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                onPressed: onClear,
              ),
            ),
        ],
      ),
    );
  }
}
