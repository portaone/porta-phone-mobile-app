# Canary builds

Last reviewed: 2026-12-14

A canary is a build of `master` between two releases, for the team's own use: to see the build
and store flow of a coming version work end to end - the brand build, the upload, the store's
review - while that version is still on `master`. It is not a QA step and not a step of a
release: a canary build may never become a release, and nothing about the next cut waits for
it. It goes to the canary brand only.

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

1. **The version on `master`.** One commit changes `app_version` in `phone/pubspec.yaml` and
   nothing else:

   ```yaml
   app_version: 1.23.0-canary.1
   ```

   Subject `WT-1234 Canary 1.23.0-canary.1`, under the canary ticket. callkeep is not bumped for
   a canary: its version moves at the cut. Push it for review (`scripts/gerrit-push.sh --topic
   WT-1234`) and wait for the merge.

2. **The tag**, annotated, on the merge commit, with a message that says what the canary is for
   and what it carries since the last tag:

   ```bash
   git fetch origin master
   git show origin/master:phone/pubspec.yaml | grep '^app_version:'   # 1.23.0-canary.1
   git tag -a 1.23.0-canary.1 -F tag-message.txt origin/master
   git push --no-verify origin refs/tags/1.23.0-canary.1
   ```

   `--no-verify` for the reason in [release.md](release.md): the pre-push gate has nothing to
   check on a tag and the push dies under it.

3. **In the configurator**, once the tag is on the mirror: pin it in Phone versions, so the
   canary's schema is registered under `1.23.0-canary.1` and nothing of it lands on `1.23.0`.
   Then build the canary brand from that tag. The tag list puts canaries after every release,
   so no other brand takes one by default; pick it by hand on the canary brand only.

## At the cut

The cut sets `app_version: 1.23.0+0` on `master` as always, over whatever canary it held; the
release branch and its tag come from that commit. The next canary on `master` is
`1.24.0-canary.1`.

Canary tags stay where they are after the release: they are the record of what was built.

## The rules

- A canary is cut from `master` only. Released versions are not given canaries; a fix for one
  goes through a patch round ([hotfix_builds.md](hotfix_builds.md)).
- One canary brand builds canaries. A customer brand is never built from a canary tag.
- The canary `app_version` lives on `master` between cuts and never reaches a release branch:
  the cut replaces it.
