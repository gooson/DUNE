---
topic: session-efficiency-followup
date: 2026-12-21
status: implemented
confidence: medium
related_solutions:
  - docs/solutions/architecture/2026-09-26-codex-token-efficiency.md
  - docs/solutions/general/2026-12-06-session-audit-spawn-metadata.md
---

# DUNE 세션 비용 후속 개선

## Context

12월 12일 도입 전후 동일 8일 23시간 45분의 관측에서 DUNE의 신규 입력+출력은 54,102,941→121,423,057, 메인 완료 턴은 154→336이었다. 메인·하위 에이전트 합계는 완료 턴당 15.2% 감소했으나 자동 권한 검토는 13,283,454→45,885,614로 증가했다. 같은 실행 상태의 반복 응답은 완료 턴당 5.46→3.60이었다. 기간과 작업 구성 차이를 고려해 실측과 인과 효과를 구분한다.

## Requirements

- 자동 검토 요청의 정확한 관측과 반복 후보를 집계하되 권한, 승인 및 공개 범위를 유지한다.
- 일반 작업은 실제 지원되는 Sol 6.2 Medium을 배정하고 위험·사용자 지정에 따라 상향한다.
- 작업 단계 인계에는 짧은 검증 요약과 snapshot/evidence ID를 사용한다. 원본 출력은 로컬에 보관하고 모델에 재출력하는 양을 제한한다.
- 진행 중인 프로세스는 기존 runner의 follow 및 대기 핸들을 이용하며, 한 worktree의 실행·검증 계약을 유지한다.
- 동일한 기간의 감사 JSON을 직접 비교하고 실제 모델·승인·대기·커버리지를 주간 보고한다. 검증 품질, 실제 workload와 모델별 실측이 부족하면 판정을 보류한다.

## Approach

기존 감사·snapshot·pipeline·ship 도구를 확장한다. 전역 권한/자동 검토의 내부 정책이나 현재 parent 모델을 교체할 수 없으므로 저장소에서 제어 가능한 배정, 요청 및 출력 경로를 개선한다. 비교는 과거 실측과 이번 실제 리뷰 실행 및 후속 주간 관측으로 진행하며 절감 측정용 중복 출시를 만들지 않는다.

## Affected Files

| File | Description |
|---|---|
| `scripts/audit-agent-sessions.py`, 감사 테스트 | 실제 자동 검토 요청 분류, 반복 후보, 근거 유무 집계 |
| `scripts/compare-session-windows.py`, 대응 테스트 | 동일 기간 신규 토큰/턴·모델·역할·대기·권한 검토와 자료 누락의 비교 |
| `scripts/codex-context.py`, 대응 테스트 | 검증 가능한 snapshot 기반 짧은 단계 인계 및 필요한 로그 구간의 제한 출력 |
| `.codex/agent-map.md`, `.codex/skill-compat.md`, `.codex/token-efficiency.md`, `AGENTS.md` | 실제 routing/권한 요청·대기·인계·주간 평가 절차 |
| `docs/solutions/architecture/` | 관측 결과, 운영 및 재현 방법 보존 |

## Implementation Steps

1. 감사의 실제 승인 요청과 동일 부모 턴 내 반복 후보를 추가한다. 원문·명령·권한 정보는 결과에 저장하지 않고 실행 안전 여부를 판단하지 않는다.
2. 기존 감사의 동일 기간 비교기를 추가한다. 프로젝트/역할별 신규 토큰, 핵심 모델, 실행/동일 상태 지표, 자료 누락을 요약한다. 12월 21일 저장된 실제 전후 감사로 기존 수치와 대조한다.
3. 기존 context 도구에서 snapshot 검증과 짧은 인계·로그 구간 출력을 지원한다. 원본 데이터를 수정하지 않고 stale·누락·잘못된 범위를 거부한다.
4. 운영 adapter에 실제 지원 모델의 배정, 단계 인계, 권한 범위와 기존 runner 재사용을 연결한다. weekly automation은 한국 시간 월요일 09:00에 같은 기준으로 실제 데이터를 비교한다.
5. 관련 계약 유닛 테스트 및 현재 브랜치의 실제 리뷰 실행을 계측한다. 비교 가능한 새 작업을 사전 배정한 경우 해당 Sol High/Medium 관측을 파일럿으로 기록하며, 20쌍의 품질·비용 기준을 충족하기 전에는 장기 절감의 인과 효과를 확정하지 않는다.

## Testing Strategy

- Python 유닛: `scripts.tests.test_audit_agent_sessions`, `scripts.tests.test_compare_session_windows`, `scripts.tests.test_codex_context`, 기존 `scripts.tests.test_compare_session_efficiency` 및 `scripts.tests.test_codex_pipeline` 관련 계약.
- 실제 12월 21일 감사 JSON으로 역할별·턴별 집계 및 변화율을 교차 확인. 이번 실행의 실제 기록을 가능한 범위에서 측정하고 이후 주간 자동화로 추적.
- 실제 차이 확인, adapter parity 및 `git diff --check`. 변경 범위는 Codex 로컬 도구/문서이며 앱 빌드, UI 게이트, 디자인맵 재캡처는 적용하지 않는다.
- Ship: `Work/tooling-contracts` 로컬 계약, 변경 diff 리뷰 및 원격 보호 규칙 확인. 앱 선택 CI에 대한 독립 사용자 요구가 동일하게 적용될 때만 기다린다.

## Risks and Edge Cases

| Risk | Handling |
|---|---|
| 중복 rollout, 누락된 기록, 승인 요청의 잘린 본문 | 기존 ID 중복 제거 유지, 요청 불명/충돌과 누락 공개 |
| 권한 요청 반복을 모두 낭비로 오인 | 동일 요청은 후보로만 집계하고 fresh state와 권한 의무 확인 |
| 모델 선택과 실제 실행 불일치 | 실제 모델·추론 usage를 사용, unsupported 시 명시적 fallback |
| 새 검증 또는 phase 전환에서 stale receipt 사용 | 기존 snapshot/receipt 검증을 실행한 후 인계 및 재사용 |
| 측정 효과를 과금·장기 인과 효과로 과장 | 신규 토큰, 출력 bytes, 실행 시간과 품질을 각각 측정 |

## Result

- 실제 비교 실험·선별 검증과 주간 계측은 [해결책 기록](../solutions/architecture/2026-12-22-measured-session-efficiency.md)을 참고한다. 승인, 모델, 증거 인계, 대기 및 출력의 운영 계약을 반영했다. 장기 모델 효과는 사전 배정한 작업 쌍과 주간 평가에서 계속 측정한다.
