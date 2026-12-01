---
tags: [widgetkit, app-group, healthkit, privacy, timeline, workout-plan]
date: 2026-12-01
category: solution
status: implemented
related_files: [Shared/WidgetScoreData.swift, Shared/WidgetWorkoutSchedule.swift, Shared/WidgetLinkDestination.swift, DUNE/Data/Services/WidgetDataWriter.swift]
---

# 위젯 점수의 기록 날짜와 운동표의 탭을 일치시키기

## 문제

세 점수가 하나의 파일을 갱신하면 마지막 저장 시각으로 각 지표가 언제 계산됐는지 알 수 없다. 당일 점수가 비는 경우와 건강 데이터 접근 범위가 바뀐 경우에도 이전 기록을 처리하는 방식이 다르다. 운동표에 표시한 루틴은 위젯을 누르기 전에 변경될 수 있다.

## 해결

- 앱에서 지표별 평가 시각을 저장한다. 날짜를 모르는 이전 형식은 그대로 읽고, 일주일의 빈 날짜는 비워 둔다. 오늘 계산된 지표 중 가장 낮은 점수를 대표로 표시한다. 어제와 오늘 양쪽 기록이 있을 때 전날 대비를 계산한다.
- 당일 데이터 누락은 이전 날짜의 기록을 보존한다. 접근 범위가 바뀌면 해당 입력을 사용하는 점수만 삭제한다. 저장 실패에 대비해 처리할 지표를 기록하며, 먼저 시작된 조회가 뒤늦게 끝나도 삭제한 기록을 되살리지 않는다.
- 일주일의 운동표는 날짜, 템플릿 ID, 이름, 첫 종목, 종목 수를 앱 그룹으로 전달한다. 앱은 위젯 URL에 담긴 날짜와 ID를 실제 배정 및 현재 템플릿과 대조한다. 일치하면 준비 화면을 열고 시작 버튼을 제공한다. 변경되거나 삭제된 배정은 오늘의 주간 계획으로 돌아간다.
- 갤러리의 7일 점수 예시는 고정 숫자를 사용한다. 갤러리 샘플과 실제 타임라인을 구별해 개인정보 가림을 적용한다. 앱과 확장에 번들 ID를 보존하는 시뮬레이터 임시 서명이 있어야 설정형 위젯의 스냅샷이 렌더링된다. 실행 파일 이름만 있는 서명에서는 siriactionsd가 AppIntent 요청을 거부하고 갤러리가 placeholder를 표시했다.

## 재발 방지

`WidgetScoreDataTests`, `HealthDataAccessWindowTests`, `WorkoutPlanWidgetTests`와 `WidgetLinkDestinationTests`에서 날짜 경계, 기록 누락, 지연된 조회, 변경된 접근 종류와 운동표 URL을 검사한다. `SystemWidgetDesignTests`는 홈 화면의 시스템 편집 메뉴에서 DUNE을 검색하고 실제 WidgetKit 호스트를 캡처한다. `WidgetNavigationUITests`와 `WidgetPrepareNavigationUITests`는 앱이 받은 링크의 기간과 현재 배정을 검사한다.

[배치 기준](../../design/layout-map/home-screen-widgets.md) · [이전 위젯 식별자 보존](2026-10-14-preserve-widget-identity-with-configurable-score.md)
