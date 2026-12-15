# Release

How a new version of the app is cut: version bumps on `master`, a release branch, and a tag. A fix
to a version already cut is in [Patching a released version](hotfix_builds.md); the build and the
store uploads are in [Build](build.md); how callkeep is declared on `master` and on release
branches is in [The callkeep dependency](../reference/callkeep_dependency.md). The push form used
below is in [Pushing to Gerrit](../../../docs/gerrit_push.md).
Last reviewed: 2026-12-15.

## The release ticket

Every release has a YouTrack ticket of its own, opened by the release manager, and nothing is cut
without it. It is usually shared with the backend release of the same date, so its summary names
both (`Release v1.5.0 and mob1.22.0`) and its Planned Version is `mob/X.Y.Z`. Find it with
`project: WT summary: {mob*}` or `Planned Version: mob/X.Y.Z`. When there is none, ask the release
manager for one: a feature ticket or the previous release's ticket is not borrowed.

Every commit the cut makes carries this ticket's id, and it is the topic they are pushed under.
`WT-1234` below stands for it. The bumps of every patch round carry it too, while the fixes keep
their own tickets ([Patching a released version](hotfix_builds.md#the-ticket-of-a-round)).

The wiki release checklist of the backend (`addon_mart_scheme`, Core, Janus, monitoring) is not
the app's: the app takes only the ticket id from it and ships as described here.

## The steps

1. **Look at what is still open.** Anything that has to ride along is better merged before the
   cut than cherry-picked after it:

   ```sh
   git fetch origin
   git ls-remote origin 'refs/heads/release/*' 'refs/tags/X.Y*'    # nothing for X.Y.Z yet
   ssh -p 29418 git.portaone.com gerrit query 'status:open repo:porta-phone/mobile-app' limit:40
   ```

2. **Bump on `master`.** In a branch off `origin/master`:
   - if `callkeep/` changed since the previous release tag, `WT-1234 Bump callkeep to A.B.C`:
     `version:` in `callkeep/webtrit_callkeep/pubspec.yaml` and the `version:` of the
     `webtrit_callkeep` entry in `phone/pubspec.lock`. The number follows semver by content: new
     behaviour or a raised platform floor is a minor, fixes only a patch; the body says which.
     Only the umbrella `webtrit_callkeep` moves, the platform packages keep their numbers, and
     the build number goes back to `+0` (a patch round raises it on the branch,
     [Patching a released version](hotfix_builds.md#the-shape-of-a-patch)).
     `flutter pub get` afterwards leaves the lock unchanged;
   - then `WT-1234 Release X.Y.Z`: `app_version: X.Y.Z+0` in `phone/pubspec.yaml`, one line,
     nothing else. `master` never holds a canary version: a canary lives on `dev/canary` and
     its tag ([Canary builds](canary_builds.md)).

   Push both as WIP under the ticket's topic (`scripts/gerrit-push.sh --topic WT-1234`); the release
   owner publishes and submits them.
3. **Cut the branch** at the merge commit of those bumps on `master`, after checking it:

   ```sh
   git fetch origin
   git show <merge commit>:phone/pubspec.yaml | grep '^app_version:'      # X.Y.Z+0
   git push --no-verify origin <merge commit>:refs/heads/release/X.Y.Z
   ```

   The branch is `release/X.Y.Z`, no `v`. A branch cannot be deleted or moved afterwards: a
   `release/v1.19.0` pushed by mistake stays on the server for good.
4. **Tag the same commit**, annotated, with a message that says what the release carries
   ([The tag message](#the-tag-message)). Show the message to the release owner before the push:

   ```sh
   git tag -a X.Y.Z+0 <merge commit> -F tag-message.txt
   git show --no-patch X.Y.Z+0
   git push --no-verify origin refs/tags/X.Y.Z+0
   git ls-remote origin refs/heads/release/X.Y.Z 'refs/tags/X.Y.Z*'     # both on <merge commit>
   ```

   `master`, the branch and the tag now agree. `master` keeps `app_version: X.Y.Z+0` until the
   next release; patch rounds raise `+N` on the branch only.
5. **After the tag**: the mirror, the configurator and the build ([After the tag](#after-the-tag)).

Bump on `master` first, then branch. When the bumps went onto the release branch only, `master`
missed them and needed them cherry-picked afterwards.

`--no-verify` on the branch and the tag pushes is required, not a shortcut: the commit is already
on `master`, and a plain push runs the four-minute pre-push gate and then dies with SIGPIPE
without creating the ref.

To see whether `callkeep/` changed since the previous release:
`git diff --stat <previous tag> origin/master -- callkeep`.

## The tag message

Every tag, the cut's `X.Y.Z+0` as well as each `+N`, says what that build carries. GitHub's Tags
page shows it under the name; a bare `Release X.Y.Z` says nothing the name does not.

- It starts with `X.Y.Z+N:` and goes straight to the content. No `Release X.Y.Z` line.
- One paragraph per change, in product words: what a user or an operator saw before and what the
  build does now, with the ticket in brackets. No change numbers, hashes, branches or file names.
- `+0`: what the release brings compared with the previous release, from
  `git log --no-merges <previous X.Y.Z+0>..<merge commit>`, grouped by ticket - features first,
  then fixes, then the internal line (the callkeep number). A long release gets one line per
  ticket.
- `+N`: what this round adds over `+N-1`, one paragraph per fix.
- Wrapped at 72 columns, plain ASCII.

```text
X.Y.Z+0: compared with <previous X.Y.Z>.

<feature, as a user sees it> (WT-1234).

Fixed: <what went wrong before, what the build does now> (WT-1234).

callkeep A.B.C.
```

The configurator lists tag names only, so the message does not reach the deploy screen; it is read
on GitHub and with `git show`.

## After the tag

**The mirror.** The tag and the branch reach `github.com/portaone/porta-phone-mobile-app` within
a minute:

```sh
git ls-remote https://github.com/portaone/porta-phone-mobile-app.git \
  'refs/tags/X.Y.Z+0' 'refs/heads/release/X.Y.Z'
```

`PortaOne-Inc/porta-phone-mobile-app` is an older mirror that still holds `1.16.6+0`: a check there
finds a plausible tag and reads as a lagging mirror rather than a wrong URL.

**The configurator.** It offers phone refs from tags. Phone versions -> Pin the new version; the
pin starts the schema scan in the build pipeline, which deposits the version's schema. A scan that
fails is rerun as the same run: a new run carries a new correlation id and settles a different
row. A scan of a cut that touches nothing under `phone/packages/theme_schema` or
`phone/assets/themes` adds, reshapes and removes nothing:
`git diff --stat <previous tag> <tag> -- phone/packages/theme_schema phone/assets/themes`.

**Until QA has passed**, keep the tag off the deploy screen: switch it off in Phone versions. A
tag switched off can still be pinned, but nobody can deploy from it.

**The build** is the "PortaOne builder" pipeline on the Deploy screen: pick the version, Android
and iOS.

## Rules

**`app_version` equals the tag exactly, `+N` included.** Every release and patch tag so far
carries the `app_version` of its own name: `1.18.0+2` is a commit with `app_version: 1.18.0+2`.
A tag on a commit whose version was not bumped produces a build that reports a version its tag
does not carry, and the app's version gate (`lib/features/version_gate/`) compares against that
reported version.

**A published tag cannot be corrected.** Besides the policy in
[Patching a released version](hotfix_builds.md), the server refuses it for a normal user:

```
git push origin :refs/tags/X                -> prohibited by Gerrit: not permitted: delete
git push --force origin <sha>:refs/tags/X   -> prohibited by Gerrit: not permitted: force update
```

So there is no re-cutting the same version. A tag on the wrong commit is superseded by the next
build number: bump `app_version` to `+1` in a change of its own, and tag its merge commit. The
wrong tag stays as a version that was never built, which is cheaper than one name meaning two
commits. `1.16.6+0` is such a tag.

**A release branch is changed only through review.** Creating `refs/heads/release/X.Y.Z` is
allowed; updating it directly is refused (`not permitted: update`). Everything after the cut goes
to `refs/for/release/X.Y.Z`, as WIP, and is submitted by the release owner.

**The branch never merges back.** `master` is the only integration line: a fix lands there first
and is cherry-picked onto the branch.

**Tags come from Gerrit only.** A tag made on GitHub is not in Gerrit, and the mirror sync drops it.

## Tags in a local clone

**Local tags are not what the server has.** A clone that predates the move to Gerrit holds over a
thousand tags from the GitHub era (`v1.15.*`, `*_apk_*`, `shorebird-*` and others) that no remote
carries, because git never prunes tags on its own. Ask the server:

```sh
git ls-remote --tags origin
```

**`git tag --contains` is wrong for old releases.** The migration rewrote history, so the old
tags point at commits that are not ancestors of `master`. Find which release first carried a
change by content instead:

```sh
git show "$(git rev-parse '1.16.5^{commit}'):lib/app/router/app_router.dart" | grep -c '<marker>'
```

**Old tags have the old layout.** Before the monorepo the app sat at the root (`lib/...`); now it
is `phone/lib/...`. A script that walks tags has to try both paths.

**In zsh, brace the variable in a ref expression.** In `"$c:lib/..."` zsh reads `:l` as a
modifier (lowercase) and the path arrives mangled; write `"${c}:lib/..."`.
