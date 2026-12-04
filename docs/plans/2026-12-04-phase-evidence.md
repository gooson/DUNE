---
topic: Pipeline phase evidence identity
tags: [codex-pipeline, testing, verification]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions: [docs/solutions/testing/2026-12-04-pipeline-finite-timeout.md]
related_brainstorms: []
---

# 파이프라인 단계 완료 판정을 검증 실행에 연결

## 배경

같은 검증 ID와 인자로 다시 실행하면 새 성공 기록이 이전 단계 판정의 근거를 대체한다. 수정 전 CLI에서 검증과 단계 완료를 기록하고 소스를 바꾸자 판정이 `passed`에서 `stale`로 바뀌었다. 새 검증만 실행하자 단계 완료를 다시 기록하기 전에 `passed`로 돌아왔다.

## 요구사항

- 단계 완료에 연결된 검증 실행과 저장소 fingerprint가 모두 유효한 동안 판정을 유지한다.
- 검증 실행을 교체하면 같은 ID와 인자를 써도 단계 완료를 다시 기록할 때까지 `stale`을 반환한다.
- 이전 형식의 기록은 가장 최근에 일치한 검증이 단계 판정 시각까지 끝난 경우에 유효한 것으로 처리한다.

## 접근

단계 완료를 기록할 때 검증 로그의 기존 고유 이름을 보존한다. 현재 검증의 경로, 해시, fingerprint를 기존 함수로 확인한 뒤 그 이름을 단계에 저장한 값과 비교한다. 이전 형식은 실행 종료 시각과 판정 시각을 사용한다. 별도의 검증 기록을 복제할 필요 없이 각 실행을 구별할 수 있다.

## 영향 파일

| 파일 | 변경 |
|---|---|
| scripts/codex-pipeline.py | 단계에 검증 로그 식별자를 저장하고 보고 시 비교 |
| scripts/tests/test_codex_pipeline.py | 새 기록과 이전 형식의 단계 판정을 CLI에서 확인 |

## 구현 순서

1. 격리한 Git 저장소에서 `passed → stale → passed` 흐름을 재현한다.
2. 새 단계 기록을 검증 로그 이름에 연결하고 상태를 보고할 때 이를 비교한다.
3. 무효화, 재승인, 이전 기록의 판정을 회귀 테스트로 고정한다.

## 경계 조건

| 상황 | 처리 |
|---|---|
| 같은 검증이 다시 성공함 | 검증은 성공으로 표시하고 이전 단계 판정은 다시 기록할 때까지 stale |
| 검증 로그 식별자가 없는 이전 형식 | 검증 종료와 단계 판정 시각이 유효하고 순서가 맞을 때 판정 유지 |
| 리뷰 문서로 통과하거나 범위에 해당하지 않는 단계 | 기존 문서 해시와 fingerprint 검사 적용 |

## 테스트 전략

Python 파이프라인 계약, Codex·Claude 설정 일치, Git diff를 검증한다. 회귀 테스트에서 `status`와 `report`를 모두 호출한다. UI CI가 Python 계약을 소비하며 앱 코드와 기기 실행에는 영향이 없다.
