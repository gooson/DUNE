---
tags: [codex, git, review, snapshot, race-condition]
date: 2026-12-06
category: architecture
status: implemented
severity: important
related_files: [scripts/codex-context.py, scripts/tests/test_codex_context.py]
related_solutions: [docs/solutions/architecture/2026-12-05-review-snapshot-base.md]
---

# 리뷰 스냅샷 재사용 검사 중 상태 변경 감지

## 문제

리뷰 스냅샷의 `check` 명령은 워크트리 fingerprint와 merge base를 먼저 비교했다. 패치 해시 검사 도중 이미 변경 목록에 있던 파일을 편집하거나 기준 브랜치의 공통 조상이 달라지면 오래된 스냅샷에 `current`를 출력할 수 있었다.

## 해결

루트와 공통 조상으로 검사 대상을 확인한 뒤 기존 경로 목록과 패치 해시를 검사한다. 성공 출력 직전에 워크트리 fingerprint를 한 번 계산하고 공통 조상을 다시 확인한다. 처음 기록한 상태와 달라지면 종료 코드 1과 `snapshot is stale; collect current changes` 오류를 반환한다.

## 재발 방지

- `python3 -B -m unittest scripts.tests.test_codex_context`는 마지막 패치 해시를 읽은 직후 작업 파일 내용을 바꾸거나 기준 브랜치를 이동시킨다. 두 경우 모두 성공 출력이 없어야 한다.
- 리뷰를 이어갈 때 `python3 scripts/codex-context.py check <snapshot-directory>`를 실행한다. 오래된 결과는 실제 PR 기준으로 다시 수집한다.

## 배운 점

읽기 전용 검사에도 동시에 진행되는 편집과 fetch가 영향을 준다. 워크트리 전체를 읽는 검사를 성공 출력 가까이에 배치하면 검사 중 변경을 확인하면서 같은 파일을 두 번 읽는 비용을 피할 수 있다.
