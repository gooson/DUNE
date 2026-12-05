---
tags: [ci, watchos, simulator, diagnostics]
date: 2026-12-05
category: plan
status: implemented
topic: Watch 시뮬레이터 준비 확인 실패 진단
confidence: high
related_solutions:
  - ../solutions/testing/2026-12-05-destination-fields.md
  - ../solutions/testing/2026-11-15-ci-model-evaluations-and-watch-readiness.md
related_brainstorms: []
---

# Watch 시뮬레이터 준비 확인 실패 진단

## Context

표준 Watch 단위 테스트 실행기는 테스트 바이너리 컴파일 뒤 CoreSimulator와 Xcode가 부팅된 대상에 동의하는지 확인한다. 이 준비 단계에서 하위 명령이 실패하면 stderr를 캡처하고도 종료 코드만 출력한다. 2026-12-05 HAL에서 CoreSimulator 연결이 거부된 실제 실패로 이 문제를 재현했다.

## Requirements

- 실패한 명령과 종료 또는 타임아웃 정보 옆에 해당 명령의 stderr 마지막 부분을 표시한다.
- 실행 파일을 시작할 수 없는 경우도 동일한 CLI 실패 형식과 종료 코드 2를 사용한다.
- 성공한 명령의 출력과 준비 판정, 30초 명령 제한 및 표준 Watch 실행기의 호출 순서를 유지한다.

## Approach

| 접근 | 판단 |
|---|---|
| CLI의 기존 오류 처리에 캡처한 진단을 추가 | 실패 경로에서만 바뀌며 readiness JSON과 하위 명령의 순서를 유지한다. |
| 하위 명령의 stderr를 스트리밍 | 정상 실행에서도 경고가 섞이고 기존 로그 계약에 영향을 주어 보류한다. |

## Affected Files

| 파일 | 변경 | 목적 |
|---|---|---|
| `scripts/lib/verify-simulator-ready.py` | 수정 | 실패한 subprocess의 stderr와 시작 오류를 표준 형식으로 표시 |
| `scripts/tests/test_simulator_readiness.py` | 수정 | 실패, 타임아웃, 실행 파일 누락 및 성공의 CLI 계약 확인 |

## Implementation Steps

1. 테스트에 3곳의 명령 실패, stderr 없음, 긴 stderr, 타임아웃, 실행 실패, 정상 CLI 출력을 기록한다.
2. 기존 CLI 오류 경계에서 stderr를 최대 2,000자만 남기고 행마다 진단 접두사를 붙인다. 타임아웃의 바이트 출력은 UTF-8 대체 디코딩으로 읽고 터미널 제어 문자를 이스케이프한다.
3. Python 테스트와 기존 Watch runner의 dry-run, UI 범위 판정, parity 및 diff 검사를 실행한다.

## Edge Cases and Risks

| 경우 | 처리 |
|---|---|
| stderr 없음 | 기존 명령 또는 종료 진단만 표시 |
| 타임아웃에서 잘린 UTF-8 | 대체 문자로 디코딩하고 원인과 종료 코드를 유지 |
| 매우 긴 진단이나 여러 행 | 마지막 2,000자와 생략 표시를 남기고 각 행을 하위 명령 출력으로 표시 |
| stderr가 있으나 성공 | 기존과 동일하게 준비 JSON만 반환 |

## Testing Strategy

Python 3.9 호스트에서 `test_simulator_readiness`, `test_unit_test_runner`, `test_watch_simulator_preflight`를 검증한다. 실제 실패를 한 차례 다시 확인하고 Watch-only dry-run으로 정상 호출 형태를 확인한다. 변경은 준비 실패 로그에 한정되어 로컬 앱 빌드·UI 캡처가 필요하지 않다. 변경 경로가 트리거하는 iOS와 Watch CI는 PR HEAD에서 확인한다.

판정과 소비자가 이미 모의 입력으로 검증되며 HAL 샌드박스의 실제 연결 실패도 재현되어 변경 범위의 신뢰도는 높다.
