# Guides

How to do a thing: build, test, ship, translate, make a control accessible.

| Page | What it holds |
| --- | --- |
| [accessibility.md](accessibility.md) | Exposing controls to screen readers and UI automation - mandatory for UI |
| [browserstack_upload.md](browserstack_upload.md) | Uploading builds to BrowserStack App Live |
| [build.md](build.md) | Building, running, signing and shipping the app |
| [build_verification.md](build_verification.md) | Which check to run for a change, what it costs, the flags a build needs |
| [canary_builds.md](canary_builds.md) | Canary builds of `master` ahead of a release: version, tag, configurator |
| [certificates.md](certificates.md) | Trusted SSL certificates bundled with a brand |
| [design.md](design.md) | Where the screens are drawn, and how a change to a screen reaches the design canvas |
| [development.md](development.md) | Git hooks and the development setup |
| [format_and_codegen.md](format_and_codegen.md) | Formatter and generator traps: pinned SDK, directory formatting, stray `build_runner` outputs |
| [fresh_checkout.md](fresh_checkout.md) | What a new clone or worktree lacks for building, linting and formatting |
| [hotfix_builds.md](hotfix_builds.md) | Patching a released version |
| [integration_test_commands.md](integration_test_commands.md) | Running the host integration suites and the Patrol scenarios |
| [localization.md](localization.md) | ARB files, keys, translations and the configurator catalog |
| [logging.md](logging.md) | Writing a log line: level, content, one line per event |
| [material_ui.md](material_ui.md) | Two copies of Material in the pinned SDK: delegates, the legacy bridge, test traps |
| [refactor_equivalence.md](refactor_equivalence.md) | Showing a refactoring changed no behaviour: old and new code on random inputs |
| [release.md](release.md) | Cutting a version: bumps on master, the release branch and the annotated tag |
| [web.md](web.md) | Flutter web support (experimental) |

Belongs here: a procedure someone follows. What does not: why the app works the way it does ([architecture/](../architecture/README.md)), what a key or variable means ([reference/](../reference/README.md)).
