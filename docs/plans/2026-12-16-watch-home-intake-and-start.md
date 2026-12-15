---
topic: Watch home intake and start
date: 2026-12-16
status: approved
confidence: medium
related_solutions: [2026-10-19-watch-home-start-scroll-visibility, 2026-12-13-coffee-intake]
related_brainstorms: [2026-02-28-watch-popular-recent-carousel]
---

# Watch 홈의 운동 시작과 섭취 기록

## 배경과 요구사항

붉은 호흡 원화, 테마 색, 운동 카드 순서와 한 장씩 정렬되는 세로 스크롤을 유지한다. 정지 상태에만 각 카드의 기존 시작 캡슐을 표시하고 누르면 바로 운동을 시작한다. 상단 물방울로 섭취 기록을 한 번에 연다. 기존 커피 기록과 반 잔 계산, 로컬 저장과 되돌리기를 확인한다. 같은 요청의 휴식 조절 진입 햅틱도 함께 반영한다.

## 방법과 영향 파일

| 파일 | 변경 |
| --- | --- |
| `DUNEWatch/Views/CarouselHomeView.swift` | 섭취를 독립 toolbar 링크로 이동. 카드의 본문과 시작 버튼을 분리하고 기존 ScrollPhase에 연결한다. |
| `DUNEWatch/Views/Components/{ExerciseCardView,CarouselRoutineCardView}.swift` | 카드의 기존 정보·재질·간격을 유지한다. 시작 캡슐은 홈이 같은 위치에 둔다. |
| `DUNEWatch/Views/WorkoutPreviewView.swift`, `DUNEWatch/Helpers/WatchExerciseHelpers.swift` | 미리보기와 홈이 같은 활동·단위 결정과 시작 입력을 사용한다. |
| `DUNEWatch/Views/RestTimerView.swift` | ±10초 행을 열 때 클릭 햅틱 한 번. |
| `DUNEWatchUITests`, `DUNEWatchTests` | 시작 정지 상태, 단일 탭 운동 시작, 섭취/커피, 휴식 회귀 확인. |
| `docs/design/layout-map/`, `docs/design/phone-design-map/`, `docs/solutions/` | 구현 기준과 실제 새 캡처, 검증 설명 갱신. |

## 구현 순서와 경계 조건

1. 넓은 섭취 인셋을 상단 물방울 링크로 교체한다. 달력·설정·접근성 ID와 `WatchRoute.intake`를 재사용한다. 40mm에서 세 버튼과 카드가 겹치지 않는지 확인한다.
2. 본문 탭은 정보와 운동 설정을 열고 기존 위치의 시작은 한 탭으로 기록을 시작한다. 스크롤 중 공간은 예약하고 시작 버튼과 접근성 동작을 숨긴다. 중복 시작은 가드로 막는다. 운동은 기존 매니저의 인증·시작 경로를 통해 진행하고 실패 시 기존 오류 문구를 쓴다.
3. 빠른 유산소 시작은 기존 실내 기본 경로와 기구 레벨을 사용한다. 계단은 기존 조회에서 얻은 마지막 값 또는 5를 사용한다. 실외·경사·세트 재배열은 본문에서 연 미리보기에서 선택할 수 있다. 커피의 저장·동기화 코드와 WorkoutManager의 복구는 이번 시안의 교체 대상이 아니다.
4. 휴식 조절에 진입할 때 한 번 클릭한다. 조절 화면으로 들어가는 동작은 남은 시간을 바꾸지 않고, 만료 후에는 반응하지 않는다. 짧은 탭과 10초 단위 조절을 기존 flow에서 확인한다.

## 테스트 전략

- Watch 40mm와 46mm 전용 시뮬레이터에서 `WatchHomeSmokeTests/testStartPromptReturnsAfterCarouselScroll`, 홈 직접 시작, `WatchIntakeUITests/testCoffeeEditsBothAmountsAndUndoesOneEntry`와 휴식 조절 selector를 선택한다. 40mm에는 물 기록·백업 배너 회귀도 포함한다.
- 변경한 시작 구성과 접근성 ID의 단위 검증을 실행하거나 기존 테스트의 새 호출부를 검사한다. Watch UI suite가 같은 실제 빌드를 컴파일한 결과를 재사용한다.
- 실제 Watch 캡처에는 홈 정지 카드와 섭취/커피를 담는다. XCTest에서 기록한 이동 중 증거가 있을 때만 해당 상태를 표시한다. 시뮬레이터는 물리 진동과 페어링된 iPhone 전송을 증명하지 않는다.

## 위험과 선택 근거

| 검토 | 선택 |
| --- | --- |
| 넓은 섭취 인셋 유지 | 홈 카드와 독립된 상단 진입으로 겹치는 축을 없앤다. |
| 카드 전체를 즉시 실행 | 기존 카드 본문의 운동 설정 경로는 유지하고 시작 캡슐을 실제 버튼으로 분리한다. |
| 새 운동 시작 파이프라인 | 기존 WorkoutManager 권한·시작·복구로 연결한다. |
| 전체 UI 회귀 | Watch 변경과 직접 소비자만 정해 검증한다. |
