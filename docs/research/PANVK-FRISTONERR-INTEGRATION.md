# FristOneRR PanVK integration audit

Status: investigation branch only. PanVK is **not enabled or shipped** by this change.

## Verified upstream artifact

- Repository: https://github.com/FristOneRR/FristOneRR-Panvk-Driver
- Release: `v4.0.1` (published 2026-12-14)
- Asset: `PanVK-FristOneRR-v4.0.1.zip`
- Asset SHA-256: `d047e424f2a12662e35e74d8c6c680756b6dafe163107ab9485e303be743f4a5`
- Driver library SHA-256 (release notes): `a2ac19c6e57bcafb2b7b4c879ccf5cadebc9249249515d2c5fd111823423caf0`
- Release notes identify the driver as Mesa 27.0.0 and describe a Mali Android kbase implementation. The upstream README lists Mali-G57 / Valhall v9 as its main target.

This is a prebuilt custom-driver ZIP, not a source revision suitable for the existing Mesa 26.3.1 derivations. Do not treat it as interchangeable with the Mesa tarball already pinned by Amphora.

## Current Amphora architecture

- `scripts/turnip.sh` builds Mesa with `-Dvulkan-drivers=freedreno` and `-Dfreedreno-kmds=kgsl`, producing `libvulkan_freedreno.so`. This path is Adreno/Turnip-specific.
- `scripts/wrapper.sh` builds the separate `wrapper-bionic` HAL, producing `libvulkan_wrapper.so`.
- `scripts/runtime.sh` stages both libraries and currently records the Turnip driver and wrapper in `amphora-runtime.json`.
- `nix/android/components.nix` owns the derivations and passes both roots into the runtime packager.
- `pins.json` pins Mesa 26.3.1 for the current Android Mesa builds.

## Integration blockers (must be resolved before shipping)

1. **Container-driver contract:** the FristOneRR ZIP is documented for custom-driver installation through a wrapper. Amphora's runtime currently stages Android HAL modules directly. We must inspect the ZIP layout, identify the exact driver library and metadata, and confirm how the runtime's Wine Android Vulkan loader selects it. Copying `libvulkan_panfrost.so` beside the existing HALs is not sufficient.
2. **ELF / ABI validation:** verify ARM64 ABI, 16 KB page alignment, SONAME, NEEDED dependencies, RPATH/RUNPATH, exported HAL entry points, and all companion files against Amphora's existing runtime checks.
3. **Kernel interface:** FristOneRR documents an Arm kbase path. The target device's kernel interface and required ioctl/UAPI contract must be validated; a Mesa PanVK build targeting DRM/Panfrost cannot be assumed to work on kbase without the relevant bridge.
4. **Selection and fallback:** runtime metadata and SDK loader logic need an explicit Mali/PanVK selection path while preserving Turnip for Adreno and wrapper fallback for other devices.
5. **Reproducibility/licensing:** pin the exact upstream artifact with its verified hash or build from the corresponding source and pin every patch/revision. Preserve the upstream Mesa and project license notices.

## Safe implementation sequence

1. Inspect the v4.0.1 ZIP contents and verify its internal library hash.
2. Trace Amphora SDK/Wine Vulkan HAL discovery and define the exact runtime manifest contract.
3. Add an optional PanVK component and staging path; do not replace Turnip or wrapper.
4. Add ELF, manifest, archive-layout, and loader-selection tests.
5. Run CI build and device smoke tests on a supported Mali kbase device before enabling the path by default.

## Current result

This audit deliberately does not add the prebuilt ZIP to the production archive. The connector can read GitHub text and release metadata but did not provide the binary asset for inspection in this session, so its internal layout and ELF properties remain unverified. Shipping it without those checks risks a broken runtime or an Android app crash.
