# BlackHole audio driver

Selectable macOS audio devices are generated from BlackHole by Existential Audio Inc. under GPL-3.0.

Upstream: https://github.com/ExistentialAudio/BlackHole
Tested commit: 6008d295ff00c8b57412a23564619963f4ecbeac

Driver sources are cloned locally into the ignored ThirdParty/BlackHole directory. Build scripts override the names and bundle identifiers for separate devices. GPL drivers are separate from the Swift mixer binary. Compiled driver redistribution must include corresponding GPL source and build modifications.
