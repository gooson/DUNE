---
tags: [dashboard, documentation, http, redirect, relative-links]
category: general
date: 2026-12-04
status: implemented
severity: minor
related_files:
  - scripts/serve-docs-dashboard.py
  - scripts/tests/test_serve_docs_dashboard.py
related_solutions:
  - docs/solutions/general/2026-10-31-offline-html-dashboard.md
---

# 문서 서버에서 디자인맵 하위 링크 열기

## 문제

`/docs/design/phone-design-map/actual`을 열면 서버가 바로 200으로 변환된 HTML을 반환했다. 이 주소에서 브라우저는 `regular/index.html`을 `/docs/design/phone-design-map/regular/index.html`로 해석한다. 실제 링크의 목적지는 `/docs/design/phone-design-map/actual/regular/index.html`이다.

## 해결

문서 서버는 디렉터리의 공개 `index.html`을 확인한 뒤, 슬래시 없는 GET과 HEAD를 슬래시가 붙은 주소로 301 리디렉션한다. Location에는 경로의 퍼센트 인코딩과 쿼리를 유지한다. 브라우저는 새 주소를 기준으로 상대 링크를 해석한다. 숨김 경로와 공개 index가 없는 디렉터리는 기존 접근 검사에서 차단된다.

`scripts/tests/test_serve_docs_dashboard.py`의 HTTP 계약은 GET·HEAD 상태, Location, 빈 응답 본문, 이중 슬래시 경로, 정규 주소와 하위 문서 접근을 확인한다.

## 검증 및 예방

```bash
python3 -B -m unittest scripts.tests.test_serve_docs_dashboard
python3 scripts/serve-docs-dashboard.py --port 8765
```

로컬 서버에서 `/docs/design/phone-design-map/actual?view=phone%2Fregular`는 `/docs/design/phone-design-map/actual/?view=phone%2Fregular`로 이동한다. 도착 문서의 `regular/index.html`과 index 직접 주소는 모두 200을 반환한다. 새 디렉터리 변환 경로를 검증할 때는 정규 주소 도착 후 상대 링크 하나까지 확인한다.

## 배운 점

디렉터리 index의 상대 링크는 브라우저가 실제로 받은 URL에 의존한다. 서버에서 변환한 HTML을 반환하기 전에 표준 디렉터리 리디렉션을 적용하면 문서마다 링크를 고칠 필요가 없다.
