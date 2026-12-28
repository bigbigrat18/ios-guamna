# Mesa freedreno for iOS 16 (arm64)

From HakiOS (oosexgang/hakios-xnu-kernel, commit af2c289, `graphics/arcturus/tools/mesa`, MIT, see
`LICENSE.hakios`): `freedreno-darwin.patch` and `darwin-sdk.patch` for Mesa 25.0.7, and `hakios-drm/`,
a libdrm stand-in that sends freedreno's msm DRM requests to the kernel's `HakiosGPU` IOKit user
client (struct method = the msm ioctl number; buffer memory = client memory of type = handle).

`.github/workflows/mesa.yml` cross-builds libOSMesa (Gallium freedreno, GLES2) for arm64 iOS 16 with
Xcode's iPhoneOS SDK on a macOS runner. Mesa's source is fetched by hash; nothing Apple's goes into git.
