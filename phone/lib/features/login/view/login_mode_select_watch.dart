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
        child: switch ((single, actionFirst)) {
          (true, false) => _EdgeLayout(params: params),
          (false, false) => _ListLayout(params: params),
          (true, true) => _ActionFirstLayout(params: params),
          (false, true) => _ActionFirstListLayout(params: params),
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

/// The one way in first: a small logo on top, the button under it, and the
/// greeting below the button.
///
/// A greeting that fits whole sits with the button on the bottom of the
/// face, the room left over between them and the logo - or, where the theme
/// asks for [LoginModeSelectWatchAlignment.top], right under the logo, the
/// room left over below them. One that does not
/// takes all the room under the button: its plate runs down to the face's
/// edge and its first lines show, with a way to the rest. The face does not
/// scroll, so the button stays where the eye lands.
class _ActionFirstLayout extends StatelessWidget {
  const _ActionFirstLayout({required this.params});

  final LoginModeSelectParams params;

  @override
  Widget build(BuildContext context) {
    final greeting = params.greeting;
    final gap = context.adaptiveMetrics.gap;
    final list = context.watchListPadding();
    final top = params.style?.watchActionAlignment == LoginModeSelectWatchAlignment.top;

    return Padding(
      // The bottom of the list's padding is left to the greeting's room: a
      // plate may run into it, the text stays out of it.
      padding: list.copyWith(bottom: 0),
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            _WatchLogo.of(
              context,
              params,
              _GreetingSize.logoHeight,
              top: list.top,
              maxHeight: greeting == null ? null : _logoRoomLeft(context, greeting, constraints.biggest, list.bottom),
            ),
            SizedBox(height: gap),
            Expanded(
              child: Column(
                // The spare room above them, or below.
                mainAxisAlignment: top ? MainAxisAlignment.start : MainAxisAlignment.end,
                children: [
                  LoginModeSelectEntryButton(
                    entry: params.entries.single,
                    style: WatchPill.style.merge(params.buttonStyle),
                    maxLines: 1,
                  ),
                  if (greeting == null)
                    SizedBox(height: list.bottom)
                  else ...[
                    SizedBox(height: gap * 1.5),
                    Flexible(
                      child: _GreetingBelow(greeting: greeting, params: params, bottomInset: list.bottom),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The height a scaled logo may take of [area], the face under the top
  /// padding: what is left once the button and the greeting at its small
  /// size - its first two lines at most, in their plate - have their room.
  double _logoRoomLeft(BuildContext context, String greeting, Size area, double bottomInset) {
    final gap = context.adaptiveMetrics.gap;
    final plate = params.style?.onboardingTextStyle?.decoration?.padding ?? EdgeInsets.zero;
    final painter = TextPainter(
      text: TextSpan(
        text: greeting,
        style: DefaultTextStyle.of(context).style
            .merge(_GreetingSize.style(context, params, _GreetingSize.small).textStyle),
      ),
      textAlign: TextAlign.center,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 2,
    )..layout(maxWidth: math.max(0, area.width - plate.horizontal));
    final lines = painter.height;
    painter.dispose();
    final room = lines + plate.top + math.max(plate.bottom, bottomInset);
    return area.height - gap - WatchPill.height - gap * 1.5 - room - _WatchLogo._padding(params).vertical;
  }
}

/// The greeting in the room under the way in, down to the face's edge.
class _GreetingBelow extends StatelessWidget {
  const _GreetingBelow({required this.greeting, required this.params, required this.bottomInset});

  final String greeting;
  final LoginModeSelectParams params;

  /// The bottom of the room the text keeps out of: where a round face
  /// narrows.
  final double bottomInset;

  /// How far above the face's bottom edge lines of [width], centred on the
  /// face, still fit whole: on a round face, where the circle's chord is as
  /// wide as they are - lower than the list's own inset, which keeps clear a
  /// full-width row; on a rectangular face, that inset.
  double _textInset(BuildContext context, double width) {
    if (!context.isRoundScreen) return bottomInset;
    final radius = MediaQuery.sizeOf(context).height / 2;
    final half = width / 2;
    return math.min(bottomInset, radius - math.sqrt(math.max(0, radius * radius - half * half)));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = constraints.biggest;
        final whole = _GreetingFit.measure(
          context,
          greeting: greeting,
          params: params,
          area: Size(area.width, math.max(0, area.height - bottomInset)),
          // No logo shares this room: it sits over the button.
          wholeLogoHeight: 0,
          logoRoom: (_) => 0,
        );

        // Whole: as tall as it is, so the column takes the button down with
        // it to the bottom of the face.
        if (whole.maxLines == null) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExtendedText(
                greeting,
                extendedStyle: _GreetingSize.style(context, params, whole.size),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: bottomInset),
            ],
          );
        }

        // Cut: the plate fills the room to the face's edge, and the text
        // inside it keeps its padding and stays above the narrowing bottom.
        final plate = params.style?.onboardingTextStyle?.decoration;
        final padding = plate?.padding ?? EdgeInsets.zero;
        final inner = padding.copyWith(
          bottom: math.max(padding.bottom, _textInset(context, area.width - padding.horizontal)),
        );
        final fit = _GreetingFit.measure(
          context,
          greeting: greeting,
          params: params,
          area: Size(math.max(0, area.width - inner.horizontal), math.max(0, area.height - inner.vertical)),
          wholeLogoHeight: 0,
          logoRoom: (_) => 0,
          padding: EdgeInsets.zero,
        );
        final style = _GreetingSize.style(context, params, fit.size);
        final bare = ExtendedTextStyle(textStyle: style.textStyle);
        final maxLines = fit.maxLines;

        // Whole in the room that reaches lower, where a round face still
        // holds its lines: the plate wraps it, as a greeting that fits does,
        // rather than run empty to the edge.
        if (maxLines == null) {
          return Align(
            alignment: Alignment.topCenter,
            child: ExtendedText(greeting, extendedStyle: style, textAlign: TextAlign.center),
          );
        }

        final text = _GreetingTeaser(
          greeting: greeting,
          style: bare,
          maxLines: maxLines,
          onTap: () => _openGreeting(context, params),
        );

        // The whole plate opens the greeting, not only its lines: it reads
        // as one card down to the face's edge. Screen readers reach it
        // through the lines' own button.
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () => _openGreeting(context, params),
          child: DecoratedBox(
            decoration: BoxDecoration(color: plate?.color, borderRadius: plate?.borderRadius),
            child: Padding(
              padding: inner,
              // A guard for the window nobody designed for (a raised font
              // scale on the smallest face): the greeting shrinks, the button
              // above never does.
              child: Align(
                alignment: Alignment.topCenter,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: math.max(0, area.width - inner.horizontal)),
                    child: text,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The ways in first as a list: a small logo, the buttons, and the greeting
/// under them, read whole as the list scrolls.
class _ActionFirstListLayout extends StatelessWidget {
  const _ActionFirstListLayout({required this.params});

  final LoginModeSelectParams params;

  @override
  Widget build(BuildContext context) {
    final greeting = params.greeting;
    final gap = context.adaptiveMetrics.gap;

    return WatchScrollList(
      children: [
        _WatchLogo.of(context, params, _GreetingSize.logoHeight, top: context.watchListPadding().top),
        SizedBox(height: gap),
        _EntryButtons(params: params),
        if (greeting != null) ...[
          SizedBox(height: gap * 2),
          ExtendedText(
            greeting,
            extendedStyle: _GreetingSize.style(context, params, _GreetingSize.read),
            textAlign: TextAlign.center,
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
  /// is the room a logo of the height given takes, gap included. [padding]
  /// is the room the greeting's plate takes inside [area], the style's own
  /// by default.
  static _GreetingFit measure(
    BuildContext context, {
    required String greeting,
    required LoginModeSelectParams params,
    required Size area,
    required double wholeLogoHeight,
    required double Function(double logoHeight) logoRoom,
    EdgeInsets? padding,
  }) {
    final plate = padding ?? params.style?.onboardingTextStyle?.decoration?.padding ?? EdgeInsets.zero;
    final width = area.width - plate.horizontal;
    double height(double size) {
      final logo = size > _GreetingSize.read ? wholeLogoHeight : _GreetingSize.logoHeight;
      return area.height - logoRoom(logo) - plate.vertical;
    }

    // Laid out as the Text that shows it will be: over the ambient default
    // style, in the app's locale and line height behaviour.
    final defaultStyle = DefaultTextStyle.of(context).style;
    TextPainter laidOut(double size, double width) {
      return TextPainter(
        text: TextSpan(text: greeting, style: defaultStyle.merge(_GreetingSize.style(context, params, size).textStyle)),
        textAlign: TextAlign.center,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        textHeightBehavior: DefaultTextHeightBehavior.maybeOf(context),
      )..layout(maxWidth: width);
    }

    for (final size in [_GreetingSize.whole(context), _GreetingSize.small]) {
      final painter = laidOut(size, width);
      final fits = painter.height <= height(size);
      painter.dispose();
      if (fits) return _GreetingFit(size);
    }

    final painter = laidOut(_GreetingSize.small, math.max(0, width - _chevronSize - ExtendedText.trailingGap));
    final lines = painter.computeLineMetrics();
    final lineHeight = painter.height / lines.length;
    painter.dispose();
    final maxLines = (height(_GreetingSize.small) / lineHeight).floor();
    return _GreetingFit(_GreetingSize.small, maxLines: math.max(1, maxLines));
  }
}

/// The brand's logo on the landing, at the height an arrangement gives it
/// and as the theme's watch block sets it: scaled from that height, with
/// room around it and placed across the face.
abstract final class _WatchLogo {
  /// A theme's scale is kept within these: smaller and the logo is a speck,
  /// larger and it crowds out the way in.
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
  /// [maxHeight] is what the screen can spare: a scale past [height] grows
  /// the logo only as far as that, so the way in and the greeting keep their
  /// room. [top] is how far the logo stands below the face's top edge; on a
  /// round face a logo placed to a side keeps within the circle's chord
  /// there.
  static WatchLogo of(
    BuildContext context,
    LoginModeSelectParams params,
    double height, {
    double? maxHeight,
    double? top,
  }) {
    final style = params.style;
    final padding = _padding(params);
    var scaled = _height(params, height);
    if (maxHeight != null && scaled > height) scaled = math.max(height, math.min(scaled, maxHeight));
    return WatchLogo(
      style: style?.pictureLogoStyle,
      height: scaled,
      padding: style?.watchLogoAlignment == null || top == null
          ? padding
          : padding + EdgeInsets.symmetric(horizontal: _chordInset(context, top + padding.top)),
      alignment: style?.watchLogoAlignment,
      // A scale the theme sets is a size it asks for, so a picture smaller
      // than that grows to it; without one the logo keeps to its own size.
      fit: style?.watchLogoScale?.isFinite ?? false ? BoxFit.contain : BoxFit.scaleDown,
    );
  }

  /// How much further in than the list's own side padding a row standing
  /// [top] below a round face's top edge keeps, to stay within the circle;
  /// none on a rectangular face or below the middle.
  static double _chordInset(BuildContext context, double top) {
    if (!context.isRoundScreen) return 0;
    final radius = MediaQuery.sizeOf(context).height / 2;
    final rise = radius - top;
    if (rise <= 0) return 0;
    final edge = radius - math.sqrt(math.max(0, radius * radius - rise * rise));
    return math.max(0, edge - context.watchListPadding().left);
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
      greeting: greeting == null
          ? null
          : ExtendedText(
              greeting,
              extendedStyle: _GreetingSize.style(context, params, _GreetingSize.read),
              textAlign: TextAlign.center,
            ),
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
              : ExtendedText(
                  greeting,
                  extendedStyle: _GreetingSize.style(context, params, fit.size),
                  textAlign: TextAlign.center,
                ),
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
