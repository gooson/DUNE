---
tags: [build, bash, option-parsing, argument-validation, xcodebuild]
category: testing
date: 2026-12-04
status: implemented
severity: minor
related_files:
  - scripts/build-ios.sh
  - scripts/build-target.sh
  - scripts/tests/test_xcodebuild_resources.py
related_solutions:
  - 2026-10-30-branch-core-validation-budget.md
---

# 빌드 CLI 옵션 값 누락을 작업 시작 전에 거부

## Problem

`scripts/build-ios.sh --log-file`은 Bash의 `set -u` 때문에 `$2: unbound variable`로 종료했다. 대상 빌드의 `--scheme`, `--platform`, `--log-file`도 값에 바로 접근했다. 명령 끝에 `--log-file --no-regen`을 주면 다음 옵션이 파일 이름으로 소비됐다. 수정 전 대상 빌드 fixture에서는 이 입력으로 프로젝트 생성 단계에 도달하고 새 로그를 만든 뒤 종료 코드 0을 반환했다.

## Solution

옵션 값을 읽기 전에 인자 수를 확인하고, 빈 문자열이나 대시로 시작하는 값을 거부한다. 오류에는 해당 옵션을 표시하고 종료 코드 2를 반환한다. 대시로 시작하는 로그 파일 이름은 `./-build.log`와 같이 경로의 시작을 명시한다. 대상 빌드는 세 옵션의 검사 조건을 한 곳에서 적용한다.

## Prevention

새로운 값 옵션은 명령 끝에서 잘린 호출, 빈 인자, 다음 플래그를 각각 확인한다. 잘못된 입력에서는 오류 코드와 함께 프로젝트 생성이나 로그 디렉터리 초기화가 시작되지 않았는지 검사한다.

```bash
python3 -B -m unittest scripts.tests.test_xcodebuild_resources
bash -n scripts/build-ios.sh
bash -n scripts/build-target.sh
```

## Lessons Learned

인자 존재 여부만 검사하면 다음 옵션을 값으로 넘기는 사례를 놓친다. 스크립트 진입점을 호출하는 작은 fixture로 종료 상태와 작업 시작 여부를 함께 확인할 수 있다.

## Verification

수정 전 잘못된 값 검사 15개 하위 사례가 실패했다. 최종 계약 테스트 10개는 빈 값과 누락, 단일·이중 대시를 포함한 오류 입력 20개 하위 사례를 통과했다. 두 진입점에서 공백과 대시가 있는 `./-build output.log`에도 모의 빌드 결과가 기록됐다.
