---
topic: ui-option-values
tags: [testing, bash, ui-runner, option-parsing]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions: [2026-12-04-build-option-values, 2026-10-22-codex-ui-test-bounded-execution]
related_brainstorms: []
---

# UI 테스트 실행기의 옵션 값 검사 계획

## Context

iPhone 실행기에 `--test-plan ''`을 주면 기본 전체 검증 명령을 출력하고 성공한다. 값이 필요한 옵션이 다음 플래그를 소비하거나 명령 끝에서 `set -u`로 중단될 수도 있다. Watch 실행기는 인자를 해석하기 전에 watchdog에 전달할 파일과 제한 시간을 별도로 추정한다.

## Requirements

- 값 누락·빈 값·대시로 시작하는 토큰에서 해당 옵션을 stderr에 표시하고 종료 코드 2를 반환한다.
- 거부된 호출에서는 watchdog, 잠금, Xcode, 시뮬레이터, 정리 및 로그 작업을 시작하지 않는다.
- 정상 계획·선택자·멀티 인자·로그 경로와 환경 변수 기반 timeout을 유지한다.

## Approach

각 스크립트의 기존 파서에서 값 옵션의 공통 문법을 검사한다. Watch는 파싱 결과를 watchdog에 재사용하고 원본 인자를 그대로 재실행에 전달한다. iPhone watchdog 전 소스 묶음이 바뀌므로 기존 잠금 실패 감사가 검토된 새 묶음을 알도록 등록한다.

| 대안 | 판단 |
|---|---|
| watchdog 앞에 별도 Watch 사전 스캔 추가 | 두 해석 경로를 운영해야 하므로 기존 파싱 결과를 사용 |
| simulator 준비 이후 값 검사 | 옵션 오류가 기기 준비와 정리에 닿으므로 준비 전에 검사 |

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/test-ui.sh` | iPhone의 값 옵션 검사. UDID 형식 검사도 프로세스 시작 전 실행 |
| `scripts/test-watch-ui.sh` | Watch의 값 옵션 검사, 검증된 인자로 watchdog과 잠금 실행 |
| `scripts/codex-pipeline.py` | 검토된 iPhone 실행기 소스 hash 등록 |
| `scripts/tests/test_ui_test_runner.py` | 정상/실패 CLI와 Watch watchdog fixture 계약 |
| `docs/solutions/testing/2026-12-04-ui-option-values.md` | 재현 및 예방 문서 |

## Implementation Steps

1. 양쪽 실행기의 외부 명령을 shim으로 격리해 잘못된 입력을 재현한다.
2. 값을 검사하고 Watch watchdog 및 잠금의 입력을 기존 파서 출력으로 정한다.
3. 직전 iPhone source closure와 비교해 새 hash를 등록한다.
4. CLI 계약, 잠금 감사 대상 계약, shell 문법, iPhone dry-run, parity 및 diff를 확인한다.

## Edge Cases

- 값 없이 끝나거나 빈 인자, 단일 대시, 다음 옵션을 받은 경우 종료 코드 2를 반환한다.
- `./-logs/result file.log`처럼 앞에 경로를 표기한 파일명은 허용한다.
- Watch 정리도 전체 argv를 확인하고 잠금을 얻은 뒤 실행한다.
- Watch 기본 제한, 집중 실행 제한, 환경 override 및 여러 로그 값의 마지막 값 적용을 확인한다.

## Testing Strategy

Python 3.9/Bash 3.2로 실제 두 셸 진입점을 호출한다. 도구 shim으로 fingerprint와 watchdog argv를 확인하며 iPhone dry-run에서 정상 입력의 테스트 계획과 로그 argv를 점검한다. simulator 기기 선택과 앱 코드는 그대로이므로 UI 앱 테스트와 디자인맵 대상이 없다.

## Risks

파싱 순서가 바뀌어 정상 Watch 재호출에서 토큰이 손실될 수 있다. watchdog과 잠금 fixture에서 원본 인자를 대조한다. 감사 허용 목록에는 검토한 소스의 hash 한 개를 추가한다.

## Confidence Assessment

높음. 로컬에서 CLI 오류를 관측했으며 외부 작업을 차단하고 실제 진입점 검증을 수행할 수 있다.
