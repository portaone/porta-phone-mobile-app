# Patching a released version

How a fix reaches a version that is already cut, without becoming a new version.

Last reviewed: 2026-12-14

For the build itself see [Build](build.md); for the cut, the tag message and what follows a tag,
[Release](release.md).

---

## The shape of a patch

A patch keeps the release's name and raises its build number. `pubspec.yaml` carries two
version fields and only one of them moves:

| Field | Value | Moves on a patch |
|---|---|---|
| `version:` | `0.0.0+0` by convention, never edited | no |
| `app_version:` | the release version, `X.Y.Z+N` | yes, `+N` only |

So `1.16.5+0` becomes `1.16.5+1`. The release is still 1.16.5; the store and the phone version
registry tell the two builds apart by the build number.

callkeep follows the same shape. When the round changes anything under `callkeep/`, its build
number moves too: `version: 1.8.0+0` in `callkeep/webtrit_callkeep/pubspec.yaml` becomes
`1.8.0+1`, and the `webtrit_callkeep` entry in `phone/pubspec.lock` with it. `A.B.C` stays: the
next cut moves it on `master`, so the numbers of a branch and of `master` never meet. A round that
does not touch `callkeep/` leaves its number alone.

---

## The steps

On `release/X.Y.Z`:

1. Cherry-pick the fix from `master` with `git cherry-pick -x`, always: the `(cherry picked from
   commit ...)` line it adds is how the branch says which `master` commit each fix came from. Take
   the commit that is already merged there - a patch is never the first place a fix lands,
   because then it would be missing from the next release. Work off `origin/release/X.Y.Z`: a local `release/X.Y.Z` left from an
   earlier round points at an older head, and a round built on it ships without the previous bump.
2. If the cherry-picks changed `callkeep/`
   (`git diff --stat origin/release/X.Y.Z HEAD -- callkeep`), raise callkeep's build number in a
   commit of its own, `WT-1234 Bump callkeep to A.B.C+M` (`WT-1234` is the release ticket):
   `version:` in `callkeep/webtrit_callkeep/pubspec.yaml` and the `webtrit_callkeep` entry in
   `phone/pubspec.lock`;
   `flutter pub get` afterwards leaves the lock unchanged.
3. Raise `app_version` to `X.Y.Z+N`, one line, in a commit of its own
   ([The ticket of a round](#the-ticket-of-a-round)).
4. Push the fixes and the bumps as one chain, as WIP, to `release/X.Y.Z` under one topic
   (`scripts/gerrit-push.sh --target release/X.Y.Z --topic WT-5678`, see
   [The ticket of a round](#the-ticket-of-a-round)). The release owner publishes and submits it.
5. **Tag the merged commit `X.Y.Z+N` by hand**, annotated, after checking its `app_version`, with a
   message that says what the round adds over `+N-1`
   ([The tag message](release.md#the-tag-message)); push the tag with `--no-verify`.
6. Pin `X.Y.Z+N` in the configurator and leave the `X.Y.Z` registration as it is (the
   configurator backend's `docs/reference/api/phone-versions.md`, "Pinning a patch build").

Step 5 is the one that is easy to skip and the one that everything downstream needs. See below.

On a branch that is weeks old, rehearse first in a throwaway worktree: does the cherry-pick apply,
and does the branch still pass its tests?

```sh
git worktree add --detach ../cp-probe origin/release/X.Y.Z
cd ../cp-probe && git cherry-pick -x <fix commits>
cd phone && flutter pub get && flutter test
git worktree remove --force ../cp-probe
```

---

## The ticket of a round

The fixes keep their own commits and tickets (`WT-5678 ...`). The bumps - `WT-1234 Bump callkeep
to A.B.C+M` when there is one, and `WT-1234 Release X.Y.Z+N` - carry the release ticket, the same
one as the cut: every version change of a release, the cut and each round, is under one ticket, and
a round of several fixes needs no choice between them (`WT-2249 Release 1.20.0+1`..`+3`,
`WT-2350 Release 1.21.0+2`, `+3`).

The chain goes up under one topic: the fix's ticket when the round ships one fix, so the round is
found with the fix (`WT-2350 Release 1.21.0+3` was submitted with topic `WT-2440`), and the release
ticket when it ships several.

## Several fixes, several releases

Fixes waiting at the same time go in one round with one set of bumps: every `+N` is a build, a
pin, a scan and a QA pass.

A fix needed by more than one live release is a round on each branch, the same day. Each branch
gets its own cherry-picks (conflicts differ between branches), its own bump and its own tag. The
`+N` numbers of two branches are independent of each other.

---

## The tag nobody creates

Nothing creates it: no Jenkins job tags a commit. A patch therefore never produces a tag on its
own.

The configurator offers phone refs from tags and nothing else, and both the build (including the
one testers are given) and the scan that pins a phone version point at a ref from that list. A
patch commit without its own tag cannot be built, tested or pinned.

---

## Never move a published tag

Re-pointing `X.Y.Z` at the patch would leave one entry in the picker, which is tempting, and it is
still wrong: the build already shipped under that tag stops being reachable by name, and anyone who
fetched it keeps a different commit under the same name. Tags here are immutable. A patch gets its
own.
