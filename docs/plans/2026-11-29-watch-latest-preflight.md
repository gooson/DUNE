---
topic: Watch unit runner의 OS=latest 사전 검증
tags: [watchos, simulator, preflight, unit-runner]
date: 2026-11-29
category: plan
status: implemented
confidence: high
related_solutions:
  - ../solutions/general/2026-11-14-watch-simulator-preflight.md
  - ../solutions/testing/2026-11-02-watch-ci-destination-default.md
---

# Watch unit runner의 OS=latest 사전 검증

## 배경

GitHub main과 일치하는 `fdea5fee3`에서 Watch preflight를 조사했다. 기존 CI
재현 fixture의 같은 이름 기기 두 대 중 watchOS 27.0은 사용 불가, 27.2는
사용 가능하다. 명시적 `name=…,OS=latest`는 가용성을 검사하기 전에 이름이
중복됐다는 오류를 내고 종료한다. 같은 목록에서 기본 선택은 27.2의 ID를 반환한다.

2026-11-29 KST 기준 열린 Duo 이슈는 실제 화면과 접힘 상태 검증이 필요하다.
라이브 AI CI 후속 과제는 모델의 safety asset이 있는 실행 환경이 필요하다.
Watch 사전 검사는 기존 CI fixture에서 바로 재현되며, 준비도 및 iCloud 변경과
파일이 겹치지 않는다.

## 요구 사항과 접근

- 명시적 Watch 이름과 `OS=latest`를 받으면 가용 기기와 실제 runtime
  bundle을 확인하고, 사용 가능한 동일 이름 후보 중 가장 높은 버전을 숫자로 비교한다.
- 가장 높은 버전에 후보가 여럿이거나 사용 가능한 동일 이름 후보가 없으면 오류를 반환한다.
- ID와 고정 OS, OS 생략, 자동 선택, clone 전후 검증은 기존 계약을 유지한다.
  원본과 복제본의 런타임 및 기기 유형을 부팅 전에 대조한다.
  기존 ID 검증과 숫자 버전 해석을 재사용한다. 자동 선택을 그대로 호출하면 다른
  모델로 넘어갈 수 있으므로 명시적 이름 경로에서 후보를 좁힌다.

## Affected Files

| 파일 | 변경 |
| --- | --- |
| `scripts/lib/watch-simulator-preflight.py` | 명시적 최신 OS 해석 및 원본 대조 |
| `scripts/test-unit.sh` | Watch 사전 검사에 선택한 원본 ID 전달 |
| `scripts/tests/test_watch_simulator_preflight.py` | Watch preflight CLI와 실행 순서 회귀 검증 |
| `docs/solutions/general/2026-11-14-watch-simulator-preflight.md` | 목적지 선택 계약 갱신 |
| `docs/solutions/testing/2026-11-29-watch-latest-preflight.md` | 재현과 검증 결과 기록 |

## Implementation Steps

1. 기존 CI fixture로 사전 검사 실패를 재현한다.
2. 명시적 최신 OS 분기에서 후보 가용성과 버전을 검사하고 하나의 ID를 반환한다.
3. stale runtime, 27.10 대 27.2, 최신 버전 중복, 같은 이름 유지, 고정 목적지 및 복제본 호환성을 검증한다.
4. 리뷰 결과와 같은 조건의 회귀 재현법을 기록하고 전용 브랜치에 로컬 커밋한다.

## 엣지 케이스와 검증 전략

Watch preflight와 unit runner Python 계약 테스트, shell 구문, Watch-only
dry-run을 검증한다. 기기 선택 변경은 preflight 실제 CLI를 호출하는 fixture로
확인하고, source 선택이 clone 및 clone 후 검사로 전달되는 경로를 검증한다.
설치 목록을 읽을 수 있으면 시뮬레이터를 부팅하지 않고 실제 목록도 대조한다.
변경 소비자는 Watch 단위 테스트 실행기다. 앱 소스, UI, seed와 프로젝트 설정은
검증 범위 판정에서 확인한다.

최신 버전에 같은 이름의 가용 기기가 둘 이상이면 임의 선택 위험이 있다.
해당 경우에는 실패를 유지하고 고정 ID로 해소할 수 있게 한다.
