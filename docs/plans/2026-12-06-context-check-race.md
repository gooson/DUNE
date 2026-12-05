---
topic: review-snapshot-validation
tags: [codex, review, snapshot]
date: 2026-12-06
category: plan
status: approved
confidence: high
related_solutions: [docs/solutions/architecture/2026-12-05-review-snapshot-base.md]
related_brainstorms: []
---

# 리뷰 스냅샷 재사용 검사 중 변경 감지

## 배경

`codex-context.py check`는 시작 시점의 워크트리 내용과 merge base를 확인해 왔다. 경로 목록과 패치 해시를 검사하는 동안 이미 목록에 있는 파일의 내용이나 공통 조상이 바뀌면 현재 상태를 다시 확인하지 않고 성공할 수 있다.

## 접근

패치 검사를 마친 뒤 기록된 fingerprint와 공통 조상을 다시 비교한다. 기존 경로, 패치 무결성 검사와 CLI 출력 형식을 유지한다. 워크트리의 전체 fingerprint는 검사 끝에 한 번 계산한다. 편집기를 잠그는 방식은 동시 작업을 막고 Git 외부 편집까지 보장하지 못한다.

## 영향 파일

| 파일 | 변경 |
|---|---|
| `scripts/codex-context.py` | 성공 출력 직전 워크트리와 공통 조상을 확인한다. |
| `scripts/tests/test_codex_context.py` | 임시 Git 저장소에서 검사 도중 상태가 바뀌는 시점을 재현한다. |

## 구현 단계

1. 경로 목록 계산 뒤 기존 파일을 편집하는 경우와 base를 이동시키는 경우의 실패를 재현한다.
2. 스냅샷 생성에서 쓰는 fingerprint와 merge-base 비교를 재사용하고, 바뀐 상태는 기존 stale 오류로 반환한다.
3. 기존 계약과 새 회귀를 실행하고 사용법을 해결책 문서에 남긴다.

## 경계 조건과 검증

- 같은 공통 조상을 유지하는 기준 ref 이동과 안정된 상태는 계속 허용한다.
- 검사는 완료 시점의 재사용 판단이다. 검사 뒤에 새로 생긴 편집은 다음 검사에서 확인한다.
- `python3 -B -m unittest scripts.tests.test_codex_context scripts.tests.test-codex-check`, parity 검사, UI 범위 계획 및 diff 검사를 수행한다. iOS와 Watch 실행 경로에 변경이 없다.
