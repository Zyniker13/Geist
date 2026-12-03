# 0001 — CI uses the runner's preinstalled Swift

## Context

The first CI run (M0) was red on both platforms. `swift-actions/setup-swift@v2`
with `swift-version: "6.0"` fails on `ubuntu-latest` (Ubuntu 26.04 is not
supported by the action) and on `macos-latest` the standalone Swift 6.0.3
toolchain it installs cannot build against the Xcode 26.6 SDK
(`could not build Objective-C module '_Builtin_float'`).

## Decision

Drop the `setup-swift` action and use the Swift toolchain that ships with the
GitHub-hosted runners. The package is `swift-tools-version: 5.10`, so it builds
with any current toolchain; pinning a specific version buys nothing and only
adds a failure mode.

## Consequences

- CI depends on the runner image's Swift version, which GitHub updates over
  time. That is acceptable: the package targets the 5.10 tools version and
  must keep building on whatever the runners ship.
- If a future runner image ships a toolchain that breaks the build, the fix is
  to pin the runner image (e.g. `macos-15`), not to reintroduce a standalone
  toolchain action.
