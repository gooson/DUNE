---
topic: Watch 시뮬레이터 준비 검사 JSON 검증
date: 2026-12-06
category: plan
status: implemented
confidence: high
tags: [watchos, simulator, ci, json]
related_solutions: [2026-12-05-simulator-readiness-errors, 2026-12-05-destination-fields]
related_brainstorms: []
---

# Watch 시뮬레이터 준비 검사 JSON 검증

## Context

Watch CI는 컴파일과 부팅 후 CoreSimulator 목록과 Xcode 목적지를 대조한다. 목록 명령이 성공해도 컨테이너나 항목이 잘못된 JSON이면 준비 검사에서 `AttributeError`가 나며 어느 필드를 확인해야 하는지 알기 어렵다.

## Requirements

- JSON 컨테이너와 목록 항목의 형식을 검사하고 잘못된 필드 이름을 기존 실패 경로에 전달한다.
- 정상 준비 영수증과 기기·런타임·목적지 확인 조건을 유지한다.

## Approach

기기 목록과 런타임 목록을 사용하는 경계에서 JSON 구조를 검증한다. 예외 종류만 넓게 잡는 방법은 입력 위치를 잃고 구현 오류까지 같은 진단으로 처리할 수 있다. 잘못된 항목을 건너뛰는 방법은 불완전한 목록을 근거로 기기가 준비됐다고 판정할 수 있다.

## Affected Files

| File | Change Type | Description |
| --- | --- | --- |
| `scripts/lib/verify-simulator-ready.py` | 수정 | CoreSimulator JSON 컨테이너와 항목 검증 |
| `scripts/tests/test_simulator_readiness.py` | 수정 | CLI의 정상 영수증과 비정상 목록 회귀 확인 |

## Implementation Steps

1. 기존 세 응답을 흉내 낸 CLI fixture에서 잘못된 기기·런타임 컨테이너와 항목을 재현한다.
2. 구조 오류를 필드별 `ValueError`로 전달하고 정상 영수증과 종료 상태를 재검증한다.

## Edge Cases

루트가 배열 또는 null인 경우, 컬렉션 키 누락, 배열 대신 객체, 배열 안의 비객체, 정상 빈 목록을 다룬다. 필드 값 전체를 진단에 출력할 필요는 없다.

## Testing Strategy

Python 준비 검사와 Watch 단위 테스트 실행기 계약, Bash 구문, Watch build-before-boot dry-run, parity와 diff를 검사한다. 기존 호스트의 읽기 전용 목록 및 GitHub iOS·Watch 작업 결과로 통합 경로를 확인한다.

## Risks

정상 장치가 있어도 목록의 다른 항목 구조가 손상됐으면 준비 검사가 실패한다. 신뢰 가능한 입력이 필요한 준비 단계에서 구조 오류를 명시하는 동작이다.

## Confidence Assessment

기준에서 세 가지 구조 오류를 재현했다. 공개된 변경 범위는 Python 준비 검사와 계약 테스트다.
