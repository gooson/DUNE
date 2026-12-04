---
tags: [dashboard, html-inventory, performance]
topic: dashboard-inventory
category: plan
date: 2026-12-04
status: approved
confidence: high
related_solutions:
  - docs/solutions/general/2026-10-31-offline-html-dashboard.md
related_brainstorms: []
---

# 문서 대시보드 목록 탐색 비용 줄이기

기본 체크아웃에서는 HTML 후보 1,049개 중 513개가 색인에서 제외되는 다른 워크트리에 있었다. 생성과 `--check` 모두 페이지를 만든 뒤 개수를 출력하려고 HTML 목록을 다시 수집한다.

## Affected Files

| 파일 | 변경 | 목적 |
|---|---|---|
| `scripts/build-docs-dashboard.py` | 수정 | 제외 경로 진입 생략과 문서 목록 재사용 |
| `scripts/tests/test_build_docs_dashboard.py` | 수정 | 실제 탐색 경로와 두 CLI 모드 검증 |

## Implementation Steps

1. 상위 디렉터리부터 탐색하면서 이름이 점으로 시작하거나 `node_modules`인 하위 디렉터리를 제거한다. 기존 목록과 정확히 비교할 수 있도록 HTML 필터와 최종 정렬 기준을 유지한다.
2. CLI에서 수집한 목록을 렌더링과 문서 수 출력에 전달한다. 기존 `render()` 호출 형태도 유지한다.
3. 임시 저장소 구조에서 숨김 폴더, 의존성 디렉터리 및 공개 HTML을 확인하고 생성·확인 모드가 한 번씩 탐색하는지 검사한다. 실제 파일을 기준 코드와 새 코드로 각각 렌더링해 바이트 단위로 비교한다.

## Testing Strategy

- Python 대시보드 계약, `--check`와 생성 동작, 저장소 parity 및 diff 검사.
- 동일 입력에 대한 HTML 및 CSS·SVG 생성 바이트의 일치 여부를 비교한다. 기준 체크아웃의 추적된 HTML에 기존 생성 차이가 있으므로 정상 생성·확인 경로는 격리된 복사본에서 검증한다.

## Risks

숨김 파일 및 디렉터리, 중첩된 `node_modules`, 링크된 디렉터리, 다른 HTML과 이름이 같은 대시보드 파일을 확인한다. 앱 실행이나 화면 디자인 변경은 없다.
