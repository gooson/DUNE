---
topic: deadline-launch-status
tags: [python, runner, subprocess, exit-status]
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-01-unit-ci-runner-paths.md
related_brainstorms: []
---

# 공용 시간 제한 실행기의 시작 실패 보고

## 배경

빌드 훅, 시뮬레이터 관리, iOS·Watch 테스트와 AI 평가가 `scripts/lib/command-deadline.py`를 사용한다. 이 실행기에서 존재하지 않는 명령을 호출하면 `Popen`의 `FileNotFoundError`가 처리되지 않아 Python traceback과 종료 코드 1이 남는다. 이 결과만으로는 명령 시작 실패와 자식 명령의 일반 실패를 구분하기 어렵다.

최신 main의 #1095·#1096과 로컬 브랜치의 작업 범위를 대조했다. 열린 Duo #1011은 폴더블 상태 전환 및 캡처가 필요하다. 직전 #1096의 Swift Testing 결과 파싱은 이미 머지됐다. 호스트에서 바로 재현 가능한 실행기 시작 실패를 이번 개선으로 선택했다.

## 요구사항과 접근

`Popen` 호출에서 발생한 `OSError`를 처리한다. 실행 파일이나 인터프리터가 없으면 127, 실행 권한이나 형식으로 실행할 수 없으면 126을 반환한다. 기타 OS 시작 실패는 1을 유지하며 stderr 한 줄에 실행 파일과 OS 오류를 표시한다. 시작한 명령의 종료 코드와 시그널 전달, 제한 시간 및 잠금 처리는 기존 테스트로 확인한다.

| 대안 | 판단 |
|---|---|
| 실행 전 파일과 실행 권한을 미리 검사 | PATH 탐색, shebang 인터프리터 및 검사와 실행 사이의 상태 변경을 놓칠 수 있다. |
| 실제 `Popen` 결과를 처리 | 권한·형식·PATH 판단을 OS에 맡기고 실행 지점에서 진단할 수 있다. |

## 영향 파일

| 경로 | 변경 |
|---|---|
| `scripts/lib/command-deadline.py` | 시작 실패의 stderr와 종료 상태 |
| `scripts/tests/test-command-deadline.py` | 실제 프로세스 시작 실패와 중첩 실행 회귀 |
| `docs/solutions/testing/2026-12-05-deadline-launch-status.md` | 재현 및 확인 절차 |

## 구현 단계

1. 존재하지 않는 실행 파일·인터프리터, 실행 권한이 없는 파일, 잘못된 형식의 실행 파일을 임시 경로에 구성하고 기준 실패를 확인한다.
2. `Popen`의 시작 실패를 처리하고 직접 호출과 중첩 호출에서 상태와 진단을 확인한다.
3. 기존 deadline·실행기 계약, iOS·Watch dry-run, parity와 diff를 확인하고 결과를 문서화한다.

## 경계, 리스크와 검증

| 경계 또는 리스크 | 확인 |
|---|---|
| 같은 126/127을 자식이 직접 반환 | 성공적으로 시작한 자식의 코드 전달은 유지된다. 시작 실패는 stderr 진단으로 확인한다. |
| 시스템 자원, 상속 잠금 FD 등 기타 OS 오류 | 일반 비정상 상태 1과 stderr 진단을 유지한다. |
| 종료 상태를 처리하는 기존 호출부 | 훅과 UI 실행기는 기존처럼 비정상 상태를 전파하거나 실패로 처리한다. 실패 fixture 및 기존 호스트 테스트로 검증한다. |
| 앱 화면 및 설치·부팅 | 분류는 명령 실행 전 실패에만 적용한다. 표준 계획기, 계약 fixture 및 dry-run으로 영향 범위를 검증한다. |

Python 3.9에서 변경한 분기와 시작·종료 계약을 확인한다. 앱 빌드 및 UI 실행은 적용 범위에서 제외하며 GitHub의 기존 CI는 그대로 적용한다. 전체 확신도는 높다. 실행 파일 시작 성공과 실패의 경계가 운영체제 호출 한 곳에 있다.
