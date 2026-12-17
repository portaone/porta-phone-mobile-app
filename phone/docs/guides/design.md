# Design

Where the screens of the app are drawn, and the order a visible change is made in.

Last reviewed: 2026-12-17

What the app looks like is kept on one design canvas, PortaPhone, a Claude artifact shared with
the organisation: everyone at PortaOne can open and edit it. The way into it from the code is
[design_index.md](../reference/design_index.md): every screen, one row each, by the screen code
its artboard is titled with.

The link to the canvas is not in the repository, because the repository is mirrored publicly. It
is `PORTAPHONE_DESIGN_URL` in `phone/.env` (see `.env.example`) or in the environment, and
`tool/scripts/design_url.sh` prints it; in a worktree without its own `.env` the script reads the
main checkout's. Ask a teammate for the value.

## The canvas

One canvas, nine pages: Kit; Phone, Watch, Tablet and Desktop, drawn from the Kit; and Phone: shots,
Watch: shots, Tablet: shots and Desktop: shots, screenshots of the real app. Tablet and Desktop
differ by window size, not by layout: the code has three device classes (watch, handset, large;
see [../architecture/adaptive_layout.md](../architecture/adaptive_layout.md)), and Desktop is the
web build in a full browser window.

### Kit and theme

Kit holds what every screen is built from: about thirty handset components - top bar, bottom
navigation, list row, avatar, settings row, text field, buttons, dialpad, call buttons, chat
bubble, dialog, snackbar and the rest - and three watch components: a chip row, the edge button at
the bottom of a round screen, and a round tile with a label. Each component is an artboard of its
own with its variants as properties, and a screen mounts it rather than copying it, so a change to
a component reaches every screen that uses it.

Colours, the logo, the app name and the typeface are not in the components: they are CSS variables
in one file of the canvas, `project/theme.css`, which the Tokens artboard shows. The file is made
from a brand's `color_scheme.light.config.json`, its `widget.light.config.json` for the
typeface and its `page.light.config.json` for the sign-in and call backgrounds and the keypad
digits (the files `assets/themes/` holds). Every colour is the palette value as the app draws it:
nothing is lightened or darkened for contrast, a low contrast is only noted in the file's header.
So a brand with another colour scheme or logo is one new `theme.css`, and every drawn page
repaints - no new screenshots.

### Drawn pages

- Phone: one artboard per screen state, 390x844, titled with the screen code.
- Tablet: the same screens at 600x1000 dp. The app has no tablet layout today, the handset one
  stretches, and the page draws exactly that.
- Desktop: the same screens as fluid pages at 1440x900, as the web build stretches them, except
  the call screens, which the web build lays out in a row: caller, buttons, hang up.
- Watch: the round 192 dp screen, drawn from the watch components: the home grid of sections,
  chip lists, the edge button for call, hang up, new chat and reply.

In Play the drawn screens link to each other: the bottom navigation, the account avatar, sign-in
through to the tabs, the keypad to a call. Not every screen is drawn yet; the sticky note on each
page lists what is still only on the shots pages.

### Shots

The shots pages hold screenshots of the real app on the test stand (a
phone, a tablet, a Wear OS emulator, a browser), so they show what ships today. Private data in
the screenshots (phone book numbers, session tokens) is masked.

On these pages one artboard is one screen. The first card is the screen in its base state: a
full-featured brand on a backend that supports everything. The cards after it are the same screen
under one gate each, in the order:

- `C-` a backend capability (what `system-info` reports as supported),
- `K-` a brand configuration switch (`app.config.json`),
- `L-` sign-in options, `P-` presence, `T-` sign-in theme, `V-` backend version, `D-` account data,
- `E-` an environment state: no network, loading, an error, an empty list, many items, a long
  translation, dark theme, a denied permission.

The note under each card names the gate, the variant and the screenshot it was taken from. A grey
card marks a state that the test stand cannot produce, with the reason, so a missing card is never
a guess. Which source decides each gate is described in
[../architecture/feature_gates.md](../architecture/feature_gates.md) and
[../reference/application_config.md](../reference/application_config.md).

## A visible change keeps the canvas in step

The canvas shows the app as it is and as it is about to be. A change that alters what the user
sees changes the canvas before its first push to Gerrit (WIP included), by the rules below: from
that push on, others review and build on it. An agent does it on its own with the `design-sync`
skill and says in its hand-over what it drew or why it could not. Work that stays in a local
branch - a prototype, a probe, an experiment never pushed - does not touch the canvas, unless
someone asks for a design of it.

1. A change asked for as a design starts on the canvas: the new or changed screens are drawn
   first, the ticket links to them, and the code follows them. A difference found while building
   goes back to the canvas first.
2. A change that comes as code (a new screen, a new state, a moved control, a new string on a
   screen) brings the canvas along before it is pushed to Gerrit. Later patchsets that change
   the screens again update the boards again before their push.
3. A change with no visual effect (logic, performance, a fix that keeps the screen as it is)
   leaves the canvas alone.
4. When the change is merged, the shots of the screen are retaken from a stand build. The shots
   pages are never drawn: they hold screenshots of the real app only.

### Adding a screen (a new frame)

- **Code.** A new screen gets a new code, `B-<AREA>-<NAME>` in capitals (`B-SET-LANG`), and a
  row in [design_index.md](../reference/design_index.md). A sub-page of a screen (a settings
  page, a sheet over a screen) takes the parent's area: `SET-`, `CALL-`, `LOGIN-`.
- **Every device class the screen exists on.** One board per page, the code without `B-` after
  the page prefix: `ph-<CODE>.dc.html` (Phone, 390x844), `tb-<CODE>.dc.html` (Tablet, 600x1000),
  `dt-<CODE>.dc.html` (Desktop, 1440x900, fluid), `wt-<CODE>.dc.html` (Watch, 192x192, radius
  96). A screen a device class does not have is not drawn there, and the page's sticky note says
  so (the web build has no audio device choice, the browser picks the output; the watch has no log
  console). Which
  class has which screen: [../architecture/adaptive_layout.md](../architecture/adaptive_layout.md).
- **Title.** `B-<CODE> <Name>`: the code first, so the index and the board find each other.
- **Built from the Kit only.** Components through `<dc-import>`; colours, the logo, the app name
  and the typeface through the variables of `theme.css`, never a colour or a font of its own. A
  kind of element the Kit lacks becomes a Kit component first (a board on page Kit, in the row
  of its kind, with its variants as properties), then the screen uses it.
- **Text is the app's.** Labels, titles and messages are the English values of
  `lib/l10n/arb/app_en.arb`, copied, never paraphrased. Sample data is the stand's: names
  `Stand 5554xx`, numbers `5554xx`, never a real person's name, number or address.
- **Placement.** In the section row the screen belongs to, after its last board; the step
  between boards is 470 on Phone, 680 on Tablet, 1560 on Desktop and 252 on Watch. A row longer
  than the page is wide (7, 7, 3 and 8 boards) wraps into a new line under it. A screen of a new
  area starts a new section: a title note, the boards 240 below it, and everything under it
  moved down. Nothing overlaps.
- **Links.** In Play the control that opens the screen links to its board
  (`<a href="ph-<CODE>.dc.html">`), and the screen's back arrow links back.

### Changing a screen

- Edit the board in place: the file, the code and the title stay, so links and the index keep
  working.
- A change to something several screens share (a row, a bar, a button, a dialog) is made in its
  Kit component, not on one screen; every screen that imports it repaints. Look at each of them
  after the change.
- A new state of an existing screen (a gate, an empty list, an error) is a board of its own next
  to the base one, `ph-<CODE>-<STATE>.dc.html`, titled `B-<CODE> <state>`.
- A board that grows or shrinks moves the boards under it by the same amount.
- A screen removed from the app is removed from every drawn page and from `canvas.json`, and
  its row in the index is deleted.

### Publishing a change to the canvas

- Read the live version first (`list_files`, `read_file`), change only the boards the change is
  about and `canvas.json`, and publish them as one version with `mode: patch` and
  `base_version` set to the live version. Never `mode: replace`, never the files of the canvas
  type, never the shots pages.
- `canvas.json` is shared by everyone who edits the canvas, the canvas itself included (it saves
  boards moved by hand), and a publish from an older base is not refused: it is applied over the
  newer version and replaces the whole file. So `canvas.json` is read again right before the
  publish and only your own entries are put into that copy; after the publish, a result whose
  `appliedOver` is not your base means someone published in between: read `canvas.json` again
  and check that both their entries and yours are there.
- Before publishing, `python3 tool/design/check_canvas.py <dir>` over the local copy: sizes,
  overlaps, missing imports and links, English only.
- After publishing, look at the changed boards on the canvas when a browser is at hand; the
  checker sees files, not how they render.
- The version label says what changed, in plain words.

## Keeping the index up to date

[design_index.md](../reference/design_index.md) lists the screens by code: a screen code, its
name, how many states are shot and how many are unreachable. A new screen adds its row in the
same change that draws it. Every artboard title starts with
its screen code, so the code is how a row and its artboard find each other; a redrawn artboard keeps
its code, and a new screen gets a new code and a new row.
