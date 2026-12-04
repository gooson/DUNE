---
topic: UI 검증 계획의 Git 경로 처리
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions:
  - ../solutions/testing/2026-12-04-ui-plan-index.md
related_brainstorms: []
---

# UI 검증 계획의 Git 경로 처리

## 배경

Git 변경 경로는 NUL로 구분된 바이트열이다. 기준 코드에서 Git 인덱스에 UTF-8로 해석할 수 없는 경로를 넣으면 `UnicodeDecodeError`가 나고, `plan-ui-tests.py`를 호출하는 로컬 검증과 CI 범위 판정에 필요한 JSON이 생성되지 않는다.

## 접근 및 대안

경로 분류와 중복 제거까지 바이트를 되돌릴 수 있게 유지한다. JSON에서는 해석할 수 없는 바이트만 이스케이프하고, 해당 행에 원래 경로의 16진 바이트를 기록한다. 단순 치환은 서로 다른 경로를 합칠 수 있다. JSON에 고립 surrogate를 직접 넣으면 엄격한 JSON 파서가 출력을 거절할 수 있다.

## 영향 파일

| 파일 | 작업 |
|---|---|
| `scripts/plan-ui-tests.py` | 경로 해석과 JSON 표현을 보완 |
| `scripts/tests/test_plan_ui_tests.py` | 실제 Git과 CLI로 경로, 범위, JSON 검증 |
| `docs/solutions/testing/` | 재현 및 검증 방법 기록 |

## 구현 순서

1. 임시 Git 인덱스에 바이트 경로를 추가해 기존 CLI가 실패하는지 확인한다.
2. 기존 경로 분류를 유지하고 유효한 UTF-8 JSON으로 경로와 원본 바이트를 내보낸다.
3. 회귀와 인접 계약을 실행하고 코드 리뷰 후 해결책을 기록한다.

## 경계와 위험

- 같은 이스케이프 표기를 가진 일반 파일과 바이트 경로는 모두 남긴다.
- 일반 UTF-8 경로와 보수적인 범위 판정을 유지한다. Git 명령 실패는 계속 실패로 처리한다.
- 테스트는 Git 인덱스에서 경로를 만들어 macOS 파일시스템의 UTF-8 제한과 독립적으로 실행한다.

## 테스트 전략

실제 임시 저장소의 CLI 출력에서 0 종료, 두 경로의 구분, 정상 한글, iOS 및 Watch 범위와 원래 바이트를 확인한다. 기존 Python 계약, UI 실행기의 선택 dry-run, shell 구문, Codex/Claude parity와 diff 검사로 마무리한다. 앱 변경이 없어 기기 실행은 범위 밖이다.
