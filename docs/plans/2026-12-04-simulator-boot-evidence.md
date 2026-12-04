---
topic: simulator-boot-evidence
date: 2026-12-04
status: approved
confidence: high
related_solutions:
  - ../solutions/testing/2026-04-06-ci-simulator-boot-hardening.md
  - ../solutions/testing/2026-12-03-current-simulator-lock-audit-profile.md
related_brainstorms: []
---

# 시뮬레이터 부팅 확인 개선 계획

## 문제와 요구사항

iOS·Watch 테스트 실행기가 공유하는 부팅 helper는 부팅 요청이 실패해도 출력에 `Booted`가 포함되면 성공을 반환한다. 대체 조회 역시 기기 이름에 포함된 단어를 상태로 오인할 수 있다.

- `bootstatus` 종료 코드 0 또는 성공한 JSON 목록에서 정확한 UDID의 Booted 상태를 확인한다.
- 부팅 요청 오류를 로그에 남긴다. 시도 deadline과 재시도 횟수를 유지한다.
- 기존 잠금 감사의 시작 경로를 검토하고 현재 소스 묶음 해시를 등록한다.

## 구현 방법

기존 deadline 안에 `bootstatus`를 유지하고, 대체 상태는 CoreSimulator JSON에서 읽는다. 문자열 검색 범위만 좁히면 기기 이름과 상태를 별도로 해석해야 한다. 대체 조회를 제거하면 `bootstatus` 실패 뒤에 정상 부팅된 기기를 놓친다.

| 파일 | 변경 |
| --- | --- |
| `scripts/lib/simulator-boot.sh` | 부팅 요청 진단과 성공 판정 분리 |
| `scripts/tests/test-simulator-boot.py` | 종료 상태와 정확한 기기 판정을 실제 셸 호출로 검증 |
| `scripts/codex-pipeline.py` | 잠금 전 경로 검토 및 현재 소스 해시 추가 |

## 검증과 위험

1. 정상 bootstatus, 오류의 Booted 문구, 다른 UDID, 잘못된 JSON과 조회 실패, 정확한 기기 성공, 기존 deadline을 계약 검사로 확인한다.
2. Bash 구문, 잠금 감사 계약, iOS·Watch 단위 테스트 dry-run을 확인한다. 실제 부팅 경로는 GitHub Unit Tests에서 두 플랫폼의 정확한 PR HEAD를 확인한다.
3. GitHub CI가 실제 기기를 준비하므로 로컬에서는 실패 주입과 설치된 CoreSimulator의 조회 형식을 확인한다. 앱 화면·빌드·프로젝트 파일을 바꾸지 않으므로 디자인맵 변경은 없다.
