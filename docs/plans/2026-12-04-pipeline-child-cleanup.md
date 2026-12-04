---
tags: [codex-pipeline, process-group, verification]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions: [docs/solutions/architecture/2026-10-05-codex-context-snapshot.md]
---

# 검증 명령 종료 후 잔류 프로세스 정리

## 배경과 요구사항

기준 커밋 700d0987a에서 부모 명령이 종료 코드 0을 반환하면 pipeline이 성공을 기록하고, 같은 그룹의 자식이 이후에도 파일을 썼다. 검증 로그와 작업 파일에 뒤늦게 쓰거나 후속 검증과 자원을 공유할 수 있다. 부모의 종료 상태는 보존하고, 정상 종료 경로에서도 로그와 작업 상태를 확인하기 전에 전용 그룹에 종료 신호를 보낸다.

## 영향 파일

| 파일 | 변경 |
|---|---|
| scripts/codex-pipeline.py | 부모 명령이 반환한 직후 같은 그룹에 남은 프로세스 정리 |
| scripts/tests/test_codex_pipeline.py | 부모 종료 코드 0 및 비정상 종료 코드의 실제 프로세스 회귀 검사 |
| docs/plans/2026-12-04-pipeline-child-cleanup.md | 범위 및 검증 계획 |
| docs/solutions/testing/2026-12-04-pipeline-child-cleanup.md | 재현과 정리 경계 |

## 구현 순서

1. 임시 Git 저장소에서 성공과 실패 각각의 부모가 자식 프로세스를 남기는 회귀 테스트를 추가하고 기준 실패를 확인한다.
2. 이미 생성한 전용 프로세스 그룹에 직접 종료 신호를 보낸다. 명령이 실행 중일 때의 timeout·interrupt는 기존 종료 경로를 사용한다.
3. Python 3.9.6에서 pipeline 계약 중 실행·정리·증거 검사를 실행한다. 범위 판정, parity와 Git diff 검사까지 한 뒤 검증 결과를 기록한다.

## 테스트 전략과 위험

- 자식이 파이프에 연결되도록 한 뒤 부모가 종료한다. 검증 CLI가 반환한 뒤 자식이 잡았던 파일 잠금이 해제됐는지 확인한다.
- 부모가 종료한 뒤 그룹이 이미 비어 있으면 정상 완료다. 신호 전송에 운영체제 오류가 발생하면 검증 실패로 기록한다.
- timeout과 interrupt 경로는 기존 테스트로 확인한다. 새 세션이나 다른 프로세스 그룹으로 이동한 자식은 이 그룹의 정리 범위 밖이다.
- 공유 watchdog이나 전역 프로세스 검색을 추가하는 방안은 소유 범위와 영향이 커진다. 기존 세션과 그룹을 그대로 사용한다.
- 앱 코드, 앱 실행 명령, 시뮬레이터 및 CI 설정은 영향 범위에 포함되지 않는다.
