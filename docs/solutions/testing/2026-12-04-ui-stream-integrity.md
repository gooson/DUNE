---
tags: [bash, tee, pipestatus, ui-test-runner, result-receipt, simulator-lock]
category: testing
date: 2026-12-04
severity: important
related_files:
  - scripts/test-ui.sh
  - scripts/test-watch-ui.sh
  - scripts/tests/test_ui_test_runner.py
  - scripts/codex-pipeline.py
related_solutions:
  - docs/solutions/testing/2026-10-30-audited-prestart-simulator-lock-deferral.md
  - docs/solutions/testing/2026-12-03-current-simulator-lock-audit-profile.md
---

# UI 테스트 스트리밍 로그 저장 실패

## 문제

iPhone과 Watch UI 실행기의 스트리밍 모드는 `xcodebuild | tee`에서
`xcodebuild` 종료 코드만 사용했다. 마지막 XCTest 통과와 실행 건수가 적힌
뒤에 로그 저장이 실패하거나, 파일을 열지 못해 이전 로그가 남으면 두 실행기
모두 해당 로그로 통과 영수증을 생성할 수 있었다. `xcodebuild`도 실패한
경우에는 불완전한 로그를 해당 실행의 실패 영수증에 사용했다.

## 해결

두 실행기는 파이프 직후 `PIPESTATUS` 전체를 배열에 복사한다. `tee`가
실패하면 표준 오류에 두 코드와 로그 파일 경로를 출력하고 요약과
`.result.json` 생성을 건너뛴다. 이전 영수증은 실행기의 기존 preflight에서
제거한다.

| xcodebuild | tee | 반환 및 출력 |
|---|---|---|
| 성공 | 실패 | `tee` 종료 코드, 로그 경로, 결과 영수증 없음 |
| 실패 | 실패 | `xcodebuild` 종료 코드, 로그 경로, 결과 영수증 없음 |
| 실패 | 성공 | `xcodebuild` 종료 코드와 현재 실패 영수증 |
| 성공 | 성공 | 현재 로그로 실행 결과와 selector를 검증 |

iPhone 실행기의 정확한 소스 묶음 해시를 잠금 감사 목록에 추가했다. 잠금
획득 이전 코드는 그대로이며, 기존의 출처·명령행·종료 코드·한 줄 잠금
진단 조건을 통과해야 실행 전 대기로 분류된다.

## 재현과 예방

아래 계약은 두 진입점에서 이전 로그, 일부만 저장된 로그, 두 프로세스의
동시 실패 및 정상 저장을 검사한다. 모의 도구를 사용하므로
시뮬레이터가 필요 없다.

```sh
python3 -B -m unittest -v scripts.tests.test_ui_test_runner.RunnerIntegrationTests
```

## 교훈

테스트 프로세스가 끝난 뒤에도 로그 저장이 실패할 수 있다. 테스트 결과를
로그에서 파싱하는 실행기는 두 종료 상태를 모두 확인해야 한다. Bash에서
후속 명령이 `PIPESTATUS`를 덮어쓰므로 파이프라인 직후에 복사한다.
