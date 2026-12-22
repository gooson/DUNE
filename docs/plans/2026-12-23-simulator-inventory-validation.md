---
tags: [simulator, ownership, cleanup, python, testing]
date: 2026-12-23
category: plan
status: implemented
topic: simulator-inventory-validation
confidence: high
related_solutions: ["docs/solutions/testing/2026-12-06-readiness-json.md", "docs/solutions/testing/2026-12-13-simulator-four-way.md"]
related_brainstorms: []
---

# Implementation Plan: 시뮬레이터 소유권 조회 검증

## Context

정리기가 성공한 simctl 응답의 runtime 항목이 빈 객체인 경우를 기기 없음으로 해석한다. 임시 등록부와 복구 표식에 대해 실제 기기 삭제 명령 없이 두 기록이 제거되고 exit 0이 반환되는 현상을 재현했다. 삭제와 clone 등록에 사용하는 조회 결과의 구조 및 UDID를 확인해야 한다.

## Requirements

- 유효한 빈 목록과 비정상 목록을 구분한다.
- 잘못된 live 조회나 clone 이전 기준 목록은 오류로 처리한다.
- 등록부 및 복구 표식을 보존하고, 정상 기기 삭제와 등록 흐름은 유지한다.

## Approach

기존 registry helper의 목록 변환을 단일 함수로 검증한다. 구조 및 UDID와 중복을 확인하고 기존 ValueError 처리 경로를 재사용한다. 호출부별로 검증을 복제하거나 잘못된 항목을 건너뛰면 기기 부재를 오인할 수 있어 선택하지 않았다.

## Affected Files

| File | Change Type | Description |
|---|---|---|
| scripts/lib/worktree-simulator-registry.py | fix | live 및 baseline JSON 검증 |
| scripts/lib/simulator-worktree.sh | fix | 이름 조회와 복제 전 기준 목록 검증 |
| scripts/codex-pipeline.py | fix | 변경된 runner source closure를 검토된 parallel lock profile로 등록 |
| scripts/tests/test-simulator-worktree.py | test | 잘못된 목록과 정상 빈 목록, 복제 사전 조건 회귀 |

## Implementation Steps

1. 임시 registry와 orphan marker로 cleanup 실패 및 보존을 검증하는 테스트를 추가한다.
2. 공통 목록 변환 함수에서 구조, UDID 및 중복을 확인한다. live와 baseline 조회에 적용한다.
3. 이름 조회와 복제 전 저장된 기준 목록에 같은 검증을 적용한다. 기존/신규 parallel lock source profile을 유지한다.
4. 기존 clone/cleanup, lock 감사 계약과 호스트에서 확보한 정상 목록을 검사한다.

## Edge Cases

| Case | Handling |
|---|---|
| runtime 값이 null, 객체, 문자열 | 명시적인 ValueError |
| 기기 항목이 객체가 아니거나 UDID 불량, 중복 | 목록 전체 거절 |
| 유효한 빈 배열 | 실제 부재로 처리 |
| 삭제 후 목록 오류 | 등록 보존 및 nonzero |
| clone 전 목록 오류 | source shutdown과 clone 전에 중단하고 등록 및 rollback 판단도 거절 |
| 중복 JSON 키와 대소문자만 다른 UDID | 중복 키 및 중복 기기 거절, 소유권 비교는 대소문자 무시 |
| 이름 조회 실패 또는 여러 일치 기기 | 복제 및 초기화 중단 |

## Testing Strategy

- Python 3.9 호환 simulator-worktree 계약 테스트와 cleanup 관련 계약.
- 실제 읽기 전용 호스트 JSON 재생, 구문, diff, parity 검사.
- 변경이 호스트 도구에 한정되어 앱 빌드, UI, 디자인맵, 전문 앱 품질 검사는 제외한다.
- PR HEAD의 GitHub CI와 일반 머지 조건을 확인한다.

## Risks

잘못된 조회 거절로 정리가 일시 보류될 수 있다. 정상 목록 및 실제 호스트 샘플을 검증하며 소유 근거 손실보다 보수적인 실패가 적합하다.

## Confidence Assessment

High. 재현은 실제 삭제 없이 임시 파일과 simctl 응답 대역에서 결정적으로 확인됐다.
