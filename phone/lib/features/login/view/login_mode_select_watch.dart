import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'login_mode_select_params.dart';
import 'widgets/login_mode_select_widgets.dart';

/// The landing on a watch face.
///
/// Not the phone screen made smaller: a watch shows one thing and one
/// action. With a single way in, the brand sits in the middle of the face and
/// the button fills its bottom edge. With several - more launch buttons, or
/// the demo build's custom sign-in - the face becomes a short list the user
/// scrolls, because two edge buttons do not fit and a row of small ones
/// cannot be hit.
///
/// A brand whose greeting is a long note can put the way in first instead
/// ([LoginModeSelectWatchLayout.actionFirst]): a small logo on top, the ways
/// in under it, and the greeting below them.
class LoginModeSelectWatch extends StatelessWidget {
  const LoginModeSelectWatch({super.key, required this.params});

  final LoginModeSelectParams params;

  @override
  Widget build(BuildContext context) {
    final single = params.entries.length == 1 && params.customCoreEntry == null;
    final actionFirst = params.style?.watchLayout == LoginModeSelectWatchLayout.actionFirst;

    return LoginModeSelectScaffold(
      params: params,
      body: SemanticId(
        identifier: loginModeScreenId,
        child: switch ((actionFirst, single)) {
          (true, _) => _ActionFirstLayout(params: params),
          (false, true) => _EdgeLayout(params: params),
          (false, false) => _ListLayout(params: params),
        },
      ),
    );
  }
}

/// The brand in the middle of the face, the one way in along its bottom.
///
/// A greeting the face cuts short opens whole on the watch's text page, and
/// going back returns to the landing.
class _EdgeLayout extends StatelessWidget {
  const _EdgeLayout({required this.params});

  final LoginModeSelectParams params;

  @override
  Widget build(BuildContext context) {
    return WatchEdgeLayout(
      body: _Brand(
        params: params,
        logoHeight: context.isSmallWatch ? 46 : 56,
        onMore: () => _openGreeting(context, params),
      ),
      edge: (context, overlay) => LoginModeSelectEntryButton(
        entry: params.entries.single,
        style: overlay.merge(params.buttonStyle),
        // One line: the edge narrows with the face, so a second line would
        // run past its curve.
        maxLines: 1,
      ),
    );
  }
}

/// The ways in as a list under a small brand header.
class _ListLayout extends StatelessWidget {
  const _ListLayout({required this.params});

  final LoginModeSelectParams params;

  @override
  Widget build(BuildContext context) {
    return WatchScrollList(
      bottom: [_EntryButtons(params: params)],
      children: [
        _BrandHeader(params: params),
        SizedBox(height: context.adaptiveMetrics.gap * 2),
      ],
    );
  }
}

/// The ways in first: a small logo on top, the ways in under it and the
/// greeting below them, as one column.
///
/// A column the face holds rests with the ways in and the greeting on its
/// bottom, the spare room between them and the logo - or, where the theme
/// asks for [LoginModeSelectWatchAlignment.top], right under the logo, the
/// spare room below. One it does not hold - a brand's long note, a large
/// logo, a raised font scale - scrolls, the ways in first and the greeting
/// read whole under them.
class _ActionFirstLayout extends StatelessWidget {
  const _ActionFirstLayout({required this.params});

  final LoginModeSelectParams params;

  @override
  Widget build(BuildContext context) {
    final greeting = params.greeting;
    final gap = context.adaptiveMetrics.gap;
    final top = params.style?.watchActionAlignment == LoginModeSelectWatchAlignment.top;

    final logo = [
      _WatchLogo.of(context, params, _GreetingSize.logoHeight, top: context.watchListPadding().top),
      SizedBox(height: gap),
    ];
    final actions = [
      _EntryButtons(params: params),
      if (greeting != null) ...[SizedBox(height: gap * 1.5), _GreetingRead(greeting: greeting, params: params)],
    ];

    return WatchScrollList(
      childrenAlignment: Alignment.topCenter,
      bottom: top ? const [] : actions,
      children: top ? [...logo, ...actions] : logo,
    );
  }
}

/// The ways in as pills, one under another, the demo build's custom sign-in
/// last.
class _EntryButtons extends StatelessWidget {
  const _EntryButtons({required this.params});

  final LoginModeSelectParams params;

  @override
  Widget build(BuildContext context) {
    final gap = context.adaptiveMetrics.gap;
    final buttonStyle = WatchPill.style.merge(params.buttonStyle);
    final customCore = params.customCoreEntry;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, entry) in params.entries.indexed) ...[
          if (index > 0) SizedBox(height: gap * 1.5),
          LoginModeSelectEntryButton(entry: entry, style: buttonStyle, maxLines: 2),
        ],
        if (customCore != null) ...[
          SizedBox(height: gap * 1.5),
          _CustomCoreButton(
            entry: customCore,
            shortTitle: params.customCoreShortTitle,
            color: params.style?.secondaryActionColor ?? Theme.of(context).colorScheme.onSurface,
          ),
        ],
      ],
    );
  }
}

/// Opens the greeting whole on the watch's text page; going back returns to
/// the landing.
void _openGreeting(BuildContext context, LoginModeSelectParams params) {
  unawaited(
    // Navigate rather than push: a second tap on the way there must not
    // stack the same text twice.
    context.router.root.navigate(
      WatchTextScreenPageRoute(
        text: params.greeting!,
        style: _GreetingSize.style(context, params, _GreetingSize.read),
        background: params.style?.background,
        contentThemeOverride: params.style?.contentThemeOverride ?? ThemeMode.system,
      ),
    ),
  );
}

/// The demo build's custom sign-in as one outlined line on the page.
///
/// The face holds [shortTitle]; the full phrase stays the name assistive
/// technology reads.
class _CustomCoreButton extends StatelessWidget {
  const _CustomCoreButton({required this.entry, required this.shortTitle, required this.color});

  final LoginModeSelectEntry entry;
  final String shortTitle;

  /// The colour the page's background calls for.
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SemanticAction(
      label: entry.title,
      identifier: entry.semanticsId,
      child: OutlinedButton(
        key: entry.buttonKey,
        // A narrower padding than the pill's, so the short title keeps to one
        // line on the smallest face.
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          foregroundColor: color,
          disabledForegroundColor: color.withValues(alpha: 0.38),
        ).copyWith(side: WidgetStateProperty.resolveWith(_side)).merge(WatchPill.style),
        onPressed: entry.onPressed,
        child: ExcludeSemantics(
          child: Text(shortTitle, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
        ),
      ),
    );
  }

  BorderSide _side(Set<WidgetState> states) {
    return BorderSide(color: color.withValues(alpha: states.contains(WidgetState.disabled) ? 0.19 : 0.5));
  }
}

/// The greeting's sizes on a watch: the brand's colour, weight and plate at
/// a size a face can hold - the phone's display size would not fit a word.
abstract final class _GreetingSize {
  /// A greeting the brand area holds whole, as a name or a slogan.
  static double whole(BuildContext context) => context.isSmallWatch ? 16 : 18;

  /// A greeting read as text: the list header and the whole of it.
  static const read = 13.0;

  /// A greeting too long for [whole], on the landing.
  static const small = 11.0;

  /// The logo over a greeting read as text, so the text gets the room.
  static const logoHeight = 28.0;

  /// The most lines of the greeting the theme lets the landing show; null
  /// without a cap.
  static int? maxLines(LoginModeSelectParams params) {
    final lines = params.style?.watchGreetingMaxLines;
    return lines == null || lines < 1 ? null : lines;
  }

  static ExtendedTextStyle style(BuildContext context, LoginModeSelectParams params, double size) {
    final onboardingStyle = params.style?.onboardingTextStyle;
    // Text set tighter than a title's line, so a paragraph shows more of it.
    final textStyle = Theme.of(context).textTheme.titleMedium
        ?.merge(onboardingStyle?.textStyle)
        .copyWith(fontSize: size, height: size > read ? null : 1.3);
    return (onboardingStyle ?? const ExtendedTextStyle()).copyWith(textStyle: textStyle);
  }
}

/// How the greeting goes into the brand area: whole at [size], or cut to
/// [maxLines] with a way to the rest. Below its whole size the logo steps
/// down to [_GreetingSize.logoHeight].
class _GreetingFit {
  const _GreetingFit(this.size, {this.maxLines});

  final double size;
  final int? maxLines;

  bool get whole => size > _GreetingSize.read;

  static const _chevronSize = 16.0;

  /// The largest of the greeting's sizes that holds it whole in [area]
  /// under its logo, else its small size cut to the lines left. [logoRoom]
  /// is the room a logo of the height given takes, gap included. With
  /// [maxLines], the theme's cap, a greeting counts as whole only within
  /// that many lines, and a cut one shows no more of them.
  static _GreetingFit measure(
    BuildContext context, {
    required String greeting,
    required LoginModeSelectParams params,
    required Size area,
    required double wholeLogoHeight,
    required double Function(double logoHeight) logoRoom,
    int? maxLines,
  }) {
    final padding = params.style?.onboardingTextStyle?.decoration?.padding ?? EdgeInsets.zero;
    final width = area.width - padding.horizontal;
    double height(double size) {
      final logo = size > _GreetingSize.read ? wholeLogoHeight : _GreetingSize.logoHeight;
      return area.height - logoRoom(logo) - padding.vertical;
    }

    for (final size in [_GreetingSize.whole(context), _GreetingSize.small]) {
      final painter = _laidOut(context, greeting, params, size, width);
      final fits =
          painter.height <= height(size) && (maxLines == null || painter.computeLineMetrics().length <= maxLines);
      painter.dispose();
      if (fits) return _GreetingFit(size);
    }

    final painter = _laidOut(
      context,
      greeting,
      params,
      _GreetingSize.small,
      math.max(0, width - _chevronSize - ExtendedText.trailingGap),
    );
    final lines = painter.computeLineMetrics();
    final lineHeight = painter.height / lines.length;
    painter.dispose();
    final room = math.max(1, (height(_GreetingSize.small) / lineHeight).floor());
    return _GreetingFit(_GreetingSize.small, maxLines: maxLines == null ? room : math.min(room, maxLines));
  }

  /// Whether the greeting at [size], laid out [width] wide, runs past
  /// [maxLines].
  static bool exceeds(
    BuildContext context, {
    required String greeting,
    required LoginModeSelectParams params,
    required double size,
    required double width,
    required int maxLines,
  }) {
    final painter = _laidOut(context, greeting, params, size, width);
    final lines = painter.computeLineMetrics().length;
    painter.dispose();
    return lines > maxLines;
  }

  // Laid out as the Text that shows it will be: over the ambient default
  // style, in the app's locale and line height behaviour.
  static TextPainter _laidOut(
    BuildContext context,
    String greeting,
    LoginModeSelectParams params,
    double size,
    double width,
  ) {
    return TextPainter(
      text: TextSpan(
        text: greeting,
        style: DefaultTextStyle.of(context).style.merge(_GreetingSize.style(context, params, size).textStyle),
      ),
      textAlign: TextAlign.center,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      textHeightBehavior: DefaultTextHeightBehavior.maybeOf(context),
    )..layout(maxWidth: math.max(0, width));
  }
}

/// The brand's logo on the landing, at the height an arrangement gives it
/// and as the theme's watch block sets it: scaled from that height, with
/// room around it and placed across the face.
abstract final class _WatchLogo {
  /// A theme's scale is kept within these: smaller and the logo is a speck,
  /// larger and it takes the face from the way in.
  static const _minScale = 0.5;
  static const _maxScale = 2.0;

  static double _height(LoginModeSelectParams params, double height) {
    final scale = params.style?.watchLogoScale;
    if (scale == null || !scale.isFinite) return height;
    return height * scale.clamp(_minScale, _maxScale);
  }

  /// The theme's room around the logo, none of it below zero: a negative
  /// inset is not room, and a layout cannot take it.
  static EdgeInsets _padding(LoginModeSelectParams params) {
    final padding = params.style?.watchLogoPadding;
    if (padding == null) return EdgeInsets.zero;
    double positive(double value) => value.isFinite && value > 0 ? value : 0;
    return EdgeInsets.fromLTRB(
      positive(padding.left),
      positive(padding.top),
      positive(padding.right),
      positive(padding.bottom),
    );
  }

  /// The logo at [height] as the theme sets it.
  ///
  /// [top] is how far the logo stands below the face's top edge, where that
  /// is known: on a round face a logo placed to a side keeps within the
  /// circle there.
  static WatchLogo of(BuildContext context, LoginModeSelectParams params, double height, {double? top}) {
    final style = params.style;
    final padding = _padding(params);
    return WatchLogo(
      style: style?.pictureLogoStyle,
      height: _height(params, height),
      padding: style?.watchLogoAlignment == null || top == null
          ? padding
          : padding + EdgeInsets.symmetric(horizontal: _sideInset(context, top + padding.top)),
      alignment: style?.watchLogoAlignment,
      // A scale the theme sets is a size it asks for, so a picture smaller
      // than that grows to it; without one the logo keeps to its own size.
      fit: style?.watchLogoScale?.isFinite ?? false ? BoxFit.contain : BoxFit.scaleDown,
    );
  }

  /// How much further in than the list's own side padding a row standing
  /// [top] below a round face's top edge keeps, to stay within the circle.
  static double _sideInset(BuildContext context, double top) {
    return math.max(0, context.watchSideInsetAt(top) - context.watchListPadding().left);
  }

  /// The room [of] takes, its padding included; none without a logo.
  static double room(LoginModeSelectParams params, double height) {
    final style = params.style;
    if (style?.pictureLogoStyle == null) return 0;
    return _height(params, height) + _padding(params).vertical;
  }
}

/// The logo and the greeting as the list header: the greeting read as text,
/// and no shrinking to fit, since the list scrolls.
class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.params});

  final LoginModeSelectParams params;

  @override
  Widget build(BuildContext context) {
    final greeting = params.greeting;
    return _BrandColumn(
      logo: _WatchLogo.of(context, params, _GreetingSize.logoHeight),
      greeting: greeting == null ? null : _GreetingRead(greeting: greeting, params: params),
    );
  }
}

/// The logo and the greeting in the middle of the face, the greeting
/// measured against the room: whole when it fits, else its first lines with
/// a way to the rest.
class _Brand extends StatelessWidget {
  const _Brand({required this.params, required this.logoHeight, required this.onMore});

  final LoginModeSelectParams params;
  final double logoHeight;

  /// Opens the greeting whole, from the first lines of one the room cuts
  /// short.
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final greeting = params.greeting;
    final gap = context.adaptiveMetrics.gap;

    return LayoutBuilder(
      builder: (context, constraints) {
        final fit = greeting == null
            ? null
            : _GreetingFit.measure(
                context,
                greeting: greeting,
                params: params,
                area: constraints.biggest,
                wholeLogoHeight: logoHeight,
                // The gap above the greeting stays when there is no logo.
                logoRoom: (height) => _WatchLogo.room(params, height) + gap,
                maxLines: _GreetingSize.maxLines(params),
              );
        final maxLines = fit?.maxLines;

        final content = _BrandColumn(
          logo: _WatchLogo.of(context, params, fit == null || fit.whole ? logoHeight : _GreetingSize.logoHeight),
          greeting: greeting == null || fit == null
              ? null
              : maxLines != null
              ? _GreetingTeaser(
                  greeting: greeting,
                  style: _GreetingSize.style(context, params, fit.size),
                  maxLines: maxLines,
                  onTap: onMore,
                )
              : _GreetingText(greeting: greeting, params: params, size: fit.size),
        );

        // A guard for the window nobody designed for (a raised font scale on
        // the smallest face): the brand block shrinks, the button below never
        // does.
        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth),
              child: content,
            ),
          ),
        );
      },
    );
  }
}

/// The logo over the greeting.
class _BrandColumn extends StatelessWidget {
  const _BrandColumn({required this.logo, required this.greeting});

  final Widget logo;
  final Widget? greeting;

  @override
  Widget build(BuildContext context) {
    final greeting = this.greeting;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        logo,
        if (greeting != null) ...[SizedBox(height: context.adaptiveMetrics.gap), greeting],
      ],
    );
  }
}

/// The greeting whole, centred, at one of its [_GreetingSize]s.
class _GreetingText extends StatelessWidget {
  const _GreetingText({required this.greeting, required this.params, required this.size});

  final String greeting;
  final LoginModeSelectParams params;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExtendedText(
      greeting,
      extendedStyle: _GreetingSize.style(context, params, size),
      textAlign: TextAlign.center,
    );
  }
}

/// The greeting as text in a column that scrolls: whole, or - where the
/// theme caps its lines and it runs past them - its first lines with a way
/// to the rest.
class _GreetingRead extends StatelessWidget {
  const _GreetingRead({required this.greeting, required this.params});

  final String greeting;
  final LoginModeSelectParams params;

  @override
  Widget build(BuildContext context) {
    final maxLines = _GreetingSize.maxLines(params);
    // The column is as wide as the face inside the list's padding; measured
    // from that, since a column sized by its content cannot ask its room.
    final plate = params.style?.onboardingTextStyle?.decoration?.padding ?? EdgeInsets.zero;
    final width = MediaQuery.sizeOf(context).width - context.watchListPadding().horizontal - plate.horizontal;
    final cut =
        maxLines != null &&
        _GreetingFit.exceeds(
          context,
          greeting: greeting,
          params: params,
          size: _GreetingSize.read,
          width: width,
          maxLines: maxLines,
        );
    if (!cut) return _GreetingText(greeting: greeting, params: params, size: _GreetingSize.read);
    return _GreetingTeaser(
      greeting: greeting,
      style: _GreetingSize.style(context, params, _GreetingSize.read),
      maxLines: maxLines,
      onTap: () => _openGreeting(context, params),
    );
  }
}

/// The greeting's first lines and a chevron; a tap opens it whole.
///
/// Assistive technology reads the whole greeting here, so nothing of it is
/// lost to the cut.
class _GreetingTeaser extends StatelessWidget {
  const _GreetingTeaser({required this.greeting, required this.style, required this.maxLines, required this.onTap});

  final String greeting;
  final ExtendedTextStyle style;
  final int maxLines;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SemanticAction.button(
      label: greeting,
      identifier: loginModeScreenGreetingId,
      child: GestureDetector(
        key: loginModeScreenGreetingKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ExcludeSemantics(
          child: ExtendedText(
            greeting,
            extendedStyle: style,
            textAlign: TextAlign.center,
            maxLines: maxLines,
            trailing: Icon(Icons.chevron_right, size: _GreetingFit._chevronSize, color: style.textStyle?.color),
          ),
        ),
      ),
    );
  }
}
