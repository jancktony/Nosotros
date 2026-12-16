#!/bin/bash
set -euo pipefail
root_dir="$(cd "$(dirname "$0")/.." && pwd)"
source_dir="$root_dir/build/opencore-amr"
mkdir -p "$root_dir/build" "$root_dir/Vendor/lib/iphoneos" "$root_dir/Vendor/lib/iphonesimulator" "$root_dir/Vendor/include/opencore-amrnb" "$root_dir/Vendor/licenses"
if [ ! -d "$source_dir/.git" ]; then
  git clone --quiet --no-checkout https://github.com/BelledonneCommunications/opencore-amr.git "$source_dir"
fi
git -C "$source_dir" checkout --quiet 958395d13773834ac044c1a707cf7d2cdc3f8dc1
export LIBTOOLIZE="$(command -v glibtoolize || command -v libtoolize)"
(cd "$source_dir" && autoreconf -fi)
cp "$(automake --print-libdir)/config.guess" "$(automake --print-libdir)/config.sub" "$source_dir/"
cp "$source_dir/COPYING" "$root_dir/Vendor/licenses/opencore-amr-COPYING"
cp "$source_dir/LICENSE" "$root_dir/Vendor/licenses/opencore-amr-LICENSE"
cp "$source_dir/amrnb/interf_enc.h" "$source_dir/amrnb/interf_dec.h" "$root_dir/Vendor/include/opencore-amrnb/"
mkdir -p "$root_dir/build/amr-host"
(cd "$root_dir/build/amr-host" && "$source_dir/configure" --disable-shared --enable-static --disable-examples > configure.log && make -C amrnb -j4 > compile.log)
cc -I "$root_dir/Vendor/include" "$root_dir/scripts/codec-test.c" "$root_dir/build/amr-host/amrnb/.libs/libopencore-amrnb.a" -lc++ -lm -o "$root_dir/build/codec-test"
"$root_dir/build/codec-test"
sdk_dir="$(xcrun --sdk iphoneos --show-sdk-path)"
clang_bin="$(xcrun --sdk iphoneos --find clang)"
clangpp_bin="$(xcrun --sdk iphoneos --find clang++)"
mkdir -p "$root_dir/build/amr-iphone"
(cd "$root_dir/build/amr-iphone" && CC="$clang_bin" CXX="$clangpp_bin" CFLAGS="-arch arm64 -isysroot $sdk_dir -miphoneos-version-min=16.0 -O2" CXXFLAGS="-arch arm64 -isysroot $sdk_dir -miphoneos-version-min=16.0 -O2" LDFLAGS="-arch arm64 -isysroot $sdk_dir -miphoneos-version-min=16.0" "$source_dir/configure" --host=aarch64-apple-darwin --disable-shared --enable-static --disable-examples > configure.log && make -C amrnb -j4 > compile.log)
cp "$root_dir/build/amr-iphone/amrnb/.libs/libopencore-amrnb.a" "$root_dir/Vendor/lib/iphoneos/"
lipo "$root_dir/Vendor/lib/iphoneos/libopencore-amrnb.a" -verify_arch arm64

sim_sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
sim_arch="$(uname -m)"
mkdir -p "$root_dir/build/amr-simulator"
(cd "$root_dir/build/amr-simulator" && CC="$clang_bin" CXX="$clangpp_bin" CFLAGS="-arch $sim_arch -isysroot $sim_sdk -mios-simulator-version-min=16.0 -O2" CXXFLAGS="-arch $sim_arch -isysroot $sim_sdk -mios-simulator-version-min=16.0 -O2" LDFLAGS="-arch $sim_arch -isysroot $sim_sdk -mios-simulator-version-min=16.0" "$source_dir/configure" --host="$sim_arch-apple-darwin" --disable-shared --enable-static --disable-examples > configure.log && make -C amrnb -j4 > compile.log)
cp "$root_dir/build/amr-simulator/amrnb/.libs/libopencore-amrnb.a" "$root_dir/Vendor/lib/iphonesimulator/"
