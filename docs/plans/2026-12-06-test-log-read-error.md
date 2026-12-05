---
topic: test-log-read-error
tags: [xcodebuild, testing, diagnostics]
date: 2026-12-06
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-02-test-failure-summary.md
related_brainstorms: []
---

# 테스트 로그 읽기 실패 진단

## Context

iOS·Watch 단위 및 UI 테스트 실행기는 동일한 로그 요약기를 사용한다. 로그가 없거나 읽기에 실패하면 Python traceback이 출력된다. 로그가 사라진 조건을 재현했고 열린 이슈와 PR의 범위도 확인했다.

## Requirements

- 로그를 읽을 수 없으면 요약 대상, 로그 경로, 운영체제 오류를 stderr에 표시하고 종료 코드 1을 반환한다.
- 기존 정상 요약과 테스트 실행기의 xcodebuild 종료 코드 계약을 유지한다.

## Approach

파일을 읽는 함수의 오류를 CLI에서 처리한다. 공용 요약기에서 한 번 처리하면 각 Bash 실행기에 오류 처리를 중복 추가할 필요가 없다.

## Affected Files

| 파일 | 변경 | 목적 |
| --- | --- | --- |
| `scripts/lib/test-log-summary.py` | 수정 | 로그 입출력 오류를 CLI 진단으로 변환 |
| `scripts/tests/test_test_log_summary.py` | 수정 | 없는 경로와 디렉터리 경로 검증 |

## Implementation Steps

1. 존재하지 않는 파일과 디렉터리 경로에서 stdout이 비고 stderr에 원인과 경로가 표시되는 계약을 추가한다.
2. 요약 호출에서 발생한 `OSError`를 처리하고 나머지 종료 코드 계약을 검증한다.

## Edge Cases

| 조건 | 기대 결과 |
| --- | --- |
| xcodebuild 성공을 전달했으나 파일이 없음 | 요약기 exit 1 |
| xcodebuild 실패를 전달했고 경로가 디렉터리임 | 요약기 exit 1, 실행기는 원래 실패 코드 유지 |

## Testing Strategy

- 호스트 Python에서 공용 요약기와 iOS·Watch 실행기 계약을 확인한다.
- Bash 구문, iOS·Watch 단위 dry-run, iOS UI dry-run 및 범위 판정을 확인한다.

## Risks

실행기가 요약기 실패 코드를 받는 경로를 세 호출부에서 검토한다. 코드 변경은 요약 호출에 국한한다.

## Confidence Assessment

높음. 실패 경로를 시뮬레이터 없이 CLI에서 재현할 수 있다.
