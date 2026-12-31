Embedded mobile web preview
===========================

This adds a narrow, phone-sized webpage viewport inside the main launcher.
In the launcher, type ? followed by a search and press Enter. The page opens
inside the launcher; it does not call xdg-open or open Firefox.

Runtime requirement:
- Qt 6 WebEngine QML module must be installed (Fedora package: qt6-qtwebengine).
- The installed Quickshell build must successfully initialize Qt WebEngine.
  Some Quickshell builds have a known qArgC initialization issue. If the shell
  exits when WebPreview.qml is first loaded, disable the preview by reverting
  Launcher.qml and do not repeatedly launch it until the runtime is fixed.

Back/forward/reload and close controls are included. The web page is rendered
at a compact mobile-like viewport width; websites may still choose their own
responsive layout.
