---
topic: 외부 DerivedData 정리 도구의 Python 3.9 호환성
tags: [worktree, deriveddata, python-3.9, cleanup]
date: 2026-12-03
category: plan
status: approved
confidence: high
related_solutions:
  - docs/solutions/general/2026-10-30-worktree-external-deriveddata-cleanup.md
  - docs/solutions/testing/2026-11-30-python39-test-runners.md
related_brainstorms: []
---

# Python 3.9에서 외부 DerivedData 정리 실행 복구

## Context

`342ac3a6b`의 정리 도구는 HAL 기본 Python 3.9.6에서 두 반환 타입의
union을 평가한다. 첫 번째 함수 정의의 `TypeError`로 도움말, dry run,
`--apply`, 상위 머지 정리 명령의 자식 프로세스가 시작되지 않는다.

## Requirements

기본 Python에서 명령을 시작하고 기존 dry run, 소유권 확인, 격리 삭제,
실패 종료 코드 계약을 유지한다.

## Approach

`scripts/lib/command-deadline.py`가 쓰는 타입 주석 평가 지연을 재사용한다.
`Optional`로 바꾸는 방법도 가능하지만 기존 호환 패턴을 적용하면 타입 표현을
그대로 유지할 수 있다. 인터프리터 교체는 기존 호출 환경에 새 의존성을 만든다.

## Affected Files

| 파일 | 변경 | 목적 |
|---|---|---|
| `scripts/cleanup-worktree-deriveddata.py` | 타이핑 호환 수정 | 기존 CLI 시작 복구 |
| `docs/solutions/testing/2026-12-03-deriveddata-python39.md` | 해결책 추가 | 재현과 계약 검증 명령 보존 |

## Implementation Steps

1. Python 3.9.6에서 직접 `--help`가 exit 1로 실패함을 확인한다.
2. 타입 주석 평가를 지연하고 직접 `--help`가 exit 0으로 끝나는지 확인한다.
3. 기존 두 정리 계약 테스트 모듈로 직접 실행과 상위 도구 호출을 확인한다.

## Edge Cases and Risks

| 조건 | 검증 |
|---|---|
| primary checkout, 다른 소유자, symlink, 손상된 plist | 기존 계약에서 보존 확인 |
| 소유 캐시와 경로 교체, 부분 실패 | 임시 fixture에서 삭제 및 복구 동작 확인 |
| hook 설치 사본 | 소스 변경과 독립된 기존 사본은 갱신하지 않는다 |

## Testing Strategy

`python3 -B -m unittest scripts.tests.test_cleanup_worktree_deriveddata scripts.tests.test_cleanup_merged_worktrees`
및 CLI 도움말, Python 구문, parity, diff 검사를 수행한다. 상위 도구는 임시
저장소와 캐시를 사용한다. 기존 테스트가 초기 import 및 CLI 시작 실패를
감지하므로 별도의 중복 테스트가 필요하지 않다. 앱 코드와 화면 소비자가 없다.
