---
tags: [python, dashboard, html-inventory, directory-traversal]
category: performance
date: 2026-12-04
status: implemented
severity: minor
related_files:
  - scripts/build-docs-dashboard.py
  - scripts/tests/test_build_docs_dashboard.py
related_solutions:
  - docs/solutions/general/2026-10-31-offline-html-dashboard.md
---

# 문서 색인에서 제외 디렉터리의 탐색을 건너뛰기

## Problem

`Path.rglob("*.html")`로 하위 디렉터리를 탐색한 뒤 결과에 숨김 경로 필터를 적용했다. 기본 체크아웃에서는 다른 워크트리에서만 HTML 513개를 찾았다. CLI는 페이지 생성과 완료 메시지를 위해 목록을 두 번 수집했다.

## Solution

`document_files()`는 `os.walk`의 하위 디렉터리 목록에서 숨김 폴더와 `node_modules`를 제거한다. `main()`은 한 번 수집한 문서를 렌더링과 개수 출력에 사용한다. 목록을 직접 전달하지 않는 `render()` 호출도 지원한다.

| 파일 | 변경 |
|---|---|
| `scripts/build-docs-dashboard.py` | 제외 폴더를 진입 전에 걸러내고 수집한 목록을 재사용 |
| `scripts/tests/test_build_docs_dashboard.py` | 실제 디렉터리 방문과 생성·확인 모드의 수집 횟수 검증 |

## Prevention

- 탐색 최적화는 최종 목록과 함께 실제로 방문한 경로를 확인한다.
- 생성기 변경은 동일 입력의 바이트 비교와 임시 디렉터리의 생성 후 `--check`로 확인한다.

```sh
python3 -B -m unittest scripts.tests.test_build_docs_dashboard
```

## Lessons Learned

2026-12-04 기준 기본 체크아웃에서 한 번의 수집이 방문한 고유 디렉터리는 4,863개에서 2,239개로 줄었다. 수정 전후 각 5회 측정한 중앙값은 655ms와 514ms였다. 문서 목록 535개와 HTML·CSS·SVG 생성 바이트가 일치했다. 기준 브랜치에서 이미 오래된 `index.html`이 추적되고 있어, 해당 체크아웃의 `--check`는 실패하고 격리된 생성·확인 계약은 통과했다.
