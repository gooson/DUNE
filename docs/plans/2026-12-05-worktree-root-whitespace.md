---
topic: 검증 도구의 Git 작업공간 경로 보존
tags: [codex, git, verification, worktree]
date: 2026-12-05
category: plan
status: approved
confidence: high
related_solutions: [docs/solutions/architecture/2026-10-05-codex-context-snapshot.md]
related_brainstorms: []
---

# 검증 도구의 Git 작업공간 경로 보존

## 배경과 요구사항

`git rev-parse --show-toplevel` 출력에 `strip()`을 적용하면 디렉터리 이름 끝 공백까지 사라진다. 공백 없는 형제 저장소가 있으면 `codex-pipeline.py run`이 그 저장소에서 명령을 실행하고 성공 기록을 남긴다. 세 진입점이 호출한 Git 작업공간에 결과를 남겨야 한다.

## 영향 파일

| 파일 | 변경 |
| --- | --- |
| `scripts/codex-check.py` | 공유 루트 탐색에서 Git이 붙인 마지막 줄바꿈 한 개 제거 |
| `scripts/tests/test_codex_pipeline.py` | 서로 다른 저장소를 쓰는 CLI 회귀 계약 |
| `scripts/codex-pipeline.py`, `scripts/codex-context.py` | 공유 함수의 기존 호출부 확인 |

## 구현 순서

1. 올바른 저장소와 후행 공백이 없는 형제 저장소에 서로 다른 추적 파일을 둔다. 파이프라인의 명령 출력과 기록 저장 위치가 호출한 저장소와 일치하는지 확인한다.
2. 공용 함수에서 경로의 마지막 문자를 그대로 보존한다. `rstrip("\n")`은 디렉터리 이름 자체의 줄바꿈도 지우므로 한 개만 제거한다. 진입점마다 수정하면 다른 호출부에 같은 문제가 남는다.
3. 공백·탭·줄바꿈으로 끝나는 경로를 검증한다. 기존 기본 경로, 일반적인 콘텐츠 변경 무효화 및 스냅샷 검사를 함께 확인한다.

## 테스트 전략과 위험

- macOS Python 3.9의 대상 계약에서 실제 Git과 CLI를 실행한다. 정상 위치와 형제 저장소의 기록 부재를 확인한다.
- 변경 범위에서 parity와 Git diff를 검사한다. 앱 실행·화면 캡처는 범위에 해당하지 않는다.
- 정상 경로의 반환값과 기존 기록 형식을 보존한다. 이전에 잘못된 형제 저장소에 쓰인 기록은 자동 이동하지 않는다.
