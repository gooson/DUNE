---
title: 리뷰 스냅샷의 기준 브랜치 변경 확인
topic: review-snapshot-base
tags: [codex, git, review, snapshot]
date: 2026-12-05
category: plan
status: approved
confidence: high
related_solutions: [docs/solutions/architecture/2026-12-05-context-paths.md]
related_brainstorms: []
---

# 리뷰 스냅샷의 기준 브랜치 변경 확인

## 배경

종료 시 워크트리 fingerprint만 검사하므로 수집 중 PR 기준 ref의 공통 조상이 바뀌면 이미 오래된 패치를 성공으로 반환한다. 기존 `check`는 그 결과를 뒤늦게 거부한다.

## 접근

패치 수집 직후 현재 공통 조상을 다시 계산한다. 시작 시와 달라졌으면 결과를 게시하기 전에 종료 코드 1로 오류를 반환한다. 기준 ref가 이동해도 공통 조상이 같으면 패치 범위가 같으므로 게시한다. ref를 잠그면 다른 Git 작업도 영향을 받으므로 상태 비교를 사용한다.

## 영향 파일

| 파일 | 변경 |
|---|---|
| `scripts/codex-context.py` | 게시 전 공통 조상 재검사 |
| `scripts/tests/test_codex_context.py` | 임시 저장소에서 공통 조상이 달라지는 경우와 유지되는 경우 검증 |
| `docs/solutions/architecture/2026-12-05-review-snapshot-base.md` | 재현 조건과 복구 절차 기록 |

## 구현 순서

1. 임시 저장소에서 경로 목록을 수집하는 동안 기준 브랜치를 이동시킨다.
2. 공통 조상 조회를 공유하고 패치 게시 전에 재검사한다.
3. Python 계약, 실제 CLI snapshot/check, UI 범위 판정, parity, diff를 검증한다.

## 테스트 전략과 경계 사례

| 조건 | 예상 결과 |
|---|---|
| 기준 브랜치가 HEAD까지 이동해 공통 조상 변경 | 종료 1, 새 스냅샷 경로 출력 없음 |
| 기준 브랜치 이동 후 공통 조상 유지 | 생성 성공, `check`에서 current |
| 고정 커밋 또는 안정된 ref | 기존 생성, staged/unstaged diff, 재사용 계약 유지 |
| 명령 종료 후에 ref 이동 | 나중에 `check`가 감지 |

`python3 -B -m unittest scripts.tests.test_codex_context scripts.tests.test_plan_ui_tests`를 90초 이내에 실행한다. 검증 범위는 리뷰 도구와 UI 범위 판정기이며, 앱 화면·프로젝트·UI 테스트 본문에는 변경이 없다.
