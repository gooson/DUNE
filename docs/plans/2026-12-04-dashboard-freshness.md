---
tags: [dashboard, generated-files, documentation]
topic: dashboard-freshness
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions:
  - ../solutions/performance/2026-12-04-dashboard-inventory.md
  - ../solutions/general/2026-10-31-offline-html-dashboard.md
related_brainstorms: []
---

# 문서 대시보드 색인 갱신

## 배경과 목표

현재 추적된 루트 대시보드에는 109개 문서가 있고, 같은 체크아웃에서 생성기는 535개를 찾는다. 오프라인 문서 색인과 검색용 데이터에 누락된 문서를 복구한다. 생성물 검증에 실패하면 갱신해야 할 경로를 모두 출력한다.

## 접근

기존 HTML 인벤토리, 템플릿과 공유 스타일 입력을 그대로 사용한다. 수동 목록이나 별도 생성 경로 없이 동일 CLI에서 색인과 디자인 토큰의 유효성을 검사한다. 자동으로 파일을 수정하는 검사 흐름은 추가하지 않는다.

| 파일 | 변경 |
| --- | --- |
| `scripts/build-docs-dashboard.py` | 오래되거나 없는 생성물 경로 전체 출력 |
| `scripts/tests/test_build_docs_dashboard.py` | 정상 및 여러 생성물이 불일치하는 경우 계약 검증 |
| `index.html` | 저장소 문서 집합으로 재생성 |
| `docs/dashboard/README.md` | 고정 문서 개수를 제거하고 재생성 방법 안내 |

## 구현과 검증

1. 기존 CLI의 실패를 재현하고 임시 루트에서 누락 파일, 오래된 파일, 정상 파일을 함께 둔 계약 테스트를 추가한다.
2. 경로별 진단을 구현하고, 작업 트리에서 대시보드를 생성한다. 정상적인 `--check`가 성공하고 기존 생성 CSS와 SVG가 그대로인지 확인한다.
3. 정적 문서 행, 내장 검색 데이터, 기존 색인과 새 실제 화면 자료의 경로를 비교한다. 가능한 경우 화면과 입력을 점유하지 않는 브라우저에서 대표 문서 진입을 확인한다.

## 위험과 경계 조건

- HTML 원본을 수동으로 옮기면 자바스크립트 검색과 정적 목록이 달라질 수 있다. 두 목록을 동일 인벤토리에서 생성하고 결과를 대조한다.
- 여러 생성물이 없거나 오래되면 한 번의 검사로 모든 경로를 알려준다. 검사는 결과만 출력하고 파일을 쓰지 않는다.
- 작업은 문서 포털 생성기에 한정된다. 저장소 앱 UI 판정과 실제 앱 디자인맵 갱신 범위를 별도 확인한다.
