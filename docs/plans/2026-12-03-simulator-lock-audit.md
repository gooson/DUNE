---
topic: simulator-lock-audit
date: 2026-12-03
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-10-30-audited-prestart-simulator-lock-deferral.md
related_brainstorms: []
---

# 시뮬레이터 잠금 대기 감사 복구

## 배경과 요구사항

`origin/main`의 `71aee203a`에서 표준 iOS UI 실행기가 잠금 전에 exit 2와 예상 한 줄을 남겨도, 감사 도구는 현재 소스 묶음이 등록되어 있지 않아 분류를 거부한다. 전용 임시 Git 저장소에서 실제 파일 잠금으로 재현했다. 검토된 원본 기록은 보존하고 조건부 재실행에 적용하는 본래 실패 한도를 유지한다.

## 영향 파일과 구현 단계

| 파일 | 변경 |
| --- | --- |
| `scripts/codex-pipeline.py` | 잠금 획득 전 호출 흐름과 두 기존 프로필 이후 바뀐 파일을 확인한 뒤 최신 7개 파일의 Git mode 및 바이트 해시를 등록한다. |
| `scripts/tests/test_codex_pipeline.py` | 현재 실행기와 실제 파일 잠금, 과거의 정확한 Git 스냅샷, source mode와 해시 변조를 각각 검사한다. |
| `.codex/token-efficiency.md` | 허용 프로필의 코드 기준과 향후 검토 방법을 명시한다. |
| `docs/solutions/testing/2026-12-03-current-simulator-lock-audit-profile.md` | 원인, 검토한 경로, 재현 및 예방 절차를 기록한다. |

1. 현재 파일과 Git tree의 mode 및 SHA-256이 일치하고, 잠금 busy 외의 pre-start 종료가 감사 대기가 되지 않는지 확인한다.
2. 현재의 정확한 묶음만 추가한다. 과거 스냅샷 테스트는 고정된 Git 객체에서 소스를 읽는다. 얕은 체크아웃에 해당 객체가 없으면 과거 호환성 테스트에만 명시적인 skip을 반환한다.
3. 실제 잠금 충돌과 보존된 60초 worktree 로그, 파일 내용/mode 변경, 오래된 승인 소스와 최신 소스 조합, 일반 실패의 재시도 한도를 검증한다.

## 테스트 전략과 종료 조건

- `PipelineTests`에서 잠금 감사 관련 10개 selector와 기존 두 시작 오류 selector를 120초 안에 실행한다. 예상 결과는 감사 분류 후에도 nonzero, 원본 attempt 동일, 변조/실패 한도 우회 거부다.
- Python 구문, parity, `git diff --check`, UI 범위 판정기를 확인한다. 잠금 fixture는 임시 Git 저장소에서만 실행한다. Swift/Xcode 프로젝트/기기 선택은 이 변경의 영향 범위에서 제외한다.
- GitHub에서는 최종 PR HEAD의 CI 및 머지 가능 상태를 확인한다.

## 경계와 리스크

잘못된 프로필 등록은 과거 실행 출처 판단을 약화할 수 있다. 동일 파일명의 변형을 자동 승인하는 대안은 배제하고, 두 기존 해시 및 최신 Git tree와 파일 mode를 대조한다. 검토한 해시는 환경과 원본 기록에 대한 담당자 확인과 함께 사용한다. 오래된 fixture를 최신 파일에서 부분 편집으로 복원하면 실행기 변경 때 재현이 깨지므로 고정 Git 객체를 사용한다.
