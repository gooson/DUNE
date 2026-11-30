---
topic: watch-scheme-and-location-warning
tags: [watchos, xcode, xcscheme, swift-concurrency, workout-location]
date: 2026-11-30
category: plan
status: approved
confidence: high
related_solutions:
  - docs/solutions/general/2026-09-19-watch-scheme-regeneration-churn.md
  - docs/solutions/general/2026-03-09-dunewatch-ui-scheme-stability.md
related_brainstorms: []
---

# Watch 스킴 형식과 운동 종료 위치 경고 수정

## Context

Xcode 27.2는 현재 Watch 앱과 단위 테스트 스킴을 `1.3`으로, 테스트 플랜을 사용하는 UI 테스트 스킴을 `1.7`로 저장한다. 저장소의 정규화는 모든 `1.3`을 `1.7`로 올려 작업 트리에 같은 변경을 다시 만든다. 최적화 빌드에서 운동 종료용 임시 위치 recorder가 약한 delegate 경고를 낸다.

## Requirements

- Watch 스킴 세 개를 Xcode 27.2 저장 형식과 맞추고, 테스트 플랜과 빌드 참조를 보존한다.
- WorkoutManager의 컴파일 경고를 제거하고, 운동 종료 위치 요청이 끝날 때까지 delegate 인스턴스를 유지한다.
- 사용자의 기본 작업 폴더에 남아 있는 수정은 보존한다.

## Approach

공유 스킴 생성과 Git 필터가 사용하는 기존 정규화 진입점에 Watch 스킴 처리를 보완한다. Watch 형식은 설치된 Xcode가 저장한 세 파일을 기준으로 삼고, 기존 iOS 스킴의 처리는 유지한다. 운동 종료 시 사용하는 recorder는 위치 요청이 반환될 때까지 명시적으로 유지한다.

| 대안 | 결정 |
|---|---|
| Git 필터 설정만 적용 | 생성 결과와 Xcode 저장 결과가 계속 달라진다. |
| Watch에 빈 테스트 플랜 추가 | 스킴의 테스트 설정을 불필요하게 바꾼다. |
| Watch 스킴의 생성 후처리를 Xcode 형식에 맞춤 | 공유 스킴과 재생성 출력을 같이 검증할 수 있다. |

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/lib/regen-project.sh` | Watch 스킴의 저장 형식 정규화 |
| `DUNE/DUNE.xcodeproj/xcshareddata/xcschemes/DUNEWatch*.xcscheme` | Watch 스킴 세 개 갱신 |
| `scripts/tests/test-watch-scheme-normalization.py` | 파일 형식과 옵션 보존 회귀 검사 |
| `scripts/test-unit.sh` | Watch CI에서 빌드 전에 재생성한 스킴을 커밋 원본과 바이트 단위로 비교 |
| `scripts/tests/test_unit_test_runner.py` | Watch CI 검사 실패가 빌드를 막는지 확인 |
| `DUNEWatch/Managers/WorkoutManager.swift` | 운동 종료 위치 요청 동안 recorder 수명 유지 |
| `DUNEWatchTests/WorkoutRouteRecorderTests.swift` | 약한 delegate를 통한 지연 위치 콜백 검증 |

## Implementation Steps

1. 스킴 생성과 Xcode 저장본의 실제 차이를 확인하고 같은 형식으로 수렴하게 한다.
2. 최적화 빌드에서 경고를 재현하고 recorder 수명을 요청 종료까지 유지한다.
3. 변경 전후 Watch 컴파일 로그, 스킴 정규화, 테스트 플랜 및 대상 참조를 검증한다.

## Edge Cases

| 상황 | 확인 |
|---|---|
| 테스트 플랜이 있는 Watch UI 스킴 | 버전 `1.7`과 기본 플랜이 유지된다. |
| 명시 설정과 기본값이 함께 있는 XML | 활성화한 설정, 실제 인자와 참조는 유지한다. |
| 반복 정규화 | 두 번째 실행 출력이 첫 번째와 같다. |
| 위치 요청 중 권한 거절, 시간 초과 또는 유효한 GPS 응답 | 기존 위치 선택과 종료 처리 결과를 유지한다. |

## Testing Strategy

- `python3 -B scripts/tests/test-watch-scheme-normalization.py`로 대상 스킴, 설정 보존 및 반복 실행을 확인한다.
- 임시 프로젝트에서 설치된 XcodeGen과 표준 후처리를 실행해 Watch 스킴 세 개를 저장소 파일과 바이트 단위로 비교한다.
- Watch CI는 단위 테스트에서 재생성한 파일을 같은 커밋의 스킴과 비교한다.
- 기기나 화면을 사용하지 않는 최적화 Watch 빌드에서 같은 경고가 사라졌는지 확인한다. Watch 단위 테스트에서는 지연 응답과 위치를 가져올 수 없는 경우를 확인한다.
- 렌더링과 조작 흐름은 이번 범위에 포함되지 않는다.

## Risks

| 위험 | 대응 |
|---|---|
| 옵션 의미 변경 | 스킴별 기본값만 정규화하고 비기본값과 TestPlans 내용을 대조한다. |
| 위치 요청 중 delegate 해제 | 요청 전후 빌드 경고를 대조하고, 지연 GPS 테스트에서 약한 delegate를 사용한다. |
