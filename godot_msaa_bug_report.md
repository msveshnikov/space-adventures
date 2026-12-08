# Android (Mali-G615): MSAA 2x leaks native memory on GL Compatibility and crashes the Vulkan driver (Godot 4.7.2)

## Tested versions

- Reproducible in: Godot **4.7.2.stable** (official build, export templates 4.7.2.stable).
- Not tested on other versions.

## System information

- **Phone:** Xiaomi **Redmi Note 15 Pro**, **Mali-G615** GPU
- **Android version:** 16
- **Renderers:** `gl_compatibility` (OpenGL ES 3) and Mobile (Vulkan)

The same projects on Windows desktops (Vulkan and OpenGL) do **not** show the problem: in desktop soak tests memory stays flat and nothing crashes.

## Issue description

Four separate Godot 4.7.2 projects had out-of-memory kills or driver crashes on the same Android phone. In every case the only fix was to turn MSAA off (`Viewport.msaa_3d = MSAA_DISABLED`).

### 1. Native memory leak with MSAA 2x on GL Compatibility

**Project: "Hot Bag"**, a 3D courier game. It uses Forward+ on desktop and `gl_compatibility` on mobile.

- **Symptom:** Android killed the game after about 29 minutes of play. The log showed `Scudo: Out of memory` inside a graphics-driver `malloc` on the `GLThread`.
- **Measurement:** we ran a soak test on the phone and read memory with `adb shell dumpsys meminfo`.
  - The native heap grew by about **3.5 MB/s**.
  - Godot's own counters stayed flat: object count, node count, orphan nodes, resource count and static memory.
- **Bisection:** a soak script switched off one subsystem at a time for 40–60 s. The heap stopped growing only in two cases:
  - with 3D rendering disabled;
  - with only **MSAA 2x** disabled.
- **Ruled out:** glow, shadows, fog, color adjustment, tonemapping, the level geometry, characters, water and the sky made no difference.
- **After the fix:** with MSAA off (`msaa_3d.mobile=0`, `msaa_3d.web=0`, plus a runtime guard), the native heap stayed flat at about 210 MB for 8 minutes of the same soak.

**Project: "Fruit Slice Master"**, a 3D arcade game using `gl_compatibility` everywhere.

- **Symptom:** the game was killed for out of memory at about level 10 on the phone.
- **Desktop check:** an 18-level desktop soak test showed the game itself clean: 57–92 nodes, 0 orphans, 322 resources, flat process memory.
- **Fix:** turning off MSAA 2x on mobile fixed it.

**Project: "Space Adventures"**, a 3D space game using `gl_compatibility` on mobile, with MSAA 2x on.

- **Symptom:** memory grew during play and the game crashed on the phone.
- **Fix:** disabling MSAA fixed it.

### 2. Vulkan driver crash with an MSAA SubViewport (Mobile renderer)

**Project: "Smash Atlas"**, a 3D game using the Mobile renderer (Vulkan) on Android.

- **Setup:** the shop screen shows a turntable preview in its own `SubViewport`.
  - The viewport has `own_world_3d = true`, `transparent_bg = true` and `msaa_3d = MSAA_2X`.
  - It is created when the shop opens and freed when the shop closes.
  - It was the only MSAA render target in the game at that quality level.
- **Crash:** the game crashed twice with **SIGSEGV in `VkThread`** while the shop was opening or closing.
- **Fix:** we changed two things at the same time:
  - no MSAA on that viewport on mobile;
  - the shop is freed two frames after the preview viewport is stopped.

  Since then there have been no crashes.

### Expected behaviour

- With MSAA 2x on, memory use should stay flat during play.
- Creating and freeing a `SubViewport` with MSAA should not crash the Vulkan driver.

If this is a Mali driver bug rather than an engine bug, could Godot work around it? For example, it could skip MSAA on affected GPUs, or document the problem.

## Steps to reproduce

**Memory leak (GL Compatibility):**

1. Make a simple 3D scene with a moving camera and a `DirectionalLight3D`, using the `gl_compatibility` renderer.
2. Set `rendering/anti_aliasing/quality/msaa_3d` to 2x.
3. Export to Android and run it on a Mali-G615 device (Redmi Note 15 Pro).
4. Run `adb shell dumpsys meminfo <package>` every 30 s.
   - The native heap grows by a few MB/s until Android kills the app.
5. Set MSAA to Disabled and repeat step 4.
   - The native heap stays flat.

**Crash (Vulkan, Mobile renderer):**

1. Repeatedly create a `SubViewport` with `own_world_3d = true`, `transparent_bg = true` and `msaa_3d = MSAA_2X`.
2. Render a model in it for a few seconds, then `queue_free()` it.
3. Within a few open and close cycles, the app crashes in `VkThread`.

## Minimal reproduction project (MRP)

_Not attached yet._ The projects above are full games. We can share the soak and bisection scripts, which toggle MSAA, glow, shadows, fog and so on at runtime and log memory.

**Workaround we use now:**

```gdscript
# project.godot: rendering/anti_aliasing/quality/msaa_3d.mobile=0 (and msaa_3d.web=0)
func _ready() -> void:
    if OS.has_feature("mobile"):
        get_viewport().msaa_3d = Viewport.MSAA_DISABLED
```
