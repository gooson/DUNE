---
tags: [codex-pipeline, git, verification-receipts]
topic: pipeline-git-report
date: 2026-12-06
category: plan
status: approved
confidence: high
related_solutions: [docs/solutions/testing/2026-12-05-pipeline-report-receipts.md, docs/solutions/testing/2026-12-06-check-git-errors.md]
related_brainstorms: []
---

# Git 조회 실패 시 파이프라인 보고서 유지

## 배경

성공한 체크와 통과한 단계의 유효성을 확인할 때 Git으로 워크트리 fingerprint를 계산한다. HEAD가 아직 커밋이 없는 브랜치를 가리키면 Git 조회가 실패하고 CLI는 JSON을 출력하기 전에 종료한다. Git 검증을 요구하지 않는 기존 실패 기록도 이때 함께 누락된다. 최신 main, 열린 PR #1117, 이슈 #1011과 기존 개선 브랜치의 범위를 확인했다.

## 요구사항

검증할 수 없는 영수증은 기존 부분 보고서의 `invalid_receipts`에 파일명과 원인을 기록하고 종료 코드 1을 반환한다. 읽을 수 있는 기록과 원본 영수증 및 로그를 보존한다. Git 복구 후에는 기존 영수증을 다시 검증할 수 있어야 한다.

## 접근법

보고서를 모으는 기존 영수증 단위 예외 처리에 Git 하위 프로세스 오류를 포함한다.

| 대안 | 영향 | 판단 |
|---|---|---|
| CLI 최상위 예외 처리 | 종료 코드는 남지만 다른 영수증이 누락됨 | 현재 문제 |
| `stale` 상태 처리 | Git 조회 자체가 실패해도 정상 종료로 해석될 수 있음 | 제외 |
| 영수증별 Git 오류 처리 | 부분 보고서의 스키마와 종료 코드를 재사용 | 채택 |

## 영향 파일

| 파일 | 변경 내용 |
|---|---|
| scripts/codex-pipeline.py | 보고서 집계 시 Git 조회 실패를 해당 영수증에 기록 |
| scripts/tests/test_codex_pipeline.py | 부분 출력, 원본 증거 보존 및 HEAD 복구 확인 |
| docs/solutions/testing/2026-12-06-pipeline-git-report.md | 진단과 회귀 검증 기록 |

## 구현 단계

1. 임시 Git 저장소에 성공 체크, 해당 체크를 참조하는 통과 단계, 독립 실패 단계를 만들고 HEAD를 미생성 브랜치에 연결해 JSON 누락을 재현한다.
2. 집계 루프의 예외 처리 범위를 확장한다. 전체 `report`, 전체 `status`, ID 지정 `status`의 JSON과 종료 코드를 확인한다.
3. HEAD 복구 후 원래 결과와 원본 파일의 바이트 일치를 확인하고 해결책을 기록한다.

## 경계 조건

| 조건 | 기대 동작 |
|---|---|
| 체크 및 종속 단계의 Git 검증 실패 | 각각의 파일명과 원인을 보고 |
| 독립 실패 단계의 조회 | 기록된 상태를 그대로 반환 |
| HEAD 복구 | 원래 체크와 단계의 검증을 재개 |
| 처음부터 저장소를 확인할 수 없음 | 기존 명령 단위 실패 처리 |

## 테스트 전략

회귀를 기준 코드와 수정 코드에서 실행한다. 기존 보고서와 ID 필터링, 단계 증거 검증, fingerprint 재사용의 Python 계약 및 parity와 diff를 확인한다. 변경 범위는 호스트 보고서 CLI와 계약 테스트다.

## 위험

Git 검증 실패를 성공으로 표시하면 과거 증거가 잘못 활용될 수 있다. 종료 코드 및 해당 영수증의 목록과 HEAD 복구 결과를 함께 확인한다.

## 신뢰도

높음. 기존 예외 처리 분기와 실제 Git을 사용하는 CLI 회귀 테스트로 범위를 제한한다.
