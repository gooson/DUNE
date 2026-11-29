---
tags: [watchos, simulator, preflight, os-latest, clone, unit-runner]
category: testing
date: 2026-11-29
status: implemented
severity: important
related_files:
  - scripts/lib/watch-simulator-preflight.py
  - scripts/test-unit.sh
  - scripts/tests/test_watch_simulator_preflight.py
related_solutions:
  - ../general/2026-11-14-watch-simulator-preflight.md
  - 2026-11-02-watch-ci-destination-default.md
---

# Watch 단위 테스트의 최신 OS 선택과 복제본 검증

## Problem

Watch unit runner에 이름과 OS=latest를 명시하면 같은 이름의 기기가
두 런타임에 등록된 경우 사전 검사에서 실행이 중단됐다. 기존 CI 기기 목록을
반영한 fixture에서 27.0은 사용 불가였고 27.2는 사용 가능했다. 명시적 선택은
가용성을 확인하기 전에 두 이름을 중복으로 처리했다.

리뷰에서 원본 선택에 성공해도 같은 이름으로 저장된 복제본이 이전 OS나
다른 모델일 수 있음을 확인했다. 기존 부팅 전 검사는 복제본 자체의
가용성과 ID만 확인했다.

## Solution

| 파일 | 변경 |
| --- | --- |
| scripts/lib/watch-simulator-preflight.py | 요청한 이름에서 가용 기기와 실제 runtime bundle을 확인하고 숫자로 가장 높은 버전의 ID를 반환한다. 숫자로 같은 최신 버전에 둘 이상 있으면 ID 지정을 안내한다. |
| scripts/test-unit.sh | 원본 ID를 복제본 검사에 전달한다. 다른 런타임 또는 기기 유형의 복제본이면 부팅 전에 중단한다. |
| scripts/tests/test_watch_simulator_preflight.py | 기존 CI 목록과 clone 결과를 모의 입력으로 넣고 정상 선택, 중복, 다른 모델, 고정 OS, 오래된 복제본을 검사한다. |

고정 OS와 ID의 원본 선택은 기존 검증을 사용한다. 복제본 호환성은
모든 Watch unit 실행에 적용하며 불일치한 복제본을 자동으로 삭제하지 않는다.

## 검증

- Watch preflight 및 단위 테스트 실행기 Python 계약 48개가 통과했다.
- Watch-only dry-run에서 명시적 목적지와 테스트 selector 전달을 확인했다.
  셸 구문과 Git diff 검사도 통과했다.
- 실제 로컬 목록에서 Apple Watch Series 12 (46mm), watchOS 27.2를
  선택했고 원본 ID 검증을 통과했다. 기기는 Shutdown 상태였다.
- 복제와 부팅 이후의 앱 실행은 모의 실행기로 검증했다. 실제 Watch XCTest,
  앱 UI 및 GitHub Actions 실행은 이번 로컬 개선 범위에서 제외했다.

## Prevention

- 기기 목록 fixture에는 같은 이름의 가용·비가용 런타임을 함께 둔다.
- 최신 버전의 유일성과 고정 버전의 엄격한 선택을 각각 확인한다.
- 원본 ID와 실제 실행에 전달되는 복제본 ID를 모두 확인한다.
  복제본이 다르거나 불가용하면 부팅 및 테스트 호출이 없어야 한다.

## Lessons Learned

원본 선택과 최종 실행 목적지는 소유 워크트리에서 별도의 결정이다.
복제본 이름만으로 원본과 같은 OS 및 모델임을 판단할 수 없다.
