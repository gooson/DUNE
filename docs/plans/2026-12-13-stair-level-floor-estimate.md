---
topic: 천국의 계단 레벨별 층수 추정
date: 2026-12-13
status: approved
---

# 천국의 계단 레벨별 층수 추정

- 기준 브랜치는 GitHub main `7443a948d976e465381101ec0628362d32c4c4b1`이다.
- Watch C10·F07, iPhone·iPad·Duo W27·W28에 계기판 입력 또는 측정값이 없으면 레벨별 활동 시간과 PowerMill 속도표를 적용한다. 모델을 모르는 기존 기록의 비교용 기준으로 출처를 표시한다. 레벨이 운동 초반부터 기록되지 않았으면 기존 걸음 추정을 사용한다.
- 계단 수는 레벨별 분당 계단 수와 활동 시간의 곱을 더한다. 16.25칸당 1층 기준으로 마지막에 완료 층수만 남긴다. 저장된 레벨 기록에서 계산하므로 기존 추정값과 HealthKit 원본은 보존된다.
- Watch 운동 종료 시 현재 운동에 속한 최신 FTMS 층수를 기존 측정 필드로 전달한다. 종료 시점에 끊김·만료가 확인되면 추정 경로를 사용한다.
- 검증은 층수 계산·출처 우선순위·FTMS 종료 조건 단위 검사, Watch C10·F07 및 W27·W28 선택 UI 검사와 새 캡처다. 기구 실측과 개인 운동 대조는 사용자 검증으로 남겨둔다. 앱에서 보이는 추정 방식 변경이므로 새 소식 공지 후보다.

[PowerMill 레벨별 속도](https://www.lftechsupport.com/c/document_library/get_file?folderId=4454135&name=DLFE-102707.pdf&p_l_id=1691375#page=20) · [층 환산 기준](https://www.lifefitness.com/en-us/catalog/cardio/stair-climbers-stepper-machines/powermill-climber)

## 검증 결과

- iOS 선택 단위 검사 16개가 통과했다. `StairMachineFloorCountTests`와 `WatchWorkoutUpdateValidationTests`에서 시간 가중 합산, 출처 우선순위, 만료된 기구 값, 동일 기록 재수신을 확인했다.
- 전용 시뮬레이터 대상 최종 빌드에서 DUNE과 DUNEWatch를 컴파일했고 문자열 카탈로그 검사를 통과했다.
- 첫 UI 실행은 저장소 실행권 대기에서 멈췄다. 실행권이 풀린 뒤 일반 iPhone과 Duo 접힘·펼침에서 W27·W28 검사를 각각 통과했다. Duo 펼침은 실행 전후 활성 내부 패널 `LCD-1`과 테스트 중 내부 PNG로 확인했다.
- Watch의 C10 운동 중 추정, F07 종료 및 연결 끊김 시 추정과 마지막 수신값을 확인했다. 마지막 값의 문구는 화면에 들어오도록 줄였고 같은 연결 끊김 검사를 통과했다.
- iPad에서 DUNE 운동(W27)과 Apple 건강에서 가져온 운동(W28) 모두 계기판 값 저장을 통과했다. iPad 입력 시트의 높이를 고정하고 숫자 줄이 있는 전체 너비 키보드를 사용했다. 키보드가 열린 상태에서 각각 82층과 52층을 첫 탭으로 저장했고, 상세를 닫고 다시 열어도 같은 값이 표시됐다. W28의 연결된 운동에서 레벨 기반 추정도 확인했다.
- [합성 운동의 실제 앱 화면 및 테스트 출처](../design/phone-design-map/actual/stair-level-floors-2026-12-13/index.html). W28 합성 데이터는 Apple 건강 시간과 연결된 DUNE 레벨 기록의 활동 시간이 다른 조건을 사용한다.
