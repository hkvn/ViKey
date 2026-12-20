#!/bin/bash
# Native GUI and event-callback integration test, in a separate app/settings domain.
# The event collector never posts test keystrokes to other apps. Requires a logged-in macOS GUI.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"
OUT="$REPO_ROOT/build/typing-tools"
APP_SOURCES="$REPO_ROOT/Sources/OpenKey/macOS/ModernKey"
ENGINE="$REPO_ROOT/Sources/OpenKey/engine"
mkdir -p build
trap 'defaults delete com.hkvn.vikey.typing-tools-smoke >/dev/null 2>&1 || true' EXIT
xcodebuild -quiet -project Sources/OpenKey/macOS/OpenKey.xcodeproj -scheme OpenKey -configuration Debug \
    -destination 'generic/platform=macOS' -derivedDataPath "$OUT" CODE_SIGNING_ALLOWED=NO build > build/typing-tools-build.log 2>&1
clang++ -fobjc-arc -std=c++17 -mmacosx-version-min=13.0 -I"$APP_SOURCES" -I"$ENGINE" \
    -c Tests/macos/TypingToolsIntegration.mm -o build/typing-tools-integration.o
python3 - <<'PY'
from pathlib import Path
import platform, plistlib, subprocess
root = Path.cwd()
arch = platform.machine()
bundle = root / 'build/ViKey Typing Tools Preview.app/Contents'
(bundle / 'MacOS').mkdir(parents=True, exist_ok=True)
(bundle / 'Info.plist').write_bytes(plistlib.dumps({
    'CFBundleIdentifier': 'com.hkvn.vikey.typing-tools-smoke', 'CFBundleExecutable': 'TypingToolsSmoke',
    'CFBundleName': 'ViKey Typing Tools Preview', 'CFBundlePackageType': 'APPL', 'NSPrincipalClass': 'NSApplication'}))
objects = root / 'build/typing-tools/Build/Intermediates.noindex/OpenKey.build/Debug/OpenKey.build/Objects-normal' / arch
modules = root / 'build/typing-tools/Build/Products/Debug'
args = ['swiftc', '-parse-as-library', '-g', '-target', arch+'-apple-macos13.0', '-I', str(modules),
    '-I', 'Sources/OpenKey/macOS/ModernKey', '-I', 'Sources/OpenKey/engine', '-import-objc-header',
    'Tests/macos/TypingToolsSmoke.h', 'Tests/macos/TypingToolsSmoke.swift', 'build/typing-tools-integration.o']
args += [str(p) for p in objects.glob('*.o') if p.name != 'main.o']
args += ['-lc++', '-framework', 'Carbon', '-framework', 'ServiceManagement', '-framework', 'UserNotifications',
    '-o', str(bundle / 'MacOS/TypingToolsSmoke')]
raise SystemExit(subprocess.run(args).returncode)
PY
: > build/typing-tools-native.log
: > build/typing-tools-native-errors.log
/usr/bin/open -n -W --stdout "$REPO_ROOT/build/typing-tools-native.log" --stderr "$REPO_ROOT/build/typing-tools-native-errors.log" \
    "$REPO_ROOT/build/ViKey Typing Tools Preview.app" --args "$REPO_ROOT"
cat build/typing-tools-native.log
cat build/typing-tools-native-errors.log
python3 - <<'PY'
from pathlib import Path
text = Path('build/typing-tools-native.log').read_text()
import re
assert re.search(r'Typing integration: \d+ checks, 0 failures', text) and 'Native UI smoke and reconversion model passed' in text
PY
defaults delete com.hkvn.vikey.typing-tools-smoke >/dev/null 2>&1 || true
