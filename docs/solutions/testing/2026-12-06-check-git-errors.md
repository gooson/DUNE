---
tags: [codex-check, git, verification-receipts, diagnostics]
date: 2026-12-06
category: testing
severity: minor
status: implemented
related_files: [scripts/codex-check.py, scripts/tests/test-codex-check.py]
related_solutions: [docs/solutions/testing/2026-12-05-invalid-check-receipt.md]
---

# Git 기준을 읽을 수 없는 경우의 검증 영수증 조회

## 문제

`codex-check.py check`는 성공한 영수증이 현재 워크트리에서도 유효한지 검사한다. 이전에 검증을 마친 저장소에서 아직 커밋이 없는 브랜치를 HEAD가 가리키면 `git rev-parse HEAD`가 실패한다. 이때 Git 하위 프로세스 예외가 영수증 검증의 오류 처리 범위를 벗어나 Python traceback이 출력됐다.

## 해결

`check()`에서 `subprocess.SubprocessError`를 기존 영수증 무효 경로로 처리한다. 명령은 실패한 Git 명령과 종료 상태를 `receipt invalid:` 진단에 포함하며 종료 코드 1을 반환한다. 원본 영수증과 로그는 보존되며 유효한 HEAD로 복구한 뒤 다시 검증할 수 있다.

## 재발 방지

임시 저장소에서 성공 영수증을 생성하고 HEAD를 커밋이 없는 브랜치에 연결한다. 종료 코드 1, Git 명령이 들어간 진단, traceback 부재를 검사한다. HEAD 복구 후 같은 영수증이 유효해지는지도 확인한다.

```sh
python3 -B scripts/tests/test-codex-check.py CodexCheckTests.test_git_head_failure_is_reported_as_invalid_receipt
```

## 교훈

재사용 판단에 필요한 Git 정보를 읽을 수 없으면 재사용을 거부한다. 개별 CLI의 진단 경계에서 처리하면 공용 fingerprint를 쓰는 다른 도구에도 같은 진단 형식을 강제할 필요가 없다.
