# Android build handoff (A1)
Status: implementation source only. Neither export nor device verification was run in I0–I3.

- Editor and export templates: [Godot 4.7.2 stable](https://godotengine.org/download/archive/4.7.2-stable/), standard edition, identical version on desktop and Android templates. GDScript only.
- Renderer: Compatibility; portrait UI design canvas 720×1280; default 60 fps, settings fallback 30 fps. This is an intended design configuration, not a measurement.
- Export: `Android Arm64` preset; app ID `com.selfbot2004.lootedhavoc`; ARM64-only debug APK recipe; no accounts, ads, internet permission or broad storage permission. Android save documents use Godot's [4.7 native file dialog](https://docs.godotengine.org/en/4.7/classes/class_displayserver.html#class-displayserver-method-file-dialog-show), passing the returned SAF URI to FileAccess for the selected operation. No production signing material in Git.
- Android host tools for I4: JDK 17 and the Android SDK platform/build tools expected by the pinned 4.7 editor/template; record the installed version numbers in the QA receipt before running. No Gradle custom build or Android plugin needed for the current source.
- At I4 only, install matching export templates, configure Android SDK/JDK and a disposable debug key in the local editor, and run `mkdir -p dist && godot --headless --path . --export-debug "Android Arm64" dist/Looted-Havoc-debug.apk`. Record exact Godot/SDK versions, revision, artifact digest, manifest, and emulator/device checks separately. Do not publish a release.
- Current export preset omits test/simulator data and sources, retaining the production domain JSON in `data/`. Verify final package listings in I4 rather than assuming pack exclusions.
