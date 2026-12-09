# Unit test images for the Gerrit check, one stage per part; see .jenkins/README.md.
# Build context: the repository root. An image holds the toolchain and the
# dependencies only, so it stays cached until a manifest changes; the sources are
# copied into the container before it starts, e.g.
#   docker build --target callkeep-test -t mobile-app-callkeep-test .
#   cid=$(docker create mobile-app-callkeep-test)
#   git archive HEAD callkeep | docker cp - "$cid:/src/" && docker start -a "$cid"; docker rm "$cid"
# Which directories each stage needs is said above it.

FROM ubuntu:noble-20260917 AS flutter
# Matches phone/.fvmrc. sha256: releases_linux.json on storage.googleapis.com/flutter_infra_release.
ARG FLUTTER_VERSION=3.50.1
ARG FLUTTER_SHA256=4ad17fc8462fbcef2ba19ff4a78c0a16b7147fde1add8578e267ea62cdb92678
ENV DEBIAN_FRONTEND=noninteractive \
    PATH=/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:${PATH}
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
    && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL -o /tmp/flutter.tar.xz \
        "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
    && echo "${FLUTTER_SHA256}  /tmp/flutter.tar.xz" | sha256sum -c - \
    && tar -xJf /tmp/flutter.tar.xz -C /opt \
    && rm /tmp/flutter.tar.xz \
    && git config --global --add safe.directory '*' \
    && flutter config --no-analytics --no-cli-animations \
    && flutter precache --universal --no-android --no-ios --no-web

# The dependency manifests only (pubspecs, Gradle files), so each stage's `pub get` /
# Gradle download below is cached until a manifest changes. `pub get` also checks that
# each Android plugin's main class exists, hence android/src/main.
FROM flutter AS manifests
COPY phone /src/phone
COPY callkeep /src/callkeep
COPY tools /src/tools
COPY analysis /src/analysis
RUN find /src -type f ! -name pubspec.yaml ! -name pubspec.lock ! -path '*/android/src/main/*' \
        ! -name '*.gradle' ! -name '*.properties' ! -name gradlew ! -path '*/gradle/wrapper/*' -delete

# phone/ and every phone/packages/** package with a test/ directory. phone/ depends on
# ../callkeep by path. integration_test/ and patrol_test/ need a device and are not run.
# Sources: phone, callkeep. PHONE_PACKAGE_TESTS=false leaves out the packages, which
# never import from phone/lib: a change outside them cannot break their tests.
FROM flutter AS phone-test
WORKDIR /src/phone
COPY --from=manifests /src/phone /src/phone
COPY --from=manifests /src/callkeep /src/callkeep
RUN flutter pub get \
    && for p in packages/signaling_service/*/; do (cd "$p" && flutter pub get) || exit 1; done
ENV PHONE_PACKAGE_TESTS=true
# flutter test compiles every test file on its own, with the whole app behind it; for the
# ~370 files of phone/test that compilation is most of the run (~16 min). test/all_test.dart,
# generated here from whatever test files there are, imports them all as groups, so they
# compile once (~3 min). They share one process, so a test that changes global state
# (platform channel mocks, Logger.root.level, the app lifecycle state) has to restore it
# in its own tearDown.
CMD cd test && { \
      echo "import 'package:flutter_test/flutter_test.dart';"; \
      find . -name '*_test.dart' ! -name all_test.dart | sort | awk '{printf "import \x27%s\x27 as t%d;\n", $0, NR}'; \
      echo 'void main() {'; \
      find . -name '*_test.dart' ! -name all_test.dart | sort | awk '{printf "  group(\x27%s\x27, t%d.main);\n", $0, NR}'; \
      echo '}'; \
    } > all_test.dart && cd ..; \
    rc=0; echo "=== ."; flutter test --no-pub --reporter=failures-only test/all_test.dart || rc=1; \
    [ "$PHONE_PACKAGE_TESTS" = true ] || exit $rc; \
    for d in $(find packages -name pubspec.yaml -not -path '*/example/*' -printf '%h\n' | sort); do \
      [ -d "$d/test" ] || continue; echo "=== $d"; \
      (cd "$d" && flutter test --no-pub --concurrency=$(nproc) --reporter=failures-only) || rc=1; \
    done; exit $rc

# Dart side of every callkeep/webtrit_callkeep* package with a test/ directory. Native
# iOS/macOS/Windows tests need those hosts; the Android JVM tests are callkeep-android-test.
# Sources: callkeep.
FROM flutter AS callkeep-test
WORKDIR /src/callkeep
COPY --from=manifests /src/callkeep /src/callkeep
RUN for p in webtrit_callkeep*/; do (cd "$p" && flutter pub get) || exit 1; done
CMD rc=0; for d in webtrit_callkeep*; do \
      [ -d "$d/test" ] || continue; echo "=== $d"; \
      (cd "$d" && flutter test --no-pub --concurrency=$(nproc) --reporter=failures-only) || rc=1; \
    done; exit $rc

# Robolectric JVM tests of callkeep/webtrit_callkeep_android. The module compiles against
# the Flutter engine jar: Flutter's Android artifacts, JDK 17 (test toolchain), JDK 21
# (Gradle daemon JVM) and the Android SDK. Sources: callkeep.
FROM flutter AS callkeep-android-test
ARG ANDROID_CMDLINE_TOOLS=https://dl.google.com/android/repository/commandlinetools-linux-13114758_latest.zip
ENV ANDROID_HOME=/opt/android-sdk \
    JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64 \
    GRADLE_OPTS="-Dorg.gradle.daemon=false -Dorg.gradle.workers.max=4"
RUN apt-get update \
    && apt-get install -y --no-install-recommends openjdk-17-jdk-headless openjdk-21-jdk-headless \
    && rm -rf /var/lib/apt/lists/* \
    && flutter precache --android \
    && mkdir -p "$ANDROID_HOME/cmdline-tools" \
    && curl -fsSL -o /tmp/cmdline-tools.zip "$ANDROID_CMDLINE_TOOLS" \
    && unzip -q /tmp/cmdline-tools.zip -d "$ANDROID_HOME/cmdline-tools" \
    && mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest" \
    && rm /tmp/cmdline-tools.zip \
    && yes | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --licenses > /dev/null \
    && "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --install "platforms;android-36" "build-tools;35.0.0" > /dev/null
# The Android framework jars Robolectric runs the tests on, one per SDK level a test
# names in @Config. Robolectric fetches a missing one from Maven Central while the tests
# run, and the container starts with none, so every run fetched about 730 MB; Maven
# Central answers 429 to an address that fetches that much, for a day, and the test class
# then failed. It takes the jar from ~/.m2 when the jar and its .sha512 are there. They
# come from Google's mirror of Maven Central, which serves while repo1 refuses. The
# versions are those of the Robolectric in build.gradle; a test on another SDK level
# still runs, fetching its jar as before.
ARG ROBOLECTRIC_ANDROID_ALL="\
    7.0.0_r1-robolectric-r1-i7 \
    7.1.0_r7-robolectric-r1-i7 \
    8.0.0_r4-robolectric-r1-i7 \
    8.1.0-robolectric-4611349-i7 \
    9-robolectric-4913185-2-i7 \
    12-robolectric-7732740-i7 \
    14-robolectric-10818077-i7"
RUN repo=https://maven-central.storage-download.googleapis.com/maven2/org/robolectric/android-all-instrumented \
    && for v in $ROBOLECTRIC_ANDROID_ALL; do \
         dir="/root/.m2/repository/org/robolectric/android-all-instrumented/$v"; \
         mkdir -p "$dir" || exit 1; \
         for f in "android-all-instrumented-$v.jar" "android-all-instrumented-$v.pom"; do \
           curl -fsSL --retry 5 -o "$dir/$f" "$repo/$v/$f" \
             && curl -fsSL --retry 5 -o "$dir/$f.sha512" "$repo/$v/$f.sha512" \
             && echo "$(cat "$dir/$f.sha512")  $dir/$f" | sha512sum -c --quiet - || exit 1; \
         done; \
       done
WORKDIR /src/callkeep/webtrit_callkeep_android/android
COPY --from=manifests /src/callkeep/webtrit_callkeep_android/android .
RUN echo "flutter.sdk=/opt/flutter" > local.properties \
    && ./gradlew dependencies --configuration debugUnitTestRuntimeClasspath > /dev/null \
    && ./gradlew :lint:dependencies > /dev/null
CMD ["./gradlew", "testDebugUnitTest"]

# tools/, with `dart test` as tools/ CI and lefthook run it. tools/ depends on ../analysis
# and ../phone/packages/theme_schema by path. Sources: tools, analysis,
# phone/packages/theme_schema.
FROM flutter AS tools-test
WORKDIR /src/tools
COPY --from=manifests /src/tools /src/tools
COPY --from=manifests /src/analysis /src/analysis
COPY --from=manifests /src/phone/packages/theme_schema /src/phone/packages/theme_schema
RUN dart pub get
CMD ["dart", "test", "--concurrency=4", "--reporter=failures-only"]
