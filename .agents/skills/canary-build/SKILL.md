---
name: canary-build
description: Prepare a canary build of master ahead of the next release - the app_version X.Y.Z-canary.N commit on top of master, pushed to dev/canary without review or merge, and the annotated tag of the same name - and show the push and configurator steps for the release owner. Load when a request says canary, canary build, canary tag, -canary, or a build of master for the canary brand.
---

# Canary build

When: the team wants `master` built for the canary brand, to see the build and store flow of a
coming version work. It is not a QA step and not part of a release: the build may never be
released, and the cut does not wait for it. A canary is never sent for review and never
merged: its commit reaches the server through the branch `dev/canary` and its tag. A canary of
a version already released (made from its release tag) has no settled version yet: stop and ask
before tagging one. A fix for customers is a patch round (`release-cut`), never a canary. The
process is [canary_builds.md](../../../phone/docs/guides/canary_builds.md); the push form is
[gerrit_push.md](../../../docs/gerrit_push.md). `WT-1234` below is the canary ticket.

Pushing to `dev/canary` and pushing a tag are the release owner's steps, and a tag cannot be
undone. Prepare the commit and print the exact commands; run a push only when explicitly asked to
run that push.

## Steps

1. Find the version. The next release is the minor after the newest release tag on the server
   (`git ls-remote --tags origin | grep -v '\^{}'`, not `git tag`): newest `1.22.0+1` gives
   `1.23.0`. The canary number is one above the newest `1.23.0-canary.*` tag there, or `1` when
   there is none. Never reuse a number, never a version that already has a release tag.
2. Branch off `origin/master`: `git fetch origin && git switch -c WT-1234-canary origin/master`,
   and check `grep '^app_version:' phone/pubspec.yaml` - the release before; `master` never
   holds a canary.
3. Commit `WT-1234 Canary X.Y.Z-canary.N`: only `app_version: X.Y.Z-canary.N` in
   `phone/pubspec.yaml`, no `+N`. Leave `version: 0.0.0+0`, callkeep and `pubspec.lock` alone.
4. Check the commit: `git show HEAD:phone/pubspec.yaml | grep '^app_version:'` prints exactly
   `app_version: X.Y.Z-canary.N`, and `git diff --stat origin/master HEAD` shows one file.
5. Write `tag-message.txt`: first line `X.Y.Z-canary.N: <what it is for>`, then what `master`
   carries since the previous tag (`git log --oneline <previous tag>..HEAD~1`), one line a
   change.
6. Print, for the release owner - the branch first, so that Gerrit lets the tag be created:

   ```sh
   git push --no-verify --force origin HEAD:refs/heads/dev/canary
   git tag -a X.Y.Z-canary.N HEAD -F tag-message.txt
   git push --no-verify origin refs/tags/X.Y.Z-canary.N
   git ls-remote --tags origin | grep -F 'X.Y.Z-canary.N'
   git ls-remote --tags https://github.com/portaone/porta-phone-mobile-app.git | grep -F 'X.Y.Z-canary.N'
   ```

7. Delete the local branch after the tag is on both servers: the tag keeps the commit.
8. Then, in the configurator: pin `X.Y.Z-canary.N` in Phone versions, and build the canary brand
   from that tag, picked by hand.

## Before handing over

- `app_version` on the commit to be tagged equals the tag name exactly.
- The version is the next release, not one already tagged; the number is new.
- The commit changes one line, sits on top of `origin/master`, and goes to `dev/canary` only:
  never to review, `master` or a release branch.
- Every printed push of a tag has `--no-verify` and is followed by `ls-remote`.

## Traps

- Only `-canary.<n>` is a canary: `-beta.1`, `-rc1` or `canary` without a number fail the
  configurator's scan - [canary_builds.md](../../../phone/docs/guides/canary_builds.md).
- A canary is never pinned or built on a customer brand; the tag list keeps it after the
  releases, but nothing stops a hand pick - [canary_builds.md](../../../phone/docs/guides/canary_builds.md).
- A pushed tag cannot be moved: a wrong canary costs the next number - [release.md](../../../phone/docs/guides/release.md).
- Pushing a tag under lefthook runs the gate and may not create the tag: push with `--no-verify`,
  check `ls-remote` - [gerrit_push.md](../../../docs/gerrit_push.md).
- A tag on a commit no branch holds is refused: nobody may push to `refs/tags/*`, only create
  tags on known commits. Push `dev/canary` first - [canary_builds.md](../../../phone/docs/guides/canary_builds.md).
- `master` never holds a canary, so the cut has nothing to replace; the next canary after
  `X.Y.Z+0` is `X.(Y+1).0-canary.1` - [canary_builds.md](../../../phone/docs/guides/canary_builds.md).
- `+` and `.` in a tag name are regex characters: use `grep -F` - [gerrit_push.md](../../../docs/gerrit_push.md).
