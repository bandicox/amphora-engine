# Android/Bionic engine components (Wine, FEX, Turnip, Wrapper, Mesa WGL,
# Fossilize) and final runtime archive built cleanly via Nix reusing the
# battle-tested `scripts/*.sh` build logic and shared `/var/cache/ccache`.
{ pkgs, pins, root, androidLib, ccacheLib, androidNdk, llvmMingw, androidLibs, dxvk, vkd3dProton, fonts, sources }:
let
  P = import ../lib/path.nix;
  A = pins.android;
  mesaTar = pkgs.fetchurl {
    url = A.mesa.url;
    sha256 = A.mesa.sha256;
  };
  pyMesa = pkgs.python3.withPackages (ps: [ ps.mako ps.pyyaml ps.packaging ]);
  checkUnwind = P.file (root + "/scripts/check-arm64ec-unwind.py");
  hostFreetype = pkgs.symlinkJoin {
    name = "amphora-host-freetype";
    paths = [
      pkgs.freetype pkgs.freetype.dev
      pkgs.zlib pkgs.zlib.dev
      pkgs.libpng pkgs.libpng.dev
      pkgs.bzip2 pkgs.bzip2.dev
      pkgs.brotli pkgs.brotli.dev
    ];
  };

  fexPatchDir = P.dir "patches-android-fex" (root + "/patches/android/fex");
  fexSh = P.file (root + "/scripts/fex.sh");
  fex = pkgs.stdenvNoCC.mkDerivation {
    pname = "amphora-android-fex";
    version = A.fex.describe;
    src = sources.androidFex;
    dontFixup = true;
    dontStrip = true;
    dontUseMesonConfigure = true;
    dontUseCmakeConfigure = true;
    dontUseNinjaBuild = true;
    nativeBuildInputs = [ pkgs.cmake pkgs.ninja pkgs.python3 pkgs.coreutils pkgs.findutils pkgs.gnused pkgs.gawk pkgs.gnugrep ];
    patches = [
      (fexPatchDir + "/unixlib-android.patch")
      (fexPatchDir + "/suspend-all-threads-unlock.patch")
      (fexPatchDir + "/maximum-processors-off-by-one.patch")
      (fexPatchDir + "/fextl-fmt-allocator-mismatch.patch")
    ];
    TARGET_TRIPLE = A.targetTriple;
    ANDROID_NDK_HOME = "${androidNdk}";
    LLVM_MINGW_ROOT = "${llvmMingw}";
    FEX_PREFIX = "/opt/fex";
    FEX_COMMIT = A.fex.rev;
    FEX_DESCRIBE = A.fex.describe;
    PATCHES_DIR = "${fexPatchDir}";
    buildPhase = ''
      export JOBS="$NIX_BUILD_CORES"
      bash ${fexSh} build
    '';
    installPhase = ''
      export INSTALL_ROOT="$PWD/_install"
      mkdir -p "$INSTALL_ROOT"
      bash ${fexSh} install
      mkdir -p "$out"
      cp -a "$INSTALL_ROOT/opt/fex/." "$out/"
    '';
  };

  turnipPatchDir = P.dir "patches-android-turnip" (root + "/patches/android/mesa-turnip");
  turnipSh = P.file (root + "/scripts/turnip.sh");
  turnip = pkgs.stdenvNoCC.mkDerivation {
    pname = "amphora-android-turnip";
    version = A.mesa.version;
    src = mesaTar;
    dontFixup = true;
    dontStrip = true;
    dontUseMesonConfigure = true;
    dontUseCmakeConfigure = true;
    dontUseNinjaBuild = true;
    nativeBuildInputs = [
      pkgs.meson pkgs.ninja pkgs.bison pkgs.flex pkgs.pkg-config pyMesa pkgs.glslang
      pkgs.gcc pkgs.binutils pkgs.coreutils pkgs.findutils pkgs.gnused pkgs.gawk pkgs.gnugrep
    ];
    patches = [
      (turnipPatchDir + "/gralloc-fallback-qcom-ubwc-without-gmsm.patch")
      (turnipPatchDir + "/nir-lower-explicit-io-keep-32bit-offset-wrap.patch")
      (turnipPatchDir + "/tu-a830-indexed-draw-split.patch")
      (turnipPatchDir + "/tu-a8xx-lrz-reset-cntl-after-flush.patch")
      (turnipPatchDir + "/tu-flush-before-suspended-render-pass-chain.patch")
      (turnipPatchDir + "/tu-keep-retained-lto-nir-serialized.patch")
      (turnipPatchDir + "/tu-release-oversized-cs-bos-on-reset.patch")
      (turnipPatchDir + "/turnip-kgsl-preserve-tp-ubwc-flag-hint.patch")
    ];
    postPatch = ''
      patchShebangs --build .
    '';
    TARGET_TRIPLE = A.targetTriple;
    ANDROID_NDK_HOME = "${androidNdk}";
    GLSLANG_ROOT = "${pkgs.glslang}";
    HOST_CC = "${pkgs.gcc}/bin/gcc";
    MESA_VERSION = A.mesa.version;
    TURNIP_PREFIX = "/opt/turnip";
    PATCHES_DIR = "${turnipPatchDir}";
    buildPhase = ''
      export JOBS="$NIX_BUILD_CORES"
      bash ${turnipSh} build
    '';
    installPhase = ''
      export INSTALL_ROOT="$PWD/_install"
      mkdir -p "$INSTALL_ROOT"
      bash ${turnipSh} install
      mkdir -p "$out"
      cp -a "$INSTALL_ROOT/opt/turnip/." "$out/"
    '';
  };

  wrapperSh = P.file (root + "/scripts/wrapper.sh");
  wrapper = pkgs.stdenvNoCC.mkDerivation {
    pname = "amphora-android-wrapper";
    version = builtins.substring 0 8 A.wrapper.rev;
    src = sources.androidWrapper;
    dontFixup = true;
    dontStrip = true;
    dontUseMesonConfigure = true;
    dontUseCmakeConfigure = true;
    dontUseNinjaBuild = true;
    nativeBuildInputs = [
      pkgs.meson pkgs.ninja pkgs.bison pkgs.flex pkgs.pkg-config pyMesa pkgs.glslang pkgs.patchelf
      pkgs.gcc pkgs.binutils pkgs.coreutils pkgs.findutils pkgs.gnused pkgs.gawk pkgs.gnugrep
    ];
    postPatch = ''
      patchShebangs --build .
    '';
    TARGET_TRIPLE = A.targetTriple;
    ANDROID_NDK_HOME = "${androidNdk}";
    GLSLANG_ROOT = "${pkgs.glslang}";
    WRAPPER_COMMIT = A.wrapper.rev;
    WRAPPER_PREFIX = "/opt/wrapper";
    buildPhase = ''
      export PATH="${pkgs.glslang}/bin:$PATH"
      export JOBS="$NIX_BUILD_CORES"
      bash ${wrapperSh} build
    '';
    installPhase = ''
      export INSTALL_ROOT="$PWD/_install"
      mkdir -p "$INSTALL_ROOT"
      bash ${wrapperSh} install
      mkdir -p "$out"
      cp -a "$INSTALL_ROOT/opt/wrapper/." "$out/"
    '';
  };

  # FristOneRR PanVK v4.0.1 Android kbase HAL for Mali-G57.
  # Keep it independent: Turnip remains the Adreno backend and Wrapper stays the fallback.
  panvkArchive = pkgs.fetchurl {
    url = A.panvk.url;
    sha256 = A.panvk.sha256;
  };
  panvk = pkgs.stdenvNoCC.mkDerivation {
    pname = "amphora-android-panvk";
    version = A.panvk.version;
    src = panvkArchive;
    dontUnpack = true;
    dontFixup = true;
    dontStrip = true;
    nativeBuildInputs = [ pkgs.unzip pkgs.patchelf pkgs.coreutils pkgs.findutils pkgs.gnugrep pkgs.gawk pkgs.gnused pkgs.binutils ];
    ANDROID_NDK_HOME = androidNdk;
    PANVK_LIBRARY_SHA256 = A.panvk.librarySha256;
    PANVK_LICENSE_FILE = P.file (root + "/licenses/fristonerr-panvk/LICENSE");
    buildPhase = ''
      set -euo pipefail
      work="$TMPDIR/panvk-unpack"
      mkdir -p "$work" "$TMPDIR/panvk-stage" "$TMPDIR/panvk-stage/share/licenses/fristonerr-panvk"
      unzip -q "$src" -d "$work"
      count="$(find "$work" -type f -name libvulkan_panfrost.so | wc -l)"
      if [ "$count" -ne 1 ]; then
        echo "expected exactly one libvulkan_panfrost.so in the release archive; found $count" >&2
        exit 1
      fi
      so="$(find "$work" -type f -name libvulkan_panfrost.so -print -quit)"
      actual_sha="$(sha256sum "$so" | cut -d" " -f1)"
      if [ "$actual_sha" != "$PANVK_LIBRARY_SHA256" ]; then
        echo "PanVK library SHA256 mismatch: $actual_sha" >&2
        exit 1
      fi
      NDK_BIN="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin"
      "$NDK_BIN/llvm-readelf" -h "$so" | grep -q "Machine:.*AArch64" || {
        echo "PanVK library is not an AArch64 ELF" >&2
        exit 1
      }
      "$NDK_BIN/llvm-readelf" --dyn-syms -W "$so" | grep -Eq "[[:space:]]HMI$" || {
        echo "PanVK library does not export Android Vulkan HAL symbol HMI" >&2
        exit 1
      }
      # The upstream prebuilt may carry a vendor build RUNPATH. The verified
      # source hash above binds the input; strip embedded search paths before staging.
      if "$NDK_BIN/llvm-readelf" -dW "$so" | grep -Eq "\\((RPATH|RUNPATH)\\)"; then
        "$NDK_BIN/llvm-readelf" -dW "$so" | grep -E "\\((RPATH|RUNPATH)\\)" >&2
        patchelf --remove-rpath "$so"
      fi
      if "$NDK_BIN/llvm-readelf" -dW "$so" | grep -Eq "\\((RPATH|RUNPATH)\\)"; then
        echo "PanVK library still contains RPATH/RUNPATH after stripping" >&2
        exit 1
      fi
      load_alignments="$("$NDK_BIN/llvm-readelf" -lW "$so" | awk '$1 == "LOAD" { print $NF }')"
      if [ -z "$load_alignments" ]; then
        echo "PanVK library has no PT_LOAD segments" >&2
        exit 1
      fi
      while IFS= read -r alignment; do
        value="$(printf "%s" "$alignment" | cut -c3-)"
        if [ "$alignment" != "0x4000" ]; then
          echo "PanVK PT_LOAD alignment must be exactly 16 KB (0x4000): $alignment" >&2
          exit 1
        fi
      done <<< "$load_alignments"
      cp "$so" "$TMPDIR/panvk-stage/libvulkan_panfrost.so"
      license_files="$(find "$work" -type f -iname "*license*" -print)"
      if [ -z "$license_files" ]; then
        echo "PanVK release archive contains no license files" >&2
        exit 1
      fi
      while IFS= read -r license; do
        [ -n "$license" ] || continue
        cp "$license" "$TMPDIR/panvk-stage/share/licenses/fristonerr-panvk/$(basename "$license")"
      done <<< "$license_files"
    '';
    installPhase = ''
      mkdir -p "$out/lib"
      cp "$TMPDIR/panvk-stage/libvulkan_panfrost.so" "$out/lib/libvulkan_panfrost.so"
      mkdir -p "$out/share/licenses/fristonerr-panvk"
      cp -a "$TMPDIR/panvk-stage/share/licenses/fristonerr-panvk/." "$out/share/licenses/fristonerr-panvk/"
      cp "$PANVK_LICENSE_FILE" "$out/share/licenses/fristonerr-panvk/LICENSE-FristOneRR.txt"
      printf "PANVK_VERSION=%s\\nPANVK_LIBRARY_SHA256=%s\\n" "$version" "$PANVK_LIBRARY_SHA256" > "$out/amphora-panvk.env"
    '';
  };

  wglPatchDir = P.dir "patches-android-wgl" (root + "/patches/android/mesa-wgl");
  wglSh = P.file (root + "/scripts/mesa-wgl.sh");
  mesaWgl = pkgs.stdenvNoCC.mkDerivation {
    pname = "amphora-android-mesa-wgl";
    version = A.mesa.version;
    src = mesaTar;
    dontFixup = true;
    dontStrip = true;
    dontUseMesonConfigure = true;
    dontUseCmakeConfigure = true;
    dontUseNinjaBuild = true;
    nativeBuildInputs = [
      pkgs.meson pkgs.ninja pkgs.bison pkgs.flex pkgs.pkg-config pyMesa pkgs.glslang
      pkgs.gcc pkgs.binutils pkgs.coreutils pkgs.findutils pkgs.gnused pkgs.gawk pkgs.gnugrep
    ];
    patches = [
      (wglPatchDir + "/detect-arch-mingw-arm64ec.patch")
      (wglPatchDir + "/wgl-prefer-rgba8-for-android-swapchain.patch")
      (wglPatchDir + "/zink-mali-packed-vertex-and-dual-src-blend.patch")
    ];
    postPatch = ''
      patchShebangs --build .
    '';
    LLVM_MINGW_ROOT = "${llvmMingw}";
    GLSLANG_ROOT = "${pkgs.glslang}";
    HOST_CC = "${pkgs.gcc}/bin/gcc";
    MESA_VERSION = A.mesa.version;
    WGL_PREFIX = "/opt/mesa-wgl";
    PATCHES_DIR = "${wglPatchDir}";
    buildPhase = ''
      export PATH="${pkgs.glslang}/bin:${llvmMingw}/bin:$PATH"
      export JOBS="$NIX_BUILD_CORES"
      bash ${wglSh} build
    '';
    installPhase = ''
      export INSTALL_ROOT="$PWD/_install"
      mkdir -p "$INSTALL_ROOT"
      bash ${wglSh} install
      mkdir -p "$out"
      cp -a "$INSTALL_ROOT/opt/mesa-wgl/." "$out/"
    '';
  };

  fossilizePatchDir = P.dir "patches-android-fossilize" (root + "/patches/android/fossilize");
  fossilizeSh = P.file (root + "/scripts/fossilize.sh");
  fossilize = pkgs.stdenvNoCC.mkDerivation {
    pname = "amphora-android-fossilize";
    version = builtins.substring 0 8 pins.common.fossilize.rev;
    src = sources.fossilize;
    dontFixup = true;
    dontStrip = true;
    dontUseMesonConfigure = true;
    dontUseCmakeConfigure = true;
    dontUseNinjaBuild = true;
    nativeBuildInputs = [ pkgs.cmake pkgs.ninja pkgs.python3 pkgs.coreutils pkgs.findutils pkgs.gnused pkgs.gawk pkgs.gnugrep ];
    patches = [
      (fossilizePatchDir + "/0001-android-bionic-env-and-no-libandroid.patch")
      (fossilizePatchDir + "/0002-android-memfd-robust-replayer.patch")
      (fossilizePatchDir + "/0003-android-turnip-hal-loader.patch")
    ];
    TARGET_TRIPLE = A.targetTriple;
    ANDROID_NDK_HOME = "${androidNdk}";
    FOSSILIZE_COMMIT = pins.common.fossilize.rev;
    FOSSILIZE_PREFIX = "/opt/fossilize";
    PATCHES_DIR = "${fossilizePatchDir}";
    buildPhase = ''
      export JOBS="$NIX_BUILD_CORES"
      bash ${fossilizeSh} build
    '';
    installPhase = ''
      export INSTALL_ROOT="$PWD/_install"
      mkdir -p "$INSTALL_ROOT"
      bash ${fossilizeSh} install
      mkdir -p "$out"
      cp -a "$INSTALL_ROOT/opt/fossilize/." "$out/"
    '';
  };

  wineSh = P.file (root + "/scripts/wine.sh");
  wine = pkgs.stdenvNoCC.mkDerivation {
    pname = "amphora-android-wine";
    version = "${A.wine.upstreamTag}-${builtins.substring 0 12 A.wine.rev}";
    src = sources.androidWine;
    dontFixup = true;
    dontStrip = true;
    dontUseMesonConfigure = true;
    dontUseCmakeConfigure = true;
    dontUseNinjaBuild = true;
    nativeBuildInputs = [
      pkgs.gcc pkgs.binutils pkgs.gnumake pkgs.bison pkgs.flex pkgs.m4
      pkgs.autoconf pkgs.automake pkgs.libtool
      pkgs.pkg-config-unwrapped pkgs.python3 pkgs.perl pkgs.gettext pkgs.ccache
      pkgs.coreutils pkgs.findutils pkgs.gnused pkgs.gawk pkgs.gnugrep pkgs.diffutils pkgs.file
    ];
    postPatch = ''
      patchShebangs --build .
    '';
    TARGET_TRIPLE = A.targetTriple;
    ANDROID_NDK_HOME = "${androidNdk}";
    LLVM_MINGW_ROOT = "${llvmMingw}";
    TARGET_SYSROOT = "${androidLibs.wineSysroot}";
    HOST_FREETYPE = "${hostFreetype}";
    WINE_PREFIX = "/opt/wine";
    AMPHORA_CCACHE = "local";
    buildPhase = ''
      export HOME="$TMPDIR"
      ${ccacheLib.shellLib}
      amphora_ccache_init android wine
      export JOBS="$NIX_BUILD_CORES"
      bash ${wineSh} build
      amphora_ccache_report
    '';
    installPhase = ''
      export INSTALL_ROOT="$PWD/_install"
      mkdir -p "$INSTALL_ROOT"
      bash ${wineSh} install
      mkdir -p "$out"
      cp -a "$INSTALL_ROOT/opt/wine/." "$out/"
    '';
  };

  runtimeSh = P.file (root + "/scripts/runtime.sh");
  sysLibsTxt = P.file (root + "/scripts/android-system-libs.txt");
  runtime = pkgs.stdenvNoCC.mkDerivation {
    pname = "amphora-android-runtime";
    version = "${A.wine.upstreamTag}-${builtins.substring 0 12 A.wine.rev}";
    dontUnpack = true;
    dontFixup = true;
    dontStrip = true;
    dontUseMesonConfigure = true;
    dontUseCmakeConfigure = true;
    dontUseNinjaBuild = true;
    nativeBuildInputs = [ pkgs.python3 pkgs.gnutar pkgs.xz pkgs.coreutils pkgs.findutils pkgs.diffutils pkgs.file pkgs.gnused pkgs.gawk pkgs.gnugrep ];

    TARGET_TRIPLE = A.targetTriple;
    ANDROID_NDK_HOME = "${androidNdk}";
    LLVM_MINGW_ROOT = "${llvmMingw}";
    TARGET_SYSROOT = "${androidLibs.sysroot}";
    WINE_ROOT = "${wine}";
    FEX_ROOT = "${fex}";
    DXVK_ROOT = "${dxvk}";
    VKD3D_ROOT = "${vkd3dProton}";
    TURNIP_ROOT = "${turnip}";
    PANVK_ROOT = "${panvk}";
    WRAPPER_ROOT = "${wrapper}";
    MESA_WGL_ROOT = "${mesaWgl}";
    FOSSILIZE_ROOT = "${fossilize}";
    FONTS_ROOT = "${fonts}";
    WINE_COMMIT = A.wine.rev;
    WINE_UPSTREAM_TAG = A.wine.upstreamTag;
    GSTREAMER_VERSION = A.libs.gstreamer.version;
    FFMPEG_VERSION = A.libs.ffmpeg.version;
    CHECK_UNWIND_PY = "${checkUnwind}";
    ANDROID_SYSTEM_LIBS_TXT = "${sysLibsTxt}";

    buildPhase = ''
      mkdir -p "$out/artifacts"
      export OUTPUT_DIR="$out/artifacts"
      bash ${runtimeSh}
    '';
    installPhase = ''true'';
  };

  llvmSpec = A.libs.llvm;
  llvmSrcTar = pkgs.fetchurl { url = llvmSpec.srcUrl; sha256 = llvmSpec.srcSha256; };
  llvmCmakeTar = pkgs.fetchurl { url = llvmSpec.cmakeUrl; sha256 = llvmSpec.cmakeSha256; };
  llvmThirdPartyTar = pkgs.fetchurl { url = llvmSpec.thirdPartyUrl; sha256 = llvmSpec.thirdPartySha256; };
  llvmSh = P.file (root + "/scripts/llvm.sh");
  llvm = pkgs.stdenvNoCC.mkDerivation {
    pname = "amphora-android-llvm";
    version = llvmSpec.version;
    dontFixup = true;
    dontStrip = true;
    dontUseCmakeConfigure = true;
    dontUseNinjaBuild = true;
    nativeBuildInputs = [
      pkgs.cmake pkgs.ninja pkgs.python3 pkgs.gcc pkgs.binutils
      pkgs.gnutar pkgs.xz pkgs.coreutils pkgs.findutils pkgs.gnused pkgs.gawk pkgs.gnugrep
    ];
    TARGET_TRIPLE = A.targetTriple;
    ANDROID_NDK_HOME = "${androidNdk}";
    LLVM_PREFIX = "/opt/android-llvm";
    HOST_CC = "${pkgs.gcc}/bin/gcc";
    HOST_CXX = "${pkgs.gcc}/bin/g++";
    unpackPhase = ''
      mkdir -p llvm cmake third-party
      tar -xf ${llvmSrcTar} -C llvm --strip-components=1
      tar -xf ${llvmCmakeTar} -C cmake --strip-components=1
      tar -xf ${llvmThirdPartyTar} -C third-party --strip-components=1
    '';
    buildPhase = ''
      export JOBS="$NIX_BUILD_CORES"
      bash ${llvmSh} build
    '';
    installPhase = ''
      export INSTALL_ROOT="$PWD/_install"
      mkdir -p "$INSTALL_ROOT"
      bash ${llvmSh} install
      mkdir -p "$out"
      cp -a "$INSTALL_ROOT/opt/android-llvm/." "$out/"
    '';
  };

  lavapipePatchDir = P.dir "patches-android-lavapipe" (root + "/patches/android/mesa-lavapipe");
  lavapipeSh = P.file (root + "/scripts/lavapipe.sh");
  lavapipeSysroot = androidLib.mkAndroidSysroot "lavapipe-libdrm" [ androidLibs.libdrm ];
  lavapipe = pkgs.stdenvNoCC.mkDerivation {
    pname = "amphora-android-lavapipe";
    version = A.mesa.version;
    src = mesaTar;
    dontFixup = true;
    dontStrip = true;
    dontUseMesonConfigure = true;
    dontUseCmakeConfigure = true;
    dontUseNinjaBuild = true;
    nativeBuildInputs = [
      pkgs.meson pkgs.ninja pkgs.bison pkgs.flex pkgs.pkg-config pyMesa pkgs.glslang
      pkgs.gcc pkgs.binutils pkgs.patchelf
      pkgs.coreutils pkgs.findutils pkgs.gnused pkgs.gawk pkgs.gnugrep
    ];
    patches = [
      (lavapipePatchDir + "/lavapipe-anb-alias-layout.patch")
      (lavapipePatchDir + "/llvmpipe-dmabuf-tail-pad.patch")
    ];
    postPatch = ''
      patchShebangs --build .
    '';
    TARGET_TRIPLE = A.targetTriple;
    ANDROID_NDK_HOME = "${androidNdk}";
    GLSLANG_ROOT = "${pkgs.glslang}";
    ANDROID_SYSROOT = "${lavapipeSysroot}";
    ANDROID_LLVM_ROOT = "${llvm}";
    MESA_VERSION = A.mesa.version;
    LVP_PREFIX = "/opt/lavapipe";
    buildPhase = ''
      export JOBS="$NIX_BUILD_CORES"
      bash ${lavapipeSh} build
    '';
    installPhase = ''
      export INSTALL_ROOT="$PWD/_install"
      mkdir -p "$INSTALL_ROOT"
      bash ${lavapipeSh} install
      mkdir -p "$out"
      cp -a "$INSTALL_ROOT/opt/lavapipe/." "$out/"
    '';
  };
in
{
  inherit fex turnip panvk wrapper mesaWgl fossilize wine runtime llvm lavapipe;
}
