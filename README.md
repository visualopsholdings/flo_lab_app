# flo_lab_app

macOS SwiftUI infinite-canvas lab app with direct Swift/C++ interop into `$HOME/Dev/flo` (`vops::flo`, `vops::Dict`).

## Prerequisites

needs https://github.com/visualopsholdings/flo in $HOME/Dev/flo.

- Xcode with Swift/C++ interop (macOS deployment target from the project settings).
- The `flo` debug build at `$HOME/Dev/flo/build-debug`, including:
  - `$HOME/Dev/flo/include`
  - `$HOME/Dev/flo/build-debug/_deps/dict-src/include`
  - `$HOME/Dev/flo/build-debug/_deps/dates-src/include`
  - `$HOME/Dev/flo/build-debug/libFloLib.a`
  - `$HOME/Dev/flo/build-debug/_deps/dict-build/libDictLib.a`
  - `$HOME/Dev/flo/build-debug/_deps/dates-build/libDatesLib.a`
- External dylibs resolved via rpath from `/usr/local/lib` (Boost) and `/opt/homebrew` (`yaml-cpp`).

## Build and run in Xcode

1. Open `flo_lab_app.xcodeproj`.
2. Select the `flo_lab_app` scheme and a macOS run destination.
3. Build and run (`Cmd+R`). Debug uses automatic/ad-hoc signing.

## Build from the command line

```bash
xcodebuild -project flo_lab_app.xcodeproj -scheme flo_lab_app \
  -configuration Debug -destination 'generic/platform=macOS' build
```
