---
tags: [cardio, workout-history, healthkit, swiftui]
date: 2026-12-05
category: plan
status: implemented
---

# 유산소 상세와 종목별 지표 순서

승인된 Bevel 흐름의 `cardiodetail`을 Activity 운동 이력에서 제공한다. 러닝은 거리·평균 페이스·심박·누적 고도, 자전거는 거리·평균 속도·심박·누적 고도, 계단은 층수·머신 평균/최고 레벨·심박을 기록에 있는 순서대로 표시한다. 편집기는 선택한 종목의 첫 지표를 저장하며 재진입과 앱 재실행에서 복원하고 기본 순서도 저장할 수 있다.

## 배치와 구현

1. W27 기록 상세 및 W28 건강 앱 운동 상세의 공용 유산소 읽기 컴포넌트를 헤더 바로 아래 배치한다. 기존 제목 편집, 운동 지도, 세트, 심박 회복, 날씨 및 탭 구조를 유지한다.
2. Domain에서 종목별 지표 기본 배열, 운동 구간과 집계, 레거시/잘못된 선호 값의 복구를 정의한다. Data의 HealthKit 서비스는 해당 운동에 연결된 거리 샘플과 운동 이벤트만 읽고 기존 루트/심박 소스를 재사용한다. 운동 요약을 구간으로 분배하지 않는다.
3. 스플릿·인터벌 행을 눌러 상세를 펼친다. 실제 패널이 넓으면 거리·시간·페이스/속도·심박을 표로 정렬하고 좁거나 접근성 글자 크기에서는 읽기 순서대로 줄을 쌓는다. W27/W28 [배치 계약](../design/layout-map/cardio-details.md)에 맞춘다.
4. 편집 시트에서 첫 지표를 고르거나 기본 순서를 선택한 후 저장한다. 종목별 AppStorage에는 식별자만 기록하고 기록에 해당 시계열이 없으면 요약 지표 또는 사용 가능한 다음 차트를 표시한다.

## 검증

- Unit `DUNETests/CardioWorkoutDetailTests`에서 종목 격리와 기본 복구, 반올림 전 스플릿 경계, 마지막 부분 구간, 일시 정지와 누락 심박을 확인한다.
- UI `DUNEUITests/CardioWorkoutDetailUITests`에서 가상 러닝을 Activity에서 열고 구간 확장, 시트 취소, 순서 저장, 다른 러닝과 앱 재실행 후 복원, 자전거/계단의 기본 순서를 확인한다. iPad와 Duo는 실제 패널 너비에 따른 구간 열 배치를 확인한다.
- W27/W28 변경 상태의 새 PNG 및 접근성 증거로 실제 디자인맵을 갱신한다. Watch 화면 코드는 변경 범위에 포함되지 않는다.
- 실행기 deadline 1,200초, worktree 전용 기기, 저장소 simulator 직렬화, 증분 빌드 사용. UI 범위 판정기의 출력은 실제 PR base를 기준으로 보존한다.

## 경계 조건

과거 요약만 있는 기록에는 빈 상태를 표시한다. GPS 단절을 건너뛰며, 심박 샘플을 초과 기간으로 외삽하지 않는다. 기록의 출처와 HealthKit 권한은 기존 읽기 경로를 따른다. 선호는 현재 설치의 설정이고 원본 운동 값을 수정하지 않는다.

[Apple HealthKit 운동 이벤트](https://developer.apple.com/documentation/healthkit/hkworkoutevent) · [Apple HealthKit 연결 샘플](https://developer.apple.com/documentation/healthkit/adding-samples-to-a-workout)

## 실행 결과

- iPhone 18 Pro에서 지표 순서 취소·저장, 다른 러닝 기록 및 앱 재실행 후 복원, 기본값 복귀, 최대 글씨 및 구간 펼침·접힘을 확인했다. 계단 레벨과 자전거 구간 조회 오류도 확인했다.
- iPad Pro 13-inch에서 구간 열 배치를 확인했다. Duo는 접힘에서 318pt 한 열, 펼침에서 363pt 표를 확인했다. 첫 Duo 접힘 실행의 판정이 외부 스크롤 너비를 비교해 실패했다. 판정을 카드 콘텐츠 너비로 보정한 후 접힘과 펼침에서 각각 통과했다.
- iOS CI 결과 묶음에서 유산소 구간 단위 테스트 9건, 건강 앱 운동 상세 뷰 모델 테스트 7건의 통과를 확인했다. 실행 커밋과 PNG 원본은 [실제 화면 갤러리](../design/phone-design-map/actual/cardio-details-2026-12-05/index.html)에 기록했다. [iOS 단위 테스트 실행](https://github.com/gooson/DUNE/actions/runs/47424019469/job/145360317110)
