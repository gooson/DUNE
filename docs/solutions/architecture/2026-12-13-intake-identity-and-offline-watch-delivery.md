---
tags: [watchconnectivity, local-first, identity, duplicate-review, swiftui, intake]
category: architecture
date: 2026-12-13
severity: important
related_files:
  - DUNE/Domain/Models/IntakeLedger.swift
  - DUNE/Domain/Models/WatchConnectivityModels.swift
  - DUNE/Data/Persistence/IntakeStore.swift
  - DUNE/Presentation/Life/LifeIntakeSection.swift
  - DUNEWatch/Views/WatchIntakeView.swift
related_solutions:
  - docs/solutions/architecture/watch-settings-sync-pattern.md
---

# Solution: Keep intake totals consistent through background deliveries

## Problem

A single Watch record can arrive again after an interrupted connection or an undo. A different issue arises when the wearer independently records the same drink on their iPhone and Watch. Both can look identical when the quantities and times are close.

Native checks also identified two presentation issues. With a Boolean sheet flag and a separate page value, tapping either Life action initially rendered history. A Watch home container applied its accessibility identifier to the new intake link.

## Solution

| Area | Decision |
|---|---|
| Identity | Persist the record ID, operation ID and undo tombstone. Replaying an accepted operation produces a receipt and leaves the ledger intact. |
| Candidate comparison | An independent matching record is held from the total. Its time, quantity and source remain visible for a decision. |
| Storage and delivery | Commit the Watch operation before showing it as saved. The phone commits the ledger before sending a receipt. The observation store keeps pending changes separate from confirmed state and reconciles by ID. |
| Daily configuration | Compute totals by calendar day. A change to the personal water goal or caffeine limit starts on the day it was saved. |
| Presentation | Present the Life sheet from the selected route itself. Put the Watch home identifier on the original content so the new action retains an independent accessibility identifier. |

The Watch store treats a queued delivery as pending until it receives a successful phone receipt. Failed deliveries remain visible and can be retried. The screen shows whether iPhone totals have arrived. Apple Health import was outside the approved implementation.

## Prevention

- Cover the distinct failure cases of repeated delivery, out-of-order undo, independent entry and a missing snapshot.
- Exercise the first tap of each presentation route. An element's existence alone does not prove that its accessibility identifier or destination survived changes to its parent.
- Inspect the captured Watch viewport and assert that both intake categories are directly tappable with the existing bottom banner visible.
- Preserve the first failure and post-fix evidence. If a test never reaches the app, distinguish the infrastructure block from an app assertion.

## Validation limits

Use a paired iPhone and Watch to verify background delivery, receipt and deferred undo after reconnect. Apple's [transferUserInfo documentation](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferuserinfo%28_%3A%29) identifies Simulator support as unavailable for this transfer. The simulator captures demonstrate native local interactions using synthetic records.

## Release-note candidate

**수분과 카페인 기록**
Life에서 오늘 마신 물과 카페인을 확인해요. Watch 홈에서 **섭취 기록**을 열고 물이나 카페인 양을 누르면 지금 시각에 저장돼요.

iPhone의 목표와 상한은 **Life → 빠른 기록 → 목표·상한**에서 설정해요. Watch에서는 저장 뒤 **되돌리기**를 눌러 마지막 입력을 취소할 수 있어요. 연결이 끊기면 Watch에 먼저 저장하고 iPhone 전송 상태를 알려줘요.

The Watch quick options and confirmation, and the iPad goal screen provide the approved start and result images using synthetic records. See the [native gallery and capture provenance](../../design/phone-design-map/actual/life-intake-2026-12-13/index.html). Leave the in-app announcement pending until the release version and physical paired delivery are verified.

## Native verification follow-up

The standard iOS runner and the lock helper retained the pre-start exclusion when the latest test-plan checks and watchdog diagnostics changed. Reviewing and pinning the exact runner closure restored the lock audit. Its contract tests passed and the historical retry was recorded as an operator-attested pre-start deferral with the original attempt unchanged. The old iPhone clone was then absent from CoreSimulator and its full target suite could not start. The new caffeine timestamp scenario was run separately on an owned iPhone 18 Pro and an owned Duo.

Both scenarios passed. On the unfolded Duo, the host applied the hinge event after app launch and verified active LCD-1 before releasing the capture checkpoint. It checked the same display after the run. Genuine guest PNGs show time selection, the updated 75 mg total and the recorded device source on the Duo inner display. The first retry failed when a task-local helper expected checkpoint 1. The helper was corrected to use the emitted sequence, and the earlier failure remains in the receipt.

Physical background delivery still requires an iPhone and its paired Watch. A physical iPad can validate the Life screens and iPad source labeling.
