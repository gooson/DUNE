---
tags: [codex, session-audit, token-efficiency, approval-review]
date: 2026-12-12
category: plan
status: approved
---

# DUNE 세션 절감 실험

감사 집계의 소유권을 먼저 고정한다. 동일 결과의 반복 대기, 권한 확장 신호, 실제 모델·추론을 측정하고 각 실행 방식의 영향을 순서대로 비교한다.

## Affected Files

| 파일 | 적용 |
|---|---|
| `scripts/audit-agent-sessions.py` | 파일 소유 ID와 하위 스레드의 이력 경계, 확인된 대기 응답, 부모 턴별 자동 검토, 모델·추론 집계 |
| `scripts/tests/test_audit_agent_sessions.py` | 복제된 부모 이벤트, 대기 대상과 정상 종료, 자동 검토의 부모 턴 연결 회귀 |
| `AGENTS.md` | 실행 담당, 증거 인계, 요청 기반 감사 경로 |

## Implementation Steps

1. 고정된 기간으로 감사 CLI를 실행하고 변경 전후의 고유 응답 수, 세션·역할, 레거시 증가량을 대조한다.
2. DUNE의 장시간 검증 작업에서 기존 실행 세션으로 완료·실패·타임아웃을 기다린다. 같은 실행의 재조회가 이어지면 작업 소유자와 receipt를 다음 단계로 전달한다.
3. 자동 검토 사용량이 큰 부모 턴부터 실제 승인 동작과 권한 범위를 확인한다. 같은 권한과 결과를 제공하는 읽기 경로가 확인된 후보부터 시험한다.
4. 실행 경로와 게이트를 고정한 뒤 일반 작업에서 Sol 6.2 High와 Medium을 비교한다. Luna는 제한된 조회·분류 작업에서 별도 비교한다. 복잡한 동시성·복구·정합성은 Astra 검토를 사용한다.

## 감사 재현

```sh
python3 -B scripts/audit-agent-sessions.py \
  --start 2000-01-01T00:00:00+09:00 \
  --end 2026-12-12T18:38:29+09:00 \
  --output .codex-checks/session-audit/baseline.json
python3 -B -m unittest scripts.tests.test_audit_agent_sessions
```

로컬 압축 기록을 읽으려면 `zstd` CLI가 필요하다. `read_errors`, `malformed_lines`, 사용량 없는 세션 수를 확인한다. 파일이 추가되거나 삭제됐으면 파일 ID와 인덱스를 기간 필터 전에 대조한다. `.codex-checks/`의 상세 기록을 로컬에 보관한다.

- 새 입력+출력은 `input - cached + output`이다. 화면 캡처의 직렬화 bytes를 토큰으로 환산하지 않는다.
- `workflow.waiting_by_project`는 대상 ID가 확인된 호출, 대응 결과, 결과 없는 호출과 해석하지 못한 래퍼를 표시한다. 정상 실행 중인 두 결과를 동일 턴과 대상에서 비교한다. 확인 가능한 종료·실패·시간 초과와 상태 불명은 실행 중 결과와 구분한다. 셀 종료나 프로세스 종료 코드만으로 검증 통과를 판정하지 않고 실행기 receipt를 함께 확인한다. 기존 탐색 보고서와 비교할 때는 같은 버전으로 다시 계측한다.
- `workflow.approval_reviews_by_parent`를 프로젝트로 골라 상위 10개 부모 턴을 검토한다. 각 동작에 대해 정확한 요청·대상·실행 맥락과 권한 범위를 확인한다. 개별 승인과의 연결 정보가 없으면 근거 부족으로 기록한다. 동일한 원격 ref 조회 결과는 조회 이후 원격 변경 가능성과 최신 조회가 필요한지 확인한 후 재사용한다. 같은 부모 턴의 호출 신호 수만으로 승인 생략이나 자동 재시도를 결정하지 않는다. 스킬 이름으로 시작한 실제 출시를 검증할 때는 첫 푸시 SHA, PR 생성 응답, 일반 머지 커밋과 사용자 추가 답변 여부를 같은 세션에서 대조한다.
- `groups.model_effort`와 세션별 `usage_breakdown`을 실제 모델·추론 확인에 사용한다. `unknown`은 확인 가능한 설정이 없었다는 뜻이다.

## 실험과 완료 조건

| 단계 | 작업별 기록 | 확대 기준 |
|---|---|---|
| 대기 | 실행기·검증 소유자, receipt의 시작·종료, 확인 가능한 동일 상태 조회 수, 상태 변화와 실패 응답 | 실행 시간당 동일 결과 재조회 50% 감소, 변화·종료·실패 누락 0건 |
| 승인 | 부모 턴, 정확하게 연결된 승인 동작, 사용한 읽기 경로, 필요한 검토 결과 | 확인된 중복 조회 감소, 필수 검토 누락 0건 |
| 증거 재사용 | PR base, 변경 fingerprint, 대상 기기와 환경, selector, receipt·캡처 경로, 재실행 이유 | 유효한 증거 재사용 증가, 필수 게이트와 최종 보고의 누락 0건 |
| 모델 | 작업 유형·위험·플랫폼·selector, 최초 배정과 실제 모델·추론, 상향·하위 실행·후속 수정 포함 토큰, 자동 승인 검토, 시간과 결과 | 일반 작업 20쌍에서 쌍별 절감률 중앙값 15% 이상, 95% 구간 하한 양수, 필수 UI·테스트·승인과 재작업·P1/P2 지표 악화 없음 |

일반 작업은 같은 위험도와 검증 범위로 짝짓고 새 작업을 두 군에 무작위 배정한다. 실패와 재작업 사용량도 최초 배정군에 포함하고, 사용자가 지정한 모델과 추론 강도는 해당 작업에서 적용한다. 절감 측정을 위해 동일 작업의 전체 배포를 반복하지 않는다. 대기와 재사용은 [공통 실행 규칙](../../.codex/skill-compat.md)과 [동일 증거 기준](../../.codex/token-efficiency.md)을 따른다. 요청된 `$run`은 모든 필수 단계와 보고를 수행한다.

## 모델 비교 실행

별개의 새 작업을 사전 배정하고 로컬 manifest에 쌍을 기록한다. 실험 기간을 포함하는 감사 JSON과 manifest를 사용한다.

```json
{
  "pairs": [
    {
      "id": "pair-01",
      "high": {
        "sessions": ["task-high-session"],
        "required_checks_passed": true,
        "unresolved_p1_p2": 0,
        "rework_count": 0,
        "elapsed_seconds": 180
      },
      "medium": {
        "sessions": ["task-medium-session", "escalated-followup-session"],
        "required_checks_passed": true,
        "unresolved_p1_p2": 0,
        "rework_count": 0
      }
    }
  ]
}
```

```sh
python3 -B scripts/compare-session-efficiency.py \
  --audit .codex-checks/session-audit/pilot.json \
  --pairs .codex-checks/session-audit/pairs.json
```

- 비교 작업마다 전용 세션을 사용하고 사전 배정 기록을 남긴다. 각 arm의 `sessions`는 배정 당시 시작한 주 세션을 첫 번째에 둔다. 같은 작업의 모든 후속 턴과 실패·중단·상향·하위 작업 비용을 최초 배정에 포함한다. 로그에서 연결이 확인된 하위 세션이 목록에서 빠지면 판정을 보류한다. 별도 세션에서 이어진 작업의 연결이 로그에 없으면 입력자가 기록을 확인해 추가한다.
- 완료 또는 중단 증거를 확인한 작업만 기록한다. 감사 기간은 배정된 세션의 관측 전체 구간을 포함해야 한다. 최신 작업 이벤트가 완료 또는 중단인지, 첫 세션의 첫 사용량이 배정된 Sol 6.2 모델·추론으로 기록됐는지 확인한다. 관련 Codex 로그의 읽기·시간 누락 및 귀속을 확인할 수 없는 Codex 오류는 판정을 보류한다. 승인 검토의 부모 연결이나 집계 기간 내 완료·사용량 증거가 부족해도 보류한다.
- 양 군의 필수 검증과 미해결 P1/P2를 확인하고, Medium의 쌍별 재작업 증가를 표시한다. 쌍별 절감률 중앙값의 95% 구간은 독립적인 작업 쌍을 가정한 이항 순서통계량으로 구한다. 소표본으로 구간을 산출할 수 없으면 미확인으로 기록한다.
- 결과는 수동 검토 가능, 표본 수집 중, 품질·근거·비용 기준 보류 중 하나다. 검증·미해결 P1/P2·재작업 입력은 작업자가 증거를 확인해 기록한 값이다. 확대 적용 전에 해당 검증 receipt와 리뷰 결과를 확인한다. 입력 세션의 사용량이 확인되지 않으면 명시적인 오류를 반환한다.
