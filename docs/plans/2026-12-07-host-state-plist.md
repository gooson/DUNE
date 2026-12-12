---
tags: [ui-test, host-state, plist, testing]
date: 2026-12-07
category: plan
status: implemented
topic: UI 테스트 호스트 잠금 진단 보존
confidence: high
related_solutions: [../solutions/testing/2026-10-25-session-audit-and-ui-host-context.md]
related_brainstorms: []
---

# UI 테스트 호스트 잠금 진단 보존

## Context

iOS와 Watch 실행기는 preflight에서 `.host.json`에 호스트 진단을 기록한다. 성공 종료한 `ioreg`가 끝이 잘린 XML을 반환하면 `plistlib.loads`가 `ExpatError`를 발생시키고 진단 파일 전체가 누락된다.

## Requirements

- 잘린 XML의 잠금 상태는 `unknown`으로 기록하고 나머지 호스트 진단도 저장한다.
- 정상 XML과 기존의 누락 또는 모호한 콘솔 상태를 처리하는 규칙을 유지한다.

## Approach

`parse_host_lock`의 기존 파서 오류 처리에 XML 파서 예외를 포함한다. 파서 경계에서 잠금 진단만 대체하면 나머지 수집 및 저장 경로를 그대로 사용한다. CLI 전체에서 예외를 처리하는 접근은 진단 파일을 계속 잃으므로 채택하지 않는다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/lib/ui-host-state.py` | XML 파서 예외 처리 |
| `scripts/tests/test_ui_host_state.py` | 두 runner 옵션의 진단 파일 회귀 검사 |

## Implementation Steps

1. 프로브를 대체한 CLI 경로에서 성공 종료와 잘린 XML을 주입한다. 기존 구현에서 진단 파일 작성이 실패하는지 확인한다.
2. 파서 예외를 기존 `unknown` 경로에 연결한다. 두 runner 옵션에서 잠금 값 외 진단과 스키마가 유지되는지 확인한다.

## Edge Cases

| 조건 | 기대 결과 |
|---|---|
| 닫는 태그가 없는 XML | 진단 파일을 쓰고 잠금 값은 `unknown` |
| 정상 XML, 현재 콘솔 사용자와 일치 | 기존 `yes` 또는 `no` |
| 유효한 XML에 콘솔 정보 누락 또는 충돌 | 기존 `unknown` |

## Testing Strategy

- `python3 -B -m unittest scripts.tests.test_ui_host_state`로 호스트 프로브와 진단 파일을 검사한다.
- `bash -n`으로 두 실행기를 각각 확인하고 `scripts/plan-ui-tests.py --base origin/main`과 diff로 앱 화면 영향 범위를 확인한다.
- 앱이나 시뮬레이터 없이 위 입력 경계와 실제 CLI 진단 파일 저장 경로를 검증할 수 있다.

## Risks

`unknown`은 UI 실행 성공 여부를 나타내지 않는다. 기존 진단 스키마를 유지하고 콘솔 상태를 추정하지 않는다.

## Confidence Assessment

높음. 재현한 예외를 표준 라이브러리가 전달하는 경계와 두 실행기의 호출 지점을 확인했다.
