---
topic: 파이프라인 실행 기록 검증
tags: [codex-pipeline, verification, receipt]
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions: [../solutions/testing/2026-12-05-invalid-check-receipt.md]
related_brainstorms: []
---

# 파이프라인 실행 기록 검증

## 배경과 요구사항

기준 커밋에서 이전 check의 attempts가 null이거나 마지막 상태가 알 수 없는 값이면 새 검증을 시작한다. 마지막 항목이 null이면 traceback이 출력된다. 새 검증을 시작하기 전에 기록의 형태와 상태를 확인하고, 확인할 수 없는 기록은 파일명을 표시하며 보존한다.

## 접근 방식

기존 마지막 시도 검사와 정상 상태 목록을 재사용한다. 새 실행을 승인하는 경로는 기존 파일의 마지막 상태와 현재 ID의 전체 재시도 이력을 확인해야 한다. 오류만 포착하는 방식은 null이 정상 기록처럼 처리되는 경우를 놓친다.

| 영향 파일 | 변경 |
| --- | --- |
| scripts/codex-pipeline.py | 실행 직전 기록 검증 및 파일명 진단 |
| scripts/tests/test_codex_pipeline.py | 격리된 저장소를 사용하는 CLI 계약 회귀 |
| docs/solutions/testing/2026-12-05-pipeline-history.md | 원인과 확인 절차 |

## 구현 순서와 검증

1. 잘못된 형태와 알 수 없는 상태를 이전 파일에서 재현한다. 정상 완료 상태와 살아 있는 프로세스 차단을 보존한다.
2. CLI 계약에서 오류 종료, 기록 바이트 보존, 새 로그와 자식 프로세스 부재를 확인한다. 손상된 과거 시도가 동일 ID의 재시도 경로에 남은 경우도 확인한다.
3. Python 계약, UI 영향 판정, parity, diff를 확인한다. 앱 타깃과 화면에 영향이 없어 Xcode 실행과 디자인맵 캡처는 적용 범위 밖이다.

## 위험과 경계

기존 CLI가 기록한 상태와 진행 중인 프로세스 처리의 호환성이 중요하다. 상태 값은 현재 report의 허용 목록을 사용하고, 정상 실행 및 중단·복구의 기존 계약을 재사용한다.
