---
topic: pipeline-launch-failure
tags: [codex-pipeline, verification, retry]
date: 2026-12-03
category: plan
status: implemented
confidence: high
related_solutions:
  - ../solutions/architecture/2026-10-05-codex-context-snapshot.md
  - ../solutions/testing/2026-10-30-audited-prestart-simulator-lock-deferral.md
related_brainstorms: []
---

# 검증 명령 실행 실패의 재시도 근거 보존

## 배경

`codex-pipeline.py`가 실행 파일을 시작하지 못하면 실패 원인만 남기고 작업공간의 종료 시점 fingerprint와 로그 hash를 기록하지 않는다. 누락된 저장소 내 실행 파일을 복구해도 같은 실행 환경에서는 이전 실패와 현재 상태를 비교할 수 없어 이력이 있는 검사 ID의 재시도가 거부된다.

## 요구사항

- 자식 프로세스 시작에 실패하면 운영체제 오류와 종료 시점의 작업공간 정보를 한 시도에 보존한다.
- 같은 검사 ID에서 기존 수정 근거와 재시도 한도를 적용한다. 실행된 검사가 있어야 성공 증거를 발급한다.

## 접근 방식

`subprocess.Popen`의 `OSError`를 실행 단계에서 실패로 기록하고 기존 종료·fingerprint·로그 처리 경로로 보낸다. 시작 전 fingerprint만 재사용하면 시작 실패 직전의 동시 파일 변경을 감지할 수 없으므로 종료 시점 값을 다시 읽는다. 기존 이력을 별도로 마이그레이션하려면 과거 시점의 작업공간 상태가 필요하다.

## Affected Files

| 파일 | 변경 | 역할 |
|---|---|---|
| `scripts/codex-pipeline.py` | 수정 | 명령 시작 실패 기록을 일반 실패 종료 경로로 전달 |
| `scripts/tests/test_codex_pipeline.py` | 수정 | 임시 Git 저장소에서 실패, 거부, 복구와 증거 확인 |
| `docs/solutions/testing/2026-12-03-pipeline-launch-failure.md` | 추가 | 원인과 복구 조건 기록 |

## Implementation Steps

1. 기존 Python 계약 테스트에 누락된 실행 파일의 복구 사례를 추가하고 수정 전 실패를 확인한다.
2. 시작 오류를 로그와 receipt에 저장하고 기존 종료 처리에 연결한다. 같은 입력 그대로의 재시도는 거부되고, 저장소 파일 복구와 근거를 제출하면 동일 환경에서 단 한 번 재실행할 수 있는지 확인한다.
3. Python 계약, UI 범위 계획기, parity와 diff를 확인하고 해결책을 기록한다.

## Edge Cases

| 상황 | 기대 동작 |
|---|---|
| 파일 누락, 실행 권한 또는 OS 실행 오류 | 실패 상태, exit code 없음, OS 메시지와 log hash 보존 |
| 실패 후 파일·환경 변화 없음 | 기존 재시도 거부 |
| 저장소에 올바른 실행 파일 복구 | 동일 ID·환경과 근거로 재시도 가능 |
| 검사 로그 또는 저장소 상태를 읽을 수 없음 | 현재 보수적 실패 처리 적용 |
| 이전 버전의 불완전한 기록 | 현재 호환 처리와 한도를 적용 |

## Testing Strategy

- 새 테스트를 단독으로 실행해 수정 전 실패를 확인한다.
- 관련 `PipelineTests` 및 공용 fingerprint 계약을 실행한다. `codex-pipeline.py check`는 실제로 성공한 재시도에서만 통과해야 한다.
- `plan-ui-tests.py --base origin/main`, pipeline `--help`, parity, `git diff --check`를 실행한다. 검증 도구와 문서에 한정된 변경이므로 앱 빌드와 기기 실행 대상은 없다.

## Risks

| 위험 | 완화 |
|---|---|
| 실패가 성공 증거로 재사용됨 | 실행 실패 직후 check 거부 검증 |
| 재시도 정책이 완화됨 | 변경 없는 재시도 거부와 기존 한도 테스트 |
| 로그가 오류 원인을 잃음 | receipt와 로그를 모두 검증하고 로그 hash를 비교 |

## Confidence Assessment

높음. 기존 CLI에서 재현하고 같은 파일과 환경으로 실패와 복구를 검증할 수 있다.
