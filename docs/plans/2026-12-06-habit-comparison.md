---
topic: Life habit and next-day comparison
date: 2026-12-06
status: implemented
confidence: high
related_solutions: [2026-10-28-life-daily-totals-and-accessibility, 2026-11-06-life-habit-l08]
---

# Life 습관과 다음 날 비교

승인 시안 `comparison`을 Life 주간 리포트에 연결한다. 설정에서 빠른 기록에서 한 날과 안 한 날을 구분해 저장할 수 있는 수동 체크형 습관과 다음 날 수면·컨디션을 고른다. 결과, 비교에 포함된 날짜 목록, 날짜 쌍의 기록 상세는 현재 탭에서 연다.

| 단계 | 영향 파일 | 검증 |
|---|---|---|
| 계산 | `HabitComparison`, `HabitComparisonRecords` | 60일의 시작·끝, 전날 실천일, DST, 그룹별 한 날짜, 5일 경계, 미기록·측정 누락 |
| 데이터 | `HabitLogResolution`, 기존 수면·컨디션 조회 | 관계·별도 조회 병합, 총합 대체, 명시적 안 함, 자동·삭제 표식, 다음 날 실측 0점 |
| 화면 | `LifeView`, `WeeklyHabitReportView`, 비교 상세, Shared 문자열 카탈로그 | 설정, 두 지표의 결과, 표본 부족, 날짜 쌍 상세, 뒤로 이동, 실제 화면 맵 |
| 합성 검증 | `HabitComparisonTests`, `HabitComparisonUITests`, DEBUG seed | 로컬 XCTest와 전용 iPhone, iPad, Duo 접힘·펼침에서 실제 탐색 |

기상일 기준 오늘과 이전 59일을 포함한다. 수면은 기존 날짜 이력의 기상일로, 컨디션은 그날의 최신 유효 스냅샷으로 연결한다. 습관은 그 전날의 사용자 선택 날짜를 사용한다. 달력 일수를 더하고 빼서 하루 길이와 독립적으로 처리한다. 습관과 선택한 측정이 모두 확인된 날짜만 분모에 포함하고 한 그룹이라도 5건 미만이면 평균과 차이를 숨긴다. 분모는 표본 부족 상태에도 진행 수로 표시한다. 저장 방식, 동기화 및 기존 HealthKit 권한을 재사용한다.

빈 기록과 측정 실패를 분리한다. 표본 충족 시 점수 또는 시간의 평균 차이 방향과 표본 수를 표시하고 기록 상세에서 사용한 실천일·기상일과 실제 값을 확인한다. 표본과 관찰된 차이를 표현하고 인과에 대한 설명은 추가하지 않는다.

단위 검사는 `DUNETests/HabitComparisonTests`와 기존 저장 계약의 `DUNETests/LifeLogReplacementTests`를 실행한다. UI는 `DUNEUITests/HabitComparisonUITests/testComparisonShowsPairedDatesAndInsufficientSamples`와 `DUNEUITests/HabitComparisonUITests/testWeeklyReportAvailableWithOlderRecords`를 기기별로 순차 실행한다. 표준 실행기와 저장소 잠금 및 1,200초 deadline을 사용한다. XCTest PNG에서 L01 28일 밖의 기록, L08 진입, L10 설정, L11 결과·부족, L12 날짜 목록, L13 기록 상세를 수집한다. Life iOS 콘텐츠의 iPad·Duo 크기 클래스까지 확인한다.

최초 분기 SHA는 `7f0b9eb3a7e7e4032318f44dd42bcc73778c8233`이다. 최신 `5831a982cfadfb26bacd813a40dabf5e932f7617`을 반영한 뒤 같은 앱·단위 테스트 소스를 확인하고 최신 계획 검증기로 실행 기록을 검증했다. [실제 화면·출처](../design/phone-design-map/actual/habit-comparison-2026-12-06/index.html)
