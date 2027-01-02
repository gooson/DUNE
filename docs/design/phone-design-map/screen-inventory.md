---
tags: [ios, ipados, iphone-duo, design-system, screen-inventory]
date: 2026-10-12
category: plan
status: draft
---

# 폰 계열 전체 화면 인벤토리

SwiftUI View와 인라인 프레젠테이션 **190개**를 화면 단위로 대조한다. A04·W17·W18은 현재 iOS 앱의 캡처 대상 수에서 제외한다. 차트·카드·버튼 같은 내부 컴포넌트는 별도 화면이 아니다.

## 시작 · 오늘 · 알림 (36)

| ID | 화면 | 진입 | 표시 방식 | 일반 iPhone | iPad | Duo | 코드 |
|---|---|---|---|---|---|---|---|
| T01 | 앱 시작 | 앱 실행 | launch | 앱 시작 · 준비 상태 | 앱 시작 · 준비 상태 | 앱 시작 · 준비 상태 | `DUNE/App/DUNEApp.swift:1197` |
| T02 | iCloud 동기화 동의 | 앱 시작 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Shared/CloudSyncConsentView.swift:3` |
| T03 | 오늘 | 탭 | root | 하단 탭 · 한 열 | 사이드바 · 넓은 콘텐츠 | 외부 한 열 → 내부 확장 | `DUNE/Presentation/Dashboard/DashboardView.swift:4` |
| T04 | 컨디션 상세 | 오늘 점수 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/ConditionScoreDetailView.swift:8` |
| T05 | 누적 스트레스 | 오늘 카드 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/CumulativeStressDetailView.swift:7` |
| T06 | 건강 지표 상세 | 오늘·웰니스 카드 | push/inspector | 상세 push · 선택 상태 | push 또는 선택 상세 inspector | 닫힘 push → 내부 선택 상세 | `DUNE/Presentation/Shared/Detail/MetricDetailView.swift:5` |
| T07 | 전체 데이터 | 지표 상세 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Shared/Detail/AllDataView.swift:4` |
| T08 | 날씨 상세 | 오늘 브리핑 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/WeatherDetailView.swift:5` |
| T09 | 아침 브리핑 | 오늘 카드·자동 표시 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Dashboard/MorningBriefingView.swift:4` |
| T10 | 일간 요약 | 알림·오늘 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/DailyDigestNotificationView.swift:4` |
| T11 | 알림함 | 오늘 도구막대 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/NotificationHubView.swift:161` |
| T12 | 알림 메시지 | 알림함 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/NotificationHubView.swift:782` |
| T13 | 알림 대상 없음 | 알림함 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/NotificationHubView.swift:892` |
| T14 | 운동 기록 없음 | 운동 알림 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Shared/NotificationTargetNotFoundView.swift:4` |
| T15 | 수면 알림 상세 | 수면 알림 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/App/ContentView.swift:558` |
| T16 | 기록 알림 상세 | 개인 기록 알림 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Shared/NotificationPersonalRecordsPushView.swift:3` |
| T17 | 건강 데이터 질문 | 오늘 카드 | inspector | 좁은 폭에서는 시트 | 선택 상세 inspector | 닫힘 시트 → 내부 보조 | `DUNE/Presentation/Dashboard/HealthDataQASheet.swift:3` |
| T18 | 고정 지표 편집 | 오늘 지표 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Dashboard/Components/PinnedMetricsEditorView.swift:3` |
| T19 | 건강 정보 조회 | 오늘 질문·Siri | push/sheet | 정보 유형·기간·한 열 결과 | 넓은 시트·보조 탐색 | 접힘 한 열·펼침 확장 | `DUNE/Presentation/HealthQuery/HealthQueryView.swift:4` |
| T20 | 날짜 선택 | Today 상단 달력 버튼 | sheet | 달력·선택한 날짜 보기 | 월별 달력 시트 | 접힘·펼침 공통 달력 | `DUNE/Presentation/Dashboard/TodayDatePicker.swift:4` |
| T21 | 선택 날짜 요약 | 날짜 선택 | root state | 컨디션·수면·브리핑·운동 | 같은 탭의 요약·상세 | 날짜 유지·폭에 맞춘 행 | `DUNE/Presentation/Dashboard/TodayHistoryView.swift:4` |
| T22 | 측정 근거 | Today 브리핑 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/Components/TodayDailyBriefView.swift:187` |
| T23 | 예정 운동 | Today 브리핑/측정 근거 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/Components/TodayDailyBriefView.swift:279` |
| T24 | 하루 타임라인 | 하루 기록 카드 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/TodayTimelineView.swift:83` |
| T25 | 하루 기록 원본 | 타임라인 행 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/TodayTimelineView.swift:297` |
| T26 | 새 배지 획득 | 알림함·시스템 배지 알림 | cover | 전체 화면 · 한 열 | 중앙 메달 · 가용 높이로 제한 | 접힘 한 열 → 펼침 크기 제한 | `DUNE/Presentation/Dashboard/WorkoutBadgeRevealView.swift:3` |
| T27 | 누적 스트레스 기록 근거 | 누적 스트레스의 시간 선택 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/Components/CumulativeStressDayEvidence.swift:3` |
| T28 | 에너지 잔량 | 오늘 에너지 카드 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/TodayEnergyView.swift:107` |
| T29 | 에너지 입력 상태 | 에너지 잔량 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/TodayEnergyView.swift:403` |
| T30 | 지난 브리핑 | Today·아침 브리핑 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/BriefingArchiveView.swift:3` |
| T31 | 작성 당시 브리핑 | 보관함·선택 날짜 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/BriefingArchiveView.swift:190` |
| T32 | 브리핑 측정 근거 비교 | 작성 당시 브리핑·선택 날짜 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/BriefingArchiveView.swift:278` |
| T33 | 체크인 일정 | Today·보관함·알림 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/CheckInView.swift:126` |
| T34 | 체크인 설정 | 체크인 일정·결과 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/CheckInView.swift:214` |
| T35 | 오늘 체크인 | 체크인 일정·결과 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Dashboard/CheckInView.swift:486` |
| T36 | 체크인 결과 | 오늘 체크인 저장·건너뜀 | state | 현재 흐름 내부 | 세션 내부 | 초안·타이머 유지 | `DUNE/Presentation/Dashboard/CheckInView.swift:656` |

## 활동 · 분석 (31)

| ID | 화면 | 진입 | 표시 방식 | 일반 iPhone | iPad | Duo | 코드 |
|---|---|---|---|---|---|---|---|
| A01 | 활동 | 탭 | root | 하단 탭 · 한 열 | 사이드바 · 넓은 콘텐츠 | 외부 한 열 → 내부 확장 | `DUNE/Presentation/Activity/ActivityView.swift:83` |
| A02 | 운동 준비도 | 활동 점수 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/TrainingReadiness/TrainingReadinessDetailView.swift:8` |
| A03 | 근육 회복 지도 | 활동 회복 카드 | push | 상세 push · 한 열 | 적응형 두 pane | 접힘 후 pane 재배치 | `DUNE/Presentation/Activity/MuscleMap/MuscleMapDetailView.swift:5` |
| A04 | 3D 근육 지도 (현재 진입 경로 없음) | 이전 iOS 근육 상세 | push | iOS 빌드 제외 | iOS 빌드 제외 | iOS 빌드 제외 | `DUNE/Presentation/Activity/MuscleMap/MuscleMap3DView.swift:5` |
| A05 | 주간 운동 통계 | 활동 통계 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/WeeklyStats/WeeklyStatsDetailView.swift:5` |
| A06 | 훈련 볼륨 | 활동 볼륨 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/TrainingVolume/TrainingVolumeDetailView.swift:6` |
| A07 | 운동 종류 상세 | 훈련 볼륨 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/TrainingVolume/ExerciseTypeDetailView.swift:7` |
| A08 | 부상 위험 상세 | 활동 위험 카드 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/InjuryRiskDetail/InjuryRiskDetailView.swift:4` |
| A09 | 주간 운동 리포트 | 활동 리포트 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/WorkoutReportDetail/WorkoutReportDetailView.swift:4` |
| A10 | 개인 기록 | 활동 기록 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/PersonalRecords/PersonalRecordsDetailView.swift:5` |
| A11 | 운동 일관성 | 활동 카드 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/Consistency/ConsistencyDetailView.swift:16` |
| A12 | 운동 구성 | 활동 카드 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/ExerciseMix/ExerciseMixDetailView.swift:5` |
| A13 | 근육 상세 팝오버 | 근육 지도 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Activity/Components/MuscleDetailPopover.swift:6` |
| A14 | 피로도 설명 | 근육 상세 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Activity/Components/FatigueInfoSheet.swift:4` |
| A15 | 피로도 계산 설명 | 회복 지도 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Activity/Components/FatigueAlgorithmSheet.swift:5` |
| A16 | 볼륨 계산 설명 | 회복 지도 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Activity/Components/VolumeAlgorithmSheet.swift:5` |
| A17 | 개인 기록 설명 | 활동 기록 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Activity/Components/PersonalRecordsInfoSheet.swift:4` |
| A18 | 일관성 설명 | 활동 카드 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Activity/Components/ConsistencyInfoSheet.swift:4` |
| A19 | 운동 구성 설명 | 활동 카드 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Activity/Components/ExerciseMixInfoSheet.swift:4` |
| A20 | 추천 장비 정보 | 추천 운동 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Activity/Components/SuggestedWorkoutSection.swift:601` |
| A22 | 권장 운동량 범위 | 활동 오늘 운동량 통합 상세 | state | 동일 상세의 하단 섹션 · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/DailyWorkoutLoadView.swift:334` |
| A23 | 운동별 기여 | 활동 오늘 운동량 통합 상세 | state | 동일 상세의 상단 섹션 · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/DailyWorkoutLoadView.swift:431` |
| A24 | 운동 원본 세트 | A03 근육 지도 · 운동별 기록 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/MuscleMap/A03MuscleEvidenceViews.swift:422` |
| A25 | 운동 경쟁 | 활동 경쟁 카드 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/Competition/CompetitionHubView.swift:47` |
| A26 | 운동 경쟁 순위와 지난 결과 | 운동 경쟁 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/Competition/CompetitionRankingView.swift:3` |
| A27 | 운동 경쟁 순위 상세 | 운동 경쟁 순위 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/Competition/CompetitionRankingView.swift:217` |
| A28 | 운동 경쟁 점수 근거 | 운동 경쟁 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/Competition/CompetitionScoreView.swift:108` |
| A29 | 운동 경쟁 설정 | 운동 경쟁 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/Competition/CompetitionConsentView.swift:3` |
| A30 | 운동 경쟁 참여 동의 | 운동 경쟁 설정 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/Competition/CompetitionConsentView.swift:26` |
| A31 | 활동 링 기록 | A01 활동 링 또는 배지 상세 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/ActivityRingRecordsView.swift:162` |
| A32 | 활동 링 배지 | A01 활동 링 배지 또는 도감 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Activity/ActivityRingBadgesView.swift:3` |

## 운동 · 계획 · 기록 (33)

원래 대기열 W34는 W13 생성 Form 내장 AI 상태이며 별도 화면으로 세지 않습니다. [배치 계약](../layout-map/ai-workout-builder-w34.html)을 따릅니다.

| ID | 화면 | 진입 | 표시 방식 | 일반 iPhone | iPad | Duo | 코드 |
|---|---|---|---|---|---|---|---|
| W01 | 운동 목록 | 활동 최근 운동 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Exercise/ExerciseView.swift:10` |
| W02 | 운동 선택 | 활동 추가·운동 시작 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/ExercisePickerView.swift:9` |
| W03 | 운동 정보 | 운동 선택·추천 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/ExerciseDetailSheet.swift:3` |
| W04 | 맞춤 운동 생성 | 운동 선택 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/CreateCustomExerciseView.swift:4` |
| W05 | 운동 시작 설정 | 운동 선택 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/ExerciseStartView.swift:6` |
| W06 | 근력 운동 중 | 운동 시작 | push | 상세 push · 한 열 | 넓은 폭: 기록 + 입력 병렬 | 닫힘 한 열 → 내부 병렬 | `DUNE/Presentation/Exercise/WorkoutSessionView.swift:9` |
| W07 | 세트 휴식 | 운동 중 | state | 현재 흐름 내부 | 세션 내부 | 초안·타이머 유지 | `DUNE/Presentation/Exercise/Components/RestTimerView.swift:3` |
| W08 | 세트 RPE | 운동 중 | state | 현재 흐름 내부 | 세션 내부 | 초안·타이머 유지 | `DUNE/Presentation/Exercise/Components/SetRPEPickerView.swift:4` |
| W09 | RPE 도움말 | 강도 입력 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/RPEHelpSheet.swift:4` |
| W10 | 운동 완료 | 근력·복합 운동 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/WorkoutCompletionSheet.swift:13` |
| W11 | 운동 공유 | 운동 완료·기록 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/ShareImageSheet.swift:10` |
| W12 | 운동 템플릿 목록 | 운동 도구막대 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Exercise/Components/WorkoutTemplateListView.swift:4` |
| W13 | 템플릿 편집 | 템플릿·추천 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/CreateTemplateView.swift:13` |
| W14 | 템플릿 운동 선택 | 템플릿 편집 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/CreateTemplateView.swift:551` |
| W15 | 주간 운동 계획 | 템플릿 목록 | push | 상세 push · 한 열 | 적응형 두 pane | 접힘 후 pane 재배치 | `DUNE/Presentation/Exercise/WeeklyWorkoutPlanView.swift:4` |
| W16 | 템플릿 운동 세션 | 템플릿 시작 | cover | 전체 화면 흐름 | 전체 화면 흐름 | 촬영·세션 상태 유지 | `DUNE/Presentation/Exercise/TemplateWorkoutContainerView.swift:16` |
| W17 | 템플릿 운동 (현재 진입 경로 없음) | 템플릿 세션 | state | 현재 흐름 내부 | 세션 내부 | 초안·타이머 유지 | `DUNE/Presentation/Exercise/TemplateWorkoutView.swift:6` |
| W18 | 운동 순서 변경 (현재 진입 경로 없음) | 템플릿 운동 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/ExerciseReorderSheet.swift:5` |
| W19 | 복합 운동 설정 | 운동 추가 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/CompoundWorkoutSetupView.swift:12` |
| W20 | 복합 운동 선택 | 복합 운동 설정 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/CompoundWorkoutSetupView.swift:151` |
| W21 | 복합 운동 중 | 복합 운동 설정 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Exercise/CompoundWorkoutView.swift:4` |
| W22 | 다음 운동 전환 | 복합·템플릿 운동 | state | 현재 흐름 내부 | 세션 내부 | 초안·타이머 유지 | `DUNE/Presentation/Exercise/Components/ExerciseTransitionView.swift:5` |
| W23 | 유산소 시작 설정 | 운동 선택 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/CardioSession/CardioStartSheet.swift:5` |
| W24 | 유산소 운동 중 | 유산소 시작 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Exercise/CardioSession/CardioSessionView.swift:5` |
| W25 | 유산소 완료 | 유산소 운동 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Exercise/CardioSession/CardioSessionSummaryView.swift:5` |
| W26 | 운동 기록 목록 | 운동 목록·활동 | push/sheet | 운동 상세에서는 시트 · 기타 진입은 push | 상세 콘텐츠 | 좁은 자세에서 시트 | `DUNE/Presentation/Exercise/ExerciseHistoryView.swift:5` |
| W27 | DUNE 운동 기록 상세 | 운동 기록 | push/sheet/inspector | 운동 목록에서는 시트 · 기타 진입은 push | 운동 목록 선택 상세 패널 | 접힘 시트 · 펼침 상세 패널 | `DUNE/Presentation/Exercise/ExerciseSessionDetailView.swift:5` |
| W28 | HealthKit 운동 상세 | 활동 최근 운동 | push/sheet/inspector | 운동 목록에서는 시트 · 기타 진입은 push | 운동 목록 선택 상세 패널 | 접힘 시트 · 펼침 상세 패널 | `DUNE/Presentation/Exercise/HealthKitWorkoutDetailView.swift:5` |
| W29 | 운동 분류 관리 | 운동 목록 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Exercise/Components/UserCategoryManagementView.swift:5` |
| W30 | 운동 분류 편집 | 분류 관리 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/Components/UserCategoryManagementView.swift:113` |
| W31 | 마지막 세트 선택 | 운동 중 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/WorkoutSessionView.swift` |
| W32 | 운동 분석 시트 | 운동 중 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/WorkoutSessionView.swift` |
| W33 | 운동 이름 편집 | 운동 기록 상세 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Exercise/HealthKitWorkoutDetailView.swift` |

## 웰니스 · 수면 · 신체 (25)

| ID | 화면 | 진입 | 표시 방식 | 일반 iPhone | iPad | Duo | 코드 |
|---|---|---|---|---|---|---|---|
| H01 | 웰니스 | 탭 | root | 하단 탭 · 한 열 | 사이드바 · 넓은 콘텐츠 | 외부 한 열 → 내부 확장 | `DUNE/Presentation/Wellness/WellnessView.swift:4` |
| H02 | 웰니스 점수 상세 | 웰니스 점수 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Wellness/WellnessScoreDetailView.swift:8` |
| H03 | 수면 예측 | 웰니스 수면 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Wellness/SleepPredictionDetail/SleepPredictionDetailView.swift:4` |
| H04 | 지표 비교 | 웰니스 도구막대 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Wellness/MetricComparisonView.swift:5` |
| H05 | 신체 기록 입력·수정 | 웰니스 추가·이력 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/BodyComposition/BodyCompositionFormSheet.swift:3` |
| H06 | 신체 기록 이력 | 웰니스 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Wellness/BodyHistoryDetailView.swift:5` |
| H07 | 자세 기록 열기 | 웰니스 최근 자세 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Wellness/WellnessView.swift:801` |
| H08 | 부상 기록 입력·수정 | 웰니스 추가·이력 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Injury/InjuryFormSheet.swift:3` |
| H09 | 부상 이력 | 웰니스 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Injury/InjuryHistoryView.swift:5` |
| H10 | 부상 기록 상세 | 부상 이력 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Injury/InjuryHistoryView.swift:238` |
| H11 | 부상 통계 | 부상 이력 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Injury/InjuryStatisticsView.swift:5` |
| H12 | 수면 부족 설명 | 수면 카드 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Sleep/SleepDebtInfoSheet.swift:4` |
| H13 | 중간 각성 설명 | 수면 상세 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Sleep/Components/WASOInfoSheet.swift:4` |
| H14 | 심박 회복 설명 | 운동·웰니스 지표 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Shared/Extensions/HeartRateRecovery+View.swift:67` |
| H15 | 웰니스 기록 범위 | H01 측정 기록의 28일 기록 범위 또는 신체 나이 Beta 카드 | push · sheet | 네 지표의 날짜별 기록 범위 · Beta 진입 시 계산 상세 | 읽기 폭 중앙 정렬 | 외부·내부 같은 순서 | `DUNE/Presentation/Wellness/WellnessRecordCoverageView.swift` |
| H16 | 지표 측정 내역과 출처 | H15 선택일 기록 또는 기록 목록 | push | 선택일 상태·측정값·기록 목록·측정 출처 | 읽기 폭 중앙 정렬 | 외부·내부 같은 순서 | `DUNE/Presentation/Wellness/WellnessRecordCoverageView.swift` |
| H17 | 지난밤 수면 | H01 최근 수면 | push | 단계·시각·구간 선택 | 읽기 폭 중앙 정렬 | 외부·내부 같은 순서 | `DUNE/Presentation/Sleep/NightSleepDetailView.swift:44` |
| H18 | 오늘 밤 계획 | H01 최근 수면·H17 | push | 수면 목표·취침·알림 | 읽기 폭 중앙 정렬 | 외부·내부 같은 순서 | `DUNE/Presentation/Sleep/NightlyBedtimePlanView.swift:10` |
| H19 | 취침 계획 편집 | H18 계획 변경 | sheet | 기상 목표·알림 간격·저장 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Sleep/NightlyBedtimePlanView.swift:370` |
| H20 | 인바디 결과 가져오기 | H01 신체 변화 · 추가 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/BodyComposition/InBodyImportSheet.swift:9` |
| H21 | 인바디 측정 결과 | H01 최근 인바디 · H06 신체 기록 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/BodyComposition/InBodyReportDetailView.swift:5` |
| H22 | 인바디 추이 | H21 추이 보기 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/BodyComposition/InBodyReportDetailView.swift:1074` |
| H23 | 신체 지표별 추이 | H06 지표별 변화 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Wellness/BodyHistoryDetailView.swift:851` |
| H24 | 개별 신체 측정 상세 | H06·H23 측정 기록 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Wellness/BodyHistoryDetailView.swift:468` |
| H25 | 영양·혈당 상세 | H01 영양 카드 | sheet | 날짜·하루/7일·점수 대기·혈당·출처 | 읽기 폭 중앙 정렬 | 외부·내부 같은 순서 | `DUNE/Presentation/Wellness/MealNutritionSection.swift` |

## 자세 · 촬영 (13)

| ID | 화면 | 진입 | 표시 방식 | 일반 iPhone | iPad | Duo | 코드 |
|---|---|---|---|---|---|---|---|
| P01 | 자세 촬영 | 웰니스·자세 이력 | cover | 전체 화면 흐름 | 전체 화면 흐름 | 촬영·세션 상태 유지 | `DUNE/Presentation/Posture/PostureCaptureView.swift:6` |
| P02 | 실시간 자세 분석 | 웰니스 추가 | cover | 전체 화면 흐름 | 전체 화면 흐름 | 촬영·세션 상태 유지 | `DUNE/Presentation/Posture/RealtimePostureView.swift:6` |
| P03 | 교정 운동 선택 | 실시간 자세 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Posture/Components/ExercisePickerSheet.swift:5` |
| P04 | 자세 분석 결과 | 자세 촬영 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Posture/PostureResultView.swift:5` |
| P05 | 자세 이력 | 웰니스 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Posture/PostureHistoryView.swift:4` |
| P06 | 자세 기록 상세 | 자세 이력 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Posture/PostureDetailView.swift:4` |
| P07 | 자세 대칭 상세 | 자세 기록 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Posture/PostureSymmetryView.swift:4` |
| P08 | 자세 전후 비교 | 자세 이력 | push | 상세 push · 한 열 | 적응형 두 pane | 접힘 후 pane 재배치 | `DUNE/Presentation/Posture/PostureComparisonView.swift:3` |
| P09 | 운동 세트 분석 | 실시간 자세·운동 기록 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Posture/ExerciseFormReportView.swift:7` |
| P10 | 반복 리플레이 | 운동 세트 분석 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Posture/FormRepReplayView.swift:6` |
| P11 | 운동 폼 분석 이력 | 실시간 자세 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Posture/ExerciseFormReportView.swift:460` |
| P12 | 운동 폼 분석 저장 | 운동 세트 분석 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Posture/ExerciseFormReportView.swift:513` |
| P13 | 바벨 측정 보정 | 운동 세트 분석·바벨 경로 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Posture/FormRepReplayView.swift:376` |

## 라이프 · 습관 (39)

| ID | 화면 | 진입 | 표시 방식 | 일반 iPhone | iPad | Duo | 코드 |
|---|---|---|---|---|---|---|---|
| L01 | 라이프 | 탭 | root | 날짜 아래 [고정 습관](actual/life-habit-pins-2026-12-23/index.html), [카페인·수분 빠른 기록](actual/life-intake-trends-2026-12-23/index.html), [식사 기록과 추이](actual/life-meal-history-2027-01-02/index.html) | 사이드바 · 넓은 콘텐츠 | 외부 한 열 → 내부 확장 | `DUNE/Presentation/Life/LifeView.swift:77` |
| L02 | 습관 추가·수정 | 라이프·관리 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/HabitFormSheet.swift:3` |
| L03 | 습관 템플릿 | 라이프 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/HabitTemplateSheet.swift:3` |
| L04 | 습관 관리 | 라이프 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Life/HabitManagementView.swift:4` |
| L05 | 습관 이력 | 라이프 카드 | inspector | 좁은 폭에서는 시트 | 선택 상세 inspector | 닫힘 시트 → 내부 보조 | `DUNE/Presentation/Life/LifeView.swift:1357` |
| L06 | 관리 중 습관 이력 | 습관 관리 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/HabitManagementView.swift:266` |
| L07 | 습관 히트맵 상세 | 라이프 분석 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Life/HabitHeatmapDetailView.swift:3` |
| L08 | 주간 습관 리포트 | 라이프 분석 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Life/WeeklyHabitReportView.swift:3` |
| L09 | 지난 날짜 습관 기록 | 라이프·습관 이력 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/HabitPastRecordSheet.swift:3` |
| L10 | 습관과 다음 날 비교 설정 | 라이프 주간 리포트 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Life/HabitComparisonView.swift:5` |
| L11 | 습관 비교 결과 | 습관 비교 설정 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Life/HabitComparisonView.swift:116` |
| L12 | 비교한 날짜 | 습관 비교 결과 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Life/HabitComparisonView.swift:281` |
| L13 | 비교에 사용한 기록 | 비교한 날짜 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Life/HabitComparisonView.swift:319` |
| L14 | 섭취 추가·수정 | Life 빠른 기록·이력 | sheet | 양과 시각 폼 | 중앙 시트 | 외부·내부 시트 | `DUNE/Presentation/Life/LifeIntakeSection.swift` |
| L15 | 섭취 이력 | Life 빠른 기록 | sheet | 날짜별 목록 | 중앙 시트 | 외부·내부 시트 | `DUNE/Presentation/Life/LifeIntakeSection.swift` |
| L16 | 물 목표와 카페인 상한 | Life 빠른 기록 | sheet | 목표와 상한 폼 | 중앙 시트 | 외부·내부 시트 | `DUNE/Presentation/Life/LifeIntakeSection.swift` |
| L17 | 겹치는 섭취 비교 | Life 빠른 기록·섭취 이력 | sheet | 섭취 시각·양·출처 | 중앙 시트 | 외부·내부 시트 | `DUNE/Presentation/Life/LifeIntakeSection.swift` |
| L18 | 세계 공통 배지 컬렉션 | L23 기념일 탭 | state | 연도·세계/국가·획득 필터·적응형 격자 | 넓은 배지 격자 | 외부·내부 선택 유지 | `DUNE/Presentation/Life/SeasonalMissionHubView.swift:3` |
| L19 | 국가별 컬렉션 탐색 | L18 국가 탭 | state | 국가 검색·대륙·관심 국가 | 넓은 검색 결과 | 외부·내부 검색·선택 유지 | `DUNE/Presentation/Life/SeasonalMissionHubView.swift` |
| L20 | 국가별 배지 컬렉션 | L19 국가 | push | 관심 국가·에디션·배지 격자 | 넓은 배지 격자 | 외부·내부 선택 유지 | `DUNE/Presentation/Life/SeasonalMissionHubView.swift` |
| L21 | 기념일 미션 상세 | L18/L20 배지 | push | 배지·미션 기간·진행·획득 기록 | 중앙 상세 콘텐츠 | 외부·내부 스크롤 유지 | `DUNE/Presentation/Life/SeasonalMissionDetailView.swift:3` |
| L22 | 기념일 배지 공개 | L21 획득 배지 | sheet | 배지·에디션·획득 기록 | 중앙 시트 | 외부·내부 시트 | `DUNE/Presentation/Life/SeasonalMissionDetailView.swift` |
| L23 | 통합 배지 컬렉션 | T03·A01·L01 배지 카드 | push | 전체 획득순·운동 기록의 획득일 자동 복원·종류별 탭 | 넓은 격자 | 외부·내부 선택 유지 | `DUNE/Presentation/Life/SeasonalMissionHubView.swift` |
| L24 | 운동 배지 컬렉션 | L23 운동 탭·A10 개인 기록 | state | 종목 메달·누적 목표 원화, 최신 기록·기록일·진행도·획득/잠김 필터 | 넓은 격자·목표 순서 | 외부·내부 스크롤 유지 | `DUNE/Presentation/Life/SeasonalMissionHubView.swift` |
| L25 | 운동 배지 상세 | L23/L24 운동 배지 | push | 원화·현재 최고 기록·최초 획득 기록·운동 상세·계단 시간과 층수·조건·공유 | 메달·기록 2열 | 외부·내부 스크롤 유지 | `DUNE/Presentation/Life/SeasonalMissionHubView.swift` |
| L26 | 배지 이미지 공유 | L18/L20/L21/L23/L24/L25 공유 | sheet | 별의 왕관·명예의 전당·기본 포스터, 피드/스토리, 테마, 날짜·QR, 전체 이미지 공유·원본 크기 | 중앙 시트 | 외부·내부 시트 | `DUNE/Presentation/Exercise/Components/ShareImageSheet.swift` |
| L27 | 식사 추가·수정 | L01 식사 카드 | sheet | 음식·분량·개수 증감/시각/저장·삭제 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/MealEditorSheet.swift` |
| L28 | 음식 찾기 | L27 | sheet | 최근 기록 우선 검색/즐겨찾기/카탈로그 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/MealFoodSearchSheet.swift` |
| L29 | 음식과 분량 | L27·L28 | sheet | 출처/개당 무게/개수·g 전환/영양 기준/확인 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/MealEditorSheet.swift` |
| L30 | 식사·영수증·영양표·바코드 인식 | L27 | sheet | [가로 타일과 촬영 대체 경로](actual/meal-source-2027-01-02/index.html) · 사진 선택/영수증 메뉴 포함·제외/추천 식품/분량 검토/복귀 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Nutrition/MealCaptureSheet.swift` |
| L31 | 식품 DB | L28 | sheet | 기본·선택 팩/설치·삭제 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/MealFoodSearchSheet.swift` |
| L32 | 건강 앱 영양 가져오기 | L01 | sheet | 출처/중복 후보/가져오기 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/MealHealthSheets.swift` |
| L33 | 건강 앱 동기화 | L01 | sheet | 저장·삭제 대기/재시도 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/MealHealthSheets.swift` |
| L34 | 수분 섭취 추이 | L01 수분 카드 | sheet | 7·30·90일, 선택일, 목표·평균·최근량·내역 | 넓은 그래프·내역 병렬 | 접힘 한 열·펼침 병렬 | `DUNE/Presentation/Life/LifeIntakeSection.swift:490` |
| L35 | 카페인 섭취 추이 | L01 카페인 카드 | sheet | 7·30·90일, 선택일, 상한·평균·최근 시각·내역 | 넓은 그래프·내역 병렬 | 접힘 한 열·펼침 병렬 | `DUNE/Presentation/Life/LifeIntakeSection.swift:490` |
| L36 | 배지 시리즈 | 도감 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Life/BadgeUniverseViews.swift:503` |
| L37 | 도감 배지 상세 | 도감 또는 활동 링 배지 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Life/BadgeUniverseViews.swift:553` |
| L38 | 도감 필터 | 도감 | sheet | 화면 내 시트 | 시트 · 보조 패널 | 닫힘/내부 시트 | `DUNE/Presentation/Life/BadgeUniverseViews.swift:351` |
| L39 | 식사 날짜 선택 | L01 식사 달력 | sheet | 날짜 선택·완료 | 달력 시트 | 달력 시트 | `DUNE/Presentation/Life/LifeMealSection.swift` |

## 설정 · 기타 (13)

| ID | 화면 | 진입 | 표시 방식 | 일반 iPhone | iPad | Duo | 코드 |
|---|---|---|---|---|---|---|---|
| S01 | 설정 | 오늘 도구막대 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Settings/SettingsView.swift:5` |
| S02 | 운동 기본값 목록 | 설정 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Settings/Components/ExerciseDefaultsListView.swift:6` |
| S03 | 운동 기본값 편집 | 운동 기본값 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Settings/Components/ExerciseDefaultEditView.swift:6` |
| S04 | 선호 운동 | 설정 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Settings/Components/PreferredExercisesListView.swift:5` |
| S05 | 새 소식 | 오늘·설정·앱 시작 | push/sheet | 상세 push 또는 시트 | 상세 push 또는 시트 | push 또는 시트 · 상태 유지 | `DUNE/Presentation/WhatsNew/WhatsNewView.swift:8` |
| S06 | 새 기능 상세 | 새 소식 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/WhatsNew/WhatsNewView.swift:151` |
| S07 | 운동 분석 별도 창 | iPad 운동 중 | window | 운동 분석 시트로 대체 | 별도 읽기 전용 창 | 운동 분석 시트로 대체 | `DUNE/App/DUNEApp.swift:1150` |
| S08 | 앱 아이콘 선택 | 설정 → 외관 → 앱 아이콘 | push | 3개 형태·시작 화면 미리보기 | 한 열 Form | 선택·스크롤 유지 | `DUNE/Presentation/Settings/AppIconPickerView.swift:3` |
| S09 | 카드 이미지 미리보기 | 오늘·활동·웰니스·라이프 카드와 기간별 기록 상세 | sheet | 이미지·옵션·공유, 기간 기록의 A 기록 전체·B 그래프 중심 | 가운데 시트 · 시스템 공유 팝오버 | 같은 시트 · 스크롤 지원 | `DUNE/Presentation/Shared/HeroShare/HeroSharePreview.swift` |
| S10 | 이전 버전 새 소식 | 새 소식 → 이전 버전 | push | 버전 인라인 펼치기 | 버전 인라인 펼치기 | 접힘·펼침 상태에서 버전 및 상세 탐색 | `DUNE/Presentation/WhatsNew/WhatsNewView.swift:121` |
| S11 | 설정 카테고리 상세 | 설정 또는 건강 지표 상세 | push | 상세 push · 한 열 | 상세 콘텐츠 | 선택·스크롤 유지 | `DUNE/Presentation/Settings/SettingsDetailView.swift:5` |
| S12 | TestFlight 진단 | 설정 → 진단 (TestFlight) | push | 진단 상세 · 한 열 | 설정 상세 열 | 접힘 한 열 · 펼침 상세 열 | `DUNE/Presentation/Settings/SiriDiagnosticsView.swift:266` |
| S13 | 러닝 안내 목소리 | 설정 → 운동 설정 → 안내 목소리 | push | 선택 이름·파형·개별 재생 | 설정 상세 열의 음성 목록 | 접힘 한 열 · 펼침 상세 열 | `DUNE/Presentation/Settings/SettingsDetailView.swift` |
