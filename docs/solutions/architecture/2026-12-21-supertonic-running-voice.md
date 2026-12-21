---
tags: [watchos, ios, running, supertonic, speech, offline-audio, watchconnectivity]
category: architecture
date: 2026-12-21
severity: important
related_files:
  - Shared/RunningVoiceRecording.swift
  - Shared/AVRunningVoiceSpeaker.swift
  - Shared/Resources/RunningVoices/README.md
  - DUNEWatch/Managers/RunningVoiceFeedback.swift
  - DUNEWatch/Views/Cardio/RunningFeedbackSettingsView.swift
  - DUNE/Domain/Models/WatchConnectivityModels.swift
related_solutions:
  - 2026-10-25-watch-running-feedback.md
  - 2026-12-19-testflight-siri-diagnostics.md
---

# Solution: Pre-generated Korean running voice

## Problem

The Watch running feedback used installed operating-system speech voices. The user wanted natural Korean audio that can speak the existing workout cues without a notification, its introductory wording, or an additional system voice download. Siri notification announcements and Shortcut experiments depend on system behavior and do not give the app control of that wording.

## Solution

Generate Korean clips for the supplied Supertonic 3 preset voice styles M1, M5, F1 and F5. F5 is the default, including migration of an absent or invalid preference. The generator produces the approved vocabulary of 152 clips per voice, compressed to AAC 48 kbps. Each pack holds concatenated M4A payloads and a validated byte-range index. The four packs, their indexes and license occupy approximately 6.2 MB per app bundle. The 398 MB inference model stays on the development machine. Both app targets embed the same voice resources.

The model is distributed under BigScience Open RAIL-M. The resource README records the source revision, presets, SDK and encoding options. The phone and Watch settings visibly identify the Korean voice as AI-generated. Full license text is included with the bundled resources.

| File | Reason |
| --- | --- |
| `RunningVoiceRecording.swift` | Typed prompt values select an exact, bounded clip sequence for each supported cue. |
| `AVRunningVoiceSpeaker.swift` | A single cached pack and preprepared audio players schedule on the audio device clock. Use the existing voice-prompt audio session, stop and restore it once, and handle interruption, decode and headphone-route changes. |
| Watch running feedback and phone session manager | Preserve progress, interval, volume and cancellation semantics. The optional recording payload carries the Watch-selected voice to an active iPhone while older messages continue decoding. |
| Phone and Watch guidance voice settings | Named voice rows with independent selection and preview, AI disclosure and a persistent preference. The phone Workout Settings screen links to a dedicated detail, and the Watch opens a compact chooser. |
| Phone and Watch connectivity managers | Versioned, timestamped choice synchronization preserves newer preferences and interoperates with legacy raw voice IDs. |

The generator is `scripts/generate-running-voice-packs.py`. Its output is packaged in `Shared/Resources/RunningVoices/`. The original localized TTS path handles non-Korean speech and unsupported or unavailable recordings.

## Verification and prevention

- All four packs contain the full 152-clip vocabulary. Every clip was encoded with `afconvert`; all 608 byte ranges are contiguous with valid M4A headers. The longest supported composed split prompt measured 8.73 seconds, below the existing phone timeout. The two app bundles both copied the folder resource during the unit build.
- On iOS 27.3 and watchOS 27.3, the two iPhone pack/transport tests and 43 Watch recording, running-feedback and tracker tests passed.
- The physical iPad Pro M4 played all four bundled voices through the Speaker route in the diagnostics flow. The earlier Workout Settings interface also selected and previewed each voice, persisted a nondefault selection across relaunch, and restored the original setting.
- The compact 40 mm Watch passed the existing running-feedback settings persistence test before the chooser redesign. The final new-voice-only simulator execution was blocked before launch by the repository simulator lock.
- The approved voice chooser redesign introduces Arin (F5, default), Seoha (F1), Ian (M1), and Taeo (M5). It has independent selection and playback controls. Integration review corrected preference migration, context delivery and stale preview completion handling. The user waived additional device and UI verification after the redesign. The latest layout, paired physical-device preference sync and locked-device audio remain unverified.
- Keep model licensing and the AI-generated audio disclosure tied to the actual generated preset resources.

## User-visible release note

Announcement candidate: choose and preview four Korean guidance voices in Settings → Workout → Guidance Voice, or in the Watch running feedback settings. Arin is the default. See the [approved layout](../../design/layout-map/running-voice-selection.md) and the [actual Watch capture history](../../design/phone-design-map/actual/watch/index.html). Capture of the redesigned interface remains pending under the user's verification waiver.
