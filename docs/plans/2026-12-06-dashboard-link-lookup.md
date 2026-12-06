---
tags: [python, dashboard, html-inventory]
topic: dashboard-link-lookup
date: 2026-12-06
category: plan
status: approved
confidence: high
related_solutions:
  - docs/solutions/performance/2026-12-04-dashboard-inventory.md
related_brainstorms: []
---

# 문서 대시보드의 반복 링크 조회 줄이기

## Context

기준 브랜치에서 HTML 543개를 수집하면서 경로를 8,526회 확인했다. 692회는 같은 경로를 다시 확인한 경우였다. 같은 폴더에 있는 여러 실제 화면 문서는 동일한 캡처 색인에 연결한다.

## Requirements

링크와 메타 리디렉션의 대상이 같은 파일이면 한 번의 수집에서 경로와 파일 존재 여부를 한 번 확인한다. 문서 목록, 정렬, 링크 그래프, 리디렉션 및 생성 바이트는 기준과 일치해야 한다.

## Approach

기존 URL 분석 뒤의 파일 경로 조회만 메모이제이션한다. 호출할 때마다 새 캐시를 만들어 다음 수집에서 파일 추가·삭제를 다시 확인한다.

| 대안 | 판단 |
|---|---|
| 수집에 한정한 경로 캐시 | 동일한 후보 경로의 조회를 공유하고 다음 수집에서는 초기화한다. |
| 전체 파일을 미리 수집 | 링크가 없는 파일도 검사하며 현재 심볼릭 링크의 해석을 따로 구현해야 한다. |

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/build-docs-dashboard.py` | 수집 내부에서 링크 대상 조회 공유 |
| `scripts/tests/test_build_docs_dashboard.py` | 조회 중복과 다음 수집의 갱신 계약 검증 |
| `docs/solutions/performance/2026-12-06-dashboard-link-lookup.md` | 들어온 경로와 출력 비교 결과 기록 |

## Implementation Steps

1. 적중과 누락을 모두 포함하는 임시 문서로 기존 조회 횟수를 확인한다.
2. 같은 부모 경로와 디코딩된 대상이 일치할 때 기존 파일 확인 결과를 재사용한다.
3. 계약 테스트를 실행하고 기준과 동일한 문서 트리에서 생성 바이트와 조회 횟수를 비교한다.

## Edge Cases

| 입력 | 기대 결과 |
|---|---|
| 같은 파일의 쿼리나 조각 식별자가 다름 | 링크 대상으로 등록하는 실제 경로는 같다. |
| 같은 상대 경로가 두 디렉터리에서 사용됨 | 각 문서의 부모 디렉터리를 기준으로 확인한다. |
| 파일이 없거나 다음 수집 전에 생성됨 | 해당 수집의 파일 상태를 반영한다. |
| 심볼릭 링크 또는 저장소 밖 대상 | 경로 해석 뒤 기존 저장소 범위 및 파일 검사를 적용한다. |

## Testing Strategy

대시보드 생성기 및 서버 계약, 생성 결과 바이트 비교, Python 어댑터 parity와 diff 검사를 실행한다. 기준의 체크인 HTML은 이미 최신 문서 8개를 빠뜨려 `--check`가 실패한다. 이번 검증은 동일 입력의 생성 결과와 격리 fixture의 생성 후 `--check`를 비교한다.

## Risks

캐시 크기는 실제 링크 후보 수에 비례한다. 수집이 끝나면 캐시도 해제되며, 수집 중 동일 후보에는 최초 파일 조회 결과를 적용한다.

## Confidence Assessment

같은 경로의 중복 조회를 계수하고 생성 결과를 직접 비교할 수 있어 신뢰도는 높다.
