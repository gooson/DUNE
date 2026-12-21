---
topic: supertonic-running-voice
date: 2026-12-21
status: implemented
confidence: high
related_solutions:
  - docs/solutions/architecture/2026-10-25-watch-running-feedback.md
  - docs/solutions/architecture/2026-12-19-testflight-siri-diagnostics.md
---

# Supertonic Korean running voice

## Context and requirements

DUNE already schedules Watch running cues and can route split cues to an iPhone playing headphone audio. Use locally generated Supertonic 3 Korean recordings for that path, with four built-in voices (M1, M5, F1, F5) and F5 as the default for new and existing settings. Make the voice selectable and previewable in the phone Workout Settings and Watch running feedback settings. The approved chooser shows Arin (F5, default), Seoha (F1), Ian (M1), and Taeo (M5), with independent selection and playback controls. Synchronize the preference across paired phone and Watch with backward-compatible stored IDs. Keep interval, duration, pace alerts, volume, interruption, and non-Korean language behavior consistent. Display an AI-generated voice disclosure. The app uses pre-generated clips and needs no model or network during a workout.

## Approach

| Approach | Decision |
| --- | --- |
| Recorded Korean unit clips | Chosen. Generate four compact AAC packs from the official preset voices. Compose supported split distances, hour/minute/second units, status, and pace prompts from typed values. |
| Full model on Watch and iPhone | The published ONNX weights are approximately 398 MB and require inference at runtime. |
| Notification announcements | System announcements introduce an alert and system-dependent spoken wording. |

Store each voice as a binary sequence of individually encoded M4A files and a small JSON offset/length index. Reuse the existing audio session and completion contract. Keep optional recording metadata in the WatchConnectivity message for older app versions. Unsupported, unavailable, or invalid recordings use the existing localized speech path; validate all structured inputs and pack ranges before playback. Scheduling all clip players on the audio device clock avoids application-level gaps.

## Affected files

| File | Changes |
| --- | --- |
| Shared/RunningVoiceRecording.swift | Voice choice, typed recording prompt, clip composition, bounded resource lookup |
| Shared/AVRunningVoiceSpeaker.swift | Recorded cue playback and stop/completion integration |
| Shared/Resources/RunningVoices/ | Four AAC packs and indices with model/license provenance |
| scripts/generate-running-voice-packs.py | Reproducible offline audio generation |
| DUNE/project.yml | Shared code and folder resources in iPhone and Watch targets |
| DUNEWatch/Managers/RunningFeedbackSettings.swift, RunningVoiceFeedback.swift, WatchRunningVoiceSpeaker.swift, WorkoutManager.swift | Persist F5 default, construct typed recording, preview, routing |
| DUNE/Domain/Models/WatchConnectivityModels.swift, DUNE/Data/WatchConnectivity/WatchSessionManager.swift | Optional recording transport and same voice on phone |
| Phone Settings, Siri Diagnostics, DUNEWatch/Views/Cardio/RunningFeedbackSettingsView.swift, localized catalogs | Named chooser, local preview, disclosure and persistent selection |
| DUNEWatchTests, DUNETests, DUNEWatchUITests | Unit, resource and focused UI verification |
| docs/design/layout-map/watch-running-feedback.md, Watch actual design map | Updated setting layout and actual capture |

## Steps and verification

1. Generate all supported clips for each of the four voices with Supertonic 3, validate coverage and AAC index ranges, record measured sizes and license.
2. Implement the typed recording and playback path with route, cancellation, failure and legacy compatibility cases; run targeted Watch feedback/recording and iPhone connectivity tests.
3. Add native Watch voice selection/preview and translated disclosure; verify new/default, four choices, persistence, preview behavior and actual C17/C18 screens using the worktree-owned Watch simulator.
4. Build iPhone and Watch, check string catalog format and manual extraction, review diff, resolve significant findings and update the solution. The physical iPad playback and earlier settings tests passed. Following the chooser redesign, the user explicitly waived further device/UI verification and fresh captures.

## Risks and edge cases

* Non-finite/invalid durations or unsupported distances must never produce an invalid file request; a rounded hour and seconds-only prompt are valid. The supported range is 1–86,400 seconds for split duration and 1–3,600 seconds for rounded pace.
* Preserve Watch fallback when no compatible iPhone is reachable, headphone requirements on phone, queued progress policy, pause/end interruption, and exact-once completion. Older Watch messages do not require recorded metadata.
* Avoid shipping the 398 MB model. The size target is roughly 2–3 MB per voice; measure the actual compressed packs. The license requires appropriate AI-generated-content disclosure and use restrictions.
* Verify iPhone/Watch resource embedding, actual Watch simulator UI and workload-specific tests. Physical locked-device and audio-route listening require real paired hardware and are recorded separately if unavailable.

## Release

User-visible running-voice improvement qualifies for an update note; the physical iPad playback evidence and approved voice-selection layout support the announcement. New actual captures and physical paired/locked-device checks remain pending.
