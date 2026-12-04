---
tags: [codex-pipeline, process-group, verification]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions: [docs/solutions/architecture/2026-10-05-codex-context-snapshot.md]
---

# 잔류 프로세스가 있는 검증의 성공 기록 차단

## 배경과 요구사항

기준 커밋 700d0987a에서 부모 명령이 종료 코드 0을 반환하면 pipeline이 성공을 기록하고, 같은 그룹의 자식이 이후에도 파일을 썼다. 검증 로그와 작업 파일에 뒤늦게 쓰거나 후속 검증과 자원을 공유할 수 있다. 부모의 종료 코드를 보존하고, 명령 반환 후 기존 프로세스 그룹이 남아 있으면 검증 실패로 기록한다.

## 영향 파일

| 파일 | 변경 |
|---|---|
| scripts/codex-pipeline.py | 그룹이 남으면 검증 실패 처리하고 후속 실행 보류 |
| scripts/tests/test_codex_pipeline.py | 부모 종료 코드 0 및 비정상 종료 코드의 실제 프로세스 회귀 검사 |
| docs/plans/2026-12-04-pipeline-child-cleanup.md | 범위 및 검증 계획 |
| docs/solutions/testing/2026-12-04-pipeline-child-cleanup.md | 재현과 검증 경계 |

## 구현 순서

1. 임시 Git 저장소에서 성공과 실패 각각의 부모가 자식 프로세스를 남기는 회귀 테스트를 추가하고 기준 실패를 확인한다.
2. 이미 생성한 전용 프로세스 그룹의 생존 여부를 조회한다. 명령이 실행 중일 때의 timeout·interrupt는 기존 종료 경로를 사용한다.
3. Python 3.9.6에서 pipeline 계약 중 실행·정리·증거 검사를 실행한다. 범위 판정, parity와 Git diff 검사까지 한 뒤 검증 결과를 기록한다.

## 테스트 전략과 위험

- 자식이 파이프에 연결되도록 한 뒤 부모가 종료한다. 자식이 파일 잠금을 계속 유지하는 상태에서 CLI가 실패하고 검증 기록을 재사용할 수 없는지 확인한다.
- 그룹이 비어 있으면 부모의 종료 코드대로 판정한다. 그룹이 살아 있거나 권한 때문에 종료 여부를 확인할 수 없으면 보수적으로 실패한다.
- timeout과 interrupt 경로는 기존 테스트로 확인한다. 새 세션이나 다른 프로세스 그룹으로 이동한 자식은 이 검사 범위 밖이다.
- 리뷰에서 부모 회수 후 그룹 ID 재사용과 비동기 SIGKILL의 경쟁 조건을 확인했다. 기존 그룹 생존 확인을 사용하고 명령에 자식 join 책임을 둔다. 이후 같은 워크트리에서 다른 검증을 시작할 때도 그룹의 종료를 확인한다.
- 앱 코드, 앱 실행 명령, 시뮬레이터 및 CI 설정은 영향 범위에 포함되지 않는다.
