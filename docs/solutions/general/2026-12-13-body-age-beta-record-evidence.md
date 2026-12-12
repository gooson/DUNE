---
tags: [healthkit, wellness, research, accessibility]
category: general
date: 2026-12-13
severity: important
related_files:
  - DUNE/Domain/Models/WellnessRecordCoverage.swift
  - DUNE/Data/HealthKit/WellnessRecordCoverageLoader.swift
  - DUNE/Presentation/Wellness/WellnessRecordCoverageView.swift
---

# 신체 나이 연구 화면에서 입력 상태와 추정값을 분리한다

## 문제

Apple 건강의 일별 걸음 수에는 하루 착용 여부가 함께 오지 않는다. 7일 중 조회가 실패하거나 표본이 부족한 날이 있으면 같은 사람의 값이 기록 상태만으로 움직일 수 있다. 웰니스 진입점과 상세가 따로 같은 값을 다시 읽을 경우 늦게 완료한 이전 요청이 권한 변경 이후의 결과를 덮을 수 있다.

## 해결

- 웰니스 H01과 H15는 하나의 연구 세션을 공유한다. 새 요청만 결과를 반영한다. 생년월일 읽기 권한을 상세에서 요청하며 생년월일과 결과를 저장하거나 전송하지 않는다.
- 어제까지 완료된 7일의 걸음 합계와 유효한 Apple Watch 심박 기록이 있는 시간대를 대조한다. 시간대 수는 직접 측정한 착용시간이 아니다. 조회 실패는 기록 부재와 분리한다. 연구 모델이나 필수 입력이 없으면 만 나이와 기록 상태만 표시한다.
- 날짜별 행에는 사용 여부와 해당 입력의 상태를 표시한다. 펼치기 버튼과 날짜 행을 형제 뷰로 둘 때 버튼의 접근성 식별자가 펼친 날짜 행에 전파되지 않는다.
- 모델 계수는 외부 연구 설정에서 받는다. 공개 저장소와 배포 빌드에는 상업 이용 허가가 확인되지 않은 계수를 포함하지 않는다. [MoveIt! Age 원 논문](https://pmc.ncbi.nlm.nih.gov/articles/PMC12972362/)

## 개발 빌드에서 확인하기

Xcode의 DUNE Debug 실행 스킴에 `DUNE_BODY_AGE_RESEARCH=1`을 설정한다. 사용할 권한이 확인된 모델이 있으면 `DUNE_BODY_AGE_MODEL`에 절편, 만 나이 계수, 최대 걸음 수 계수, 걸음 수 표본 표준편차 계수, 하루 최소 Watch 심박 기록 시간대 수를 쉼표로 연결해 설정한다. 웰니스의 ‘측정 기록’ 아래 ‘신체 나이 Beta’를 열고 Apple 건강에서 생년월일 읽기를 요청한다. 일별 기록을 펼쳐 입력 상태를 확인한다.

실제 시험에서는 Watch를 벗은 구간을 따로 기록해 화면에서 읽은 시간대와 대조한다. 시뮬레이터의 값 표시는 Apple Watch의 과소 기록과 실제 생물학적 나이의 정확도를 검증하는 근거로 쓰지 않는다.

## 예방

- 응답이 비면 권한 거부를 추정하지 않는다. 조회 실패를 가진 날짜의 빈 값을 기록 없음으로 표시하지 않는다.
- 새 수치 화면의 합성 데이터에서 수치 있음, 기록 부족, 계산에 사용한 날과 누락된 날을 각각 확인한다. 날짜 행이 펼쳐지는지 화면과 접근성 ID를 함께 확인한다.
- 하단 탭 바가 있는 스크롤 화면의 캡처는 카드의 수치가 전부 보이는 위치에서 수집한다.

## 학습과 검증

개발 빌드 표준 컴파일, 새 연구 단위 테스트 5개, 기존 기록 범위 단위 테스트 3개가 통과했다. iPhone, iPad, Duo 접힘·펼침에서 새 Beta UI 테스트를 각각 2개씩 실행했다. [실제 앱 화면 24장](../../design/phone-design-map/actual/wellness-body-age-beta-2026-12-13/index.html)은 전용 시뮬레이터의 합성 기록이다. Duo는 활성 화면의 전후 상태와 화면 크기를 대조했다. 현재 Xcode의 숫자 힌지 각도 조회는 확인되지 않았다.
