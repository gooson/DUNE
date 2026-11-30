---
tags: [xcscheme, xcodegen, watchos, weak-reference, core-location, swift-optimization]
category: general
date: 2026-11-30
status: implemented
severity: important
related_files:
  - scripts/lib/regen-project.sh
  - scripts/tests/test-watch-scheme-normalization.py
  - scripts/test-unit.sh
  - scripts/tests/test_unit_test_runner.py
  - DUNEWatch/Managers/WorkoutManager.swift
  - DUNEWatchTests/WorkoutRouteRecorderTests.swift
related_solutions:
  - 2026-09-19-watch-scheme-regeneration-churn.md
  - 2026-03-09-dunewatch-ui-scheme-stability.md
---

# Watch 스킴 형식과 운동 종료 위치 delegate

## Problem

Watch 공유 스킴 세 개가 Xcode에서 다시 저장되면서 Git에 반복해서 나타났다. 스킴의 `version`은 XML 아카이브 형식을 나타낸다. Xcode 27.2의 저장 로직은 사용한 기능을 확인해 버전을 선택한다. DUNE의 Watch 앱과 단위 테스트는 기본 형식인 `1.3`을 사용하고, 테스트 플랜이 있는 Watch UI 테스트는 `1.7`을 사용한다. 기존 후처리에서 모든 `1.3`을 `1.7`로 바꾸면서 같은 차이가 재생성됐다.

별도로, 운동 종료 시 장소가 아직 없는 실내 운동에 한해 임시 `WorkoutRouteRecorder`로 위치를 요청한다. 최적화된 Swift 빌드에서 이 인스턴스가 너무 일찍 해제될 수 있다는 약한 참조 경고를 냈다. Core Location의 delegate는 약한 참조이므로 비동기 응답을 받는 동안 호출자가 recorder를 유지해야 한다.

## Solution

- Watch 공유 스킴은 Xcode가 저장한 버전과 기본 속성 표현으로 정규화한다. 테스트 플랜, 대상 참조와 명시적으로 켠 설정을 유지한다. 프로젝트 생성과 Git clean 필터는 동일한 정규화 함수를 사용한다.
- 운동 종료 위치 요청의 recorder를 로컬 변수로 만들고, 요청이 반환된 뒤 `withExtendedLifetime`으로 수명을 보장한다. 권한, 위치 필터 및 타임아웃 정책은 기존 경로를 따른다.

## Prevention

- Watch 단위 테스트 CI에서 `scripts/test-unit.sh`는 실제 재생성 후 공유 스킴을 Git의 원본 비교로 확인하고 빌드를 시작한다. 스킴이 바뀌면 다시 생성한 결과와 Xcode 저장본을 먼저 비교한다.
- 위치 delegate 수명을 바꿀 때는 `SWIFT_OPTIMIZATION_LEVEL = -O`와 `SWIFT_COMPILATION_MODE = wholemodule`을 사용한 Watch 타깃 빌드에서 경고를 확인한다. Debug 기본 빌드에서는 이 경고가 나오지 않았다.

## Lessons Learned

Xcode 27.2에서 서로 다른 스킴 버전이 공존한다. 버전 숫자는 파일에 담긴 기능에 따라 결정되므로 일괄 올리면 Xcode의 재저장과 차이가 생긴다. 위치 요청 테스트는 Core Location과 같은 약한 delegate를 사용해 지연 응답을 확인한다.
