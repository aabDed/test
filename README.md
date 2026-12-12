# iPhone keyboard geometry shots

Simulator screenshots of the system iPhone keyboard (portrait) on several screen widths and iOS versions, for comparing key geometry. `build.sh` builds a tiny host app with one auto-focused text field; `shot.py` boots each simulator and captures the keyboard in light and dark mode. Run the `shots` workflow by hand.

## Long-press popup shots (`which` = native / nativeen / ours)

`popup.py` + `uitest/` (XCUITest, project generated with xcodegen) long-press keys in the simulator and screenshot while the key is held (inside the test; `simctl io screenshot` blocks until release). `native` = system Simplified Pinyin keyboard, `nativeen` = system English keyboard (the Pinyin keyboard switches to English with the globe key), `ours` = the test keyboard in `kb/` (letter / number / symbol / #+= pages and the long-press popup with the full-/half-width badge; `kb/AltPopup.swift` and `kb/PopupBadge.swift` are the same code as the product keyboard). Steps are given as a plan string, see `uitest/Tests/KBTests.swift`.
