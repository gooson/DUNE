# 배지 컬렉션

2026-12-21 사용자 승인 Astra 시안. 합성 획득 이력과 수치가 사용된 시안이다.

![진입과 통합 컬렉션, 운동 배지 상세](assets/unified-badge-collection/entry-collection-detail.png)
![개인 기록 진입 및 운동 탭, 획득일 미확인](assets/unified-badge-collection/workout-dark.png)
![Life 진입 및 기념일 탭](assets/unified-badge-collection/seasonal.png)

- Today, Activity, Life의 기존 미션 카드는 배지 컬렉션과 진행 중 미션을 각각 여는 영역으로 구성한다.
- 개인 기록 보상 진행도의 배지 목록에서도 운동 탭으로 이동한다.
- 전체는 획득 배지 통합 목록, 운동은 종목별 메달과 누적 목표, 기념일은 연도와 세계/국가별 컬렉션이다.
- 운동 배지 날짜가 없으면 획득일 미확인으로 표시한다. 날짜나 달성 값을 추정하지 않는다.
- 운동 기록을 복원하는 동안에도 이미 표시한 최신 기록과 기록일을 유지한다. 아직 값이 없는 메달은 기록값 행의 공간을 확보한다. 계단의 최근 기록 출처는 실제 최근 기록을 표시할 때만 보이고, 최고 기록은 종목명·기록값·날짜를 연속으로 배치한다. 출처를 위해 필요한 높이는 최고 기록의 날짜 아래에서 확보한다. 각 행의 메달은 상단을 정렬하고, 잠긴 누적 목표의 조건과 진행값은 같은 영역을 사용한다.
- 세부 화면과 상위 화면은 선택한 테마와 탭 navigation stack을 따른다. Compact/regular에서는 가용 폭과 Dynamic Type에 맞춰 그리드를 배치한다.

사용자 추가 승인으로 컬렉션과 획득 배지 상세 오른쪽 상단에 공유 버튼을 둔다. 기존 이미지 공유 시트에서 Feed·Story, 테마·밝기와 날짜 옵션을 사용한다. 개인 배지는 기존 메달을 크게 표시하고, 컬렉션 이미지에는 대표 획득 배지와 전체/추가 개수를 표시한다. 날짜는 기본 비활성이고 획득일 미확인 배지에는 표시 가능한 날짜가 없는 상태를 유지한다. 잠긴 배지에 공유 버튼이 나타나지 않는다.

[실제 앱 캡처와 기기별 검증](../phone-design-map/actual/unified-badge-collection-2026-12-21/index.html)

[기록 갱신 안정화 실제 화면 및 기기별 검증](../phone-design-map/actual/workout-badge-grid-stability-2026-12-22/index.html)
