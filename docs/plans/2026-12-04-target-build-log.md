---
topic: target-build-log
date: 2026-12-04
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-04-build-option-values.md
related_brainstorms: []
---

# 대상 빌드의 사용자 지정 로그 경로 준비

## 배경

`scripts/build-target.sh --log-file "reports/new dir/ios.log"`에 새 폴더를 지정하면 프로젝트 생성 단계에 진입하고, 로그를 열 때 종료 코드 1을 반환한다. 모의 실행에서 xcodebuild 진입과 로그 생성 모두 없었다. 표준 iOS 빌드는 로그의 상위 폴더를 먼저 만든다.

## 요구사항과 접근

기본 로그의 경로를 확정한 후 사용자 지정 로그의 상위 폴더도 기존 `mkdir -p` 호출에서 준비한다. 경로는 하나의 인자로 넘긴다. 상위 경로를 준비할 수 없으면 빌드 준비 단계 전에 오류를 반환한다. 기존 빌드 실행과 로그 기록 방식을 활용한다.

## 영향 파일

| 파일 | 변경 |
|---|---|
| `scripts/build-target.sh` | 로그 경로 확정 후 출력 디렉터리 준비 |
| `scripts/tests/test_xcodebuild_resources.py` | CLI의 상대·절대 로그 경로와 경로 준비 실패 재현 |

## 구현 및 테스트 전략

1. 복제한 CLI에서 새 상대·절대 경로와 파일로 막힌 상위 경로를 재현한다. 경로에는 공백을 포함한다.
2. 출력 폴더를 준비한 다음 프로젝트 재생성과 빌드를 실행한다. 새 경로에는 모의 빌드 로그가 남아야 한다. 경로 준비가 실패하면 재생성과 xcodebuild를 호출하지 않아야 한다.
3. 관련 Python 계약, Bash 구문, 변경 범위 판정, diff·parity를 국소 검증으로 확인한다. 원격의 기존 Build iOS 검사는 최신 PR HEAD에서 확인한다.

## 경계 및 리스크

기존 폴더에는 같은 경로를 사용한다. 기본 경로와 빌드 인자는 기존 리소스 예산 계약으로 확인한다. 셸의 상대 경로는 스크립트가 이동한 저장소 루트를 기준으로 한다. 이 변경은 앱 화면, 테스트 실행 기기, 설치에 영향을 주지 않는다.
