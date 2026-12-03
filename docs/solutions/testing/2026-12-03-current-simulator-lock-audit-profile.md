---
tags: [codex-pipeline, simulator-lock, source-profile, git-archive, retry-budget]
category: testing
date: 2026-12-03
severity: important
related_files:
  - scripts/codex-pipeline.py
  - scripts/tests/test_codex_pipeline.py
  - .codex/token-efficiency.md
related_solutions:
  - docs/solutions/testing/2026-10-30-audited-prestart-simulator-lock-deferral.md
---

# 최신 실행기의 시뮬레이터 잠금 대기 감사

## 문제

표준 iOS UI 실행기가 시작 전 저장소 잠금 대기로 exit 2와 예상 메시지 한 줄을 남겨도 `defer-lock`이 `unreviewed simulator runner source closure`로 종료했다. 실행기와 공용 helper가 바뀐 뒤 코드의 승인 목록에 현재 파일 조합이 없었다. 과거 호환성 테스트도 최신 실행기 일부를 지우는 방식으로 옛 스냅샷을 복원해 파일이 바뀔 때 실패했다.

## 해결

- `71aee203a`에서 실행기, 시작 전에 source하는 셸 helper, command deadline과 simulator lock에 해당하는 7개 파일의 내용과 mode를 검토해 `LOCK_SOURCE_PROFILES`에 묶음 SHA-256을 추가했다. 스킴 정규화·기기 조회·clone 실패 반환·서명 변경의 실행 위치는 잠금 획득 이후다. Python 3.9 호환 수정은 타입 주석의 평가를 늦춘다.
- 과거 호환성 테스트는 `a9d4cecc`의 Git 아카이브에서 정확한 파일과 mode를 가져온다. 과거 기록을 작성한 뒤 최신 실행기로 복원해 과거 출처와 현재 checkout을 각각 검증한다.
- 검증 도구에는 원본 시도·로그와 출처·환경 증빙이 필요하다. 분류 후 원본 상태는 `failed`, 보고 상태는 `deferred`이며 명령도 nonzero로 끝난다. 두 번의 실제 실패에 적용되는 재시도 한도를 계속 검사한다.

## 재현과 예방

아래 계약은 임시 Git 저장소에서 파일 잠금을 잡아 예상 로그·분류·원본 보존을 검증한다. 앱 설치나 부팅이 필요 없다.

```sh
python3 -B -m unittest -v scripts.tests.test_codex_pipeline.PipelineTests.test_genuine_prestart_lock_is_audited_non_success_without_history_mutation
```

실행기나 잠금 획득 전 helper를 변경하면 현재 Git tree와 mode를 대조하고, 변경된 시작 경로를 검토한 뒤 승인 목록을 갱신한다. 기존 승인 해시는 과거 감사 호환성에 필요하다. 동일한 fixture에서 내용·mode 변경, 과거 소스 변조와 재시도 제한도 확인한다.

## 교훈

정확한 출처 검증에는 Git에 보존된 스냅샷과 당시 환경을 확인한 담당자 기록이 함께 필요하다. 과거 호환성 fixture도 승인 목록과 같은 스냅샷을 사용하면 이후 실행기 변경에서 드리프트를 피할 수 있다.
