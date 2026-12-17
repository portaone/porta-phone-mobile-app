# Jenkins

## Gerrit check

`gerrit_check.groovy` runs on every patchset uploaded to `porta-phone/mobile-app`, on any
branch, and votes **Verified +1** (passed) or **-1** (failed) through the Gerrit Trigger
plugin. It has one stage per part below and runs a part only when the patchset changes
its paths, or the root `Dockerfile`, `.dockerignore` or `gerrit_check.groovy` itself. A
patchset that touches none of them passes without tests, so every patchset still gets one
vote. The Dart stages see only Dart code, assets and pubspecs, so a change to Kotlin,
Objective-C, docs, the callkeep example app or the phone device tests (`integration_test`,
`patrol_test`) runs none of them:

| Stage | Paths | Dockerfile stage | Runs |
|---|---|---|---|
| `tools` | `tools/**`, `analysis/**`, `phone/packages/theme_schema/**` | `tools-test` | `dart test` in `tools/` (~1 min) |
| `callkeep` | `callkeep/*/lib/**`, `callkeep/*/test/**`, `callkeep/*/pubspec.{yaml,lock}` | `callkeep-test` | `flutter test` in every `callkeep/webtrit_callkeep*` package with `test/` (~2 min) |
| `callkeep_android` | `callkeep/webtrit_callkeep_android/android/**` | `callkeep-android-test` | `./gradlew testDebugUnitTest`, Robolectric JVM tests (~3 min) |
| `phone` | `phone/{lib,test,assets}/**`, `phone/pubspec.{yaml,lock}`, `phone/android/app/src/main/AndroidManifest.xml`, `phone/ios/Runner/Info.plist`, `phone/packages/**/{lib,test,assets,bin}/**`, `phone/packages/**/pubspec.{yaml,lock}`, `callkeep/*/lib/**`, `callkeep/*/pubspec.{yaml,lock}` | `phone-test` | `phone/tool/scripts/test-as-one-suite.sh`: `flutter test` on a generated `test/all_test.dart` that imports every `phone/test` file (one compilation, ~9 min), then, only when the patchset touches the `lib`, `test`, `assets`, `bin` or pubspec of a `phone/packages/**` package or `phone/pubspec.{yaml,lock}`, every `phone/packages/**` package with `test/` (~4 min) |

The stages run one after another, the shortest first, so a failure shows early and the
agent holds one test container at a time. A failed stage does not stop the later ones:
the vote covers every part the patchset touches. The job runs one build at a time; the
next patchset waits in the queue.

Each stage builds its stage of the root `Dockerfile`, copies the committed files the part
needs into `/src` of a container of it (`git archive | docker cp`) and starts it. The image holds Flutter and the
dependencies only, so it comes from the Docker cache until a `pubspec`, a lock file or a
Gradle file changes; with the sources baked in, every run would build and export a new
image of the whole tree. Locally, from the repository root:

```sh
docker build --target phone-test -t mobile-app-phone-test .
cid=$(docker create -e PHONE_PACKAGE_TESTS=true mobile-app-phone-test)
git archive HEAD phone callkeep | docker cp - "$cid:/src/" && docker start -a "$cid"
docker rm "$cid"
```

This tests `HEAD`, as Jenkins does, not uncommitted changes. Copying a working tree with
`docker cp phone` instead brings its `.dart_tool` along, which points at the host's
Flutter and pub cache and breaks every import.

Which directories each stage needs is in the `Dockerfile`, above the stage, and in the
`runTests` calls of `gerrit_check.groovy`.

Flutter is installed from the official release tarball, pinned with its sha256 to
`phone/.fvmrc`; when `.fvmrc` changes, update `FLUTTER_VERSION` and `FLUTTER_SHA256` in
the `Dockerfile`.

The phone tests run in one process, so a test that changes global state (platform
channel mocks, `Logger.root.level`, the app lifecycle state) must restore it in its
own `tearDown`, or a later file fails.

Not run, because they cannot run in a Linux container: native iOS/macOS (XCTest) and
Windows tests, `phone/integration_test/` and `phone/patrol_test/` (need a device).

One Jenkins job, `Devel/webtrit/mobile-app-gerrit-check`: **Pipeline script from SCM**, Git
`ssh://jenkins@git.portaone.com:29418/porta-phone/mobile-app.git`, refspec
`$GERRIT_REFSPEC`, branch specifier `FETCH_HEAD`, script path
`.jenkins/gerrit_check.groovy`. Run it once by hand so the trigger registers.
Jenkins reads the pipeline from the patchset, so every branch needs it: a new branch
gets it when cut from `master`, an older one needs it cherry-picked.
