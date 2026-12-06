---
topic: watch-runtime-version
tags: [watchos, simulator, preflight, unit-runner]
date: 2026-12-06
category: plan
status: approved
confidence: high
related_solutions: [docs/solutions/testing/2026-11-29-watch-latest-preflight.md]
related_brainstorms: []
---

# Watch 단위 테스트의 런타임 버전 표기 일치

## 배경과 요구사항

같은 이름의 27.0과 27.2 Watch 런타임이 가용할 때 27.0.0 요청은 자동 선택에서 27.2로 넘어간다. 이름과 버전을 명시한 목적지는 27.0을 찾지 못한다. 두 경로에서 숫자로 동일한 버전의 기기를 선택한다.

## 접근

최신 버전 비교에 이미 쓰는 `parse_version`을 고정 버전 비교에도 적용한다. 문자열 일치로 특정 표기만 추가하면 반대 표기에서 같은 문제가 남는다. 기기 가용성, 명시 ID, 복제본의 런타임 식별자와 기기 유형 검사는 기존 방식으로 판정한다.

## 영향 파일

| 파일 | 변경 |
| --- | --- |
| `scripts/lib/watch-simulator-preflight.py` | 고정 목적지와 자동 선택의 버전 일치에 숫자 튜플을 사용한다. |
| `scripts/tests/test_watch_simulator_preflight.py` | 두 CLI 선택 경로와 서로 다른 버전 및 모호한 목적지를 검증한다. |

## 구현 단계

1. 같은 이름의 두 런타임으로 고정 목적지 실패와 자동 선택의 OS 변경을 재현한다.
2. 고정 버전은 동등한 런타임을 탐색하고, 자동 선택은 동등한 버전을 우선 순위에 반영한다.
3. Watch 검증 계약, 실행기 통합 fixture, dry-run, parity 및 diff를 확인한다.

## 경계 조건과 검증

숫자로 다른 버전은 고정 요청을 충족하지 않는다. 같은 숫자 버전에서 이름이 같은 기기가 여러 대면 고정 목적지는 ID를 요구한다. 자동 선택의 가용 fallback과 기존 `OS=latest` 선택은 계약 테스트로 확인한다. 실행기 통합 fixture는 원본과 복제본 ID 전달을 부팅 없이 검증한다. 앱 코드와 화면 범위는 UI 판정기로 확인한다.
