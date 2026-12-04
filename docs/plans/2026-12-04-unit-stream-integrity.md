---
topic: 단위 테스트 스트리밍 로그 오류 처리
date: 2026-12-04
status: implemented
confidence: high
related_solutions:
  - ../solutions/testing/2026-12-01-unit-ci-runner-paths.md
related_brainstorms: []
---

# 단위 테스트 스트리밍 로그 오류 처리

## Context

iOS·Watch 단위 테스트의 `--stream-log` 모드가 xcodebuild와 tee 중 xcodebuild의 종료 코드만 읽는다. 모의 xcodebuild가 통과 집계를 출력하고 tee가 74를 반환했는데 양쪽 진입점이 0을 반환했다. Unit Tests CI도 같은 옵션을 사용한다.

## Requirements

- xcodebuild가 성공했어도 로그 스트리밍 또는 파일 기록이 실패하면 해당 검증을 실패 처리한다.
- xcodebuild와 로그 기록이 모두 실패하면 xcodebuild 종료 코드를 전달하고 로그 오류도 보고한다.
- 정상 스트리밍과 기존 파일 로그 모드를 지원한다.

## Approach

파이프 바로 다음 명령에서 Bash의 `PIPESTATUS` 배열을 복사한다. tee 실패 시 로그를 성공 판정에 사용하기 전에 오류를 보고한다. `pipefail`의 종합 종료 코드만 사용하면 두 실패를 구분할 수 없다.

## Affected Files

| 파일 | 변경 |
| --- | --- |
| `scripts/test-unit.sh` | iOS·Watch 공용 실행 함수의 스트리밍 결과 처리 |
| `scripts/tests/test_unit_test_runner.py` | 표준 셸 진입점으로 두 종료 코드의 조합 검증 |

## Implementation Steps

1. 기존 fixture에서 로그를 남긴 뒤 실패하는 tee를 선택하고 기준 실패를 저장한다.
2. 종료 코드와 로그 오류 메시지를 처리하고 기존 테스트를 함께 실행한다.
3. 변경 파일과 CI 호출부를 확인하고 솔루션 문서에 재현법을 남긴다.

## Edge Cases

| 상황 | 기대 결과 |
| --- | --- |
| xcodebuild 0, tee 74, 통과 요약 저장 | 종료 74 및 로그 오류 출력 |
| xcodebuild 65, tee 74 | 종료 65 및 두 실패에 대한 정보 출력 |
| xcodebuild 0, tee 0 | 기존 통과 요약 및 종료 0 |

## Testing Strategy

Python 3.9 실행기 계약, Bash 구문, iOS·Watch 선택 dry-run, parity 및 diff 검사. CI에서는 같은 PR HEAD의 iOS·Watch 작업 결과를 확인한다. 변경 경로는 단위 테스트 실행기이며 기기 선택, 앱 빌드 입력과 UI 실행에는 영향이 없다.

## Risks

Bash가 `PIPESTATUS`를 다음 명령에서 갱신한다. 캡처를 항상 파이프 직후에 유지하고 정상·로그 실패·동시 실패를 fixture로 고정한다.

## 결과

- Bash 3.2·Python 3.9에서 실행기와 파서 계약 52개가 통과했다.
- 데이터 무결성 리뷰에서 발견한 이전 로그 요약을 차단했다. 양쪽 실패 시에도 로그는 요약하지 않고 xcodebuild의 종료 코드를 유지한다.
- CI 워크플로는 기존 iOS·Watch 작업으로 정상 실행을 검증한다. 오류 주입은 로컬 계약에 포함된다.
