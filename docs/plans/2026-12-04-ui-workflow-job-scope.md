---
topic: ui-workflow-job-scope
tags: [ui-gate, github-actions, regression]
date: 2026-12-04
category: plan
status: approved
confidence: high
related_solutions:
  - ../solutions/testing/2026-12-04-ui-plan-index.md
related_brainstorms: []
---

# UI 워크플로 실행 변경 감지

현재 계획기는 iOS·Watch job 본문과 전역 env/defaults만 추출한다. 실제 워크플로의 범위 출력 변경과 실행 job 추가를 이 비교에서 놓쳐 두 플랫폼을 skip으로 분류했다.

## 요구사항과 접근

기준·HEAD·인덱스·작업 파일 모두에서 두 기존 UI job의 단일 행 if/needs만 제외하고 전체 워크플로 본문을 비교한다. 트리거 입력도 workflow 실행에 영향을 줄 수 있다. 잡 몇 개를 추출하는 비교나 신규 YAML 의존성을 추가하는 방식 대신 저장소의 정해진 들여쓰기에서 제한된 예외만 정규화한다. 인식하지 못하는 형식은 실행 영향 검토가 필요한 것으로 분류한다.

## 영향 파일

| 파일 | 변경 내용 |
| --- | --- |
| `scripts/plan-ui-tests.py` | 워크플로 전체 비교 |
| `scripts/tests/test_plan_ui_tests.py` | 실제 워크플로와 임시 Git 저장소 회귀 계약 |
| `docs/solutions/testing/` | 결과와 회귀 방지 기준 기록 |

## 구현 단계

1. 범위 출력 변경과 신규 job을 임시 Git 저장소에서 재현한다. 단일 행 if/needs 편집은 skip을 유지하는지 확인한다.
2. 정규화 범위를 제한하고, job 단계·트리거·scope 출력 변경 및 인덱스나 커밋에만 남은 변경에서 full 판정을 확인한다.
3. Python 계획기·UI 실행기 계약과 iOS dry-run, Watch 실행기 fixture, Bash 구문, parity 및 diff 검사를 실행한다. 저장소의 CI 계약 job에서 실제 PR HEAD를 확인한다.

## 경계와 검증 범위

워크플로 파일이 삭제되거나 읽히지 않으면 기존의 보수적 분류를 적용한다. 멀티라인 조건, 구조나 트리거 수정은 검토 범위에 남긴다. 앱·project.yml·실행 명령이나 시뮬레이터 기기 선택을 변경하지 않으므로 실제 앱 빌드와 화면 캡처는 범위 밖이다.
