---
topic: 라이브 AI 평가 결과 트리 검증
tags: [xcresulttool, ai-evaluation, result-tree]
category: plan
date: 2026-12-05
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-04-live-ai-result-conflicts.md
  - docs/solutions/testing/2026-12-04-ai-result-freshness.md
related_brainstorms: []
---

# 라이브 AI 평가 결과 트리 검증

## Context

`xcresulttool`의 내보내기 명령이 성공해도 JSON의 결과 트리 형태를 확인해야 한다. 두 필수 통과 노드 옆에 잘못된 빈 객체를 자식 배열 자리에 두면 기존 판정기는 해당 노드를 건너뛰고 성공한다. 다른 잘못된 값은 traceback을 출력한다.

## Requirements

- 루트와 노드는 JSON 객체, `testNodes`와 존재하는 `children`은 배열이어야 한다.
- 잘못된 형식과 파일 읽기 오류는 한 줄 진단과 실패를 반환한다.
- 빈 배열은 기존 누락 판정을 유지한다. 리프의 생략된 `children`, 추가 메타데이터, 두 필수 식별자의 통과 기준, 현재 JSON 게시와 보존은 기존 계약을 유지한다.

## Approach

기존 반복 순회에서 객체와 배열을 확인한다. 배열 위치가 든 진단을 반환하고 평가 데이터 본문은 출력하지 않는다. 범용 스키마 검증기는 의존성과 형식 제약을 늘리므로 사용하지 않는다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/lib/verify-ai-evaluation-result.py` | 읽기 오류와 결과 트리 구조 검증 |
| `scripts/tests/test_verify_ai_evaluation_result.py` | JSON 구조와 판정 회귀 |
| `scripts/tests/test_ai_evaluation_runner.py` | 실행기 종료·진단·JSON 보존 회귀 |

## Implementation Steps

1. 잘못된 빈 컨테이너의 오통과와 오류 traceback을 재현한다.
2. 루트, 테스트 노드, 자식 목록을 검증하고 읽기·디코딩 실패를 정리한다.
3. 실제 Bash 진입점에 대역 추출기를 연결해 실패 상태와 결과 경로를 검증한다.

## Edge Cases

- 빈 루트 배열과 잘못된 중첩 노드를 구분한다.
- 일반 leaf 및 별도 메타데이터를 허용한다.
- 기존 누락, 알 수 없는 상태, 중복 통과, 충돌 상태 판정을 유지한다.

## Testing Strategy

두 Python 계약 모듈과 Bash 구문, 평가 실행기의 dry-run, Codex/Claude parity, diff 검사를 수행한다. 호스트의 결과 판정과 실행기 진입점만 변경한다. 시뮬레이터와 실제 모델 호출은 범위 밖이다.

## Risks

Xcode가 선택적 필드를 추가해도 무시한다. 트리 탐색에 필요한 객체와 배열의 형태만 검사한다. 테스트는 합성 내보내기이고 실제 Xcode 번들의 평가 결과 생성은 검증하지 않는다.

## Confidence Assessment

호스트에서 재현 가능하며 실제 사용 진입점을 대역으로 실행할 수 있다.
