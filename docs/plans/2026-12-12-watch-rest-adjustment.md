---
topic: watch-rest-adjustment
date: 2026-12-12
status: implemented
confidence: high
related_solutions:
  - docs/solutions/general/2026-10-14-watch-rest-timer-rpe-layout.md
  - docs/solutions/architecture/rest-time-prefill-priority-chain.md
related_brainstorms:
  - docs/brainstorms/2026-03-12-watch-rpe-auto-estimation.md
---

# Watch 세트 휴식 시간 조절

## 목표

Watch 운동 중 세트 사이의 기존 `+30초`를 짧게 누르면 30초를 더한다. 약 0.5초 동안 누르면 같은 행에서 `−10초`, `+10초`, `완료`를 제공한다. 조절과 완료는 현재 타이머에 즉시 반영되며 링의 카운트다운은 계속 흐른다.

## 접근

| 방식 | 판단 |
| --- | --- |
| 길게 눌러 조절 | 사용자가 선택한 시안. 44pt 버튼 한 줄과 기존 링 크기를 유지한다. |
| 10초 버튼 상시 표시 | 10초 조절을 발견하기 쉽지만 작은 Watch에서 링을 줄여야 한다. |

상호 배타적인 SwiftUI 제스처로 한 입력을 한 가지 행동에 연결한다. VoiceOver에는 시간 조절 사용자화 동작을 제공한다. 기존 절대 종료 시각과 배정 시간을 같은 증감으로 갱신한다. 타이머 완료와 건너뛰기는 조절된 총 배정 시간을 기존 콜백으로 넘긴다.

## 변경 파일과 순서

| 단계 | 파일 | 검증 |
| --- | --- | --- |
| 1 | `DUNEWatch/Views/RestTimerView.swift`, Watch 접근성 식별자 및 문자열 | 기존 행과 조절 행, 휴식 최대 600초, 최소 증감 조건, 자동 전환 |
| 2 | `DUNEWatchTests`, `DUNEWatchUITests` | 경계 단위 테스트와 실제 운동에서 세트 완료 후의 조작 |
| 3 | 레이아웃·테마맵, 실제 Watch 디자인맵, 해결책 | 사용자가 선택한 시안 보존, 새 S09·조절 상태·S16 캡처와 출처 |

## 경계 조건

| 조건 | 처리 |
| --- | --- |
| 길게 누른 뒤 손을 뗌 | 조절 행만 연다. |
| 배정 시간이 580초 이상 | `시간 조절` 버튼으로 진입한다. 600초를 넘기는 조작을 막는다. |
| 남은 시간이 10초 이하 | `−10초`를 비활성화한다. |
| 조절 중 0초 도달 | 기존 자동 전환을 실행한다. |
| 화면이 작은 경우 | 조절 버튼을 44pt 이상으로 유지하고 기존 스크롤 fallback을 쓴다. |

## 테스트와 위험

- Watch 단위 테스트로 허용 시간 상한과 감소 후 남은 시간의 경계를 확인한다.
- 40mm·46mm 전용 Watch에서 실제 XCUI 짧은 탭, 길게 누르기, 양쪽 조절, 완료, 초 단위 변화와 첫 viewport를 확인한다. 화면 PNG를 XCTest에서 수집한다.
- 새 모드에서 제스처가 중복 실행되거나 제스처를 붙인 버튼의 접근성 식별자가 사라지는 것이 주된 위험이다. UI 테스트에서 카운트다운 변화량과 Button hittability를 확인한다.
- Watch 화면과 Watch 전용 문자열을 변경한다. iPhone과 Live Activity는 다른 구현을 사용한다.
- 로컬 검증은 관련 selector만 실행한다. 단위 증분 컴파일과 UI 실행을 기기별로 순서대로 진행한다. 로컬 재시도는 원인이 수정된 동일 경로에 한 번까지 허용한다.
