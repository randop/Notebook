# Native Rust Cross-Compilation on Arch Linux

## Scope

This guide configures an x86-64 Arch Linux workstation to compile Rust applications for Linux on:

- x86-64
- AArch64 (ARM 64-bit)
- ARMv7-A (ARM 32-bit, hard-float)

Both GNU libc (glibc) and musl targets are included. Each target can be built with dynamic or static C runtime linkage.

The toolchain runs directly on Arch Linux. It does not use containers, virtual machines, Docker, Podman, QEMU, or CPU emulation. ARM executables are run and tested on physical ARM hardware.

The result is six Rust targets and twelve build variants:

| Architecture | libc | Rust target | Dynamic | Static |
|---|---|---|---:|---:|
| x86-64 | glibc | `x86_64-unknown-linux-gnu` | Yes | Yes, if static system libraries are present |
| x86-64 | musl | `x86_64-unknown-linux-musl` | Yes | Yes |
| AArch64 | glibc | `aarch64-unknown-linux-gnu` | Yes | Yes, if static system libraries are present |
| AArch64 | musl | `aarch64-unknown-linux-musl` | Yes | Yes |
| ARMv7-A hard-float | glibc | `armv7-unknown-linux-gnueabihf` | Yes | Yes, if static system libraries are present |
| ARMv7-A hard-float | musl | `armv7-unknown-linux-musleabihf` | Yes | Yes |

Rust target support and tier information are listed in the [Rust platform support table](https://doc.rust-lang.org/rustc/platform-support.html). The ARMv7 GNU target is ARMv7-A hard-float; the ARMv7 musl target is ARMv7-A hard-float with musl.

## 1. Target and ABI details

A target triple identifies architecture, operating system, and ABI. The ARM32 target in this guide is specifically ARMv7-A, little-endian, EABI hard-float.

| Property | ARM32 setting |
|---|---|
| Instruction set | ARMv7-A |
| Endianness | Little-endian |
| ABI | EABI hard-float |
| Floating-point ABI | VFP hard-float calling convention |
| GNU target | `armv7-unknown-linux-gnueabihf` |
| musl target | `armv7-unknown-linux-musleabihf` |

Do not substitute an ARMv6, soft-float, big-endian, or bare-metal target. Those are different ABIs or execution environments.

A successful link does not guarantee compatibility with a particular embedded Linux image. The target's dynamic loader, libc version, kernel interface, native libraries, CPU features, and ABI must match the device.

## 2. Install Arch Linux host packages

Update the system and install the native build tools and available cross toolchains:

```bash
sudo pacman -Syu

sudo pacman -S --needed \
    base-devel \
    git \
    curl \
    wget \
    cmake \
    ninja \
    clang \
    lld \
    pkgconf \
    binutils \
    file \
    gdb \
    strace \
    perf \
    rustup \
    crosstool-ng \
    musl \
    musl-aarch64 \
    aarch64-linux-gnu-gcc
```

The packages provide:

| Package | Purpose |
|---|---|
| `base-devel` | Native compiler, Make, and standard build utilities |
| `binutils` | Native assembler, linker, `readelf`, and `objdump` |
| `clang`, `lld` | LLVM compiler tools and linker |
| `pkgconf` | Native and target-specific `pkg-config` metadata lookup |
| `musl` | x86-64 musl headers, libraries, and compiler wrapper |
| `musl-aarch64` | AArch64 musl headers, libraries, and compiler wrapper |
| `aarch64-linux-gnu-gcc` | AArch64 GNU cross-compiler and target development files |
| `crosstool-ng` | Native construction of the ARMv7 GNU toolchain |
| `gdb`, `strace`, `perf` | Native debugging, system-call tracing, and performance measurement |

The Arch package file lists provide the compiler wrappers `x86_64-linux-musl-gcc` and `aarch64-linux-musl-gcc`. The AArch64 GNU compiler is `aarch64-linux-gnu-gcc`.

Check the installed files:

```bash
command -v gcc
command -v x86_64-linux-musl-gcc
command -v aarch64-linux-gnu-gcc
command -v aarch64-linux-musl-gcc
command -v ct-ng
```

If a command is not found, inspect the relevant package contents with:

```bash
pacman -Ql musl
pacman -Ql musl-aarch64
pacman -Ql aarch64-linux-gnu-gcc
```

## 3. Install and configure Rust

Use rustup to manage the compiler and standard-library components:

```bash
rustup toolchain install stable
rustup default stable

rustup component add \
    rustfmt \
    clippy \
    rust-src
```

Install all six target standard libraries:

```bash
rustup target add \
    x86_64-unknown-linux-gnu \
    x86_64-unknown-linux-musl \
    aarch64-unknown-linux-gnu \
    aarch64-unknown-linux-musl \
    armv7-unknown-linux-gnueabihf \
    armv7-unknown-linux-musleabihf
```

Verify the toolchain and targets:

```bash
rustc --version
cargo --version
rustup show
rustup target list --installed
```

For a repository that requires a fixed Rust channel and components, add `rust-toolchain.toml` to its root:

```toml
[toolchain]
channel = "stable"
profile = "minimal"
components = ["rustfmt", "clippy", "rust-src"]
```

## 4. x86-64 toolchains

### 4.1 x86-64 glibc

This is the native Arch Linux host target. Use the system compiler and linker:

```bash
gcc --version
ld --version
rustc -vV
```

The Rust target is:

```text
x86_64-unknown-linux-gnu
```

No separate cross-compiler or sysroot is required for this target.

### 4.2 x86-64 musl

The `musl` Arch package provides the musl compiler wrapper:

```bash
x86_64-linux-musl-gcc --version
x86_64-linux-musl-gcc -print-sysroot
x86_64-linux-musl-gcc -print-file-name=libc.a
```

The Rust target is:

```text
x86_64-unknown-linux-musl
```

The wrapper selects the musl headers, startup objects, libraries, and linker options. Do not use the host glibc compiler to link this target.

## 5. AArch64 toolchains

### 5.1 AArch64 glibc

Install the Arch cross-compiler:

```bash
sudo pacman -S --needed aarch64-linux-gnu-gcc
```

Inspect its target and sysroot:

```bash
aarch64-linux-gnu-gcc --version
aarch64-linux-gnu-gcc -dumpmachine
aarch64-linux-gnu-gcc -print-sysroot
aarch64-linux-gnu-gcc -print-file-name=libc.so
aarch64-linux-gnu-gcc -print-file-name=libc.a
```

The Rust target is:

```text
aarch64-unknown-linux-gnu
```

The compiler's sysroot supplies the AArch64 GNU headers, startup objects, and libraries. Its glibc version may be newer than the version installed on an embedded device. For deployment to a specific firmware image, use that firmware's SDK or sysroot instead of assuming the Arch sysroot is compatible.

### 5.2 AArch64 musl

Install the Arch package:

```bash
sudo pacman -S --needed musl-aarch64
```

Inspect the compiler and sysroot:

```bash
aarch64-linux-musl-gcc --version
aarch64-linux-musl-gcc -dumpmachine
aarch64-linux-musl-gcc -print-sysroot
aarch64-linux-musl-gcc -print-file-name=libc.a
```

The Rust target is:

```text
aarch64-unknown-linux-musl
```

The Arch package installs the AArch64 musl compiler wrapper and target files under the AArch64 musl prefix. Use this compiler for AArch64 musl links; do not mix it with the GNU compiler or glibc libraries.

## 6. Build the ARMv7 glibc toolchain with crosstool-NG

Arch provides `crosstool-ng`. Its installed samples include `armv7-rpi2-linux-gnueabihf`, which can be used as a starting configuration for an ARMv7-A hard-float GNU/Linux toolchain.

### 6.1 Create a build directory and load the sample

```bash
mkdir -p "$HOME/src/toolchains/armv7-glibc"
cd "$HOME/src/toolchains/armv7-glibc"

ct-ng list-samples | grep -E 'armv7.*linux.*gnueabihf'
```

Load the ARMv7 Raspberry Pi 2 sample:

```bash
ct-ng armv7-rpi2-linux-gnueabihf
```

The sample supplies a working starting configuration. The resulting compiler's executable prefix is sample-specific; in this case it is expected to begin with `armv7-rpi2-linux-gnueabihf-`.

### 6.2 Configure the target

Open the configuration menu:

```bash
ct-ng menuconfig
```

In the target options, configure the following properties. Menu labels can vary slightly between crosstool-NG releases.

| Setting | Value |
|---|---|
| Target architecture | ARM |
| Architecture level | ARMv7-A |
| Endianness | Little-endian |
| ABI | EABI hard-float |
| Floating-point support | Hardware FPU |
| FPU | Set to a level supported by the device, for example VFPv3-D16 |
| Operating system | Linux |
| C library | glibc |
| Kernel headers | No newer than required by the deployed kernel |
| glibc version | Compatible with the deployment root filesystem |

The `armv7-rpi2` sample may include CPU-specific settings. For a generic ARMv7-A toolchain, clear a Cortex-A7-specific CPU/tune setting and retain the ARMv7-A architecture level and a floating-point configuration supported by the actual hardware. If the entire device fleet is a single known CPU, the sample's CPU-specific configuration can be retained.

In **Paths and misc options**, set the prefix directory to:

```text
${HOME}/x-tools/${CT_TARGET}
```

In **Build system**, set the number of parallel jobs to the number of available build threads, or leave the default.

Save the configuration and exit.

### 6.3 Build and install

Run the build from the directory containing `.config`:

```bash
ct-ng build
```

The toolchain is installed under a path similar to:

```text
$HOME/x-tools/armv7-rpi2-linux-gnueabihf/
```

Add its `bin` directory to the shell path. For Bash, add this to `~/.bashrc`:

```bash
export PATH="$HOME/x-tools/armv7-rpi2-linux-gnueabihf/bin:$PATH"
```

Reload the shell configuration:

```bash
source ~/.bashrc
```

Inspect the generated compiler:

```bash
armv7-rpi2-linux-gnueabihf-gcc --version
armv7-rpi2-linux-gnueabihf-gcc -dumpmachine
armv7-rpi2-linux-gnueabihf-gcc -print-sysroot
armv7-rpi2-linux-gnueabihf-gcc -print-file-name=libc.so
armv7-rpi2-linux-gnueabihf-gcc -print-file-name=libc.a
```

The Rust target is:

```text
armv7-unknown-linux-gnueabihf
```

The compiler prefix does not have to be identical to the Rust target triple. Cargo only needs the configured linker executable to invoke a compiler driver that emits the correct ARMv7 hard-float ELF binary.

## 7. Build the ARMv7 musl toolchain with musl-cross-make

`musl-cross-make` builds a musl-targeting GCC toolchain, including target binutils, musl libc, headers, startup objects, and libraries. Its supported target tuples include `arm-linux-musleabihf`.

### 7.1 Install build prerequisites

```bash
sudo pacman -S --needed \
    base-devel \
    git \
    wget \
    curl \
    gawk \
    bison \
    flex \
    texinfo \
    python \
    gmp \
    mpfr \
    mpc
```

### 7.2 Obtain the source

```bash
mkdir -p "$HOME/src/toolchains"
cd "$HOME/src/toolchains"

git clone https://github.com/richfelker/musl-cross-make.git
cd musl-cross-make
```

### 7.3 Create `config.mak`

```make
TARGET = arm-linux-musleabihf
OUTPUT = $(HOME)/x-tools/arm-linux-musleabihf

GCC_CONFIG += \
    --with-arch=armv7-a \
    --with-fpu=vfpv3-d16 \
    --with-float=hard
```

The ARM architecture and FPU values must match the device. Change the FPU setting if the hardware requires another supported floating-point implementation. Keep the hard-float ABI consistent with `armv7-unknown-linux-musleabihf`.

### 7.4 Build and install

```bash
make -j"$(nproc)"
make install
```

The compiler should be installed at:

```text
$HOME/x-tools/arm-linux-musleabihf/bin/arm-linux-musleabihf-gcc
```

Add the directory to `PATH` in `~/.bashrc`:

```bash
export PATH="$HOME/x-tools/arm-linux-musleabihf/bin:$PATH"
```

Reload the shell configuration:

```bash
source ~/.bashrc
```

Inspect the toolchain:

```bash
arm-linux-musleabihf-gcc --version
arm-linux-musleabihf-gcc -dumpmachine
arm-linux-musleabihf-gcc -print-sysroot
arm-linux-musleabihf-gcc -print-file-name=libc.a
```

The Rust target is:

```text
armv7-unknown-linux-musleabihf
```

## 8. Configure Cargo linkers

Create a project-level `.cargo/config.toml` in each repository:

```bash
mkdir -p .cargo
```

Use the following configuration:

```toml
[target.x86_64-unknown-linux-musl]
linker = "x86_64-linux-musl-gcc"

[target.aarch64-unknown-linux-gnu]
linker = "aarch64-linux-gnu-gcc"

[target.aarch64-unknown-linux-musl]
linker = "aarch64-linux-musl-gcc"

[target.armv7-unknown-linux-gnueabihf]
linker = "armv7-rpi2-linux-gnueabihf-gcc"

[target.armv7-unknown-linux-musleabihf]
linker = "arm-linux-musleabihf-gcc"
```

No explicit linker is required for the native `x86_64-unknown-linux-gnu` target.

Cargo uses the configured linker through `rustc -C linker`. The compiler drivers must be available through `PATH`. Cargo's target linker configuration is documented in the [Cargo configuration reference](https://doc.rust-lang.org/cargo/reference/config.html#target).

Check the toolchain paths:

```bash
for tool in \
    x86_64-linux-musl-gcc \
    aarch64-linux-gnu-gcc \
    aarch64-linux-musl-gcc \
    armv7-rpi2-linux-gnueabihf-gcc \
    arm-linux-musleabihf-gcc
do
    command -v "$tool" || exit 1
done
```

## 9. C and C++ dependencies

Rust crates that compile native C or C++ code need target-specific compiler and archiver settings. This commonly applies to crates that use the `cc` crate, OpenSSL, SQLite, compression libraries, cryptographic libraries, and bindings generated from C headers.

Set the appropriate variables for each build target. Example for AArch64 GNU:

```bash
export CC_aarch64_unknown_linux_gnu=aarch64-linux-gnu-gcc
export CXX_aarch64_unknown_linux_gnu=aarch64-linux-gnu-g++
export AR_aarch64_unknown_linux_gnu=aarch64-linux-gnu-ar
```

Example for AArch64 musl:

```bash
export CC_aarch64_unknown_linux_musl=aarch64-linux-musl-gcc
export CXX_aarch64_unknown_linux_musl=aarch64-linux-musl-g++
export AR_aarch64_unknown_linux_musl=aarch64-linux-musl-ar
```

Example for ARMv7 GNU:

```bash
export CC_armv7_unknown_linux_gnueabihf=armv7-rpi2-linux-gnueabihf-gcc
export CXX_armv7_unknown_linux_gnueabihf=armv7-rpi2-linux-gnueabihf-g++
export AR_armv7_unknown_linux_gnueabihf=armv7-rpi2-linux-gnueabihf-ar
```

Example for ARMv7 musl:

```bash
export CC_armv7_unknown_linux_musleabihf=arm-linux-musleabihf-gcc
export CXX_armv7_unknown_linux_musleabihf=arm-linux-musleabihf-g++
export AR_armv7_unknown_linux_musleabihf=arm-linux-musleabihf-ar
```

Use the tool names actually installed by each toolchain. Some toolchain builds may omit a C++ compiler if C++ support was disabled.

### 9.1 pkg-config and target libraries

Do not let a cross-build resolve host `.pc` files. Host metadata can cause the linker to pick up x86-64 headers or libraries while producing an ARM executable.

For a target sysroot, set the variables for the duration of the build:

```bash
export PKG_CONFIG_ALLOW_CROSS=1
export PKG_CONFIG_SYSROOT_DIR="/path/to/target/sysroot"
export PKG_CONFIG_LIBDIR="/path/to/target/sysroot/usr/lib/pkgconfig:/path/to/target/sysroot/usr/share/pkgconfig:/path/to/target/sysroot/lib/pkgconfig"
```

Replace the example paths with directories from the compiler's actual sysroot. The sysroot layout is toolchain-specific. Confirm paths with:

```bash
<target-compiler> -print-sysroot
<target-compiler> -print-search-dirs
```

For example:

```bash
aarch64-linux-gnu-gcc -print-sysroot
aarch64-linux-gnu-gcc -print-search-dirs
```

`PKG_CONFIG_ALLOW_CROSS=1` does not make host libraries compatible. It only permits cross use of pkg-config; `PKG_CONFIG_SYSROOT_DIR` and `PKG_CONFIG_LIBDIR` must point to the target's headers and libraries.

### 9.2 Embedded SDK sysroots

For a deployed embedded Linux image, use the SDK or sysroot produced for that image whenever possible. Common SDK sources include:

- Yocto/OpenEmbedded SDKs generated with `populate_sdk`.
- Buildroot external toolchains or generated SDKs.
- Vendor SDKs that match the installed firmware.
- A distribution sysroot assembled from matching development packages.

Use the SDK's compiler, linker, libc, kernel headers, startup files, and native libraries as a consistent set. Do not combine a vendor sysroot with unrelated Arch target libraries.

For SDK compiler wrappers, configure Cargo's `linker` path to the SDK compiler driver and set `CC_<target>`, `CXX_<target>`, `AR_<target>`, and pkg-config variables to matching SDK tools and paths.

## 10. Dynamic and static linking

Rust exposes C runtime linkage through the target feature `crt-static`:

- `-C target-feature=-crt-static` requests dynamic C runtime linkage.
- `-C target-feature=+crt-static` requests static C runtime linkage.

The Rust reference documents this option under [code generation options](https://doc.rust-lang.org/rustc/codegen-options/index.html#target-feature).

Static C runtime linkage does not automatically make every third-party native dependency static. A fully static executable requires static versions of all native libraries pulled into the final program.

### 10.1 Dynamic build

Example AArch64 GNU dynamic build:

```bash
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_RUSTFLAGS='-C target-feature=-crt-static' \
    cargo build --release --target aarch64-unknown-linux-gnu
```

### 10.2 Static build

Example AArch64 musl static build:

```bash
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_RUSTFLAGS='-C target-feature=+crt-static' \
    cargo build --release --target aarch64-unknown-linux-musl
```

### 10.3 Static glibc

Static glibc builds require `libc.a`, static startup objects, and static archives for all linked native dependencies. Check the target compiler's sysroot before enabling static linkage:

```bash
<target-compiler> -print-file-name=libc.a
<target-compiler> -print-file-name=crt1.o
```

If the command prints only the filename rather than a resolved path, the requested file is not present in the compiler's search path.

Static glibc executables can have limitations involving NSS, name service, and runtime-loaded modules. A static glibc executable is not equivalent to a self-contained operating system image.

### 10.4 Dynamic musl

Dynamic musl executables require the matching musl dynamic loader and shared libraries on the target. The loader filename varies by architecture. Inspect the executable's ELF program headers rather than assuming the loader path.

## 11. Build all twelve variants

The following script builds six targets with both dynamic and static C runtime linkage. It keeps the two sets of build artifacts separate.

Create `scripts/build-matrix.sh`:

```bash
#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

TARGETS=(
    x86_64-unknown-linux-gnu
    x86_64-unknown-linux-musl
    aarch64-unknown-linux-gnu
    aarch64-unknown-linux-musl
    armv7-unknown-linux-gnueabihf
    armv7-unknown-linux-musleabihf
)

build_one() {
    local target="$1"
    local linkage="$2"
    local crt_feature="$3"
    local target_key
    local rustflags_name

    target_key="${target//-/_}"
    target_key="${target_key^^}"
    rustflags_name="CARGO_TARGET_${target_key}_RUSTFLAGS"

    printf 'Building %-42s %s\n' "$target" "$linkage"

    (
        cd "$ROOT"
        env \
            "${rustflags_name}=-C target-feature=${crt_feature}" \
            "CARGO_TARGET_DIR=${ROOT}/target/${linkage}" \
            cargo build --locked --release --target "$target"
    )
}

for target in "${TARGETS[@]}"; do
    build_one "$target" dynamic -crt-static
    build_one "$target" static +crt-static
done

printf '\nAll build variants completed.\n'
```

Make it executable and run it:

```bash
mkdir -p scripts
chmod +x scripts/build-matrix.sh
./scripts/build-matrix.sh
```

The output paths are:

```text
target/
├── dynamic/
│   ├── x86_64-unknown-linux-gnu/release/
│   ├── x86_64-unknown-linux-musl/release/
│   ├── aarch64-unknown-linux-gnu/release/
│   ├── aarch64-unknown-linux-musl/release/
│   ├── armv7-unknown-linux-gnueabihf/release/
│   └── armv7-unknown-linux-musleabihf/release/
└── static/
    ├── x86_64-unknown-linux-gnu/release/
    ├── x86_64-unknown-linux-musl/release/
    ├── aarch64-unknown-linux-gnu/release/
    ├── aarch64-unknown-linux-musl/release/
    ├── armv7-unknown-linux-gnueabihf/release/
    └── armv7-unknown-linux-musleabihf/release/
```

`--locked` requires a committed `Cargo.lock` and prevents Cargo from changing dependency resolution during the build.

## 12. ELF and ABI inspection

Install the native inspection utilities if they are not already present:

```bash
sudo pacman -S --needed file binutils
```

Inspect a binary's architecture:

```bash
file path/to/myapp
readelf -h path/to/myapp
```

For ARM32, inspect architecture attributes:

```bash
readelf -A path/to/arm32-binary
```

Inspect a dynamic executable's interpreter:

```bash
readelf -l path/to/dynamic-binary
```

Inspect dynamic shared-library requirements:

```bash
readelf -d path/to/dynamic-binary
```

A dynamically linked ELF normally has an interpreter entry and one or more `NEEDED` entries. A fully static executable normally has no ELF interpreter and no dynamic `NEEDED` entries.

Do not use the host's `ldd` to inspect foreign-architecture executables. `readelf` inspects the ELF file without trying to execute it.

## 13. Build and test without emulation

The x86-64 host can compile ARM binaries, but it cannot execute ARM instructions natively. ARM runtime tests must run on physical ARM hardware.

### 13.1 Native x86-64 tests

Run the native suite:

```bash
cargo test --workspace
```

### 13.2 Compile ARM test executables

Compile test binaries without attempting to run them:

```bash
cargo test --workspace --target aarch64-unknown-linux-gnu --no-run
cargo test --workspace --target aarch64-unknown-linux-musl --no-run
cargo test --workspace --target armv7-unknown-linux-gnueabihf --no-run
cargo test --workspace --target armv7-unknown-linux-musleabihf --no-run
```

This checks that the test code compiles and links for each target. It does not execute the tests.

### 13.3 Run tests on physical devices

Copy the test executable to a device with the matching architecture, libc, and ABI. For example:

```bash
scp target/aarch64-unknown-linux-gnu/debug/deps/TEST_EXECUTABLE \
    user@arm64-device:/tmp/rust-tests
```

Run it on the device:

```bash
ssh user@arm64-device '/tmp/rust-tests --test-threads=1'
```

For ARM32, copy the test executable built for `armv7-unknown-linux-gnueabihf` to an ARMv7 hard-float GNU/Linux device. Use the musl-built test executable on an ARMv7 musl device.

Test executables are stored under `target/<triple>/debug/deps/` unless `CARGO_TARGET_DIR` is set. Use the exact executable emitted by Cargo; test binary filenames normally include a hash.

### 13.4 Physical-device test coverage

Run tests on the actual firmware for:

- Process startup and shutdown.
- Dynamic loader and shared-library resolution.
- Filesystem access and permissions.
- DNS and network access.
- Signals and process handling.
- Thread creation and synchronization.
- Memory usage and long-running stability.
- Serial, GPIO, I²C, SPI, USB, and other hardware interfaces used by the application.
- Power-loss recovery and persistent storage behavior, where applicable.

## 14. Embedded Linux compatibility

For each deployment image, record the following information:

```bash
uname -m
uname -r
getconf LONG_BIT
ldd --version 2>&1 | head -n 1
```

For musl systems, identify the installed musl version and loader path using the firmware's package information and filesystem.

For ARM32, inspect a target executable or system binary:

```bash
readelf -h /bin/sh
readelf -A /bin/sh
```

Confirm:

- ARMv7-A CPU support.
- Little-endian operation.
- EABI hard-float calling convention.
- Required VFP/FPU features.
- Kernel compatibility.
- glibc or musl version compatibility.
- Dynamic interpreter path.
- Availability of all required shared libraries.

For glibc, the Rust platform support table lists the minimum platform baseline for each target. The actual embedded image may impose additional constraints through its native libraries and firmware configuration.

## 15. Common build failures

### Linker command not found

Check `PATH` and the linker configured in `.cargo/config.toml`:

```bash
command -v aarch64-linux-gnu-gcc
command -v aarch64-linux-musl-gcc
command -v armv7-rpi2-linux-gnueabihf-gcc
command -v arm-linux-musleabihf-gcc
```

### Wrong ELF architecture

Inspect the executable:

```bash
file path/to/binary
readelf -h path/to/binary
```

Confirm that Cargo used the intended `--target` value and the correct linker.

### ARM hard-float ABI mismatch

Inspect the ARM attributes:

```bash
readelf -A path/to/arm-binary
```

The Rust target, C compiler, startup files, libc, and native libraries must all use the hard-float ABI expected by the device.

### Missing header or library

Check the target compiler's sysroot and search paths:

```bash
<target-compiler> -print-sysroot
<target-compiler> -print-search-dirs
<target-compiler> -print-file-name=libc.so
<target-compiler> -print-file-name=libc.a
```

Check the C build environment variables and pkg-config paths. A host library must not be selected during a target build.

### Missing dynamic loader on the device

Inspect the executable:

```bash
readelf -l path/to/binary
```

The interpreter path embedded in the executable must exist on the target filesystem. The target must also provide compatible shared libraries.

### Static link failure

Check that all required static archives and startup objects are present. A static Rust runtime does not make external C dependencies static automatically.

## 16. Toolchain inventory commands

Run the following commands to record the installed toolchains and target sysroots:

```bash
rustc --version
cargo --version
rustup show
rustup target list --installed

gcc --version
x86_64-linux-musl-gcc --version
aarch64-linux-gnu-gcc --version
aarch64-linux-musl-gcc --version
armv7-rpi2-linux-gnueabihf-gcc --version
arm-linux-musleabihf-gcc --version

for compiler in \
    gcc \
    x86_64-linux-musl-gcc \
    aarch64-linux-gnu-gcc \
    aarch64-linux-musl-gcc \
    armv7-rpi2-linux-gnueabihf-gcc \
    arm-linux-musleabihf-gcc
do
    if command -v "$compiler" >/dev/null 2>&1; then
        printf '\n%s\n' "$compiler"
        "$compiler" -dumpmachine
        "$compiler" -print-sysroot
    fi
done
```

## 17. References

- [Rust platform support](https://doc.rust-lang.org/rustc/platform-support.html)
- [Rust code generation options: `target-feature` and `crt-static`](https://doc.rust-lang.org/rustc/codegen-options/index.html#target-feature)
- [Cargo configuration: target linkers](https://doc.rust-lang.org/cargo/reference/config.html#target)
- [Arch Linux: AArch64 GNU binutils](https://archlinux.org/packages/extra/x86_64/aarch64-linux-gnu-binutils/)
- [Arch Linux: AArch64 GNU GCC](https://archlinux.org/packages/extra/x86_64/aarch64-linux-gnu-gcc/)
- [Arch Linux: AArch64 musl](https://archlinux.org/packages/extra/x86_64/musl-aarch64/)
- [Arch Linux: crosstool-NG](https://archlinux.org/packages/extra/x86_64/crosstool-ng/)
- [Arch Linux: crosstool-NG sample file list](https://archlinux.org/packages/extra/x86_64/crosstool-ng/files/)
- [ArchWiki: cross-compiling tools package guidelines](https://wiki.archlinux.org/title/Cross-compiling_tools_package_guidelines)
- [crosstool-NG documentation](https://crosstool-ng.github.io/docs/)
- [musl-cross-make source and configuration](https://github.com/richfelker/musl-cross-make)
