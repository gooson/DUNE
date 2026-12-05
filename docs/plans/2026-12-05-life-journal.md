---
topic: Life pinned habits and quick journal
date: 2026-12-05
status: approved
confidence: medium
related_solutions: [2026-10-28-life-daily-totals-and-accessibility]
---

# Life 고정 항목과 빠른 기록

승인 보드 journal, habits 경로를 L01 오늘의 실천과 기존 날짜별 이력에 연결한다. Life 히어로 다음에 고정 습관을 두고 얇은 행에서 입력 시트를 연다. 습관 관리와 주간 리포트 경로를 유지한다.

| 단계 | 영향 파일 | 검증 |
|---|---|---|
| 기록 의미 | HabitLogResolution, LifeViewModel, LifeLogReplacementTests | 명시적 안 함과 기존 0 삭제 표식 구분, 원래 합계와 이력 |
| 고정 및 빠른 기록 | LifeView, 새 journal view, LifeHealthKitWorkouts, 지역화 | 고정 저장·재실행, 날짜별 상태·수량, 운동 원천·시각과 미수신 |
| 화면 계약 | Life 레이아웃 맵, 실제 화면 맵, LifeFlowUITests | 소유 iPhone, iPad, Duo 접힘·펼침에서 합성 기록의 화면·이력 확인 |

고정은 기기별 사용자 설정으로 저장하고 습관 UUID로 연결한다. 기존 수량의 날짜별 교체 경로를 재사용한다. 명시적 안 함만 별도 memo로 식별하고 미기록에는 기존 삭제 표식을 쓴다. 이력이 양수 기록이나 건너뜀·미룸과 혼동되지 않아야 한다. 자동 운동은 실제 운동과 출처를 표시하고 수동 입력을 차단한다. 빈 날·생성 전·미래·동일 날짜 재저장·기존 로그·자동 확인 상태를 검사한다. 실제 UI 및 핵심 검증이 통과한 뒤 리뷰, 해결, 문서화, 최종 검토, PR을 진행한다.
