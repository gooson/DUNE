---
topic: UI 테스트 스트리밍 로그 저장 실패 처리
tags: [bash, tee, pipestatus, ui-test-runner, result-receipt, simulator-lock]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-10-30-audited-prestart-simulator-lock-deferral.md
  - docs/solutions/testing/2026-12-04-deadline-signal-status.md
related_brainstorms: []
---

# UI 테스트 스트리밍 로그 저장 실패 처리

## 배경

iPhone과 Watch 실행기의 `xcodebuild | tee` 파이프라인은 첫 번째 종료
코드만 사용한다. 로그 저장이 실패하기 전에 통과한 XCTest 기록과 실행
건수가 기록되면 불완전한 로그로도 실행을 통과 처리할 수 있다. 파일을
열지 못하면 같은 경로에 남은 이전 로그를 읽게 된다.

## 요구사항

- `tee`가 실패하면 실행을 실패 처리한다. `xcodebuild`도 실패한 경우
  `xcodebuild` 종료 코드를 반환한다.
- 두 종료 코드와 로그 경로를 출력하고 요약과 결과 영수증 생성을
  건너뛴다.
- 로그 저장이 성공한 경로의 결과 판정과 실행 전 잠금 감사를 보존한다.

## 구현 방식

파이프라인 다음 명령에서 Bash의 `PIPESTATUS`를 배열로 복사한다.
`pipefail`의 기본 반환값은 두 프로세스가 모두 실패한 경우 마지막 실패
코드다. 각 실행기가 두 복사본 값을 확인하게 해 `xcodebuild` 오류가
있으면 그 코드를 보존한다. 진단은 각 실행기의 스트리밍 분기에서 출력한다.

## 영향받는 파일

| 파일 | 변경 |
|---|---|
| `scripts/test-ui.sh` | iPhone 스트리밍 종료 처리 |
| `scripts/test-watch-ui.sh` | Watch 스트리밍 종료 처리 |
| `scripts/codex-pipeline.py` | 변경된 iPhone 실행기의 정확한 잠금 감사 프로필 |
| `scripts/tests/test_ui_test_runner.py` | 실패를 주입한 두 실행기의 진입점 계약 |
| `scripts/tests/test_codex_pipeline.py` | 기존 현재·이전 소스 감사 계약을 실행해 확인 |

## 구현 순서

1. 통과 기록을 포함한 부분 로그와, 파일을 열지 못해 이전 로그가
   남은 상황을 재현한다.
2. 두 종료 코드를 처리하고 검토한 iPhone 소스 프로필을 등록한다.
   실행 전 잠금 대기는 기존 근거 조건으로 판정한다.
3. 양쪽 실행기의 정상 저장, 이중 실패의 종료 코드 우선순위, 잠금 감사,
   셸 구문, iPhone dry-run 및 Codex/Claude parity를 확인한다.

## 테스트 전략

실제 진입점과 로그 검증기를 사용하고 Xcode·시뮬레이터 명령 및 실패를
주입할 로그 작성 도구를 모의로 제공한다. 정상 저장과 저장에 성공한
`xcodebuild` 실패에는 시스템의 `tee`를 사용한다. 저장소 시간 제한
실행기로 파이썬 계약을 실행한다. 앱 빌드, 기기 선택, 앱 실행 및 캡처는
변경 범위에서 벗어난다.

## 위험과 경계 조건

| 상황 | 기대 결과 |
|---|---|
| 저장 실패 전에 통과와 실행 건수가 기록됨 | 0이 아닌 종료 코드, 결과 영수증 없음 |
| 로그를 열 수 없어 이전 통과 파일이 남음 | 이전 파일에서 현재 실행의 요약을 만들지 않음 |
| `xcodebuild`와 `tee` 모두 실패 | `xcodebuild` 코드를 반환하고 두 코드를 출력 |
| `tee`가 성공하고 `xcodebuild`가 실패 | 현재 실패 영수증 생성 |
| iPhone 실행기 바이트 변경 | 검토한 최신 프로필을 추가하고 이전 프로필 유지 |

## 결과

수정 전 로그 작성 실패 8개 하위 사례에서 문제를 재현했다. 네 사례는
성공으로 종료했고 네 사례는 신뢰할 수 없는 로그로 실패 영수증을 만들었다.
수정 후 두 실행기의 진입점 계약과 잠금 감사 계약을 통과했다.
