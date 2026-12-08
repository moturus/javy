# Motor OS port

This branch builds the `javy` JavaScript compiler and the `wasmi` core-Wasm
runner. Wasmi executes the compiler/plugin and Wizer instrumentation; Binaryen
still optimizes static output. Compiler VM, snapshot, Walrus and Binaryen
lifetimes are separated to limit peak memory. Motor memory reservations are
owned by Wasmi memories and released with their store. The C++ TLS bridge stays
local to Javy.

This is branch `motor-9.1.0` of `moturus/javy`, based on upstream
`04a467bc776b72450e660274929e0eafc8558c19`. Its Motor dependencies are the
published `moto-rt` and `moto-sys` crates and git dependencies on the Motor
forks below, all pinned by the checked-in lockfiles, never sibling checkouts:

- `wasmi`, `wasmi_core`, `wasmi_ir`: `moturus/wasmi` branch `motor-1.1.0`,
  based on `8273dfb09d493971b7bb12fe614d740cdc857175`.
- `wasmtime-wizer`: `moturus/wasmtime` branch `motor-50.0.0`, based on
  `ebe5e8df1f4e12c5fc2f5954926881d8d61367d8`; its instrumentation and snapshots
  use the Wasmi backend. Linux host-test Wasmtime/WASI dependencies also use v50.
- `moto-rt`, `moto-sys`: crates.io (`moto-rt = "0.17"`, `moto-sys = "0.3.2"`);
  `cargo update -p moto-rt` (or `moto-sys`) takes a newer published release.

Use the checked-in lockfiles. The Motor OS tree builds the revision of this
branch named in its `src/build-scripts/external-sources.sh`.

The upstream experimental JavaScript profiler is removed from this branch,
including its helper library and disconnected CLI code. It was not part of
the installed tools; removing it also removes `whamm` and its Wasmtime v47
dependencies. Javy compilation, plugin initialization and Wasmi execution
continue to use the dependencies above.

The Motor toolchain builder runs `./motor-build.sh` to build the default
QuickJS plugin from this checkout and its `Cargo.lock`. WASI SDK 24.0
provides Clang for QuickJS. The Rust bootstrap compiler builds the
`wasm32-wasip1` guest, and the host plugin processor initializes it
deterministically. The same bytes go into Javy and the installed
`/user/lib/javy/plugins/default.wasm`.

Both the Linux plugin processor and the Motor CLI link Binaryen. The build
uses the toolchain's `llvm-ar` to sort Binaryen's object files by source
filename, so the order in which `wasm-opt-sys` reads directories cannot
affect the link.

For a standalone Linux build, set `RUSTUP_TOOLCHAIN` to the Motor toolchain,
`MOTOR_SYSROOT` to its Motor cross sysroot, `WASI_SDK` to the unpacked
SDK, and `JAVY_WASM_RUSTC` to the bootstrap rustc with the matching
`wasm32-wasip1` standard library installed. Run `./motor-build.sh`.
`CARGO_TARGET_DIR` selects the output directory, including
`default-plugin.wasm`. `JOBS` defaults to two.

Run `./motor-test.sh` (same `RUSTUP_TOOLCHAIN`) to build the native memory/TLS
test crate; Wasmi's own regressions run in its checkout with its `motor-test.sh`. On Motor, run `motor-javy-tests backing` and `motor-javy-tests tls`
with `MOTOR_OS_CAPS=0`; its tests use native reservations and thread destructors.
Run `javy build input.js -o output.wasm`, then `wasmi output.wasm`. Dynamic output
uses `javy build -C dynamic=y -C plugin=plugin.wasm` and `wasmi output.wasm --plugin plugin.wasm`.
Use `MOTOR_OS_CAPS=0x200` for compilation and a scratch directory writable
by role None (`chmod rwxrwxrwx PATH` in the Motor shell).
All workflows also run as Interactive or System, with the caller's ordinary
capabilities and filesystem permissions. The masks above select a minimal
None-role process; they are optional.

Brotli remains upstream. Its use of `f32::log2` can select different compressed
source encodings with Rust's bundled libm and Linux glibc. The prototype's
Motor-only f64 workaround is deliberately excluded: valid execution does not
require it, and it is not a general cross-platform determinism solution.
Byte-for-byte comparison with the Linux release for compressed-source artifacts
remains a separate requirement to resolve. No Motor OS or toolchain math change
is part of this branch.
