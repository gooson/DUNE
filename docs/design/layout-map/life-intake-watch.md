# Life and Watch intake

The approved browser prototype is a simulation with synthetic intake. The app entry points are the Life Quick Journal below its hero (L01) and the idle Watch home above the exercise card (H01). The Life title and device navigation retain the existing theme and tab hierarchy.

| Surface | Reading order and actions |
|---|---|
| L01 summary | Date, water hero, 250 / 500 mL quick actions, manual entry and history, caffeine row, pinned habits. Goals and limit open from the header. |
| Life input and history | Kind, quantity and unit, intake time, then save. The history groups rows by selected day and shows each origin and inclusion state. |
| Life settings and overlap | The user's water goal and optional caffeine upper limit are independent. Compare nearby independently entered records and select the included entries. |
| Watch home and quick entry | Open intake from idle home. Show two 52pt water buttons first, two 44pt caffeine buttons next, then today's known totals and custom amount/time. Keep undo near the top of confirmation. |
| Watch manual input and transfer | Enter quantity and date/time separately. Confirm local persistence and show waiting, delivered or failed transfer with retry when available. |

## 수분 중심 배치

- L01은 선택한 테마의 배경 위에 물색과 반투명 잔을 사용한다. 빈 잔 옆에는 미기록 상태를 한 번만 쓴다. 목표만 있으면 목표량을 함께 표시한다. 합계만 있으면 값과 물방울을 표시한다. 둘 다 있으면 잔의 수위는 100%에서 멈추고 실제 비율과 합계를 그대로 읽는다.
- 잔 아래 물 버튼은 같은 폭에 최소 높이 56pt, 간격 10pt다. 큰 글씨에서는 세로로 쌓는다. 오늘은 바로 저장하고 과거 날짜는 L14에서 양과 시간을 확인한다. 저장 뒤에는 실행 취소와 필요한 경우 중복 비교가 이어진다.
- 직접 입력과 내역은 44pt 이상으로 두고 카페인 행에 최근 시각, 개인 상한 및 초과 여부를 표시한다. 미설정 문구는 생략한다. L14·L15·L16의 기존 편집과 비교 경로를 유지한다.
- Watch H06은 버튼 사이를 8pt 띄우고 수량과 단위를 한 줄로 묶는다. 합계를 수신하기 전에는 확인 상태를 알린다. H07에서 저장 제목, 양과 시각, 전송 상태, 52pt 되돌리기와 취소 후 빠른 기록으로 돌아가는 버튼이 백업 경고 위에 보이는지 40mm와 46mm에서 확인한다.

[물 기록 전후와 되돌리기 실제 화면](../phone-design-map/actual/water-visual-2026-12-13/index.html) · [기존 입력·이력·설정 화면](../phone-design-map/actual/life-intake-2026-12-13/index.html)
