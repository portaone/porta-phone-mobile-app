---
name: canary-build
description: Prepare a canary build of master ahead of the next release - the app_version X.Y.Z-canary.N commit on master and the annotated tag of the same name - and show the push and configurator steps for the release owner. Load when a request says canary, canary build, canary tag, -canary, or a build of master for the canary brand.
---

# Canary build

When: the team wants `master` built for the canary brand, to see the build and store flow of a
coming version work. It is not a QA step and not part of a release: the build may never be
released, and the cut does not wait for it. A canary of a version already released (a branch
off its release tag) has no settled version yet: stop and ask before tagging one. A fix for
customers is a patch round (`release-cut`), never a canary. The process is
[canary_builds.md](../../../phone/docs/guides/canary_builds.md); the push form is
[gerrit_push.md](../../../docs/gerrit_push.md). `WT-1234` below is the canary ticket.

Pushing a tag is the release owner's step and cannot be undone. Prepare the commit and print the
exact commands; run a push only when explicitly asked to run that push.

## Steps

1. Find the version. The next release is the minor after the newest release tag on the server
   (`git ls-remote --tags origin | grep -v '\^{}'`, not `git tag`): newest `1.22.0+1` gives
   `1.23.0`. The canary number is one above the newest `1.23.0-canary.*` tag there, or `1` when
   there is none. Never reuse a number, never a version that already has a release tag.
2. Branch off `origin/master`: `git fetch origin && git switch -c WT-1234-canary origin/master`,
   and check `grep '^app_version:' phone/pubspec.yaml` - the release before, or the previous
   canary.
3. Commit `WT-1234 Canary X.Y.Z-canary.N`: only `app_version: X.Y.Z-canary.N` in
   `phone/pubspec.yaml`, no `+N`. Leave `version: 0.0.0+0`, callkeep and `pubspec.lock` alone.
4. Show the push: `scripts/gerrit-push.sh --dry-run --topic WT-1234`. Run it without `--dry-run`
   only when asked.
5. After the merge, find the merge commit on `origin/master` and check it:
   `git show <commit>:phone/pubspec.yaml | grep '^app_version:'` prints exactly
   `app_version: X.Y.Z-canary.N`.
6. Write `tag-message.txt`: first line `X.Y.Z-canary.N: <what it is for>`, then what `master`
   carries since the previous tag (`git log --oneline <previous tag>..<commit>`), one line a
   change.
7. Print, for the release owner:

   ```sh
   git tag -a X.Y.Z-canary.N <commit> -F tag-message.txt
   git push --no-verify origin refs/tags/X.Y.Z-canary.N
   git ls-remote --tags origin | grep -F 'X.Y.Z-canary.N'
   git ls-remote --tags https://github.com/portaone/porta-phone-mobile-app.git | grep -F 'X.Y.Z-canary.N'
   ```

8. Then, in the configurator: pin `X.Y.Z-canary.N` in Phone versions, and build the canary brand
   from that tag, picked by hand.

## Before handing over

- `app_version` on the commit to be tagged equals the tag name exactly.
- The version is the next release, not one already tagged; the number is new.
- The commit changes one line and goes to `master`, never to a release branch.
- Every printed push of a tag has `--no-verify` and is followed by `ls-remote`.

## Traps

- Only `-canary.<n>` is a canary: `-beta.1`, `-rc1` or `canary` without a number fail the
  configurator's scan - [canary_builds.md](../../../phone/docs/guides/canary_builds.md).
- A canary is never pinned or built on a customer brand; the tag list keeps it after the
  releases, but nothing stops a hand pick - [canary_builds.md](../../../phone/docs/guides/canary_builds.md).
- A pushed tag cannot be moved: a wrong canary costs the next number - [release.md](../../../phone/docs/guides/release.md).
- Pushing a tag under lefthook runs the gate and may not create the tag: push with `--no-verify`,
  check `ls-remote` - [gerrit_push.md](../../../docs/gerrit_push.md).
- The cut replaces the canary `app_version` with `X.Y.Z+0` on `master`; the next canary is
  `X.(Y+1).0-canary.1` - [canary_builds.md](../../../phone/docs/guides/canary_builds.md).
- `+` and `.` in a tag name are regex characters: use `grep -F` - [gerrit_push.md](../../../docs/gerrit_push.md).
