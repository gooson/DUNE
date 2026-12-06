---
tags: [ui-testing, ioreg, plistlib, host-state, expat-error]
category: testing
date: 2026-12-07
status: implemented
severity: minor
related_files: [scripts/lib/ui-host-state.py, scripts/tests/test_ui_host_state.py, scripts/test-ui.sh, scripts/test-watch-ui.sh]
related_solutions: [2026-10-25-session-audit-and-ui-host-context.md]
---

# 잘린 plist에서도 UI 테스트 호스트 진단 보존

## Problem

`ioreg -a`가 성공 코드와 함께 끝이 잘린 XML을 반환하는 상황을 주입하면 `plistlib.loads`에서 `ExpatError`가 발생한다. 기존 예외 처리 밖으로 전달돼 iOS와 Watch 모두 `.host.json` 파일을 쓰기 전에 진단 프로세스가 종료된다.

## Solution

`scripts/lib/ui-host-state.py`의 `parse_host_lock`에서 `ExpatError`를 기존 파싱 오류 처리에 포함한다. 잠금 값은 `unknown`으로 기록하고 호출 세션 등 다른 필드는 기존 방식으로 수집해 파일에 저장한다.

| 계약 | 검증 |
|---|---|
| 성공 코드와 잘린 XML을 동시에 반환 | iOS와 Watch 옵션 모두 종료 코드 0과 유효한 진단 JSON |
| 판독할 수 없는 잠금 | `host_locked: unknown` |
| 다른 프로브 결과 | `caller_launch_manager`와 `console_user_session` 값 보존 |

## Prevention

`python3 -B -m unittest scripts.tests.test_ui_host_state`로 손상된 XML과 유효한 콘솔 상태를 함께 검사한다. 실패를 재현할 때는 명령의 종료 코드와 출력 형식을 각각 제어한다.

## Lessons Learned

성공 코드는 plist의 완전성을 보장하지 않는다. Python의 XML 파싱 오류를 해당 프로브 경계에서 처리하면 같이 수집한 진단을 보존할 수 있다.
