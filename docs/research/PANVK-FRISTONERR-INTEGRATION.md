# FristOneRR PanVK integration

Status: implementation is present on the `panvk-fristonerr-integration` branches in
`bandicox/amphora-engine` and `bandicox/amphora`. It is **not yet build-verified or
device-verified**, and must not be described as a tested runtime release.

## Pinned upstream artifact

- Repository: https://github.com/FristOneRR/FristOneRR-Panvk-Driver
- Release: `v4.0.1`, published 2026-12-14.
- Asset: `PanVK-FristOneRR-v4.0.1.zip`.
- ZIP SHA-256: `d047e424f2a12662e35e74d8c6c680756b6dafe163107ab9485e303be743f4a5`.
- `libvulkan_panfrost.so` SHA-256 from the upstream release notes:
  `a2ac19c6e57bcafb2b7b4c879ccf5cadebc9249249515d2c5fd111823423caf0`.
- The upstream project identifies this as a Mesa 27.0.0 Android kbase driver and lists Mali-G57 / Valhall v9 as its primary target.

The ZIP is pinned as a prebuilt artifact; it is not substituted for Amphora's Mesa 26.3.1 source used by Turnip, WGL, and other Mesa components.

## Implemented in amphora-engine

- `pins.json` records the ZIP hash and the expected internal driver-library hash.
- `nix/android/components.nix` adds an independent `android-panvk` derivation. At build time it extracts the pinned ZIP and requires exactly one `libvulkan_panfrost.so`, verifies its internal SHA-256, AArch64 ELF machine, exported Android HAL `HMI` symbol, no RPATH/RUNPATH, and at least 16 KB alignment on every `PT_LOAD` segment.
- The derivation refuses to rewrite ELF alignment with `patchelf`; a prebuilt that does not satisfy the runtime's 16 KB invariant fails the build.
- `scripts/runtime.sh` stages `libvulkan_panfrost.so`, includes its release/hash in the graphics fingerprint, and declares `vulkanPanvk` / `panvkVersion` in `amphora-runtime.json`.
- H6 dependency validation permits PanVK to reference libraries in Amphora's pinned Android system-library snapshot, while the existing explicit prohibition on `libandroid.so` and `libandroid_runtime.so` remains in force.
- `flake.nix` exposes `.#android-panvk`; Android CI's Nix cache closure includes it.

## Implemented in the Amphora SDK

- `MesaInfo` accepts optional `vulkanPanvk` and `panvkVersion` fields, preserving compatibility with older runtime manifests.
- `VulkanDriverRouter` routes Adreno 7xx/8xx to Turnip, Mali-G57 to PanVK only when the manifest path exists on disk, and other GPUs to the existing Vulkan Wrapper. If PanVK is absent, Mali-G57 safely falls back to Wrapper; if Wrapper is also absent, the existing Turnip fallback remains.
- PanVK receives separate Mesa and DXVK/VKD3D cache directories. Fossilize stamps and shader-cloud buckets are namespaced with `:panvk` / `-panvk` so caches are not mixed with Turnip or Wrapper.
- Session diagnostics include the PanVK Mesa cache footprint, and the session graphics-stack label identifies PanVK.
- Unit tests cover G57 routing, non-G57 fallback, environment/cache isolation, SessionPlanner cache layout, Fossilize stamps, shader-cache buckets, and cache-size diagnostics.

## Validation still required

The GitHub connector exposed release metadata and documented hashes but did not provide the ZIP's binary bytes for direct inspection during this change. The Nix derivation now performs the internal archive/library checks, but those checks have **not** been run yet. In particular, the exact ZIP layout, ELF segment alignment, exported `HMI`, and all required shared-library dependencies remain pending the CI build.

Before treating PanVK as production-ready:
1. Run the Android Nix build and lint/test workflows for both branches.
2. Confirm the driver loads through Amphora's Wine Android HAL path and that its required wrapper interaction matches the upstream FristOneRR integration contract.
3. Smoke-test on a supported Mali-G57 device with the intended runtime, DXVK, and Vulkan workloads; verify fallback on non-allowlisted GPUs.
4. Only then publish a runtime release and sync the SDK recipe.

No APK or runtime archive has been built in this session, and no on-device FPS or stability claim is made.
