# FristOneRR PanVK integration

Status: implementation is present on the `panvk-fristonerr-integration` branches in
`bandicox/amphora-engine` and `bandicox/amphora`. The standalone PanVK HAL derivation is
CI build-verified; the **complete runtime archive and device behavior remain unverified**.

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

- The public `MesaInfo` ABI remains unchanged. The internal `VulkanDriverRouter` reads the optional
  `mesa.vulkanPanvk` JSON extension directly from the verified runtime manifest and rejects paths that
  escape the runtime root; older manifests without the extension continue to use the Wrapper fallback.
- `VulkanDriverRouter` routes Adreno 7xx/8xx to Turnip, Mali-G57 to PanVK only when the manifest path exists on disk, and other GPUs to the existing Vulkan Wrapper. If PanVK is absent, Mali-G57 safely falls back to Wrapper; if Wrapper is also absent, the existing Turnip fallback remains.
- PanVK receives separate Mesa and DXVK/VKD3D cache directories. Fossilize stamps and shader-cloud buckets are namespaced with `:panvk` / `-panvk` so caches are not mixed with Turnip or Wrapper.
- Session diagnostics include the PanVK Mesa cache footprint, and the session graphics-stack label identifies PanVK.
- Unit tests cover G57 routing, non-G57 fallback, environment/cache isolation, SessionPlanner cache layout, Fossilize stamps, shader-cache buckets, and cache-size diagnostics.

## CI validation status (2026-12-23)

Verified in GitHub Actions:

- Engine lint workflow: **passed** (shell syntax/ShellCheck, Python compile and tests, pin validation, Nix flake checks and cross-system evaluation).
- Standalone `.#android-panvk` derivation: **passed**. CI downloaded the pinned 8.25 MB release ZIP, verified the internal `libvulkan_panfrost.so` hash, found AArch64 and `HMI`, removed the vendor RUNPATH, confirmed it was absent afterwards, checked the PT_LOAD alignment, preserved licenses, and completed the derivation.
- Full `.#android-runtime` build: **blocked by an existing dependency**. The already-pinned `amphora-build/wrapper-bionic` source at commit `df05ac737958653ecb982b37aba1812cd2109b48` returns HTTP 404 from GitHub. This failure is independent of the PanVK derivation. The pin was not replaced with an unrelated wrapper repository or unverified hash.
- SDK checks: shell lint, per-game catalog check, and Python unit tests passed. The public SDK API-surface job is still running; the prior ABI failure was corrected by moving PanVK metadata out of the public `MesaInfo` data class and reading the optional manifest extension internally.

## Remaining production validation

1. Restore/verify the exact compatible `wrapper-bionic` source and its Nix hash, then rerun the full Android runtime build.
2. Complete SDK API surface, format, lint, Kotlin unit tests, and APK jobs.
3. Confirm driver loading in Amphora's Wine Android HAL path and validate runtime selection.
4. Smoke-test on a supported Mali-G57 kbase device with DXVK and Vulkan workloads; verify Wrapper fallback on non-allowlisted GPUs.
5. Only then publish a runtime release and sync the SDK recipe.

The standalone PanVK component is CI-verified; the **complete runtime archive, APK and on-device behavior are not yet verified**. No FPS or stability claim is made.
