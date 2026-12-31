---
topic: Watch runtime identity
date: 2027-01-01
status: approved
confidence: high
related_solutions: [2026-12-06-watch-runtime-version.md, 2026-11-29-watch-latest-preflight.md]
related_brainstorms: []
---

# Watch 런타임 중복 식별자 검증

## Context

동일 식별자의 사용 불가 항목 뒤에 사용 가능 항목이 오면 딕셔너리가 앞 상태를 덮어쓴다. 자동 선택과 명시적 지정 모두 기기를 반환했다.

## Requirements

Watch 런타임 식별자 중복을 입력 순서와 무관하게 거부한다. 서로 다른 식별자의 동등한 버전과 다른 플랫폼은 기존 규칙을 따른다.

## Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| scripts/lib/watch-simulator-preflight.py | 수정 | 중복 Watch 식별자 검사 |
| scripts/tests/test_watch_simulator_preflight.py | 수정 | 입력 순서와 목적지 지정 방식 회귀 검증 |
| docs/solutions/testing/2027-01-01-watch-runtime-identity.md | 추가 | 원인과 실행기 검증 결과 기록 |

## Implementation Steps

1. 두 순서의 중복 항목을 자동 선택, 명시적 ID, 이름과 최신 OS, 복제 원본 대조에서 재현한다.
2. 두 선택 경로의 런타임 인덱싱을 통합하고 중복 Watch ID에 ValueError를 발생시킨다.
3. 모의 simctl과 Watch 실행기에서 복제와 부팅 이전 종료를 확인한다.

## Risks and verification

한 Watch 런타임의 중복 때문에 다른 Watch 선택도 중단될 수 있다. 모순된 목록 전체를 거부하는 정책이다. 기존 버전 비교와 정상 기기 선택은 기존 계약으로 확인한다.

Python 3의 watch-runtime 계약을 codex-pipeline.py로 실행한다. Watch 사전 검사, unit 실행기 계약, bash 구문, Watch dry-run, parity 및 diff를 확인한다. 동일 소스의 결과를 재사용한다. 앱 코드와 UI 변경이 없어 앱 빌드와 화면 테스트는 제외한다. Ship은 현재 HEAD의 로컬 검증, 최종 리뷰, GitHub 필수 검사 및 관측된 실패를 확인한다.
