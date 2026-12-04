---
tags: [git, worktree, simulator-lock, filesystem-path, subprocess]
date: 2026-12-05
category: solution
status: implemented
severity: important
related_files: [scripts/lib/simulator-test-lock.py, scripts/tests/test-simulator-test-lock.py]
related_solutions: [2026-09-27-simulator-test-serialization, 2026-11-05-duo-audit-lock-fd-propagation]
---

# 시뮬레이터 테스트 잠금의 Git 경로 보존

## Problem

Git 저장소나 연결된 워크트리 경로에 LF가 있으면 테스트 잠금이 `Could not resolve Git worktree identity`와 종료 코드 2를 반환했다. 세 Git 경로를 한 응답에서 줄 단위로 나누면 경로에 포함된 LF도 구분자로 처리된다. `strip()`은 공용 Git 디렉터리 응답의 앞뒤 공백도 제거했다.

## Solution

각 Git 디렉터리를 한 명령으로 조회한다. 출력은 바이트로 받아 Git이 붙인 마지막 LF 하나를 제거하고 `os.fsdecode`로 변환한다. 실제 절대 디렉터리로 해석한 뒤 기존 SHA-256 잠금 경로 계산에 넘긴다.

회귀 테스트는 실제 임시 저장소와 LF로 끝나는 linked checkout을 만들고, 그 하위 디렉터리에서 잠금을 얻는다. checkout 루트에서 상속된 descriptor를 검증하고, 저장소 범위에서는 다른 checkout이 같은 공용 잠금에 막히는지 확인한다.

## Prevention

- Git 경로를 사람이 읽는 줄 목록처럼 다루지 않는다. 단일 경로 조회의 LF 구분자와 경로 데이터 자체를 구분한다.
- 경로 처리 변경 뒤에는 실제 하위 프로세스로 descriptor 상속과 linked checkout 간 경합을 확인한다.

## Lessons Learned

정상 경로에서 동일한 argv를 전달해도 경로가 줄바꿈을 포함하면 출력 경계가 달라진다. 이 문제의 재현에는 시뮬레이터가 필요하지 않다. 실제 Git 워크트리와 자식 프로세스로 잠금의 경계를 확인할 수 있다.

검증은 Python 3.9.6과 Apple Git 2.54.0에서 수행했다. 수정 전 두 잠금 범위가 실패했고 수정 후 잠금·정리 계약 27개와 iOS·Watch 실행기 계약 47개가 통과했다.
