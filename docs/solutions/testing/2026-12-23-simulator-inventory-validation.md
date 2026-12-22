---
tags: [simulator, simctl, json, worktree, ownership, cleanup, python]
category: testing
status: implemented
date: 2026-12-23
severity: important
related_files: [scripts/lib/worktree-simulator-registry.py, scripts/lib/simulator-worktree.sh, scripts/codex-pipeline.py, scripts/tests/test-simulator-worktree.py]
related_solutions: [2026-12-06-readiness-json, 2026-12-13-simulator-four-way]
---

# 시뮬레이터 목록 오류에서 소유권 증거 보존

## Problem

임시 등록부와 복구 표식에 기록된 시뮬레이터의 정리 과정에서 simctl 대역이 exit 0과 `{"devices":{"mock":{}}}`을 반환했다. 이전 정리기는 runtime의 빈 객체를 빈 기기 배열처럼 처리해 소유권 기록과 표식을 실제 삭제 명령 없이 제거하고 성공으로 종료했다.

복제 전 기준 목록, 이름 조회, 삭제 후 확인도 기기의 존재 여부를 알아야 한다. JSON 객체의 중복 키는 기본 역직렬화에서 마지막 값만 남으며 UDID의 대소문자 차이는 같은 기기의 조회를 놓칠 수 있다.

## Solution

| 파일 | 변경 |
|---|---|
| scripts/lib/worktree-simulator-registry.py | 한 decoder에서 중복 JSON 키, 목록 구조, UDID, 이름, 상태, 가용성 타입과 중복 기기 검증 |
| scripts/lib/simulator-worktree.sh | 정확한 이름 조회와 저장한 기준 목록에 같은 decoder 적용, 오류 시 shutdown 및 clone 이전에 중단 |
| scripts/codex-pipeline.py | 기존과 새로운 parallel lock source profile을 함께 허용 |
| scripts/tests/test-simulator-worktree.py | 임시 파일 및 대역으로 실패 시 기록 보존, 이름 조회, clone 사전 조건 및 대소문자 일치 검증 |

실제 기기의 부재를 확인하는 목록은 모든 항목이 유효해야 한다. 중복 이름의 가용 기기가 여러 개일 때도 정확한 기기 선택이 불가능하므로 오류를 반환한다. 정상적인 빈 배열은 기존과 같이 부재로 처리한다. 삭제 후 잘못된 목록을 반환하면 등록부에 소유권 기록을 보존한다.

## Prevention

- 외부 목록의 exit status와 데이터 구조를 모두 검증하고 누락 여부는 유효한 전체 목록에서 판단한다.
- 복제 등의 변경 명령이 실행되기 전에 해당 명령을 승인하는 기준 목록을 검증한다.
- 테스트에서는 stderr에만 의존하지 않고 대역 명령이 실제로 호출됐는지 기록한다.
- runner source 변경 시 정확한 파일 바이트와 mode로 감사용 profile을 확인하고 이전 profile의 증거도 유지한다.

```sh
python3 -B scripts/tests/test-simulator-worktree.py
python3 -B -m unittest scripts.tests.test_cleanup_merged_worktrees scripts.tests.test_cleanup_worktree_deriveddata
```

## Lessons Learned

기기 부재는 유효한 조회에서만 입증된다. clone 이전·정리 이후의 검증과 영속 소유권 기록이 일관된 식별자와 실패 처리 계약을 공유해야 실제 복구가 가능하다.
