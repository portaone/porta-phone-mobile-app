---
name: design-sync
description: Brings the PortaPhone design canvas (a Claude artifact) in step with a change to the app's screens - draws a new screen on every device page it exists on, redraws a changed one, adds a Kit component, places the boards, checks and publishes them. Load it when a change adds or changes a screen, a page, a dialog, a sheet, a visible state, a control, a label on a screen or a theme value, when a request says design, canvas, mockup, frame, artboard, "draw it", "update the design", or before handing over any change that alters what the user sees.
---

# Design sync

When: the change in hand alters what the user sees - a new screen or sub-page, a new state, a
moved or renamed control, a new string on a screen, a shared widget restyled - and is about to be
pushed to Gerrit (the first push, WIP included, and every later patchset that changes the screens
again); or someone asks for a design. Not when it keeps every screen as it is, and not for a
branch that stays local: a prototype or a probe that is never pushed leaves the canvas alone. The rules for what to draw and where are
[design.md](../../../phone/docs/guides/design.md); this is the procedure.

## Steps

1. **The canvas link.** `bash phone/tool/scripts/design_url.sh`. It exits 1 when
   `PORTAPHONE_DESIGN_URL` is not configured: then skip the canvas, finish the code, and say in
   the hand-over that the design was not updated and which screens need drawing. Never write the
   link into the repository, a commit message or a doc: the repository is mirrored publicly.
2. **Access.** The canvas is edited through the claude-artifacts tools (`get_artifact`,
   `list_files`, `read_file`, `publish_files`). They come with an interactive Claude session
   signed in to claude.ai; a headless run (`claude -p`, the way background agents are started)
   has none of them. No such tools in this session, or the artifact refuses the edit: same as
   step 1 - skip, finish the code, report what is left to draw, so an interactive session can
   draw it.
3. **Read the live state.** `get_artifact` with the link: note `slug`, `version`, `title` and
   `read`. `list_files`, then `read_file` with `path`, one file per call, for
   `project/canvas.json`, `project/theme.css`, the boards you change, one board of the same kind
   on each page to copy from, and the Kit components the screen uses (`paths` is refused on an
   artifact other people have written to, and this one is shared). Save them under one local
   folder (the session's scratch space, never the repository) - that folder is what the checker
   and the publish read.
4. **Decide the boards.** From design.md: the screen code, the device pages it exists on
   (`phone/docs/architecture/adaptive_layout.md`), new board or edit in place, a new Kit
   component or not. Take every label from `phone/lib/l10n/arb/app_en.arb`.
5. **Draw.** Copy the nearest board of the same kind and change it; keep its structure. Traps of
   the board runtime:
   - an imported board collapses `height: 100%`: fill a parent with `position: absolute;
     inset: 0` instead;
   - the property name `name` is reserved: call it `label`, `title`, `person`;
   - the defaults in `data-props` do not reach a board that imports the component: repeat them
     as fallbacks in `renderVals()`;
   - colours only as `var(--...)` from `theme.css`; a link to another screen is
     `href="<prefix>-<CODE>.dc.html"`.
6. **Place.** Add each new board to `canvas.json` (`boards`: `x`, `y`, `w`, `h`, `title`,
   `page`, `is_interactive: true` for a screen; `expand: "fill"` on Desktop; `radius: 96` on
   Watch) and to `order`. Positions by the placement rules of design.md; a board that changes
   height moves the boards under it.
7. **Check.** `python3 phone/tool/design/check_canvas.py <folder>` until it prints
   `problems 0`.
8. **Publish once.** Right before it, `get_artifact` again and `read_file` the live
   `project/canvas.json`; put only your own entries (the boards you added, moved or resized, the
   notes you added) into that fresh copy and run the checker on it again. A publish from an older
   base is not refused: it lands on the newer version and replaces the whole `canvas.json`, so a
   stale copy erases what others placed. Then `publish_files` with the slug, `base_version` =
   the version you just read, `shared_live` = its `read` value, `artifact_title` = its `title`
   (needed when the canvas is not yours), `mode: "patch"`, and only the files you changed
   (`as: "project/<file>"`). Label: what changed, in plain words. Never `mode: "replace"`,
   never the type's files (`artifact-type/*`, `SKILL.md`), never the shots pages.
   - The result's `appliedOver` differs from your `base_version`: someone published in between.
     Read `canvas.json` again and check that their entries and yours are both there; put back
     what is missing and publish once more.
   - Refused because this client publishes only to the user's own artifacts, or the user cannot
     edit the canvas: do not look for another way; say so in the hand-over with the boards left
     to draw, as in step 1.
9. **Look.** With a browser at hand, open the canvas, go to each page you changed and look at the
   boards at full size: clipped text, overflow, a wrong colour, a dead link. Fix and publish
   again. Without a browser, say in the hand-over that the boards were checked by the checker
   only.
10. **Index and hand-over.** A new screen adds its row to
    `phone/docs/reference/design_index.md` in the same change as the code. The hand-over names the
    boards drawn or changed, the canvas version published, and anything not drawn with the reason.

## Never

- the canvas link in the repository;
- a screenshot of a person's real data on the canvas; stand data only;
- an invented label: the app's English strings only;
- a component copied into a screen instead of imported from the Kit.
