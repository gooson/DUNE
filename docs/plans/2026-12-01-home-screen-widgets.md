---
tags: [widgetkit, scores, workout-plan]
category: plan
topic: Home Screen widgets
date: 2026-12-01
status: approved
confidence: medium
related_solutions: [2026-10-14-preserve-widget-identity-with-configurable-score, 2026-03-08-widget-app-group-file-storage]
---
# 홈 화면의 오늘 점수, 7일 흐름과 운동 계획

기본 위젯의 같은 크기 링과 단일 점수의 고정된 Today 표기를 세 시안에 맞춘다. 기존 위젯의 kind, 구성 의도와 지원 크기는 보존한다. 측정과 무관한 공용 파일 저장 시각을 개별 점수의 날짜로 추정하면 다른 지표까지 오늘 기록으로 보인다.

## 구현 순서와 영향 파일

1. Shared/WidgetScoreData.swift와 DUNE/Data/Services/WidgetDataWriter.swift에서 각 점수의 근거 날짜와 최근 7일 기록을 보존한다. 앱이 가진 실제 값만 저장한다. 같은 날 재계산은 대체하고 날짜를 건너뛴 값은 보간하지 않는다. 기존 파일과 UserDefaults 이전 경로를 읽는다.
2. DUNEWidget/Views, WidgetScoreProvider, SingleMetricWidget과 기존 두 위젯의 진입점을 수정한다. Today는 오늘 지표 중 가장 낮은 점수를 강조한다. Score는 구성된 지표와 날짜별 변화량을 보여준다. 중형 각 지표와 주간 지표에는 해당 앱 상세 링크를 둔다.
3. 주간 운동 계획의 날짜별 템플릿을 앱 그룹에 제한된 범위로 공유한다. DUNEWidgetBundle에 소형·중형 운동표를 등록한다. 운동 준비는 현재 날짜의 실제 템플릿을 앱에서 확인하고 사용자 동작으로 시작한다. 잘못된 링크, 계획 삭제와 자정 경계에서는 주간 계획으로 이동한다.
4. 앱 ContentView, URL 등록, 주간 계획, 점수 상세 화면 진입을 기존 내비게이션에 연결한다. 공유 문자열, DUNE/project.yml과 생성 프로젝트, 레이아웃·테마·실제 화면맵을 동기화한다.

## 대안과 위험

- 위젯이 건강 데이터나 개인 데이터베이스를 직접 조회하는 방식은 확장 프로세스의 접근성과 비용에 의존한다. 앱이 만든 최소 스냅샷을 사용한다.
- 날짜를 모르는 이전 형식은 별도로 취급한다. 전날 또는 오늘 값이 없으면 변화량을 생략한다. 부분 누락·전체 누락·오래된 값·자정 이후·시간대 변경과 템플릿 삭제를 검사한다.
- 점수와 시각은 개인정보로 다룬다. 큰 글씨와 시스템 틴트에서도 상태를 글자로 구별한다. 테마 그림은 상단 장식으로 제한한다.
- 주간 기록은 실제로 계산된 날짜부터 채워진다. 첫 설치나 업그레이드에서 일곱 날을 인위적으로 채우지 않는다.

## 검증 전략

- WidgetScoreDataTests 및 계획/라우팅 관련 테스트로 호환성, 당일 우선순위, 간격과 차이, URL 해석, 계획 변경을 검사한다.
- 해당 브랜치 전용 iOS simulator에서 DUNETests와 DUNEUITests의 위젯·목적지 선택자만 실행한다. WidgetKit 시스템 갤러리의 소형·중형과 대표 대형 및 앱 진입 상태를 확인하고 실제 확보한 캡처만 맵에 기록한다.
- 공식 WidgetKit 문서에 따라 각 위젯에 기본 widgetURL 하나를 두며, 서로 다른 지표는 Link로 연결한다. 전경 Mac 기기나 사용 중인 simulator를 조작하지 않는다.
- PR에는 실제 결과와 잔여 검증을 적고 필수 검증과 CI를 확인한다.
