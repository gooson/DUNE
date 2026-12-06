---
topic: codex-check-store
tags: [codex-check, verification-receipts, filesystem, diagnostics]
date: 2026-12-06
category: plan
status: implemented
confidence: high
related_solutions: [docs/solutions/testing/2026-12-06-check-git-errors.md]
related_brainstorms: []
---

# 검증 기록 경로 충돌 처리

## 배경과 요구사항

임시 Git 저장소에서 `.codex-checks` 자리에 일반 파일이 있으면 `codex-check.py run`이 `FileExistsError` traceback을 출력한다. 검증별 잠금 경로가 디렉터리인 경우에도 검증 명령을 시작하지 못한다. 두 경우 모두 오류 경로를 한 줄로 표시하고 종료 코드 1을 반환한다. 잠금과 영수증 저장 순서, 자식 명령의 종료 코드 전달은 유지한다.

확인한 기준은 `9861946c0`이다. 열린 Today 타임라인 PR과 Duo 공지 상세 이슈는 화면과 기기 검증이 필요한 범위다. 영수증 저장소 오류는 호스트에서 재현할 수 있고 해당 변경과 겹치지 않는다.

## 접근 방식

`run()`에서 기록 디렉터리 생성부터 잠금 아래 검증까지 발생한 `OSError`를 기존 `verification failed:` 형식으로 처리한다. 개별 경로 유형을 사전 확인하는 방식은 권한 오류나 잠금 획득 오류를 처리하지 못한다.

## Affected Files

| 파일 | 변경 |
| --- | --- |
| `scripts/codex-check.py` | 실행 경계에서 파일시스템 오류 처리 |
| `scripts/tests/test-codex-check.py` | 임시 Git 저장소에서 기록 폴더 및 잠금 경로 충돌 검증 |

## Implementation Steps

1. 기록 폴더 자리에 파일을 만들고 잠금 파일 자리에 디렉터리를 만들어 각각 재현한다.
2. 오류 경로와 종료 코드 1을 확인하고, 검증 명령을 시작하지 않았으며 충돌 파일을 보존했는지 검사한다.
3. 충돌을 치운 뒤 `run`과 `check` 성공을 확인한다.

## 테스트 전략

검증 기록 및 스냅샷의 Python 계약과 Codex parity를 실행한다. 테스트 명령의 제한은 120초다. UI 범위 판정기로 변경 경로의 앱 영향을 확인한다.

## 위험과 예외 상황

점유 중인 잠금은 기존과 같이 대기한다. 기록 폴더가 심볼릭 링크인 경우 기존 거절 경로를 사용한다. 충돌의 원인이 해소되지 않으면 계속 실패를 반환하며 해당 경로를 보존한다.
