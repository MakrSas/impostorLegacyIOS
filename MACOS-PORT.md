# VS IMPOSTOR: LEGACY — native macOS build

This branch builds the desktop game from MotorFrogLLC/impostorLegacyPublic at c5455d2acb055fe902b4d7599d73056fe21d4eb9. It is not the iPhone app in a wrapper. The iOS branches are unchanged. The backend is HaxeFlixel/OpenFL/Lime/hxcpp, with native Apple Silicon code and bundled libVLC. The gameplay and rhythm logic are the upstream implementations.

## Get the app

Open **Actions → Legacy • native macOS**, select a run for this branch with a **successful target job** and download **VS-IMPOSTOR-LEGACY-macOS-arm64** (GitHub requires sign-in for Actions artifacts). Unzip the Actions download, then open the inner `ImpostorLegacy-macOS-arm64.zip` with Archive Utility and move the **whole .app** to Applications. Use the normal first-open approval in System Settings if macOS asks; the development artifact is ad-hoc signed, not Apple Developer ID notarized. Do not copy just the executable. No Rosetta, iOS port, or separate game download is required. The QA artifact contains the content manifest, gameplay frame and launch logs for that exact run.

The original photosensitivity question appears on first launch (Escape disables flashing). Arrow keys navigate, Return selects; notes are configurable in Options. In Story mode move right from the starting map node to Week 1 and select it. Saves remain in the original OpenFL save system. New macOS mod data uses the per-user Application Support directory returned by Lime for the game; copied/installed user mod folders override the entire bundled mod of the same name. Built-in content is read-only. App and folder names can contain spaces.

## What is bundled and checked

All source-tracked `assets/legacy`, `assets/embeds` and `content/securitydlc` data, with original credits: 56 normal-layout song directories plus the embedded Dank Bars = 57 base song instrumentals, and five supplied Security DLC song instrumentals. Separate community/download-only add-ons not included in the original repository are not represented as bundled. Optional standalone VLC.app UI and Growl plugins are not used in-game; all game media and its decoder plugins are retained.

The workflow checks every content file against its source bytes, checks that the packaged Mach-O code contains the requested architecture and that its dynamic dependencies are not tied to the build machine, signs the bundle, and extracts the finished ZIP in a different path. The smoke check opens that copy via LaunchServices with an explicit QA flag, exercises the game's keyboard pipeline, checks video decoding, loads the real first story chart and characters, measures progression of its playing instrumental, reads a game-only framebuffer and verifies saved preferences after a separate process starts. A green build does **not** certify human input latency, audible quality, every song or controller support on a physical Mac. No signing certificates, releases, or publication to upstream are part of the workflow.

## Hosted runner fallback

If GitHub's Apple Silicon pool is unavailable, the workflow also builds **arm64** on a standard Intel-hosted macOS runner. Its separate download is deliberately named **crossbuilt-NOT-runtime-tested**. It runs the same file and native binary checks, but cannot run the arm64 game on Intel. Only the Apple Silicon job that successfully opens the game, plays the story chart and reopens its save can produce **VS-IMPOSTOR-LEGACY-macOS-arm64** with gameplay evidence.

The third job builds a separate **x86_64** executable on a real hosted Intel Mac. It exercises the same full game/intro/sound/saves from its distribution ZIP and publishes **VS-IMPOSTOR-LEGACY-macOS-x86_64** only after that smoke check passes. This tests the macOS port independently when Apple Silicon capacity is scarce; it is not evidence that the ARM binary played successfully. On an M-series Mac, use the arm64 archive, not the Intel one.
