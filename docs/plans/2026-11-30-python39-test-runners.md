---
topic: macOS Python 3.9 테스트 실행기 호환성
tags: [python, simulator, testing, tooling]
date: 2026-11-30
category: plan
status: implemented
confidence: high
related_solutions:
  - ../solutions/testing/2026-09-27-simulator-test-serialization.md
  - ../solutions/testing/2026-10-22-codex-ui-test-bounded-execution.md
---

# macOS Python 3.9에서 테스트 실행기 복구

## 배경

HAL의 기본 `python3`는 3.9.6이다. GitHub main과 일치하는 `fc0f9d109`에서
시간 제한, 잠금, 소유권 등록, UI 로그 검증의 네 도구를 직접 실행했다.
네 도구 모두 함수 정의 시점의 union 타입 평가에서 exit 1과 `TypeError`를 반환했다.
세 표준 iOS·Watch 실행기가 이 도구들을 호출한다.

열린 Duo 이슈 #1011은 기기 접힘과 화면 캡처가 필요하다. 라이브 AI CI TODO는
모델 자산의 가용성이 필요하다. 이번에는 네 도구 모두에서 같은 Python으로
즉시 재현한 공통 실행 장애를 선택했다. 열린 PR 검색 결과는 비어 있었으며
최근 Watch 목적지 선택 PR #1042는 main에 반영된 상태였다.

## 요구사항과 접근

`verify-simulator-ready.py`에서 사용하는 `from __future__ import annotations`를
재현한 네 모듈에 적용한다. 이 방식은 [Python 3.9 표준 문서](https://docs.python.org/3.9/library/__future__.html)와
[PEP 604](https://peps.python.org/pep-0604/)의 호환성 조건에 맞는다.
`typing.Optional`로 각 표기를 바꾸는 방법도 가능하다. 모듈에 한 줄을
추가하는 기존 패턴을 택했다. 호출부는 타입 주석을 런타임에 평가하지 않는다.

## Affected Files

| 파일 | 변경 |
| --- | --- |
| `scripts/lib/command-deadline.py` | 함수 타입 주석의 평가 지연 |
| `scripts/lib/simulator-test-lock.py` | 함수 타입 주석의 평가 지연 |
| `scripts/lib/worktree-simulator-registry.py` | 함수 타입 주석의 평가 지연 |
| `scripts/lib/verify-ui-test-log.py` | 함수 타입 주석의 평가 지연 |
| `scripts/tests/test_{unit,ui}_test_runner.py` | fixture의 주석 평가를 지연하고 UI fixture에서 XcodeGen 설치 의존 제거 |
| `docs/solutions/testing/2026-11-30-python39-test-runners.md` | 재현, 검증, 예방 방법 기록 |

## Implementation Steps

1. Python 3.9에서 네 도구의 시작 오류를 고정된 base에서 재현한다.
2. 각 모듈에 기존 지연 평가 패턴을 적용한다.
3. 같은 Python으로 시간 제한, 잠금 재진입, 워크트리 소유권, UI 결과 검증
   계약과 iOS·Watch 실행기 fixture를 실행한다.
4. 셸 구문과 dry-run, 영향 경로, diff를 확인하고 결과를 문서화한다.

## 테스트 전략과 리스크

- 종료 코드 전달, 시간 제한과 자식 종료, 잠금과 소유권 검증을 기존 계약
  테스트로 확인한다. iOS·Watch runner fixture에서 실행기와 로그 검증 접점을 확인한다.
- UI planner에서 미매핑 공통 스크립트가 넓은 검증을 제안할 수 있다. 변경 내용과
  호출부를 직접 확인하고 기기 부팅, 테스트 선택과 앱 화면의 영향 범위를 판단한다.
- Python에서 파일을 실행하고 모듈을 가져오는 두 형태를 확인한다.
  구문 검사만으로는 함수 주석의 실행 시점 오류를 발견할 수 없다.
