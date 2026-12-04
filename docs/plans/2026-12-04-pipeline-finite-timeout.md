---
topic: pipeline-finite-timeout
tags: [codex, verification, deadline, python]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions: [docs/solutions/architecture/2026-10-05-codex-context-snapshot.md]
related_brainstorms: []
---

# 검증 실행 제한 시간 검사

## Context

`codex-pipeline.py run`은 `--timeout`을 실수로 변환하고 0 이하를 거부한다. `nan`, `inf`, `1e999`는 이 검사를 통과하며, 하위 명령이 끝날 때까지 기다린 후 성공 기록을 남길 수 있다. 0.05초 제한은 같은 0.35초 명령을 중단한다. 앞선 실행기 개선의 종료 코드 매핑과 프로세스 정리는 이 인자 경로에 영향을 주지 않는다.

## Requirements

- 명시한 제한 시간이 유한한 양수일 때만 명령을 시작한다.
- 잘못된 제한 시간은 오류로 종료하고 명령 실행, 검증 기록 및 로그 생성을 방지한다.
- 제한 시간 생략과 양의 소수 초는 기존 계약을 유지한다.

## Approach

시뮬레이터 잠금 도구와 같이 `math.isfinite`로 변환된 실수를 확인한다. 기존 양수 검사의 위치와 진단 방식은 유지한다. 정수만 허용하는 방식은 테스트나 짧은 명령에서 사용하는 소수 초를 잃으므로 선택하지 않는다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/codex-pipeline.py` | `run`의 명시적 제한 시간 값 검사 |
| `scripts/tests/test_codex_pipeline.py` | 비유한 값의 실행과 검증 기록 거부 계약 |
| `docs/solutions/testing/2026-12-04-pipeline-finite-timeout.md` | 재현, 원인, 예방 기록 |

## Implementation Steps

1. 격리한 Git fixture에서 `nan`, `inf`, `1e999`에 대한 CLI 회귀 테스트를 추가한다.
2. `run_check` 호출 전에 유한성과 양수 조건을 검사한다.
3. Python 3.9.6의 pipeline 계약, parity 검증 및 Git diff 검사를 수행한다.

## Edge Cases and Risks

0, 음수, 음의 무한대는 계속 거부한다. 양의 소수 제한은 기존 timeout 및 자식 정리 계약으로 확인한다. 옵션 생략 시 다른 정상 명령과 검증 기록 계약을 사용한다. 변경은 Codex CLI에 한정되며 앱, CI 실행 정의, 시뮬레이터를 호출하는 경로는 기존과 같다.

## Testing Strategy

- `python3 -B -m unittest scripts.tests.test_codex_pipeline`
- `python3 -B scripts/check-codex-claude-parity.py`
- `python3 -B scripts/plan-ui-tests.py --base main`
