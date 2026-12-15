# Canary builds

Last reviewed: 2026-12-15

A canary is a build for the team's own use. Mostly it is a build of `master` between two
releases: to see the build and store flow of a coming version work end to end - the brand
build, the upload, the store's review - while that version is still on `master`. When something
has to be tried on a version already released, a canary is made from that version instead
([A canary of a released version](#a-canary-of-a-released-version)). It is not a QA step and not
a step of a release: a canary build may never become a release, and nothing about the next cut
waits for it. It goes to the canary brand only.

## The version and the tag

A canary names the release it leads to and its own number:

```text
1.23.0-canary.1
1.23.0-canary.2
```

- `1.23.0` is the next release: the one the next cut on `master` will make (see
  [release.md](release.md)), never one that has a tag already.
- The number after `canary.` grows with every canary of that release and is never reused, as a
  tag is never moved.
- The tag is the same text as `app_version`, exactly as for a release: `1.23.0-canary.1`. There
  is no `+N`; a canary that needs a fix is the next canary.
- Only `-canary.<n>` is a canary. The configurator refuses any other suffix (`-beta.1`), and a
  scan of such a tag fails.

Version order puts a canary above the release before it and below the one it leads to:
`1.22.0+1` < `1.23.0-canary.1` < `1.23.0-canary.2` < `1.23.0+0`. The app compares its version
that way too, so a minimum supported version of `1.23.0` turns a canary away.

## The steps

A canary is never merged: its commit lives on the branch `dev/canary` and under its tag, and
`master` never holds a canary `app_version`. `dev/canary` is a branch the team pushes to
directly, with no review, and every canary replaces it.

1. **The version commit**, on top of `origin/master`. One commit changes `app_version` in
   `phone/pubspec.yaml` and nothing else:

   ```yaml
   app_version: 1.23.0-canary.1
   ```

   Subject `WT-1234 Canary 1.23.0-canary.1`, under the canary ticket. callkeep is not bumped for
   a canary: its version moves at the cut.

2. **The branch.** Push the commit to `dev/canary`, replacing what the previous canary left
   there:

   ```bash
   git fetch origin master
   git switch -c WT-1234-canary origin/master
   # the app_version commit
   git push --no-verify --force origin HEAD:refs/heads/dev/canary
   ```

   The branch is what lets the tag be created: Gerrit creates a tag only on a commit that a
   branch or a tag already holds, unless the pusher may push to `refs/tags/*`, which nobody here
   may. `refs/heads/dev/*` is open to direct and forced pushes for developers, so no review and
   no merge is needed. `--no-verify` because the pre-push gate is for review pushes.

3. **The tag**, annotated, on that commit, with a message that says what the canary is for and
   what it carries since the last tag:

   ```bash
   git show HEAD:phone/pubspec.yaml | grep '^app_version:'   # 1.23.0-canary.1
   git tag -a 1.23.0-canary.1 -F tag-message.txt HEAD
   git push --no-verify origin refs/tags/1.23.0-canary.1
   ```

   `--no-verify` for the reason in [release.md](release.md): the pre-push gate has nothing to
   check on a tag and the push dies under it. Once the tag exists the commit stays with it;
   the next canary replacing `dev/canary` does not take it away.

4. **In the configurator**, once the tag is on the mirror: pin it in Phone versions, so the
   canary's schema is registered under `1.23.0-canary.1` and nothing of it lands on `1.23.0`.
   Then build the canary brand from that tag. The tag list puts canaries after every release,
   so no other brand takes one by default; pick it by hand on the canary brand only.

## At the cut

Nothing to undo: `master` holds the release before and never a canary, so the cut sets
`app_version: 1.23.0+0` as always. The next canary is `1.24.0-canary.1`.

Canary tags stay where they are after the release: they are the record of what was built.

## A canary of a released version

To try something on a version already released, start from its newest release tag instead of
`origin/master`, not from `release/X.Y.Z`: `git switch -c WT-1234-canary-1.22.0 1.22.0+1`. The
commit, the push to `dev/canary`, the tag and the configurator steps are the ones above; nothing
is merged into `release/X.Y.Z` or `master`.

The version of such a canary is not settled yet. `1.22.0-canary.N` would sort below `1.22.0+0`,
under the release it was made from; agree on the version before the first one is tagged, and
write it down here.

A fix that customers are to get still goes through a patch round
([hotfix_builds.md](hotfix_builds.md)), never through a canary.

## The rules

- A canary is made from `origin/master`, or from a released version's tag (above).
- A canary is never sent for review and never merged: its commit reaches the server through
  `dev/canary` and its tag only.
- One canary brand builds canaries. A customer brand is never built from a canary tag.
- The canary `app_version` lives on `dev/canary` and under the canary's tag, never on `master` or
  a release branch.
