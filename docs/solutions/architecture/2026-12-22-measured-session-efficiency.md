---
tags: [codex, token-efficiency, approval-review, guardian, session-audit, model-routing, bounded-output, weekly-audit]
date: 2026-12-22
category: architecture
status: implemented
severity: important
related_files:
  - scripts/audit-agent-sessions.py
  - scripts/compare-session-windows.py
  - scripts/codex-context.py
  - .codex/agent-map.md
  - .codex/skill-compat.md
  - .codex/token-efficiency.md
related_solutions:
  - docs/solutions/architecture/2026-09-26-codex-token-efficiency.md
  - docs/solutions/general/2026-12-06-session-audit-spawn-metadata.md
---

# 실제 세션 비용과 반복 검토 개선

## Problem

12월 12일 개선 전후 동일 8일 23시간 45분의 DUNE 관측 신규 입력+출력은 5,410만에서 1억 2,142만으로 증가했다. 완료된 메인 턴은 154에서 336으로 증가했고 메인·하위 에이전트 합계는 턴당 15.2% 감소했다. 자동 권한 검토는 완료 턴당 58.3% 증가했으며 동일 상태 재조회도 계속 발생했다. 자동 검토의 정확한 요청 유형, 감사 버전, 제외 턴 범위를 함께 기록해야 다음 절감 조치의 기준이 명확해진다.

## Solution

| 변경 | 검증 가능한 동작 |
|---|---|
| `audit-agent-sessions.py` | 실제 자동 검토 요청과 한 턴 내 반복 후보, 신규 토큰 및 누락을 관측. 일반 shell/tool JSON과 실제 `spawn_agent`, `followup_task`, `send_message`의 split bracket을 처리 |
| `compare-session-windows.py` | 같은 길이의 겹치지 않는 감사 기간과 메인 완료 턴, 역할별 비용 및 실제 모델을 비교. 구현 SHA와 제외 선택의 일치·누락 상태 확인 |
| `codex-context.py` | 현재 snapshot의 fingerprint와 증거 ID를 제한된 인계 메시지로 반환. 큰 로그를 16 KiB chunk로 읽고 필요한 구간을 제한 |
| Codex adapter | 실제 지원되는 Sol 6.2 Medium/Astra 6.3 High 배정, 기존 runner의 대기 기능/검증 증거 재사용, 읽기·일괄 권한 요청 제한, 독립 로그 구간의 한 번 조회 |
| 주간 실행 | 월요일 09:00 Asia/Seoul에 같은 계산을 실행하도록 로컬 예약. 정확한 감사 turn ID와 유일하게 연결된 guardian turn만 주간 업무량에서 제외 |

기존 권한 검토와 사용자 승인 범위는 유지한다. 자동 검토 후보는 검토된 실제 structured action으로 파악하며 안전성 판정이나 승인 생략의 근거가 아니다. 로그 원문, 명령·메시지 인수, 개인 기록은 집계 문서에 저장하지 않는다.

## Verification and measurements

실제 12월 21일 감사 입력과 격리된 read-only 하위 작업에서 동일한 계산을 수행하고 실제 기록의 신규 입력+출력 토큰을 집계했다. 각 arm의 요구 수치는 일치했으며 대상 데이터·파일은 변경하지 않았다.

| 비교 (각 1회) | 기준 신규 토큰 | 개선 신규 토큰 | 관측 변화 |
|---|---:|---:|---:|
| 수동 감사 집계 High → 비교 CLI High | 21,994 | 5,939 | -73.0% |
| 동일 비교 CLI High → Medium | 5,939 | 6,290 | +5.9% |
| 수동 감사 High → 비교 CLI Medium | 21,994 | 6,290 | -71.4% |
| 기존 실패 로그 전체 → 구간별 별도 조회 | 2,482 | 2,513 | +1.2% |
| 기존 실패 로그 전체 → 필요한 구간 일괄 조회 | 2,482 | 2,018 | -18.7% |
| 12초 제어 프로세스, 별도 모델 조회 2회 → 기존 핸들 대기 1회 | 878 | 868 | -1.1% |

로그 일괄 조회에서 직렬화된 tool output은 7,565→4,404 bytes였다. 대기 실험은 종료 코드와 결과를 모두 확인했다. 실제 root rollout에서 같은 기간의 두 완료 턴 중 감사 턴 하나를 제외했을 때 관측 신규 토큰은 152,099→69,982, 완료 턴은 2→1이었다. 나머지 업무 토큰과 이벤트를 보존했고 31개의 제외 응답을 확인했다.

동일한 최종 감사 구현으로 두 기간을 다시 집계해 기존 토큰 합계와 일치하는 결과를 확인했다. 후속 기간의 요청 5,592건은 모두 파싱됐고, 요청/usage 증거가 없는 검토 생명주기 20건은 별도로 기록했다. 네이티브 에이전트 호출은 1,202건에 10,810,096 신규 토큰(생성 256건, 후속 호출 142건, 메시지 804건)으로 관측됐다. 동일 부모 턴의 반복 후보는 68→199건이며 후속 후보의 관측 신규 토큰은 965,908이다. 최신 상태 확인이나 실제 승인 의무가 필요한 요청도 포함될 수 있다. 양 감사의 읽기 오류·파싱 오류는 0건, 구현 버전과 제외 선택은 일치했다.

실험은 소수의 읽기·제어 작업을 사용했다. 전체 작업의 품질·비용 인과 효과와 모델 기본값 확대 판정은 [기존 파일럿](../../plans/2026-12-12-session-efficiency-pilot.md)의 20쌍·품질·재작업 기준으로 후속 관측한다. 부모 벤치마크 계획·리뷰 등 준비 비용은 개별 하위 arm 사용량 밖에 있다. 토큰과 bytes, 실제 과금과 계정 한도를 각각 해석한다.

### Reproduction

```sh
python3 -B scripts/audit-agent-sessions.py --start 2026-12-03T00:15:00+09:00 \
  --end 2026-12-12T00:00:00+09:00 --output .codex-checks/session-audit/before.json
python3 -B scripts/audit-agent-sessions.py --start 2026-12-13T00:00:00+09:00 \
  --end 2026-12-21T23:45:00+09:00 --output .codex-checks/session-audit/after.json
python3 -B scripts/compare-session-windows.py --before .codex-checks/session-audit/before.json \
  --after .codex-checks/session-audit/after.json --project DUNE --provider codex
```

주간 평가에서 검증된 감사 turn ID가 있는 경우 반복 가능한 `--exclude-codex-turn <ID>`를 양 기간에 동일하게 전달한다. 상세 JSON과 실제 benchmark 증거는 로컬 ignored `.codex-checks/session-audit/`에 보존한다.

## Prevention and lessons

- 간단한 읽기를 여러 모델 호출로 나누는 방식은 작은 로그에서 오히려 토큰을 늘릴 수 있다. 한 번의 모델 호출에 독립적인 조회를 묶는 규칙과 원본 로그 보존을 적용한다.
- 같은 부모 턴의 동일 요청에 대해 실제 권한과 외부 상태를 확인한다. 반복 후보 토큰 전체를 절감 가능량으로 추정하지 않는다.
- 반복적인 에이전트 간 상태 보고보다 완료 결과를 한 번 인계한다. 즉시 조치할 blocker, 소유 범위 충돌, 측정 스키마처럼 실제 결정에 필요한 중간 메시지만 보낸다.
- 감사 비교의 버전, 동일 제외 목록, 귀속 누락 및 창 경계를 확인한다. 현재 진행 중인 감사 자체의 사용량은 정확히 식별된 턴을 통해 제외하고, 별도 일반 작업을 함께 제거하지 않는다.
- 손상된 native bracket, parent 충돌, 턴 경계, 대용량 단일 줄 및 주간 제외 누락은 계약 테스트로 검증한다.
- 앱 소스, 화면 및 프로젝트 설정은 수정하지 않았으므로 앱 UI 게이트는 적용하지 않는다. 기존 시뮬레이터 잠금 소스 프로파일 관련 광범위한 테스트 실패는 같은 `origin/main` 코드에서 재현했다.
