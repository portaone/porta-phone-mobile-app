# adaptive_kit

One app across a watch, a phone and later a larger screen: which device class a window is, one
decision point between a screen's arrangements, the screen shapes and parts a watch face
needs, and the parts a phone shares between features (an audio clip and its mini player). Depends on `material_ui` and `provider` only, so a part here knows no feature, theme
model or plugin of the app. How screens use it: [adaptive_layout.md](../../docs/architecture/adaptive_layout.md).

## Public API

`package:adaptive_kit/adaptive_kit.dart` exports everything. The sources sit in `lib/src`, one
folder per device a part is for:

`lib/src/core` - every device:

- Device class: `FormFactor`, `FormFactorBreakpoints`, `AdaptiveLayout`, `AdaptiveMetrics`.
- Face shape: `ScreenShape`, the value the app provides to the tree, and the `BuildContext`
  extension that answers `isRoundScreen`. Without a value, a square window of watch size counts
  as round.
- `SemanticAction`: one semantics node for an action, used across the app too.

`lib/src/watch` - the watch only:

- Screen shapes: `WatchActionLayout`, `WatchEdgeLayout`, `WatchScrollList`, `WatchIconGrid`,
  `WatchStatePage`, `WatchConfirm`.
- Parts: `WatchEdgeButton`, `WatchRoundButton`, `WatchKeyGrid`, `WatchListTile`,
  `WatchInfoRow`, `WatchListLabel`, `WatchListNote`, `WatchNoticeCard`, `WatchSearchRow`,
  `WatchKeyboardInput`, `WatchBubble`, `WatchPlayButton`, `WatchPill`, `WatchPillButton`,
  `WatchTitle`, `WatchLink`, `WatchToggleChip`, `WatchSpinner`, `WatchSeparator`,
  `WatchFadeMask`, `WatchStadiumFields`.

`lib/src/handset` - the phone and larger screens:

- Audio: `AudioClip` (variants `full` and `compact`, the statuses of one clip, `AudioClipLabels`
  for its words), `AudioPlayButton`, `AudioWaveform`, `AudioMiniBar` (the clip that plays or is
  paused, at the bottom of the toolbar, with its speed and loudspeaker), `formatClipTime`. They
  draw a state and report presses; the app's playback service plays and says which clip is
  active.

A new part goes into the folder of the devices it is drawn on.

What stays in the app, because it needs the app: `queryScreenShape()` (asks `device_profile`),
`WatchLogo` (the theme's images), `watchDialKeys` (the app's keypad model).

## Tests

`flutter test` here. Watch parts run on the watch faces in `test/helpers/screen_presets.dart`,
the only copy of the presets; the app's tests reach the same file through their `test/helpers`.
Phone parts run at a phone's width, and a part that has to fit a row is also tried at 320 dp
with the text scaled to 2.0 (`audio_mini_bar_test.dart`).
