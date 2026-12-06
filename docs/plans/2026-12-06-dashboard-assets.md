---
topic: Dashboard assets per response
tags: [dashboard, docs-server, performance]
date: 2026-12-06
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/general/2026-10-31-offline-html-dashboard.md
related_brainstorms: []
---

# 구현 계획 — 응답당 대시보드 자산 한 번 읽기

## 배경

로컬 문서 서버는 중첩 문서마다 보호 설정과 UX 스크립트를 다시 읽는다.
Cardio Atlas 디자인 페이지의 응답 한 건에서 두 파일을 각각 두 번 읽는다.
바깥 문서와 중첩 문서에는 같은 설정이 적용된다.

## 요구사항

응답마다 삽입할 HTML을 한 번 준비한다. 다음 응답에서는 현재 자산을 새로 읽고
생성되는 응답의 바이트는 기존과 동일하게 유지한다.

## 접근 방식

재귀 처리 전에 공통 HTML을 준비한다. 응답 안에서 공유하면 로컬 자산 편집 시
별도 캐시 갱신 절차가 필요 없다.

## 영향 파일

| 파일 | 변경 |
| --- | --- |
| `scripts/serve-docs-dashboard.py` | 응답 안에서 삽입할 HTML 재사용 |
| `scripts/tests/test_serve_docs_dashboard.py` | 중첩 문서와 연속 응답에서 자산 읽기 횟수 검증 |

## 구현 단계

1. 중첩 문서 fixture로 중복 읽기를 재현한다.
2. 응답 진입점에서 삽입할 HTML을 준비하고 기존 재귀 처리에 전달한다.
3. 서버와 빌더의 계약 테스트를 실행한다. 디자인 HTML의 응답 바이트와 저장소
   설정 일치 여부를 비교한다.

## 경계 조건과 위험

| 조건 | 처리 |
| --- | --- |
| 이미 스타일이 적용된 문서 | 기존 표식 검사 유지 |
| 중첩 깊이, 이스케이프, CSP, sandbox | 기존 변환과 응답 바이트 비교 |
| 자산 편집 또는 다른 경로 요청 | 요청마다 파일을 새로 읽고 응답 설정 생성 |

## 테스트 전략

```sh
python3 -B -m unittest scripts.tests.test_serve_docs_dashboard scripts.tests.test_build_docs_dashboard
```

동일한 스타일, 브리지, origin으로 디자인 HTML을 변환해 기준 커밋과 비교한다.
변경 파일을 바탕으로 앱 UI 테스트 범위를 확인한다.
