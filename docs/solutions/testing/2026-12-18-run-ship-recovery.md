---
tags: [codex, ship, resume, github-actions, timeout, receipts, worktree, simulator-lock]
category: testing
date: 2026-12-18
severity: important
related_files:
  - scripts/codex-ship.py
  - scripts/lib/ci-unit-tests.py
  - .github/workflows/test-unit.yml
  - .codex/skill-compat.md
  - .codex/token-efficiency.md
related_solutions:
  - 2026-12-13-simulator-four-way.md
  - 2026-12-05-pipeline-report-receipts.md
  - 2026-12-05-deadline-launch-status.md
---

# Run 종료 단계의 재개와 CI 진단 보존

## Problem

DUNE의 `$run`은 코드와 핵심 검증을 완료한 뒤에도 원격 실행, UI 대기, 승인, 머지 및 로컬 정리에서 반복적으로 정체되었다. #1183과 #1185는 iOS unit job의 60분 제한에 걸렸고 #1181은 러너 미배정 및 후속 제한으로 완료 결과를 확보하지 못했다. #1186의 실제 목적지 미발견은 별도 PR에서 Xcode/runtime 일치 및 simulator readiness 확인으로 해결했다.

### Root Cause

- job 전체 시간 제한에 테스트·진단·업로드가 포함되어 작업을 강제 종료하면 후속 진단이 남지 않을 수 있다.
- 기존 pipeline의 한 phase record는 전체 종료 의무의 각각의 진행 상황을 나타내지 않으며 worktree가 제거되면 로컬 기록을 다시 읽을 수 없다.
- 머지 사실, 사용자·GitHub 검사 조건, 첨부 확인, 로컬 main 동기화, 소유 자원 정리가 서로 다른 상태로 진행될 수 있다.

## Solution

| 파일 | 변경 |
|---|---|
| `.github/workflows/test-unit.yml`, `scripts/lib/ci-unit-tests.py` | job 시작, setup 경과, 수집 여유를 기록하고 기존 소유 프로세스 deadline으로 표준 unit runner 실행. exit 124 및 부분 진단 보존, 단계별 경과와 마지막 관측 test 표시. |
| `scripts/codex-ship.py` | 브랜치·검증 SHA·계약 순번·PR 관측과 후처리 상태를 Git 공용 디렉터리에 append-only 기록. 현재 채팅 ID의 첨부, 필수 검사, 사용자 검사 및 로컬 phase receipt를 확인. remote branch 완료 시 새 readback을 함께 기록. |
| `.codex/skill-compat.md`, `.codex/token-efficiency.md` | 초기 검증 조건, 새로운 원격 관측, 이전 실행 재사용 및 머지 후 정리를 연결. 기존 main 수정 보존 및 owner-scoped cleanup-check 도입. |

`codex-ship.py report --branch <작업 브랜치>`로 마지막 관측과 남은 정리 의무를 확인한다. `observe`는 실제 최신 GitHub 조회와 현재 local evidence로 다음 단계 결정을 기록한다. 원격 쓰기와 로컬 제거는 기존 승인·SHA 및 소유권 검증 절차를 적용한다. 상세 사용 및 JSON 입력은 [Ship 실행 기록과 재개](../../../.codex/token-efficiency.md#ship-실행-기록과-재개)를 따른다.

## Prevention

- 계획에서 실제 검증할 경로, 기기, 원격 필수·선택 조건을 정한다. 필요 검사 누락, 근거 없는 취소 분류, stale head/evidence는 머지 판정에서 보류한다.
- CI에서 진단용 시간을 확보하고 실제 timeout의 단계와 마지막 관측 test를 남긴다. 선택 CI 취소를 테스트 통과로 표시하지 않는다.
- 머지 응답 이후 실제 GitHub 조회로 merged SHA를 확인한다. `main-sync`와 후처리를 따로 기록하고, 기존 수정이 있는 primary를 그대로 보존한다. 소유 증거·잠금·ignored 파일·캐시 잔여 확인이 부족하면 자원은 복구 기록과 함께 보존한다.
- 자동 hook은 감사 전용으로 유지한다. 원격 브랜치 삭제 직후 readback, 현재 채팅 첨부, 일반 merge의 head SHA를 각각 확인한다.

## Verification and Lessons Learned

초기 Python 계약 148개 통과. 리뷰의 P2 네 건을 수정했고 최종 변경 경로와 simulator 4슬롯 계약 32개를 다시 검증해 통과했다. 임시 Git 저장소는 head 변경·계약 변경·채팅 전환·PR 재사용 및 worktree 삭제 후 조회를 확인했다. CI wrapper fixture는 시간 초과, 이전 로그, 정상 및 실패 종료 코드와 부분 진단을 확인했다. iOS/watch 앱 파일과 UI를 변경하지 않았다.

실제 hosted runner의 예약·컴파일·테스트 시간 분포와 artifact 업로드 성패는 예약된 원격 실행에서 관측해야 한다. 현재 네 슬롯은 기존 명시적 병행 정책을 사용하며 실제 4대 simulator 자원 점유나 처리량 개선 수치를 이 fixture로 증명하지 않는다.
