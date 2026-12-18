---
tags: [design, layout, activity, ios, ipados, duo]
date: 2026-12-18
status: implemented
---

# 오늘 운동량 배치

[조작 시안](../theme-map/themes/dune-today-workout-load.html) · [정정 시안 실제 화면 27장](../phone-design-map/actual/workout-load-visual-detail-2026-12-18/index.html) · [2026-12-18 이전 카드 통합 실제 화면](../phone-design-map/actual/workout-load-integrated-2026-12-18/index.html) · [2026-12-12 초기 실제 화면](../phone-design-map/actual/today-workout-load-2026-12-12/index.html) · [산출 계약](../../plans/2026-12-12-today-workout-load.md)

| ID | 화면 | 배치와 이동 |
|---|---|---|
| A01 | Activity의 오늘 운동량 | 운동 준비도 아래 한 카드에서 큰 점수와 상태, 석양·능선 및 눈금을 읽는다. 권장 범위를 축 아래 직접 표시하고 카드 전체를 누르면 하나의 통합 상세를 연다. |
| A22 | 권장 범위 근거 | 통합 상세의 하단에서 범위와 28일 기준선·오늘 준비도·수면을 같은 화면에서 읽는다. 이력이 부족하면 표본 진행을, 조회를 못했으면 해당 상태를 표시한다. |
| A23 | 운동별 기여 | 통합 상세의 상단에서 기록 시각순으로 운동명·시간·산출 출처·기여도를 읽는다. 입력을 확인하지 못한 운동에는 제외 사유를 표시한다. |

2026-12-18 사용자가 석양·능선 그래픽과 단일 상세 진입 시안을 정정 선택했다. 누적 표식은 실선, 권장 띠는 패턴과 축 아래 범위로 구분한다. 상·하한 차이는 관측된 완전 합계에서만 표시한다. 큰 글씨에서는 점수·단위 및 범위가 적응형으로 줄바꿈된다. 충분한 기록, 기준선 부족, 운동 강도 미수신, 확인한 운동 0건, 부분 합계, 운동 기록 조회 불가를 구별한다. 상세는 A23 운동별 기여와 A22 범위 근거를 같은 스크롤에 둔다. iPhone·iPad·Duo의 기존 Activity 내비게이션이 왕복을 담당한다. 시안 값은 합성 예시다.
