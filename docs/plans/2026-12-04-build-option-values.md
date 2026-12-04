---
topic: 빌드 실행기 옵션 값 검증
tags: [build, bash, cli, argument-validation]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions: [../solutions/testing/2026-10-30-branch-core-validation-budget.md]
related_brainstorms: []
---

# 빌드 실행기 옵션 값 검증 계획

## 배경과 요구사항

`--log-file` 뒤에 경로가 없으면 두 빌드 진입점이 셸 변수 오류로 종료한다. 뒤에 `--no-regen` 같은 옵션이 오면 경로로 소비되어 빌드가 시작될 수 있다. 대상 빌드의 `--scheme`과 `--platform`에도 같은 파싱 문제가 있다. 값이 없거나 비어 있거나 다음 옵션처럼 시작하면 해당 옵션을 명시하고 종료 코드 2를 반환한다.

## 접근

기존 `--archive-path` 및 단위 테스트 실행기의 파싱 검사를 두 진입점에 적용한다. 사용 중인 셸 옵션 형식을 유지한다. 공용 CLI 파서를 도입하면 두 파일의 국소 수정에 비해 호출부 검증 범위가 늘어난다.

## Affected Files

| 파일 | 변경 |
| --- | --- |
| `scripts/build-ios.sh` | `--log-file` 값 검사 |
| `scripts/build-target.sh` | `--scheme`, `--platform`, `--log-file` 값 검사 |
| `scripts/tests/test_xcodebuild_resources.py` | 정상 인자 전달 및 잘못된 인자의 조기 종료 계약 |
| `docs/solutions/testing/2026-12-04-build-option-values.md` | 재현과 검증 방법 기록 |

## Implementation Steps

1. 격리된 임시 checkout 형태의 fixture에서 기존 Bash 진입점을 실행해 잘못된 인자의 종료 코드, stderr 및 빌드 산출물을 확인한다.
2. 옵션 값을 읽기 전에 검사한다. 빌드·아카이브 명령의 정상 인자 전달은 기존 계약으로 확인한다.
3. Python 계약, Bash 구문, Codex/Claude parity 및 Git diff를 확인한다.

## 엣지 케이스와 위험

빈 값, 명령 끝에서 누락된 값, 다음 플래그로 이어지는 값을 확인한다. 대시로 시작하는 파일 이름은 `./-build.log` 또는 절대 경로로 지정할 수 있다. 공백이 있는 경로는 하나의 인자로 전달한다. 프로젝트 생성 및 빌드 도구 실행을 대체한 fixture를 사용해 잘못된 입력으로 실제 작업이 시작되는 일을 막는다.

## 테스트 전략

`python3 -B -m unittest scripts.tests.test_xcodebuild_resources`로 두 진입점과 pre-commit 호출의 계약을 확인한다. `bash -n`으로 두 파일을 확인한다. 변경 범위는 CLI 파싱에 한정되며 Swift 소스, 프로젝트, 앱 화면 및 기기 실행 경로를 바꾸지 않는다. 로컬 SDK 빌드와 디자인맵 갱신은 적용 범위 밖이다. 연결된 CI가 시작되면 PR의 실제 HEAD에서 확인한다.
