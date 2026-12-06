---
tags: [codex-check, verification-receipts, filesystem, diagnostics]
date: 2026-12-06
category: testing
severity: minor
status: implemented
related_files: [scripts/codex-check.py, scripts/tests/test-codex-check.py]
related_solutions: [docs/solutions/testing/2026-12-06-check-git-errors.md]
---

# 검증 기록 디렉터리와 잠금 경로 충돌 처리

## 문제

`codex-check.py run`은 검증 명령을 실행하기 전에 `.codex-checks`를 만들고 검증 이름별 잠금을 획득한다. 디렉터리 자리에 파일이 있거나 잠금 파일 자리에 디렉터리가 있으면 초기화 중 발생한 파일시스템 예외가 CLI까지 전파되어 traceback이 출력됐다.

## 해결

`run()`에서 기록 디렉터리 생성부터 잠금으로 보호된 검증까지 `OSError`를 처리한다. 경로 충돌은 기존 `verification failed:` 형식으로 stderr에 표시하고 종료 코드 1을 반환한다. 충돌 경로는 그대로 남아 운영자가 확인할 수 있다. 잠금을 확보한 다음 영수증을 초기화하고 명령을 실행하는 순서는 유지한다.

## 재발 방지

임시 Git 저장소에서 두 경로 충돌을 만들고, 각각 한 줄 진단과 종료 코드 1, 자식 명령 미실행을 확인한다. 충돌을 제거한 뒤 `run`과 `check`가 성공하는지도 검사한다.

```sh
python3 -B scripts/tests/test-codex-check.py
```

## 교훈

영수증 쓰기뿐 아니라 디렉터리 생성과 잠금 열기도 실패할 수 있다. 경로를 비교하는 테스트는 CLI가 출력하는 실제 경로를 기준으로 삼아 심볼릭 링크를 통해 접근한 임시 디렉터리에서도 같은 계약을 검증한다.
