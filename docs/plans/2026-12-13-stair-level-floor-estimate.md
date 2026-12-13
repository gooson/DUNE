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
- iPhone W27·W28 선택 UI 실행은 `repository simulator test lock remained busy for 60s`로 테스트 시작 전에 종료했다. 저장소 실행권이 다른 작업에 계속 할당돼 iPhone·iPad·Duo W27·W28 및 Watch C10·F07의 새 화면을 수집하지 못했다. 기존 갤러리는 이전 계산 방식의 증거다.
