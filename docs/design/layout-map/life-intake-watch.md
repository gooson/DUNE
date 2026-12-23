# Life and Watch intake

## 수분·카페인 추이 및 최근량 다시 기록

2026-12-23 [승인된 비주얼 시안](life-intake-trends-proposal.html)을 네이티브 코드에 적용했다. L01 빠른 기록은 [후속 승인 시안](life-habit-pins-redesign.html)에 따라 날짜 아래에 실제 고정한 습관만 기존 기록 행으로 표시한다. 고정 없음은 기존 안내 문구를 사용하며, 카페인과 수분은 동일한 폭의 세로 카드로 이어진다.

- L34 수분 추이와 L35 카페인 추이는 선택일 합계, 7·30·90일 그래프, 당시 목표·상한, 기록일 평균과 실제 기록일 수, 시각·기기 출처 및 일별 내역으로 이어진다. 미기록일은 그래프 공백과 표시로 구분한다. 음료량 수분 합산을 선택한 커피는 수분 내역에 음료량을 주값으로 표시한다.
- 최근량은 전체 이력에서 가장 최근에 합계에 포함된 실제 종류별 기록으로 찾는다. 커피의 이름·카페인 함량·음료량·수분 합산 선택을 함께 복제한다. 오늘 바로 기록하며 과거에는 양과 시각을 먼저 확인한다.
- H06 Watch에서 최근량 버튼을 위에 배치하고, 다른 섭취 옵션에서 250·500mL, 직접 입력, 내 커피를 연다. 오늘 합계와 수분 목표, 카페인 상한, 마지막 카페인 시각 및 전송 상태는 아래에서 확인한다. H07 저장·되돌리기와 iPhone 전송 대기 흐름을 유지한다.
- Watch 스냅샷의 오늘·어제 합계 자료와 과거 최종 확정량을 별개 필드로 전송한다. 전송 대기 또는 취소 대기 항목은 최근 확정량 추천에서 빠지고, 오래된 스냅샷은 기존 자료에서 찾는다.

실제 화면 및 검증 결과는 승인 시안과 별도로 실제 화면 디자인맵에서 추적한다. 실기기 전송은 물리 Apple Watch와 iPhone의 연결 및 저장·수신·되돌리기 확인이 완료되어야 검증된 것으로 기록한다.

The approved browser prototype is a simulation with synthetic intake. The app entry points are the Life Quick Journal below its hero (L01) and the water-drop button in the idle Watch home toolbar (H01). The Life title and device navigation retain the existing theme and tab hierarchy.

| Surface | Reading order and actions |
|---|---|
| L01 summary | Date, pinned habit rows or compact empty copy, caffeine and water cards, 250 / 500 mL quick actions, manual entry, history, goals and limit. The pinned habit opens its existing record form. |
| Life input and history | Kind, quantity and unit, intake time, then save. The history groups rows by selected day and shows each origin and inclusion state. |
| Life settings and overlap | The user's water goal and optional caffeine upper limit are independent. Compare nearby independently entered records and select the included entries. |
| Watch home and quick entry | Open intake from idle home. Show two 52pt water buttons first, a full-width 44pt coffee entry next, then today's known totals and custom amount/time. Keep undo near the top of confirmation. |
| Watch manual input and transfer | Enter quantity and date/time separately. Confirm local persistence and show waiting, delivered or failed transfer with retry when available. |

## 수분 중심 배치

- L01은 선택한 테마의 배경 위에 물색과 반투명 잔을 사용한다. 빈 잔 옆에는 미기록 상태를 한 번만 쓴다. 목표만 있으면 목표량을 함께 표시한다. 합계만 있으면 값과 물방울을 표시한다. 둘 다 있으면 잔의 수위는 100%에서 멈추고 실제 비율과 합계를 그대로 읽는다.
- 잔 아래 물 버튼은 같은 폭에 최소 높이 56pt, 간격 10pt다. 큰 글씨에서는 세로로 쌓는다. 오늘은 바로 저장하고 과거 날짜는 L14에서 양과 시간을 확인한다. 저장 뒤에는 실행 취소와 필요한 경우 중복 비교가 이어진다.
- 직접 입력과 내역은 44pt 이상으로 두고 카페인 행에 최근 시각, 개인 상한 및 초과 여부를 표시한다. 미설정 문구는 생략한다. L14·L15·L16의 기존 편집과 비교 경로를 유지한다.
- Watch H06은 버튼 사이를 8pt 띄우고 수량과 단위를 한 줄로 묶는다. 합계를 수신하기 전에는 확인 상태를 알린다. H07에서 저장 제목, 양과 시각, 전송 상태, 52pt 되돌리기와 취소 후 빠른 기록으로 돌아가는 버튼이 백업 경고 위에 보이는지 40mm와 46mm에서 확인한다.

[물 기록 전후와 되돌리기 실제 화면](../phone-design-map/actual/water-visual-2026-12-13/index.html) · [기존 입력·이력·설정 화면](../phone-design-map/actual/life-intake-2026-12-13/index.html)

## 커피와 섭취 내역 시안

2026-12-13 [Watch H06·H07과 iPhone L14·L15 연결 시안](../theme-map/themes/dune-coffee-intake.html). [앱에서 촬영한 화면](../phone-design-map/actual/coffee-intake-2026-12-13/index.html)에서 입력과 내역을 확인할 수 있다. 수치는 합성 기록이다.

- H06에서 물과 커피 진입을 나눈다. 커피는 즐겨찾기와 잔 수를 먼저 보여 준다. 반 잔씩 조절하면 한 잔에 저장된 음료량과 카페인 함량을 비례 계산한다. 각 값을 누르면 한 잔 기준으로 바뀐다. 카페인은 5mg씩, 음료량은 25mL씩 조절하고 크라운으로 1단위씩 바꾼다. 처음 사용할 때는 카페인 함량을 확인해야 저장할 수 있다. 음료량만으로 카페인을 추정하지 않는다.
- 40mm에서는 수치 입력란을 한 줄 전체에 두고 그 아래에 증감 단위를 표시한다. 46mm에서는 수치 입력란 양쪽에 증감 버튼을 둔다. 잔 수와 용량은 우선 표시하고 시각과 기록 버튼은 스크롤로 접근할 수 있다.
- 수분 합산은 기본으로 끈다. 켜면 마신 음료량을 수분 합계에 한 번 포함한다. 물을 따로 마신 경우만 물로 추가한다. H07의 되돌리기와 L15의 수정·삭제는 한 음료의 두 값을 함께 처리한다.
- L14는 물의 양과 카페인 함량을 별도로 보관한다. 물 250mL를 적고 카페인을 처음 선택하면 함량은 비어 있고 저장할 수 없다. 다시 전환해도 각 입력값과 음료량, 수분 합산 선택을 유지한다.
- L15는 왼쪽 닫기와 오른쪽 추가를 둔다. 같은 시트 안에서 L14로 이동하면 왼쪽을 시스템 뒤로 가기로 교체하고 오른쪽 완료로 저장한다. 독립적으로 연 추가 화면은 왼쪽 닫기 버튼으로 취소한다. 변경을 버리거나 기록을 삭제하기 전에 확인한다.
- Duo 접힘에서는 시스템의 오른쪽 도구 막대에 같은 동작을 배치한다. 펼칠 때 편집 중인 값과 화면을 유지한다.
- 공용 `Back` 키는 근육 부위인 ‘등’으로 유지한다. 탐색에는 시스템 기호와 전용 접근성 이름을 쓴다. 배경의 원화가 제목과 겹치지 않도록 시트는 단색 표면과 테마 강조색을 쓴다.
- [Apple Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets) · [Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars) · [Icons](https://developer.apple.com/design/human-interface-guidelines/icons)
