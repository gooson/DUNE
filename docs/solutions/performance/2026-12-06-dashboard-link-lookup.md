---
tags: [python, dashboard, html-inventory, link-resolution, caching]
category: performance
date: 2026-12-06
status: implemented
severity: minor
related_files:
  - scripts/build-docs-dashboard.py
  - scripts/tests/test_build_docs_dashboard.py
related_solutions:
  - docs/solutions/performance/2026-12-04-dashboard-inventory.md
---

# 문서 대시보드의 링크 대상 조회 재사용

## Problem

대시보드 생성기의 `inventory()`는 각 HTML 링크와 메타 리디렉션을 읽을 때 파일 경로와 존재 여부를 다시 확인했다. 같은 폴더의 캡처 문서들이 하나의 색인을 반복 참조해 HTML 543개에서 경로 해석이 8,526회 발생했다. 같은 후보 경로를 다시 확인한 횟수는 692회였다.

## Solution

`inventory()` 안의 `resolve_target()`에 `functools.cache`를 적용한다. 문서 부모 경로와 디코딩한 URL 경로를 합친 값을 사용하므로 쿼리와 조각 식별자가 달라도 실제 후보가 같으면 결과를 공유한다. 경로 해석 뒤 기존 저장소 범위와 일반 파일 여부를 검사하며, 조회에 실패한 후보도 한 번의 수집 안에서 재사용한다. 다음 수집은 새 캐시로 시작한다.

| 파일 | 변경 |
|---|---|
| `scripts/build-docs-dashboard.py` | 링크와 메타 리디렉션에서 파일 대상 조회를 공유 |
| `scripts/tests/test_build_docs_dashboard.py` | 중복 조회, 디렉터리 구분, 다음 수집의 삭제·생성 반영을 확인 |

## Prevention

경로 조회 최적화는 같은 문서 트리를 입력으로 조회 횟수와 생성물 바이트를 함께 비교한다. 기존 체크인 색인의 최신 여부는 `--check`로 따로 확인한다. 이번 기준 브랜치의 체크인 색인은 이미 문서 8개를 누락했다.

```sh
python3 -B -m unittest scripts.tests.test_build_docs_dashboard scripts.tests.test_serve_docs_dashboard
```

## Lessons Learned

동일한 543개 문서에서 경로 해석은 8,526회에서 7,834회(8.1%)로 줄었고 HTML·CSS·SVG 4개의 SHA-256은 일치했다. 한 Mac에서 교차 실행한 7회 중앙값은 약 604ms에서 596ms로 바뀌었다. 변동 범위가 겹쳐 실행 시간 개선을 단정하기 어렵다. Python 할당 추적의 피크는 한 번의 관측에서 약 1.35MiB 늘었다.
