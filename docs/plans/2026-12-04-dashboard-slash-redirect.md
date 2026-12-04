---
topic: dashboard-slash-redirect
date: 2026-12-04
status: implemented
category: plan
tags: [dashboard, http, relative-links]
confidence: high
related_solutions:
  - docs/solutions/general/2026-10-31-offline-html-dashboard.md
related_brainstorms: []
---

# 구현 계획: 문서 서버의 디렉터리 주소 정규화

## 배경

끝에 슬래시가 없는 디자인맵 주소에서 문서 서버가 변환한 HTML을 바로 응답한다. 예를 들어 `/docs/design/phone-design-map/actual`에서 `regular/index.html`을 열면 브라우저가 `actual/` 밖의 경로를 요청한다. 같은 양식의 임시 디자인맵을 기존 HTTP 테스트 도구에 넣어 슬래시 없는 GET이 200이며 Location이 비어 있음을 재현했다.

열린 PR은 0개였다. Duo 접힘 이슈 #1011은 별도 네이티브 UI 검증과 실기기 범위가 필요하다. 최근 문서 색인 및 탐색 최적화는 main에 반영됐다. 이번 문제는 로컬 서버에 한정되며 실제 HTTP 상태와 실제 디자인맵의 하위 링크로 재현할 수 있다.

## 요구사항

- 조회가 허용된 index 디렉터리에서만 끝 슬래시를 붙인 주소로 301 응답을 보낸다.
- 요청의 경로 인코딩과 쿼리를 유지한다. GET과 HEAD의 리디렉션은 본문이 비어 있고 길이가 0이어야 한다.
- 변환된 HTML, index 직접 열기, 숨김 경로와 index 없는 디렉터리의 접근 정책을 유지한다.

## 영향 파일

| 파일 | 변경 |
|---|---|
| `scripts/serve-docs-dashboard.py` | 디렉터리 주소 리디렉션 |
| `scripts/tests/test_serve_docs_dashboard.py` | HTTP 회귀 계약 |
| `docs/solutions/general/2026-12-04-dashboard-slash-redirect.md` | 재현 방법과 후속 검증 기록 |

## 구현 단계

1. `scripts/tests/test_serve_docs_dashboard.py`에 슬래시 없는 문서 GET/HEAD와 리디렉션 도착지에서 하위 링크를 확인하는 계약을 추가하고 수정 전에 실패를 확인한다.
2. `scripts/serve-docs-dashboard.py`의 기존 index 확인 직후에 HTTP 리디렉션을 처리한다. 표준 라이브러리와 같은 상태/길이를 사용하고 목적지는 이 서버의 경로에 한정한다.
3. `python3 -B -m unittest scripts.tests.test_serve_docs_dashboard`, parity, diff 검사와 실제 디자인맵 HTML 및 하위 링크에 대한 로컬 HTTP 요청을 수행한다.

## 대안과 위험

문서 HTML의 링크를 모두 고치거나 별도의 HTML base를 넣으면 문서 복사와 브라우저 이용 시 주소 자체가 그대로 남는다. 서버가 먼저 정규화하면 이미 정상인 주소와 직접 index 접근을 동일하게 처리할 수 있다. 쿼리 손실과 루프는 쿼리가 있는 GET, 이미 정규화된 GET으로 검사한다. 공개 index 검사를 앞에 유지하고 주소의 인코딩을 보존한다. 앱 소스, 앱 UI, 디자인맵 원본과 실제 캡처에는 변경이 없다.
