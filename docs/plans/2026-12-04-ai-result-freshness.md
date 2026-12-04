---
topic: 라이브 AI 평가 결과 파일의 실행 구분
tags: [xcresult, ai-evaluation, test-artifacts]
category: plan
date: 2026-12-04
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-04-live-ai-result-conflicts.md
related_brainstorms: []
---

# 라이브 AI 평가 결과 파일의 실행 구분

## Context

기존 결과 JSON을 남긴 상태에서 라이브 평가 실행기의 테스트 명령을 종료 코드 65로 실패시켰다. 실행기는 65를 반환했지만 고정 경로의 이전 통과 JSON을 보존했다. 이전 로그도 현재 실패 요약에 섞일 수 있고, `xcresulttool`이 출력 도중 실패하면 최종 경로에 일부 JSON이 남는다.

## Requirements

- 시뮬레이터 잠금을 얻어 실제 실행을 시작하면 이전 결과 JSON과 로그 내용을 지운다.
- 결과 추출이 성공한 뒤 같은 디렉터리에서 최종 JSON 경로로 이동한다. 검증기가 실패로 판정한 현재 JSON은 진단에 사용한다.
- 테스트와 검증기 실패의 종료 코드, 전용 스킴·selector, 작업공간 잠금, 정확한 결과 번들은 기존 계약을 따른다. `--dry-run`은 산출물을 수정하지 않는다.

## Approach

기존 워크트리 잠금이 직렬화한 구간에서 결과 생명주기를 관리한다. UI 테스트의 기존 결과 무효화 방식을 따르고 결과 경로 옆 임시 파일에서 추출한다. 실행별 JSON 파일명을 새로 도입하면 현재 고정 경로를 읽는 작업자가 별도 경로를 추적해야 하므로 기존 경로를 사용한다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/evaluate-ai-features.sh` | 이전 산출물 무효화와 결과 JSON 게시 |
| `scripts/tests/test_ai_evaluation_runner.py` | 명령 진입점의 산출물 계약 검증 |
| `docs/solutions/testing/2026-12-04-ai-result-freshness.md` | 재현 방법과 결과 파일 계약 |

## Implementation Steps

1. 종료 65가 이전 JSON과 로그를 남기고, 추출 실패가 부분 파일을 남기는 경로를 계약 테스트로 재현한다.
2. 잠금 이후 기존 JSON과 로그를 초기화한다. 추출이 성공했을 때만 최종 JSON을 게시한다.
3. 테스트 실패, 추출 실패, 평가 실패, 성공과 dry-run을 확인한다.

## Testing Strategy

셸 실행기와 실제 JSON 검증기를 임시 작업공간에서 실행한다. 테스트 명령, 잠금 검증, `xcresulttool`은 대역으로 교체하고 결과 경로, 추출 시점, 내용 및 종료 코드를 확인한다. Bash 구문, Codex/Claude parity 및 두 AI 계약 모듈을 확인한다.

## Risks and Edge Cases

공백이 있는 사용자 지정 로그 경로와 잠금 이전 반환을 검증한다. 검증 실패의 현재 JSON을 남겨 실패 진단에 사용한다. 앱과 시뮬레이터 설정이 동일하므로 기기 실행은 이 도구 변경의 검증 범위에서 제외한다.

## Confidence Assessment

높음. 저장소에서 직렬화되는 코드 경로를 실제 셸 진입점과 원본 검증기로 확인할 수 있다.
