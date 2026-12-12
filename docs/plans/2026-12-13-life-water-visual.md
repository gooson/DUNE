---
topic: life-water-visual
date: 2026-12-13
status: implemented
confidence: high
related_solutions: [docs/solutions/architecture/2026-12-13-intake-identity-and-offline-watch-delivery.md]
related_brainstorms: []
---

# Life 수분 섭취와 Watch 빠른 기록

## 배경과 요구사항

기존 L01은 습관을 고정하라는 안내 아래 두 칸을 두고, 기록과 목표가 없으면 단위와 대시, 미설정 문장을 반복한다. H06의 44pt 버튼 사이는 5pt이고 H07의 되돌리기 아래가 백업 안내에 걸린다. 첫 화면에서 물을 알아보고 양을 선택할 수 있게 한다.

## 접근과 대안

기존 폼의 크기만 바꾸는 안은 매번 양과 시각을 입력해야 한다. 검토한 시안대로 날짜 다음에 잔과 합계를 두고 빠른 기록은 기존 저장소에 연결한다. 물 목표가 있을 때 수위가 목표 비율을 나타낸다. 목표가 없고 기록이 있을 때는 합계와 물방울로 기록을 표현한다. 카페인 상한과 마지막 시각은 한 행에 둔다. [Apple의 조작 크기와 간격 기준](https://developer.apple.com/design/human-interface-guidelines/accessibility#Mobility)을 참고한다.

## 영향 파일과 구현 단계

| 단계 | 파일 | 변경과 확인 |
|---|---|---|
| 1 | docs/design/layout-map/life-intake-watch.md | L01과 H06·H07의 순서, 빈 상태, 목표와 입력 경로를 기록하고 시안과 대조 |
| 2 | LifeJournalSection.swift, LifeIntakeSection.swift, Shared/Resources/Localizable.xcstrings | 물잔과 56pt 버튼, 10pt 간격, 직접 입력, 카페인 진입과 기록 내역, 세 언어 확인 |
| 3 | WatchIntakeView.swift, DUNEWatch/Resources/Localizable.xcstrings | 물 52pt 버튼과 카페인, 확인·취소를 배너 위에서 읽고 누를 수 있는지 검증 |
| 4 | IntakeLedgerTests.swift, LifeIntakeUITests.swift, WatchIntakeUITests.swift | 기존 합산 및 되돌리기와 새 버튼의 실제 프레임, 폼 접근, 저장을 검사 |
| 5 | docs/design/phone-design-map/actual, docs/solutions/general | 기기별 신규 PNG와 출처 연결, 설계 근거 및 공지 경로 기록 |

## 엣지 케이스와 리스크

- 과거 날짜에서 현재 시각에 잘못 저장될 위험이 있다. 선택일과 양을 채운 폼에서 시각을 확인한다. 오늘은 한 번 눌러 저장한다.
- 미기록, 미수신, 조회 실패, 비교 대기를 구분한다. 중복 후보를 합계에 넣지 않고 비교 및 취소를 유지한다. 목표 초과 시 잔은 가득 채우고 실제 양과 백분율을 유지한다.
- 큰 글씨와 좁은 폭에서 나란한 항목은 세로로 전환한다. Watch의 백업 안내와 전송 상태를 함께 확인한다.

## 테스트 전략

- 표준 실행기로 DUNETests/IntakeLedgerTests, DUNEUITests/LifeIntakeUITests 및 DUNEWatchUITests/WatchIntakeUITests를 실행한다. 같은 대상의 컴파일 증거를 재사용한다.
- iPhone에서 미기록, 250·500 합계, 목표, 직접 입력, 카페인, 이력, 삭제·되돌리기를 확인한다. iPad, Duo 접힘·펼침은 L01의 상태 전환과 폭을 확인한다. 전용 Watch에서 H06과 H07의 250 mL 저장 및 취소를 확인한다. 기기는 순차 사용한다.
- 카탈로그 정렬 및 manual 검사, 네이티브 캡처 검수, 최종 diff 리뷰를 거친다. 신규 빠른 기록은 공지 후보로 사용법과 캡처를 준비한다.

## 신뢰도

기존 원장, 테마 토큰 및 저장 동작을 재사용할 수 있다. 작은 Watch에서의 실제 안전 영역과 Duo 자세 전환은 실행 증거로 판정한다.

## 구현 결과

단위 검사 9건, 기기별 UI 검사 14건을 확인했다. [실제 화면 30장](../design/phone-design-map/actual/water-visual-2026-12-13/index.html)과 [해결 방법·공지 후보](../solutions/general/2026-12-13-life-water-visual.md)에 범위와 확인 결과를 기록했다.
