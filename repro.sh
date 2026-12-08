#!/bin/bash
# Links the same object files many times and counts the distinct outputs.
# Usage: ./repro.sh [links per flag set, default 40]
# Tunables: FILES (Objective-C files), SELECTORS (per file), DIRECT_EVERY (every Nth file
# calls objc_msgSend directly instead of through a selector stub; 0 = none).
set -euo pipefail
cd "$(dirname "$0")"
runs=${1:-40}
files=${FILES:-80}
selectors=${SELECTORS:-100}
direct_every=${DIRECT_EVERY:-2}
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
target=arm64-apple-ios17.0-simulator
build=build
rm -rf "$build" && mkdir -p "$build"

echo "generating and compiling $files Objective-C files ($selectors selectors each) and 1 Swift file"
for file in $(seq 1 "$files"); do
  {
    echo '#import <Foundation/Foundation.h>'
    echo "@interface NSObject (Generated_$file)"
    for selector in $(seq 1 "$selectors"); do echo "- (void)method_${file}_${selector};"; done
    echo '@end'
    echo "void call_$file(id object) {"
    for selector in $(seq 1 "$selectors"); do echo "  [object method_${file}_${selector}];"; done
    echo '}'
  } > "$build/objc_$file.m"
  style=""
  if [ "$direct_every" -gt 0 ] && [ $((file % direct_every)) -eq 0 ]; then style="-fno-objc-msgsend-selector-stubs"; fi
  xcrun clang -c -target $target -isysroot "$sdk" -fobjc-arc $style "$build/objc_$file.m" -o "$build/objc_$file.o" &
  if [ $((file % 16)) -eq 0 ]; then wait; fi
done
wait
xcrun swiftc -c -parse-as-library -target $target -sdk "$sdk" -module-name JSON Sources/JSON.swift -o "$build/JSON.o"

version=$(xcrun ld -v 2>&1 || true)
echo "${version%%$'\n'*}"

link() {
  xcrun clang -target $target -isysroot "$sdk" -bundle "$build"/*.o \
    -framework Foundation -L"$sdk/usr/lib/swift" -o "$build/out" "$@"
}
for flags in "" "-Wl,-reproducible" "-Wl,-no_fixup_chains" "-Wl,-objc_stubs_small"; do
  rm -f "$build"/variant_*
  for run in $(seq 1 "$runs"); do
    link $flags
    hash=$(shasum -a 256 "$build/out" | cut -c1-12)
    echo "$hash"
    [ -n "$flags" ] || cp "$build/out" "$build/keep_$hash"
  done | sort | uniq -c | awk -v f="${flags:-(default flags)}" '{ printf "%s%d x %s", (NR>1 ? ", " : ""), $1, $2 } END { printf "   <- %s, %d distinct\n", f, NR }'
done

variants=("$build"/keep_*)
if [ "${#variants[@]}" -ge 2 ]; then
  echo
  echo "bytes that differ between the two default variants, by section:"
  python3 -I "$(dirname "$0")/diff_sections.py" "${variants[0]}" "${variants[1]}"
fi
