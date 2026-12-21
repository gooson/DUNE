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

The model is distributed under BigScience Open RAIL-M. The resource README records the source revision, presets, SDK and encoding options. The Watch settings visibly identify the Korean voice as AI-generated. Full license text is included with the bundled resources.

| File | Reason |
| --- | --- |
| `RunningVoiceRecording.swift` | Typed prompt values select an exact, bounded clip sequence for each supported cue. |
| `AVRunningVoiceSpeaker.swift` | A single cached pack and preprepared audio players schedule on the audio device clock. Use the existing voice-prompt audio session, stop and restore it once, and handle interruption, decode and headphone-route changes. |
| Watch running feedback and phone session manager | Preserve progress, interval, volume and cancellation semantics. The optional recording payload carries the Watch-selected voice to an active iPhone while older messages continue decoding. |
| `RunningFeedbackSettingsView.swift` | Native Korean voice selection, local preview, AI disclosure and persistent setting. Keep the original distance and volume controls above the new controls on compact Watches. |

The generator is `scripts/generate-running-voice-packs.py`. Its output is packaged in `Shared/Resources/RunningVoices/`. The original localized TTS path handles non-Korean speech and unsupported or unavailable recordings.

## Verification and prevention

- All four packs contain the full 152-clip vocabulary. Every clip was encoded with `afconvert`; all 608 byte ranges are contiguous with valid M4A headers. The longest supported composed split prompt measured 8.73 seconds, below the existing phone timeout. The two app bundles both copied the folder resource during the unit build.
- On iOS 27.3 and watchOS 27.3, the two iPhone pack/transport tests and 43 Watch recording, running-feedback and tracker tests passed.
- On the compact 40 mm Watch, expanding a settings form can push a previous control out of the initial accessibility viewport. Retain the distance and volume order, scroll to affected controls before asserting them and tap the switch thumb instead of the row center. The corrected existing distance/volume/pace settings persistence test passed. The new voice test confirmed the F5 default and feedback toggle, then reached a persisted zero-volume state. Its positive-volume precondition and disclosure assertion were corrected. The final new-voice-only execution was blocked before launch by the repository simulator lock (240 seconds).
- Read-only security, performance, architecture and data-integrity reviews found no significant unresolved findings. Review-driven cache and interruption fixes were covered by the final unit run.
- Keep model licensing and the AI-generated audio disclosure tied to the actual generated preset resources. Do not infer physical lock-state audio, speaker output or paired-device routing from simulator resource decoding.

## User-visible release note

Announcement candidate: choose from four Korean running voices, including F5 by default. During a Watch run, open the running control screen, open Voice settings, choose Korean Voice, and use Preview Voice. The preview works with feedback disabled and positive feedback volume. [C17/C18 actual captures and C22 pending verification](../../design/phone-design-map/actual/watch/index.html) record the compact Watch layout and observed zero-volume state. The new voice selection and positive-volume preview UI flow still requires a successful real simulator run before merging.
