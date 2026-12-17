# App bar picture

A brand's picture - a round logo, a square on a plate, a wide wordmark, a plate across the
corner - in the leading corner of the main tabs' app bar, with or without the app name after it.

Last reviewed: 2026-12-17

## Behaviour

The bar of every main tab (Favorites, Recents, Contacts, Keypad, Chats, Voicemail, Call center,
an embedded tab) shows the picture at its left edge, then the app name unless the brand hid it,
then the bar's own controls. While the session connects, the "Connecting..." line takes the
name's place; the picture stays. The picture does not grow with the system text size.

Other bars - settings, a contact, a call - have a back button in that corner and never show it.

## Configuration

`leading` of `AppBarConfig`: globally in `bar.appBarConfig` of the widget config, per page in
`<Page>Config.appBarStyle` of the page config. Fields:
[page_configuration.md, Leading picture](../reference/page_configuration.md#leading-picture-leading).

A page's `leading` falls through to the global one field by field (`padding`, `margin` and
`borderRadius` come over whole). `hidden: true` on a page drops the global picture there.
The page override reaches the bars of Favorites, Recents, Contacts, Keypad and Chats; Voicemail,
Call center and an embedded tab show the global picture, because their screens do not apply a
page bar style at all today.

The picture is a vector image (`ImageSource.uri`, SVG): the app draws theme images as vectors
only. A config that names no picture, or one that cannot be opened, leaves the corner empty.

## Layout rules

The app keeps the picture inside the bar whatever the config says:

- It is the bar's leading widget (`AppBar.leading`), so `margin.left: 0` and a fill reach the
  screen edge. The gap to the name is `margin.right`; the bar's `titleSpacing` is 0 next to it.
- Taller than the bar (48 dp) less the vertical margin, the box shrinks whole and keeps its
  proportions.
- Wider than half the bar, only the box's width gives way and `fit` places the picture in what
  is left: a plate meant to fill the bar's height still does on a 320 dp screen, and the
  "Connecting..." line and the account button keep their room.
- A hidden name stays in the tree, invisible and on one line: the bar's title is the node a
  screen reader announces a newly opened tab by. The picture itself is decoration and is not
  read out.

## Code

| Part | Where |
|---|---|
| Config | `AppBarLeadingConfig`, `BorderRadiusConfig` in `packages/theme_schema` |
| Page over global | `lib/theme/extension/app_bar_config_merge.dart` |
| Config to style | `lib/theme/factory/theme_data/app_bar_leading_style_factory.dart` |
| Style | `AppBarLeadingStyle` (`lib/theme/styles/`), a theme extension; per page `BaseScreenStyle.appBarLeading`, layered by `ThemedScaffold` |
| Drawing | `AppBarLeadingSlot` in `MainAppBar` (`lib/widgets/`) |
| Tests | `test/theme/app_bar_leading_style_factory_test.dart`, `test/theme/app_bar_config_merge_test.dart`, `test/widgets/main_app_bar_test.dart`; pictures: `LOOK=1 fvm flutter test test/look/app_bar_leading_look_test.dart --update-goldens` |
