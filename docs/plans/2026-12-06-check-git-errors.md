---
topic: codex-check-git-errors
tags: [codex-check, git, verification-receipts, diagnostics]
date: 2026-12-06
category: plan
status: approved
confidence: high
related_solutions: [docs/solutions/testing/2026-12-05-invalid-check-receipt.md]
related_brainstorms: []
---

# 검증 영수증 재조회에서 Git 오류 처리

## 배경과 요구사항

검증을 성공시킨 뒤 임시 저장소의 HEAD를 아직 커밋이 없는 브랜치에 연결하면 `codex-check.py check`의 기준 읽기가 실패한다. 현재 명령은 Git 오류 뒤에 Python traceback을 출력한다. 기존 영수증 무효 진단과 종료 코드 1을 사용하고 Git 명령 및 종료 상태를 보존한다.

## 접근 방식

`check()`의 예외 처리에 `subprocess.SubprocessError`를 추가한다. `run_locked()`와 같은 예외 계층을 쓰고 공용 Git 함수 및 fingerprint 동작을 유지한다. 공용 Git 함수에서 예외를 변환하면 pipeline과 리뷰 스냅샷의 오류 처리까지 바뀐다.

## Affected Files

| 파일 | 변경 |
| --- | --- |
| `scripts/codex-check.py` | 영수증 검증에서 Git 하위 프로세스 오류 처리 |
| `scripts/tests/test-codex-check.py` | 성공한 영수증과 미생성 HEAD를 이용한 CLI 회귀 테스트 |

## Implementation Steps

1. 임시 저장소에 성공 영수증을 만들고 미생성 HEAD에서 traceback을 재현한다.
2. 기존 영수증 무효 처리로 예외를 전달한다.
3. 정상 HEAD를 복원해 기존 영수증을 다시 검증한다.

## 테스트 전략

회귀 테스트에서 실패 시 종료 코드 1, `receipt invalid:`와 Git 명령 표시, traceback 부재를 확인한다. 기존 영수증 계약과 parity 검사를 실행하고 UI 범위 판정기로 앱 UI 영향을 확인한다.

## 위험과 예외 상황

Git 오류가 정상 검증으로 해석되면 오래된 영수증을 재사용할 수 있다. 실패를 반환하고 영수증을 읽기 전 상태로 유지한다. 작업 저장소의 Git 상태와 앱 대상에는 영향이 없다.
