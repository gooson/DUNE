---
tags: [codex, snapshot, review]
topic: 리뷰 스냅샷 경로 검증
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions: [docs/solutions/architecture/2026-10-05-codex-context-snapshot.md]
related_brainstorms: []
---

# 리뷰 스냅샷 경로 검증

## 배경

리뷰어는 `manifest.json`의 파일 목록으로 담당 범위를 확인한다. 현재 `check`는 워크트리와 패치 해시를 검사하지만 기록된 경로 목록은 검사하지 않는다. 경로가 누락돼도 정상 스냅샷으로 판정되는 경우를 수정한다.

## 접근

생성과 검증에서 같은 Git 경로 수집 함수를 사용한다. 브랜치, 인덱스, 작업 파일의 변경을 합치고 추적되지 않는 파일 목록도 확인한다. 스냅샷 형식은 그대로 사용한다. 별도 체크섬 파일을 추가하는 방식은 관리할 산출물이 늘어나므로 제외했다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/codex-context.py` | 경로 수집을 공유하고 검증 시 두 목록을 현재 Git 상태와 대조 |
| `scripts/tests/test_codex_context.py` | 누락된 tracked 및 untracked 경로에 대한 회귀 계약 |
| `docs/solutions/architecture/` | 증상, 확인 방법, 재생성 절차 기록 |

## Implementation Steps

1. 실제 임시 Git 저장소에서 목록을 일부 잃은 매니페스트를 만들고 기준 CLI의 성공을 재현한다.
2. Git 경로 수집을 공유하고 불일치 시 종료 코드 1과 재생성 안내를 반환한다.
3. 정상 스냅샷, 기존 패치 검사, staged-only 변경, 특수 문자 파일명과 비정상 목록을 계약 테스트에서 확인한다.

## Testing Strategy

- macOS 기본 Python에서 `python3 -B -m unittest scripts.tests.test_codex_context`를 실행한다.
- 전용 워크트리에서 snapshot과 check 명령을 확인하고 Codex/Claude parity와 Git diff를 검사한다.
- 변경 범위 판정기를 Plan, UI Test, Resolve 시점에 실행한다. Python 리뷰 도구와 계약만 바뀌므로 네이티브 앱 실행과 캡처는 범위에서 제외한다.

## 위험과 경계 조건

- staged 변경을 작업 파일에서 되돌린 경우에도 두 범위를 합쳐 해당 경로를 유지한다.
- NUL 구분과 정렬을 기존과 같은 방식으로 적용한다.
- 기존의 정확한 매니페스트는 새 검증에서도 재사용할 수 있다. 잘못된 매니페스트는 다시 수집한다.
- 추가 Git 조회 비용을 확인한다. 기존 전체 워크트리 해시를 다시 계산하는 코드는 추가하지 않는다.
