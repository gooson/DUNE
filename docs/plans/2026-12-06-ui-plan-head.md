---
topic: UI 검증 계획의 HEAD 일관성
tags: [testing, ui-gate, git, head]
date: 2026-12-06
category: plan
status: approved
confidence: high
related_solutions: [docs/solutions/architecture/2026-12-06-context-check-race.md]
related_brainstorms: []
---

# UI 검증 계획의 HEAD 일관성

## 배경

UI 판정기는 커밋·인덱스·작업 디렉터리의 변경을 읽은 뒤 마지막 Git 조회값을 JSON의 `head`로 내보낸다. 그 사이 HEAD가 이동하면 기존 변경 목록에 새 커밋이 표시될 수 있다. 로컬 UI 검증과 GitHub Actions의 범위 결정에서 같은 CLI를 사용한다.

## 영향 파일

| 파일 | 변경 |
| --- | --- |
| `scripts/plan-ui-tests.py` | 최초 커밋을 커밋 기반 조회에 사용하고 출력 직전 HEAD를 확인한다. |
| `scripts/tests/test_plan_ui_tests.py` | 임시 Git 저장소에서 수집 후 HEAD 이동을 재현한다. |

## 구현 순서

1. 임시 저장소에서 파일 목록 수집 후 앱 파일을 커밋해 이전 구현의 잘못된 성공을 확인한다.
2. 시작 HEAD를 커밋 diff와 workflow 검사에 전달한다. 출력 직전에 HEAD가 달라졌으면 stderr로 오류를 안내하고 종료 코드 1을 반환한다.
3. 정상적인 JSON 구조와 기존 UI 범위 분류 계약을 확인한다.

## 검증

- `python3 -B -m unittest scripts.tests.test_plan_ui_tests` 및 관련 실행기 계약, parity, Bash 구문 검사를 실행한다.
- `python3 -B scripts/plan-ui-tests.py --base main`으로 iOS와 Watch 둘 다 스크립트 검증으로 분류되는지 확인한다.
- 자동 실행 계획은 호스트 Python 계약만 사용한다. 앱 화면·설치·기기 선택·CI 실행 환경에 영향이 없다.

## 위험과 경계

HEAD 검사는 시작과 끝에 관측한 커밋을 비교한다. 인덱스·작업 파일 전체에 잠금을 걸거나 중간에 원래 커밋으로 돌아온 이동까지 탐지하는 방식은 도입하지 않는다. 기존 JSON 필드와 범위 판정은 동일한 HEAD에서 기존 계약을 따른다.
