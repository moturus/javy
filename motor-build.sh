#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# The Motor OS build exports the selected toolchain and its sysroot
# (src/build-motor-os.sh). Stand-alone: RUSTUP_TOOLCHAIN is the channel in the
# Motor OS checkout's rust-toolchain.toml, and MOTOR_SYSROOT is
# $(rustc --print sysroot)/lib/rustlib/x86_64-unknown-motor/sysroot.
: "${RUSTUP_TOOLCHAIN:?set RUSTUP_TOOLCHAIN to the selected Motor Rust toolchain}"
: "${MOTOR_SYSROOT:?set MOTOR_SYSROOT to the Motor toolchain assembly sysroot}"
export RUSTUP_TOOLCHAIN
export CC_x86_64_unknown_motor=$MOTOR_SYSROOT/bin/motor-clang
export CXX_x86_64_unknown_motor=$MOTOR_SYSROOT/bin/motor-clang++
export CXXSTDLIB_x86_64_unknown_motor=c++
export CARGO_TARGET_X86_64_UNKNOWN_MOTOR_LINKER=$MOTOR_SYSROOT/bin/motor-clang++
export CARGO_TARGET_X86_64_UNKNOWN_MOTOR_RUSTFLAGS='-C link-self-contained=no -C default-linker-libraries=yes -C link-arg=-lc++'
: "${JAVY_WASM_RUSTC:?set JAVY_WASM_RUSTC to the bootstrap rustc with wasm32-wasip1 installed}"
: "${WASI_SDK:?set WASI_SDK to the WASI SDK used to compile QuickJS}"
CARGO_TARGET_DIR=$(realpath -m "${CARGO_TARGET_DIR:-$root/target/motor}")
export CARGO_TARGET_DIR
cd "$root"
guest="$CARGO_TARGET_DIR/plugin-build"
(
    # Motor's distribution compiler targets x86. Use its bootstrap compiler
    # for the WebAssembly guest and retain target_features for Binaryen.
    unset CARGO_UNSTABLE_TRIM_PATHS CARGO_PROFILE_RELEASE_TRIM_PATHS
    export RUSTC="$JAVY_WASM_RUSTC" RUSTDOC="${JAVY_WASM_RUSTC%/*}/rustdoc" CARGO_PROFILE_RELEASE_STRIP=debuginfo
    cache=$(realpath -m "${CARGO_HOME:-$HOME/.cargo}")
    maps=("$root=/javy" "$cache=/cargo" "$WASI_SDK=/wasi-sdk" "$guest=/javy-build")
    printf -v CARGO_ENCODED_RUSTFLAGS '%s\x1f' -Ctarget-feature=+simd128 "${maps[@]/#/--remap-path-prefix=}"
    export CARGO_ENCODED_RUSTFLAGS=${CARGO_ENCODED_RUSTFLAGS%$'\x1f'}
    printf -v CFLAGS_wasm32_wasip1 '%q ' "--sysroot=$WASI_SDK/share/wasi-sysroot" "${maps[@]/#/-ffile-prefix-map=}"
    export CC_SHELL_ESCAPED_FLAGS=1 CFLAGS_wasm32_wasip1
    export CC_wasm32_wasip1="$WASI_SDK/bin/clang" AR_wasm32_wasip1="$WASI_SDK/bin/ar"
    cargo build --locked --release --target wasm32-wasip1 --target-dir "$guest" -p javy-plugin
)
host_sysroot=$(rustc --print sysroot)
export JAVY_LLVM_AR="$host_sysroot/lib/rustlib/x86_64-unknown-linux-gnu/bin/llvm-ar"
export AR_x86_64_unknown_linux_gnu="$root/scripts/motor-binaryen-ar.sh"
export AR_x86_64_unknown_motor="$root/scripts/motor-binaryen-ar.sh"
export JAVY_DEFAULT_PLUGIN="$CARGO_TARGET_DIR/default-plugin.wasm"
temp_plugin=$(mktemp "$CARGO_TARGET_DIR/.default-plugin.XXXXXX")
trap 'rm -f "$temp_plugin"' EXIT
cargo run --locked --release --target x86_64-unknown-linux-gnu \
    -j "${JOBS:-2}" -p javy-plugin-processing -- --deterministic "$guest/wasm32-wasip1/release/plugin.wasm" "$temp_plugin"
cmp -s "$temp_plugin" "$JAVY_DEFAULT_PLUGIN" || mv -f "$temp_plugin" "$JAVY_DEFAULT_PLUGIN"
cargo build --locked --release \
    --target x86_64-unknown-motor -p javy-cli -p javy-motor-engine --bin javy --bin wasmi -j "${JOBS:-2}"
