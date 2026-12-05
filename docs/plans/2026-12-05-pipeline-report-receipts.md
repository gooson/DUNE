---
topic: 파이프라인 보고의 손상된 영수증 처리
tags: [codex-pipeline, receipts, verification]
date: 2026-12-05
category: plan
status: approved
confidence: high
related_solutions: [docs/solutions/testing/2026-12-04-pipeline-phase-evidence.md]
related_brainstorms: []
---

# 파이프라인 보고의 손상된 영수증 처리

## 배경

`report`가 검증 또는 단계 영수증 JSON을 읽지 못하면 하나의 오류를 출력하고 종료한다. 같은 워크트리에서 읽을 수 있는 나머지 결과를 함께 확인할 수 없다. `status <ID>`도 무관한 영수증을 읽다가 같은 오류로 종료할 수 있다.

## 요구사항과 접근

- `report`와 전체 `status`는 읽을 수 있는 결과와 문제가 있는 파일의 이름·사유를 JSON에 함께 출력한다. 불완전한 조회는 종료 코드 1을 유지한다.
- `status <ID>`는 해당 ID의 검증 및 단계 파일만 확인한다. 유효한 결과의 형식, 조회 잠금 및 승인 경로의 기존 검증을 유지한다.
- 첫 오류에서 종료하면 전체 상태를 찾기 어렵다. 오류를 무시하고 성공하면 결과를 과신할 수 있다. 읽을 수 있는 결과와 실패 상태를 함께 반환한다.

## 영향 파일

| 파일 | 변경 |
| --- | --- |
| `scripts/codex-pipeline.py` | 조회 범위 설정과 영수증별 오류 처리 |
| `scripts/tests/test_codex_pipeline.py` | 임시 Git 저장소에서 보고·필터·승인 계약 검증 |
| `docs/solutions/testing/2026-12-05-pipeline-report-receipts.md` | 복구 시 확인할 출력과 종료 상태 기록 |

## 구현 단계

1. 정상 체크와 정상 단계를 기록한 임시 저장소에 잘린 체크 JSON과 필수 필드가 빠진 단계 JSON을 만들어 재현한다.
2. 보고 시 영수증마다 오류를 모으고, ID를 지정한 경우 Git에 무관한 영수증을 읽지 않도록 지정된 파일만 조회한다.
3. 정상 결과, 부분 오류와 종료 코드, 대상별 조회, 체크 승인 거부를 CLI에서 검증한다.

## 테스트 전략과 위험

`python3 -B -m unittest -v scripts.tests.test_codex_pipeline` 및 Codex 저장소 계약, parity, diff를 검증한다. UI 판정은 실제 PR base에서 수행한다. 앱·런너·시뮬레이터 실행 설정에 영향이 없다. 정상·이전 형식의 영수증과 stale 판정은 기존 테스트로 보호한다. 저장소 잠금 오류는 조회 전체 실패로 유지한다.
