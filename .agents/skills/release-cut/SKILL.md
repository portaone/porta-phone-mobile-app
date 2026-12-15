---
name: release-cut
description: Prepare an app release X.Y.Z+0 or a patch build X.Y.Z+N - the release ticket, the callkeep version bump, the app_version bump, the release/X.Y.Z branch, the annotated tag with its message, and what follows the tag (mirror, configurator pin, build) - and show the push commands for the release owner. Load when a request says cut a release, release branch, release/X.Y.Z, tag a version, tag message, patch build, patch round, hotfix, +N, app_version or bump callkeep.
---

# Release cut

When: a new version is cut from `master`, or a fix goes into a version already cut as `X.Y.Z+N`.
A build of `master` for the canary brand (`X.Y.Z-canary.N`) is not a release: that is
`canary-build`. The process is [release.md](../../../phone/docs/guides/release.md) and
[hotfix_builds.md](../../../phone/docs/guides/hotfix_builds.md); the push form is
[gerrit_push.md](../../../docs/gerrit_push.md).

Pushing a branch or a tag is the release owner's step and cannot be undone. Prepare the commits,
the tag message and the exact commands, and show them; run a push only when explicitly asked to
run that push. Every change pushed for review goes up as WIP; the release owner publishes and
submits it.

## Steps: a new release X.Y.Z+0

1. Find the release ticket (`WT-1234` below): YouTrack `project: WT summary: {mob*}` or
   `Planned Version: mob/X.Y.Z`. None - stop and ask for one; never borrow a feature ticket or the
   previous release's ([The release ticket](../../../phone/docs/guides/release.md#the-release-ticket)).
2. Check nothing is cut yet and nothing open must ride along:
   `git ls-remote origin 'refs/heads/release/*' 'refs/tags/X.Y*'` and
   `ssh -p 29418 git.portaone.com gerrit query 'status:open repo:porta-phone/mobile-app' limit:40`.
   Name the open changes that look release-bound to the person who asked.
3. Branch off `origin/master`: `git fetch origin && git switch -c WT-1234-release-X.Y.Z origin/master`.
4. Find the previous release tag on the server (`git ls-remote --tags origin`, not `git tag`),
   fetch it (`git fetch origin tag <prev>`) and check callkeep:
   `git diff --stat <prev> origin/master -- callkeep`.
5. If `callkeep/` changed, commit `WT-1234 Bump callkeep to A.B.C`: `version:` in
   `callkeep/webtrit_callkeep/pubspec.yaml` and the `version:` of the `webtrit_callkeep` entry
   in `phone/pubspec.lock` (`grep -n -A6 '^  webtrit_callkeep:' phone/pubspec.lock`). Minor for new
   behaviour or a raised platform floor, patch for fixes only, build number back to `+0`; the
   body says which.
   `(cd phone && flutter pub get) && git status --short` stays clean.
6. Commit `WT-1234 Release X.Y.Z`: `app_version: X.Y.Z+0` in `phone/pubspec.yaml`, over a canary
   version if `master` holds one. Leave `version: 0.0.0+0` as it is.
7. Confirm callkeep is still a path dependency:
   `grep -A4 '^  webtrit_callkeep:' phone/pubspec.yaml` shows `path:` and no `git:`.
8. Show the push: `scripts/gerrit-push.sh --dry-run --topic WT-1234`. Run it without `--dry-run`
   only when asked.
9. After both are merged, find the merge commit on `origin/master` and check it:
   `git fetch origin && git show <commit>:phone/pubspec.yaml | grep '^app_version:'` prints
   `app_version: X.Y.Z+0`.
10. Write the tag message to a file
    ([The tag message](../../../phone/docs/guides/release.md#the-tag-message)): `X.Y.Z+0:`, then
    what the release brings over the previous `+0`, from
    `git log --no-merges <previous X.Y.Z+0>..<commit>` grouped by ticket. Never `Release X.Y.Z`.
11. Show the message and print, for the release owner, the branch, tag and checks:

    ```sh
    git push --no-verify origin <commit>:refs/heads/release/X.Y.Z
    git tag -a X.Y.Z+0 <commit> -F tag-message.txt
    git push --no-verify origin refs/tags/X.Y.Z+0
    git ls-remote origin refs/heads/release/X.Y.Z 'refs/tags/X.Y.Z*'
    git ls-remote --tags https://github.com/portaone/porta-phone-mobile-app.git | grep -F 'X.Y.Z+0'
    ```

12. Then the steps after the tag: [After the tag](../../../phone/docs/guides/release.md#after-the-tag).

## Steps: a patch build X.Y.Z+N

1. The fix is merged on `master` first; take that merged commit. Several fixes waiting at once go
   in one round. A fix for more than one live release is a round on each branch.
2. Check the branch can be verified:
   `git ls-tree --name-only origin/release/X.Y.Z | grep -E '^(Dockerfile|\.jenkins)$'` prints both.
3. Branch off `origin/release/X.Y.Z` (never a local `release/X.Y.Z`, it may be a round behind),
   `git cherry-pick -x <master commit>` - `-x` every time, never a plain cherry-pick. On an old
   branch rehearse first
   ([hotfix_builds.md](../../../phone/docs/guides/hotfix_builds.md#the-steps)).
4. If the cherry-picks changed `callkeep/` (`git diff --stat origin/release/X.Y.Z HEAD -- callkeep`),
   commit `WT-1234 Bump callkeep to A.B.C+M`: only the build number moves (`1.8.0+0` -> `1.8.0+1`),
   in `callkeep/webtrit_callkeep/pubspec.yaml` and the `webtrit_callkeep` entry of
   `phone/pubspec.lock`. No callkeep change - its number stays.
5. Raise `app_version` in `phone/pubspec.yaml` to `X.Y.Z+N` (only `+N` moves) in a commit of its
   own, `WT-1234 Release X.Y.Z+N`. In both bumps `WT-1234` is the release ticket, as at the cut;
   the cherry-picked fixes keep their own tickets
   ([The ticket of a round](../../../phone/docs/guides/hotfix_builds.md#the-ticket-of-a-round)).
6. Show the push of the chain:
   `scripts/gerrit-push.sh --dry-run --target release/X.Y.Z --topic <topic>`, the topic being the
   fix's ticket for one fix and the release ticket for several; push only when asked.
7. After the merge, check `app_version` on the merged commit as above, write the tag message
   (`X.Y.Z+N:` and one paragraph per fix of this round), show it, then print for the release owner
   the annotated tag `X.Y.Z+N` with `-F`, its `--no-verify` push and the `ls-remote` check.
8. Pinning `X.Y.Z+N` in the configurator follows [hotfix_builds.md](../../../phone/docs/guides/hotfix_builds.md).

## Before handing over

- `app_version` on the commit to be tagged equals the tag name exactly, `+N` included.
- `master` carries the bumps of a new release, not only the release branch.
- The commits, target branch and topic in the dry-run output are the ones intended; the topic is
  the release ticket for a cut and for a round of several fixes, the fix's ticket for a round of
  one; the bumps of a round carry the release ticket.
- The branch is `release/X.Y.Z`, without `v`.
- The tag message starts with `X.Y.Z+N:`, describes the content, is plain ASCII wrapped at 72.
- Every printed push of a tag or branch has `--no-verify` and is followed by `ls-remote`.

## Traps

- A pushed tag or branch cannot be moved or deleted: a wrong tag costs a new `+N`, a wrongly named branch stays forever - [release.md](../../../phone/docs/guides/release.md#rules).
- A branch or tag push without `--no-verify` runs the gate and dies with SIGPIPE, the ref not created - [release.md](../../../phone/docs/guides/release.md#the-steps).
- Pushing a tag under lefthook runs the gate and may not create the tag: push with `--no-verify`, check `ls-remote` - [gerrit_push.md](../../../docs/gerrit_push.md).
- Bumps made on the release branch only leave `master` behind: bump on `master`, then branch - [release.md](../../../phone/docs/guides/release.md).
- A tag on a commit whose `app_version` differs reports the wrong version to the version gate - [release.md](../../../phone/docs/guides/release.md).
- A patch is never the first place a fix lands, and nothing tags it for you - [hotfix_builds.md](../../../phone/docs/guides/hotfix_builds.md).
- A release branch cut before `.jenkins/` and `Dockerfile` gets -1 from every check - [gerrit_checks.md](../../../docs/gerrit_checks.md).
- callkeep is not tagged and is never a git ref, on `master` or a release branch - [callkeep_dependency.md](../../../phone/docs/reference/callkeep_dependency.md).
- Local tags include GitHub-era tags the server lacks, and `git tag --contains` is wrong for old releases - [release.md](../../../phone/docs/guides/release.md).
- `PortaOne-Inc/porta-phone-mobile-app` is an old mirror; the live one is `portaone/...` - [release.md](../../../phone/docs/guides/release.md#after-the-tag).
- A failed schema scan is rerun as the same run; a new run settles a different row - [release.md](../../../phone/docs/guides/release.md#after-the-tag).
- On a branch off a release branch the gate may scope itself against a stale local `master` and pass in a second - [gerrit_push.md](../../../docs/gerrit_push.md).
- Pushing again with `%wip` puts WIP back on a change already in review; `gerrit-push.sh` refuses by default - [gerrit_push.md](../../../docs/gerrit_push.md).
- `+` in a tag name is a regex character: use `grep -F` - [gerrit_push.md](../../../docs/gerrit_push.md).
