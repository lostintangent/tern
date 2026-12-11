#!/bin/sh
set -eu
# Command Line Tools ship Swift Testing’s macros outside the compiler’s default search path.
plugins="$(xcode-select -p)/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
if [ -f "$plugins" ]; then
    exec swift test -Xswiftc -Xfrontend -Xswiftc -load-plugin-library -Xswiftc -Xfrontend -Xswiftc "$plugins" "$@"
fi
exec swift test "$@"
