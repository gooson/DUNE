---
tags: [ai-evaluation, xcresulttool, stale-artifacts, atomic-write]
category: testing
status: implemented
date: 2026-12-04
severity: important
related_files:
  - scripts/evaluate-ai-features.sh
  - scripts/tests/test_ai_evaluation_runner.py
related_solutions:
  - 2026-12-04-live-ai-result-conflicts.md
  - 2026-10-14-foundation-model-feature-evaluations.md
---

# 라이브 AI 평가 결과를 현재 실행에 연결

## Problem

같은 로그 경로에서 평가 테스트 실행이 종료 코드 65로 실패하자 이전 실행의 `<log>.result.json`이 남았다. 테스트가 로그를 생성하기 전에 종료하면 실패 요약도 이전 로그를 읽었다. `xcresulttool`이 출력 중 실패하면 최종 경로에 잘린 JSON이 저장됐다.

## Solution

`scripts/evaluate-ai-features.sh`는 시뮬레이터 잠금을 검증한 다음 이전 JSON을 지우고 로그를 초기화한다. 테스트가 완료되면 현재 `.xcresult`의 JSON을 최종 경로와 같은 디렉터리의 임시 파일에 추출한다. 추출이 성공하면 임시 파일을 `<log>.result.json`으로 이동하고 기존 필수 테스트 판정기를 실행한다.

| 실행 경로 | 고정 경로의 산출물 |
|---|---|
| Dry-run 또는 잠금 실패 | 이전 로그와 JSON 보존 |
| 테스트 명령 실패 | 현재 로그 또는 빈 로그, 결과 JSON 없음 |
| 결과 추출 실패 | 현재 로그 보존, 결과 JSON 없음 |
| 추출 성공 | 판정이 실패여도 현재 JSON 보존 |

## Prevention

이전 로그에 실패 요약으로 잡히는 문구와 이전 JSON을 넣어 두고 다시 실행한다. 테스트 실패, 일부 JSON을 쓴 후 추출 실패, 필수 모델 테스트의 통과와 스킵을 포함한다. 기존 진입점과 실제 판정기를 실행하고 잠금·테스트·추출기만 대역으로 바꾼다.

```sh
python3 -B -m unittest scripts.tests.test_ai_evaluation_runner scripts.tests.test_verify_ai_evaluation_result
bash scripts/evaluate-ai-features.sh --dry-run --no-regen
```

## Lessons Learned

고정 경로의 결과 파일은 실제 실행을 시작할 때 무효화해야 한다. 추출 도중 생성되는 파일을 임시 경로에 두면 이번 실행에서 추출이 끝난 JSON만 고정 경로에 나타난다. 최종 평가 통과 여부는 실행기의 종료 코드와 필수 테스트 판정에서 확인한다.
