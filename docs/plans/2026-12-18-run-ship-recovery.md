---
topic: run-ship-recovery
date: 2026-12-18
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-13-simulator-four-way.md
  - docs/solutions/testing/2026-12-05-deadline-launch-status.md
  - docs/solutions/testing/2026-12-05-pipeline-report-receipts.md
related_brainstorms: []
---

# Run 종료 단계 복구

## Context

최근 DUNE 세션 전수 조사에서 각각 CI 작업 시간 초과, 시뮬레이터 실행 전 대기, 원격 승인, 사용자 검증 조건의 변화, 머지 후 로컬 정리가 반복되는 중단 원인으로 확인되었다. 원격 main `8abf952b`에서 PR #1186의 iOS Xcode/runtime 및 readiness 수정과 기존 네 슬롯 잠금은 이미 반영되었다. 이번 작업은 독립적인 후속 결함을 해결한다.

## Requirements

- iOS/Watch CI job 안에서 setup 경과를 제하고 테스트 deadline 및 결과 수집 시간을 확보한다. 정상 runner 종료 코드, 시간 초과, 마지막 실행 단계 및 마지막 관측 테스트를 진단으로 보존한다.
- 종료 단계의 계약과 관측을 현재 worktree가 없어져도 다시 조회할 수 있게 기록한다. 현재 head의 검증 증거, 사용자 요구 검사, GitHub 필수 검사, 선택 검사, 머지 및 후처리를 명확하게 처리한다. 기존 pipeline 검증 영수증은 유지한다.
- 실제 GitHub 쓰기·승인·채팅 첨부는 기존 도구로 수행한다. 새 도구는 원격 상태를 읽고 판단하는 작업의 기록과 후속 단계 선택을 돕고 직접 쓰기를 실행하지 않는다.
- 전용 worktree UI 대기와 종료 cleanup의 기존 소유권, lock, deadline, 재실행 제한을 적용한다. UI·실물 요구는 Plan에서 확정한다. dirty primary의 변경은 보존하고 원격 머지·정리의 독립 관측과 지연된 작업의 재개 경로를 마련한다.

## Approach

| 선택 | 근거 |
|---|---|
| 현행 CI job 상한 안에서 deadline을 적용 | 작업 취소 전에 진단/업로드 시간 확보. 전부 재실행 또는 job 상한만 확대하면 원인 기록이 유실된다. |
| 검사 영수증과 별개로 append-only Ship 관측 | 현재 phase JSON이 같은 이름으로 덮일 수 있고 worktree 삭제 후 사라진다. Git 공용 상태에 한 브랜치의 이력을 남겨 재조회 가능하게 한다. |
| 원격 쓰기를 기존 승인된 도구에 유지 | 런타임 승인과 보호 규칙, SHA 고정 푸시/일반 머지 절차를 그대로 적용한다. |
| cleanup 기존 도구와 명시적 소유자 절차 재사용 | 다른 worktree·dirty main의 안전을 유지하면서 머지 사실과 로컬 미완료를 분리한다. |

## Affected Files

| 파일 | 변경 유형 | 설명 |
|---|---|---|
| `.github/workflows/test-unit.yml`, `scripts/lib/ci-unit-tests.py` | 변경·추가 | job 경과별 deadline, 지속 로그와 경과/결과 JSON |
| `scripts/codex-ship.py` | 추가 | head별 계약, PR/check 관측과 다음 단계, 별도 후처리 영수증 |
| `scripts/tests/test_ci_unit_tests.py`, `scripts/tests/test_codex_ship.py` | 추가 | 실행기와 기록, 실패 및 재개 계약 fixture |
| `.codex/skill-compat.md`, `.codex/token-efficiency.md` | 변경 | run/ship/review-ship 공통 진입점과 pending 대기, 정책 및 정리 연계 |
| 이 계획과 해결 기록 | 추가 | 근거 및 검증 결과 |

## Implementation Steps

1. CI 전용 helper에서 job 안의 남은 실행 시간을 산출하고 기존 `command-deadline.py`로 소유 프로세스 그룹을 제한한다. 로그/진단을 파일에 남기고 원래 종료 코드를 전달한다. 단위 fixture로 완료·실패·timeout 전후 출력과 예산 소진 확인.
2. Ship 이력 도구를 추가한다. 현재 worktree/head에서 검증 계획을 기록하고, 신뢰 가능한 원격 관측을 받아 푸시·PR·CI·머지 여부의 다음 단계 상태를 계산한다. 필수/사용자 검사 누락·실패 및 stale SHA를 차단하고 선택 검사는 계획이 승인한 경우에만 로컬 검증으로 계속 진행 가능하다. 이전 관측은 재실행에 필요한 이력으로 보존하고 실제 판단에는 새로운 관측과 유효한 local phase를 사용한다.
3. 종료 상태는 확인된 머지와 채팅 첨부, main 동기화, 프로젝트 후처리, 로컬/원격 정리 상태를 별도 기록한다. dirty main 동기화만 지연하며 안전 조건 및 증거를 갖춘 현재 작업의 소유자 cleanup을 검토한다. 다른 작업 소유권이나 잠금이 불명확하면 정확한 재개 조건과 함께 보존한다.
4. Codex adapter와 token-efficiency 문서에 실제 run 시작/재개/finish 명령을 연결하고 변경 범위 기반 UI/실물 검증 계약 및 네 슬롯을 재사용한다. `.claude/**` 원본은 그대로 유지한다.
5. 변경된 계약의 Python fixture를 실행하고 구문, workflow, parity, diff를 확인한다. UI나 앱 Swift 파일을 변경하지 않으므로 앱의 full build, unit/UI 회귀는 제외한다. CI job 실행 시간은 실제 hosted runner를 할당받는 표본에서 측정하며, fixture 성공으로 원격 시간 절감이나 전체 테스트 통과를 주장하지 않는다.

## Edge Cases and Risks

- 이미 시작된 다른 PR의 최신 변경과 stale head: 새 계약과 관측은 SHA별로 분리한다. 실제 remote 상태 readback 이후에만 새 조치.
- 필수 검사 조회 실패, 같은 이름의 다중 검사, 선택 결과의 원인 불명, closed·draft PR과 충돌: 보류 이유를 표시한다. 실제 제품 실패나 사용자 의무를 생략하지 않는다.
- 종료 시간 임박, 로그 디스크 오류, SIGTERM, 테스트 시작 전 실패: exit를 합성 성공으로 바꾸지 않고 진단의 불완전성은 명시한다.
- 작업트리 삭제 또는 이름 변경, 동시 기록, 유효성 없는 JSON, symlink: 공용 저장소의 SHA/branch별 잠금·append 이력에서 재개하며 손상된 파일은 무시하거나 덮어쓰지 않는다.
- 더티 primary와 활성 다른 작업: primary 편집·공용 캐시·타 작업 기기 보존. 원격 머지에 포함된 own checkout의 안전한 제거 근거가 부족하면 보류한다.
- 원격 실행 경로: 기존 명시 승인, SHA 고정 명령, GitHub 보호·자동 검토와 PR 첨부를 유지한다.

## Testing Strategy

- Python 3.9 호환 계약: `python3 -B -m unittest scripts.tests.test_ci_unit_tests scripts.tests.test_codex_ship` 및 영향받는 기존 runner/pipeline/cleanup 계약.
- synthetic deadline과 실패 log로 fail/timeout/partial/정상 test 증거 확인.
- 임시 Git linked worktree를 사용한 head 변경, 원격 관측, 중복/동시 기록, merged와 cleanup deferred 구분, worktree 제거 후 primary에서 기존 이력 조회.
- workflow syntax·parity·`git diff --check`; PR의 현재 head에 대한 원격 검사 범위 확인.
- GitHub 문서: https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax 와 https://cli.github.com/manual/gh_pr_checks (job/step deadline 및 required checks).

## Confidence Assessment

구현과 계약 검증은 높은 신뢰도로 수행할 수 있다. 실제 hosted runner 배정, 테스트 소요 시간 분포, 병행 simulator 네 대의 성능은 별도 실측이 필요하다.
