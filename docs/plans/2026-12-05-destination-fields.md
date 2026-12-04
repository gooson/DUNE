---
topic: Xcode 시뮬레이터 준비 판정의 필드 확인
tags: [ci, watchos, simulator, xcode]
category: plan
date: 2026-12-05
status: implemented
confidence: high
related_solutions: [2026-11-15-ci-model-evaluations-and-watch-readiness.md]
related_brainstorms: []
---

# Xcode 시뮬레이터 준비 판정의 필드 확인

## 배경과 요구사항

Watch CI의 `test-without-building` 직전에는 CoreSimulator의 부팅 상태와 Xcode 출력의 장치 식별자, OS 및 아키텍처를 대조한다. 기존 파서는 출력 행 전체에서 부분 문자열을 검색해 이름에 같은 문자열이 있으면 필드가 빠진 행을 통과시킨다. 실제 Xcode 조회에서 사용 가능 섹션과 제외 섹션, 정상 행의 필드 및 이름 순서를 확인했다.

## 접근

사용 가능 섹션의 구조화된 행에서 이름 앞 필드만 읽는다. 필드명과 값을 정확히 비교하고 아키텍처 형식을 검증한다. 줄 전체 정규식은 필드 순서에 의존하며, 전체 행을 쉼표로 나누면 이름의 쉼표를 구조로 해석한다. 이름 앞까지만 읽으면 두 문제를 피할 수 있다.

## 영향 파일

| 파일 | 변경 |
| --- | --- |
| `scripts/lib/verify-simulator-ready.py` | Xcode 섹션 및 행 경계, 필드 검증 |
| `scripts/tests/test_simulator_readiness.py` | 오판과 정상 Xcode 출력 형태 회귀 |
| `scripts/tests/test_unit_test_runner.py` | Watch 표준 실행기 모의 Xcode 출력에 실제 섹션 구조 반영 |
| `docs/solutions/testing/2026-12-05-destination-fields.md` | 구현 및 검증 근거 |

## 구현 단계

1. 이름에만 필드 문구가 있거나 실제 플랫폼 값이 다른 행의 오판, 섹션 밖 행의 오판을 기존 코드에서 재현한다.
2. 실제 필드로 확인하도록 수정하고, 정상 이름에 구두점이 포함된 경우와 제외 섹션의 동작을 검사한다.
3. 실제 Xcode 출력 재생과 단위 실행기 계약을 실행하고 GitHub의 정확한 PR HEAD에서 iOS·Watch CI를 확인한다.

## 테스트 전략과 위험

- 실제 Xcode의 들여쓰기와 스킴별 섹션 헤더를 재생한다. 대소문자와 필드 값은 기존대로 비교한다.
- 누락 및 중복 필드, 잘못된 플랫폼과 OS, 플레이스홀더를 준비 완료로 허용하지 않는다.
- Xcode 출력이 향후 바뀌면 안전하게 실패한다. 새 형식은 실제 출력과 고정 입력을 함께 추가해 지원한다.
- 부팅, 기기 선택, Swift 코드와 화면의 변경 범위는 없다. 검증은 Python 계약, 읽기 전용 Xcode 목록 재생, 기존 원격 플랫폼 CI로 수행한다.
