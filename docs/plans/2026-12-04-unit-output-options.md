---
topic: unit-runner-output-options
tags: [testing, bash, argument-validation]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions:
  - 2026-12-04-build-option-values.md
  - 2026-12-04-ui-option-values.md
related_brainstorms: []
---

# 단위 테스트 실행기 출력 경로 검사

## Context

`test-unit.sh`에서 `--log-file -q`와 `--result-bundle-path -q`는 `--dry-run`에서 종료 코드 0을 반환한다. 현재 검사는 접두사 `--`만 확인한다. 스트리밍 로그는 파일 이름을 `tee` 인자로 넘기고, 테스트 결과 경로는 `xcodebuild -resultBundlePath`에 넘긴다. 두 옵션 모두 정상 경로가 필요하다.

## Requirements

- 누락, 빈 값, 대시로 시작하는 값을 옵션별 오류와 종료 코드 2로 거부한다. 잘못된 인수는 시뮬레이터 잠금과 빌드 전에 거부한다.
- 절대 경로와 일반 상대 경로, `./-results.xcresult`처럼 명시한 대시 파일 이름과 공백은 보존한다.
- iOS와 Watch의 기본 호출, selector, 테스트 및 UI 정책을 유지한다.

## Approach

두 출력 옵션의 기존 Bash 조건을 빌드 및 UI 실행기의 `-*` 검사와 맞춘다. 하위 도구마다 `--`를 삽입하는 대안은 옵션 오타를 이미 경로로 소비한 뒤라 오류를 일관되게 진단할 수 없다.

## Affected Files

| File | Change |
| --- | --- |
| `scripts/test-unit.sh` | 출력 옵션의 잘못된 값 조기 거부 |
| `scripts/tests/test_unit_test_runner.py` | Bash 진입점과 정상 전달의 회귀 검증 |

## Implementation Steps

1. iOS와 Watch에서 잘못된 값이 실제 명령을 생성하거나 잠금 경계에 도달하는지 fixture로 재현한다.
2. 두 조건을 수정하고 오류 코드, 옵션별 진단, 외부 호출 방지를 검증한다.
3. 정상 인수 전달, 전체 실행기 계약, Bash 구문과 Codex parity를 확인한다. 브랜치 diff를 리뷰하고 기본 PR의 iOS·Watch CI를 확인한다.

## Edge Cases and Risks

| Case | Handling |
| --- | --- |
| 옵션이 마지막이거나 값이 빈 문자열 | `set -u`보다 먼저 안전하게 거부 |
| `-`, `-q`, `--watch-only` | 출력 경로로 소비하기 전에 거부 |
| 대시 이름과 공백이 있는 경로 | `./`로 시작하는 명시적 상대 경로와 실제 모의 로그로 확인 |
| CI 기본 인수나 AI 결과 경로 영향 | 소비자 인수와 기존 계약을 대조 |

## Testing Strategy

- `python3 -B -m unittest -v scripts.tests.test_unit_test_runner`
- `bash -n scripts/test-unit.sh`, 빌드/시뮬레이터 실행 없는 iOS·Watch dry-run, parity 및 diff 검사.
- 앱/UI 경로는 영향 범위를 판정한 뒤 변경된 CLI 동작을 직접 실행하는 fixture로 검증한다.
