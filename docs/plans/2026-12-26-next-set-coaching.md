---
topic: next-set-coaching
date: 2026-12-26
status: implemented
confidence: medium
related_solutions:
  - architecture/2026-09-27-rpe-aware-progression.md
  - general/2026-10-14-watch-rest-timer-rpe-layout.md
related_brainstorms:
  - 2026-03-12-watch-rpe-auto-estimation.md
---

# 다음 세트 중량과 반복 횟수 제안

## 범위

워치에서 세트가 끝나면 iPhone의 Foundation Models가 같은 종목의 이전 운동과 오늘의 세트, 목표, RPE를 비교한다. 휴식 중 다음 세트 제안과 이유를 읽고 적용하거나 유지할 수 있다. iPhone의 운동 세션에서도 같은 정책을 사용한다.

## 구현

- `WorkoutProgressionService`의 장비 단위, 감량 한도, 세트 유형을 기준으로 가능한 조합을 만든다. 모델은 조합과 근거를 선택한다. 직접 입력한 RPE와 추정치를 구분한다.
- WatchConnectivity 요청은 현재 운동의 숫자와 종목 식별자로 한정한다. iPhone에서 최근 기록을 조회한다. 워치에 별도 클라우드 권한을 요구하지 않는다.
- 세트 완료와 RPE 수정 시 새 요청을 시작한다. 운동·세트·입력값이 달라지면 지난 응답을 폐기한다. 휴식 종료와 수동 입력을 우선한다.
- 사용자가 적용한 다음 세트 목표와 수행값을 구분한다. 연결이나 모델이 준비되지 않으면 기존 규칙에 따른 추천과 수동 입력을 제공한다.

## 검증

- 워치 40·46mm 시안에서 RPE 수정, 적용, 유지, 기록 부족, 연결 끊김, 늦은 응답을 확인한다.
- 후보 검증, 추정 RPE, 잘못된 모델 응답, 중복 요청, 수동 편집 및 단위 변환을 단위 테스트로 확인한다.
- 워치의 휴식·입력 및 iPhone의 운동 세션을 전용 기기에서 확인한다. 시안과 실제 화면을 구분해 기록한다.

## 결과

- [시안](../design/layout-map/next-set-coach.html) 및 [시뮬레이터 화면](../design/phone-design-map/actual/next-set-coach-2026-12-26/index.html)
- `coach-evaluation.log`의 단위·실모델 평가 79건 통과. 첫 실모델 평가에서 60kg 10회 목표를 8회, RPE 9로 마치고도 기존 계획을 선택했다. 조정 가능할 때는 원래 계획을 AI 후보에서 제외하고 유지 버튼으로 제공했다. 수정 후 동일한 평가가 통과했다.
- Watch 46mm에서 RPE 9 입력 후 37.5kg 7회 적용과 타이머 종료 후 입력값을 확인했다. iPhone 17에서 유지 버튼과 선택 상태를 확인했다. UI는 테스트용 응답을 사용했다.
- 기존 건강 Q&A 평가에서 민감한 콘텐츠 오류가 발생했고 기존 운동 템플릿 평가는 장시간 대기로 중단했다. 실물 워치와 iPhone의 연결, 실기기 모델 실행과 장기 기록 재조회는 미검증이다.
