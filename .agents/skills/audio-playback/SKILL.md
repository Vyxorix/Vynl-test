---
name: audio-playback
description: Implement Vynl's audio playback engine, MediaSession foreground service, audio focus handling, and deterministic queue management.
---

# Audio Playback Skill

Use this skill during Milestone 3+ when implementing or modifying Vynl's audio engine (`just_audio`, `audio_service`, `audio_session`), playback queue, MediaSession controls, or lock-screen notifications.

## Responsibilities

- Isolate playback libraries behind Vynl's domain interfaces (`AudioEngine` / `PlaybackController`) so UI and queue logic remain engine-agnostic.
- Deliver gapless playback, accurate position/duration streams, seek/scrubbing, repeat modes, and shuffle without dropping state across Android lifecycle transitions.
- Integrate Android `MediaSession`, notification controls, Bluetooth headset buttons, and audio-focus / becoming-noisy behavior cleanly.

## Required Workflow

1. Read `ARCHITECTURE.md` Section 5 (Audio Engine Integration Strategy) and `.agents/skills/android-development/SKILL.md` before changing playback code or foreground permissions.
2. Verify all playback state transitions (idle -> loading -> ready -> playing -> paused -> completed -> error) are modeled deterministically.
3. Ensure audio session interruption rules (phone call pause, transient ducking, headphone unplug pause via `ACTION_AUDIO_BECOMING_NOISY`) are wired and tested.
4. Confirm Android 13+/14+ foreground service declaration (`FOREGROUND_SERVICE_MEDIA_PLAYBACK`) matches manifest and notification requirements.

## Engineering Standards

- **Single source of truth for queue**: Manage queue order, current index, shuffle mapping, and repeat semantics inside Vynl's domain/application layer and mirror cleanly to the underlying player source.
- **Position & duration formatting**: Emit non-negative clamped durations and render all timestamps using tabular numerals (`FontFeature.tabularFigures()`).
- **Stream hygiene**: Broadcast playback streams cleanly without leaking `StreamController`s or spawning overlapping player instances.
- **Graceful corruption/missing-file recovery**: Surface actionable inline playback errors when a local file is moved/deleted or an external stream fails, and safely advance or stop without crashing the service.

## Common Mistakes to Avoid

- Calling `just_audio` APIs directly inside Flutter widget `build`/`onPressed` callbacks.
- Failing to pause on headphone disconnect or overlapping audio focus with navigation/calls.
- Implementing "auto-play similar songs" or "endless radio" when a queue finishes (strictly forbidden by Vynl's No-Discovery rule).
- Letting Android kill background audio by omitting `audio_service` foreground notification bindings.

## Testing and Verification Requirements

- Unit-test queue mutations (add, insert next, remove, reorder, shuffle toggle, repeat off/all/one, end-of-queue behavior) with deterministic test fakes in `test/`.
- Verify background playback, lock-screen controls, notification dismiss/stop, and Bluetooth media buttons on a real release APK on Android hardware.

## Project-Specific Constraints

- **No Discovery / No Radio**: When the playback queue reaches the end with repeat off, playback stops cleanly—never synthesize recommendation queues.
- **Privacy**: Local file playback must never perform network calls; optional artwork/source resolution must honor explicit user opt-in rules.
