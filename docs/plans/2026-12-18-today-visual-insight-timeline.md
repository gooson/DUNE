---
topic: today-visual-insight-timeline
date: 2026-12-18
status: approved
confidence: high
related_solutions:
  - 2026-12-16-today-insight-snapshot
  - 2026-12-06-today-timeline
related_brainstorms: []
---

# 오늘 인사이트와 하루 타임라인 비주얼 적용

## Context

[승인된 Astra 시안](../design/layout-map/today-insight-timeline-visual.html)을 원격 main `01d1bf5ae`에 적용한다. Today T03과 선택 날짜 T21은 인사이트에 시간대별 풍경과 대표 수치를, 타임라인에 24시간 시계와 최근 두 기록을 보여준다. T22 측정 근거와 T24 상세에서 같은 날짜와 기록을 읽는다.

## Requirements

- 수면이 비어 있는 새벽은 밤 풍경과 상태 문구를 사용한다. 아침 수면 비교는 지난밤 값, 이전 14일의 유효 표본 평균과 표본 수를 표시한다. 저녁 운동은 기존에 확인한 합계와 활동 구간을 표시한다.
- 24시간 원에서 현재 시각과 날짜가 일치하는 기록의 시각을 구별한다. 과거 날짜에서는 현재 바늘을 생략한다. 시각 없는 합계와 계획은 별도 목록을 사용한다.
- Today 안의 날짜 선택, 상세 진입과 복귀, 조회 중·일부·실패, 접근성 글씨, 테마 표면과 의미색을 보존한다.

## Approach

SwiftUI에서 기존 상태 뷰와 도메인 스냅샷을 재사용한다. 풍경과 눈금은 그래픽으로, 수치와 기록은 접근성 트리에 있는 기본 텍스트로 그린다. Canvas의 개별 도형은 자동으로 접근성 요소가 되지 않으므로 정보는 표제와 기록 목록에도 제공한다. [SwiftUI Canvas](https://developer.apple.com/documentation/swiftui/canvas)

| 대안 | 판단 |
| --- | --- |
| HTML 화면을 앱에 넣기 | 현재 시스템 탐색, 동적 글씨 및 테마와 결합하기 어려움 |
| 이력을 별도로 재조회하여 새 시계를 계산 | 기존 목록과 다른 날짜 또는 기록을 사용할 수 있음 |
| 현재 스냅샷과 타임라인 행 위에 SwiftUI 시각 요소 추가 | 승인안의 구조를 기존 동작과 연결할 수 있어 채택 |

## Affected Files

| 파일 | 변경 |
| --- | --- |
| `TodayDailyBriefView.swift`, `TodayInsightCard.swift` 및 Dashboard 구성요소 | T03·T21·T22 풍경과 비교, 대표 값 및 기존 동작 배치 |
| `TodayTimelineView.swift`, 타임라인 시계 구성요소 | 시간 눈금, 기록점, 상세 목록 |
| `Shared/Resources/Localizable.xcstrings` 실제 프로젝트 카탈로그 | 추가된 사용자 표시 문구 |
| `DUNEUITests/Visual/` | 합성 빈 상태, 기록 상태, 과거 날짜, 상세 탐색과 캡처 |
| `docs/design/layout-map/`, `docs/design/theme-map/`, `docs/design/phone-design-map/` | 시안 출처, 적용 기준, 새 실제 화면 |

## Implementation Steps

1. 현재 레이아웃과 구현 스냅샷 계약 위에 인사이트 풍경과 값, 수면 막대, 운동 구간을 배치한다. 카드와 상세의 값 및 날짜를 비교한다.
2. 타임라인의 같은 `timed` 행으로 시계를 그린다. 기존 두 행과 다음 일정, 날짜와 상태를 표시하며 상세에서는 원본 링크와 시간순·시각 없는 기록을 유지한다.
3. 영문·한글·일본어를 대조하고 문자열 카탈로그의 포맷과 추출 상태를 검사한다. 화면과 푸시 탐색을 합성 자료의 피처 테스트로 확인한다.
4. 기기별 새 PNG를 열어 시안과 대조하고 실제 디자인맵에 등록한다. 새 데이터 수집이나 사용자 설정 기능이 없어 새 기능 공지 대상은 시각적 업데이트로 기록한다.

## Edge Cases

| 상태 | 표시 |
| --- | --- |
| 자정 직후, 일부 기록, 실패 및 대기 | 성공한 기록에만 비교 막대와 위치 표시. 실제 상태와 다시 시도 유지 |
| 과거·다른 시간대·DST | 선택한 로컬 달력의 시각을 24시간 눈금에 배치. 같은 현지 시각의 기록은 상세 행으로 읽음 |
| 시각 없는 계획과 집계 | 시간점 생략, 상세 카드와 기존 목적지 유지 |
| 큰 글씨와 좁은 창 | 카드 내 시계와 텍스트를 세로로 배치할 수 있게 구성 |

## Testing Strategy

- 앱과 테스트가 같은 검증 대상인 경우 표준 XCTest 실행의 앱 컴파일을 Work에서 재사용한다. 저장소 표준 실행기, 한 번에 한 worktree 실행, 2 jobs, index store off, UI 병렬 off, 1200초 deadline을 적용한다.
- 변경 흐름의 Today 인사이트/타임라인 selector와 관련 단위 테스트만 사용한다. 로직 재조회나 공유 Watch 기능 변경은 없다. 문서 HTML을 보고 판정기가 full을 제안해도 실제 iOS 영향 범위로 보정한다.
- 시뮬레이터 XCTest는 전용 iPhone 18 Pro에서 빈 상태 다크와 기록 상태 라이트, T22·T24 진입·표시를 확인한다. 대상 배치를 iPad와 Duo 접힘·펼침에서도 확인하고 새 PNG를 저장한다. Foreground 입력 없이 CLI와 XCTest attachment를 사용한다.

## Risks

| 위험 | 대응 |
| --- | --- |
| 누락을 0으로 보이거나 그림이 실제 값으로 읽힘 | 장식과 측정 표시를 분리하고 차트에는 확인된 기록만 사용 |
| 큰 글씨 또는 적응형 기기에서 동작이 화면 밖에 남음 | 기존 스크롤·내비게이션 유지, AX 식별자와 실제 PNG 대조 |
| 다른 설정의 실행 증거가 혼용됨 | 캡처에 합성 시드, 기기·활성 화면, selector, 소스 SHA 기록 |

## Confidence Assessment

기존 날짜·시각·수면 비교 모델을 공유하며 운영 저장소와 HealthKit 계약에는 변경이 없다. 최종 가독성과 화면 이동은 빌드에서 확인한다.
