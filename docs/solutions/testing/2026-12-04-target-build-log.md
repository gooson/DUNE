---
tags: [bash, build-target, xcodebuild, log-file, output-path]
category: testing
date: 2026-12-04
severity: minor
related_files:
  - scripts/build-target.sh
  - scripts/tests/test_xcodebuild_resources.py
related_solutions:
  - docs/solutions/testing/2026-12-04-build-option-values.md
---

# 대상 빌드의 로그 상위 폴더 준비

## 문제

`scripts/build-target.sh --scheme DUNE --platform ios --log-file "custom reports/ios/build.log"`에 아직 없는 로그 폴더를 넘기면 프로젝트 재생성 단계에 진입한 뒤 셸 리다이렉션이 실패한다. `xcodebuild`가 실행되기 전에 종료하고, 이어지는 로그 요약도 같은 파일을 열지 못한다.

대상 빌드의 준비 단계는 기본 로그 폴더와 DerivedData만 생성했다. 실제 로그 경로는 옵션에 따라 이 폴더 밖일 수 있었다.

## 해결

기본 로그 경로를 먼저 결정한다. 기존 `mkdir -p`에서 실제 로그의 상위 폴더를 함께 만들고 프로젝트 재생성을 시작한다. 로그 상위 경로가 파일로 막혀 있으면 이 단계에서 종료하며, 기존 파일을 보존한다.

| 파일 | 변경 |
|---|---|
| `scripts/build-target.sh` | 실제 로그 경로의 상위 폴더를 재생성 전에 준비 |
| `scripts/tests/test_xcodebuild_resources.py` | 새 상대·절대 경로와 막힌 상위 경로를 모의 빌드로 검증 |

## 재발 방지

직접 실행하는 CLI에 공백이 포함된 새 로그 경로를 넘기고, 지정한 위치에 로그가 작성되는지 확인한다. 상위 경로를 만들 수 없는 경우에는 모의 프로젝트 재생성 표식이 없어야 한다.

```sh
python3 -B -m unittest scripts.tests.test_xcodebuild_resources
bash -n scripts/build-target.sh
```

## 배운 점

인자 유효성 검사와 경로 준비를 모두 빌드 준비 작업보다 앞에 놓으면 파일시스템 오류가 빌드 실패로 요약되는 상황을 줄일 수 있다.
