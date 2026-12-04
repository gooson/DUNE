---
tags: [dashboard, generated-files, stale-index, python]
category: general
date: 2026-12-04
status: implemented
severity: minor
related_files:
  - index.html
  - scripts/build-docs-dashboard.py
  - scripts/tests/test_build_docs_dashboard.py
related_solutions:
  - 2026-10-31-offline-html-dashboard.md
  - ../performance/2026-12-04-dashboard-inventory.md
---

# 문서 대시보드의 오래된 색인 복구

## Problem

2026-12-04 기준 생성기는 HTML 문서 535개를 찾았지만 추적된 `index.html`에는 109개만 있었다. 대시보드의 검색과 정적 링크에서 426개가 누락됐다. 원본 문서가 바뀐 뒤 체크인된 생성물이 다시 생성되지 않았다. 기존 `--check`는 종료 코드 1을 반환했으나 확인해야 할 출력 경로가 없었다.

## Solution

동일한 인벤토리에서 정적 문서 행과 검색용 JSON을 재생성했다. 두 목록의 경로와 순서가 일치하고, 기존 109개가 모두 포함되는 것을 확인했다. 공유 CSS와 배경 SVG에는 차이가 없었다. 검사 모드는 없거나 내용이 다른 출력 경로를 저장소 기준으로 모두 나열하고 종료 코드 1을 유지한다.

## Prevention

문서 추가·삭제·제목 변경이나 토큰 변경 후 생성기를 실행한다. 아래 확인 명령이 보고한 생성물을 검토하고 원본 변경과 함께 커밋한다.

```sh
python3 scripts/build-docs-dashboard.py --check
python3 scripts/build-docs-dashboard.py
python3 scripts/build-docs-dashboard.py --check
```

## Lessons Learned

격리된 fixture의 생성·재검사 성공은 체크인된 산출물의 최신성을 증명하지 않는다. 검사 명령을 실제 체크아웃에서도 실행하고 정적 행과 검색 데이터가 동일한 문서를 가리키는지 대조한다. Headless Chromium에서 새 문서가 검색되어 미리보기로 열리는 것과 JavaScript 없이 원본 링크가 응답하는 것을 확인했다.
