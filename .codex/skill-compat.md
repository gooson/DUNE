# Codex Skill Compatibility

Claude skill 문서를 그대로 유지하면서 Codex에서 실행 semantics를 맞추기 위한 번역 규칙이다.

## Common Mappings

| Claude concept | Codex equivalent |
|----------------|------------------|
| `TodoWrite` | 사용 가능한 계획 도구, 없으면 간결한 phase 상태 기록 |
| `Task tool call to ... agent` | 아래 공통 위임 정책 + `spawn_agent` |
| `Read/Grep/Glob` | Serena read/search + `rg`/`find` |
| `Write/Edit` | `apply_patch` 우선 |
| `Bash(...)` | `exec_command` |
| `output file` / `max_turns` | bounded prompt scope, 짧은 subtask, 불필요한 polling 최소화 |
| Claude persistent memory | `.claude/agent-memory/**` read + `.codex/agent-memory/**` shadow write |

## Core Rules

- `.claude/**` 는 source of truth이고, Codex 문서는 delta-only adapter다.
- **모든 스킬의 브랜치 검증은 아래 핵심 검증·점유 예산을 우선 적용한다.** `/run` 전용 예외가 아니다. 원본 skill/agent/rule의 무조건 전체 테스트·별도 재빌드·기계적 반복 요구와 충돌하면 이 명시적 사용자 예외를 따른다. `.claude/**`는 수정하지 않는다.
- 모든 Ship 경로에는 [CI 대기 없는 Ship](#ci-대기-없는-ship)을, 모든 로컬 시뮬레이터 실행에는 [전용 시뮬레이터 사용](#전용-시뮬레이터-사용)을 적용한다. 원본 skill의 선택 CI 대기 예시와 이름 기반 simulator 실행 예시는 공통 정책을 따른다.
- review 단계에서는 **findings-first, read-only** 를 기본값으로 한다.
- Resolve/Work 단계에서만 수정/테스트 추가를 수행한다.
- sub-agent spawning은 Codex 런타임 정책을 따른다. 이 정책은 독립적으로 실행 가능한 구현/테스트/리뷰 하위 작업의 모델 분담을 요청한다. 단순 셸 실행이나 한 줄 수정은 별도 agent를 만들지 않는다.

## 공통 위임 / 컨텍스트 정책

- 위임 시 `.codex/agent-map.md`의 모델과 추론 강도를 `spawn_agent`의 `model`, `reasoning_effort`에 **명시**한다. `fork_turns="none"`으로 대화 전체를 복제하지 않는다. 문서의 모델 배정은 실제 호출 인자를 생략할 근거가 아니다.
- prompt에는 절대 workspace 경로, 단일 목표, 대상 파일/관련 diff 경로, 편집 가능 범위, 완료 조건, 이미 수행한 검증을 전달한다. **해당 `.claude/agents/<role>.md`의 정확한 절대 경로와 읽으라는 지시**, 관련 필수 규칙 경로를 포함한다. `fork_turns="none"`은 parent가 읽은 role prompt를 상속하지 않는다.
- parent가 해야 할 독립 작업이 없으면 agent 생성 비용을 피하고 inline으로 처리한다. 이 경우 실제 parent 모델 사용임을 구분하며 모델이 전환됐다고 보고하지 않는다.
- 여러 agent가 같은 파일을 수정하지 않게 소유 범위를 나눈다. 출력은 변경 파일, 검증 결과, P1/P2/P3 findings, 남은 불확실성만 반환한다. 전체 diff/로그를 재출력하지 않는다. 하위 작업의 종료 결과는 parent가 받는 실제 완료 응답을 사용하고, 같은 결과를 별도의 중간 메시지로 다시 전달하지 않는다. 즉시 조치가 필요한 blocker, 소유 범위 충돌 또는 다른 작업의 실행 결정을 바꾸는 근거만 도중에 공유한다.
- 해당 phase의 skill은 처음 진입할 때 한 번 읽고, 내용이 바뀌었거나 컨텍스트에서 사라졌을 때만 다시 읽는다. source의 필수 절차는 유지하되 동일 절차를 parent/child가 반복 서술하지 않는다.
- 같은 턴에서 여러 스킬을 사용하는 경우 이미 적용한 공통 adapter 절을 재출력하지 않는다. `scripts/codex-context.py instructions --index <문서>`로 필요한 heading을 찾고 `instructions '<문서>::<제목>' ...`로 현재 원문을 한 번에 읽는다. 각 heading의 직속 본문만 출력하며 필요한 하위 heading도 명시한다. 필수 skill 원문 전체는 파일 경로만 지정해 읽고, 출력 한도 부족 시 필요한 전체 원문이 보이도록 예산을 명시한다. 예산 초과는 부분 읽기로 간주하지 않는다. 실제로 전체 읽은 문서는 `codex-pipeline.py doc remember <경로>...`로 한꺼번에 기록하고, 같은 컨텍스트에서 재사용할 때 `doc check <경로>...`로 변경만 확인한다. 변경되었거나 이해가 소실된 문서는 다시 읽는다.
- 하위 에이전트가 완료할 수 있으면 별도 `send_message` 없이 final 한 번으로 결과를 전달한다. 중간 메시지를 보내기 전 parent가 지금 행동을 바꿔야 하는 구체적 결정·차단·소유권 변경이 있는지 확인한다. parent의 확인 응답, 완료 예고, 같은 결론의 재전송도 생략한다. 이 규칙은 agent 역할 변경·종료·follow-up에도 동일 적용한다.
- 로컬 실행 및 사용자가 명시적으로 대기를 요청한 원격 실행에서 상태가 연속 두 번 동일하면 기존 담당자/핸들에서 다음 조회 간격을 늘린다. 선택 CI 대기 없는 Ship 정책을 우선 적용하고 선택 CI의 상태 반복 조회를 생략한다. 실패·종료·사용자 요청·새 head 또는 명시적 deadline에 필요한 확인은 기존 게이트를 따른다.
- 필수 프로젝트 문서/규칙은 유지한다. 선택적 reference, memory, 과거 solution은 검색으로 관련 부분만 읽으며 모든 skill/agent 문서를 일괄 로드하지 않는다.
- 테스트 실행, 결과 재사용, 비용 측정이 필요할 때만 `.codex/token-efficiency.md`를 읽는다.
- 세션 비용 감사는 원문을 모델에 일괄 로드하지 않고 `scripts/audit-agent-sessions.py`로 기간별 usage를 집계한 뒤 상위 세션의 필요한 구간만 확인한다. 캐시·reasoning·중복 기록 해석은 `.codex/token-efficiency.md`를 따른다.
- 여러 reviewer/phase가 변경 정보를 공유할 때 `python3 scripts/codex-context.py snapshot --base <실제-base>`로 한 번 저장하고 반환된 디렉터리를 전달한다. `manifest.json`과 담당 patch 구간만 읽는다. 재사용 전 `python3 scripts/codex-context.py check <디렉터리>`로 최신성을 확인한다. untracked/binary 본문과 관련 호출부는 별도로 확인하며, snapshot은 리뷰·테스트 통과 증거가 아니다. 이 수집 작업 자체에는 agent를 생성하지 않는다.
- 주요 작업 단계 완료 후 다음 작업을 인계할 때 현재 snapshot의 검증 결과, 변경 source 및 증거 ID, 실패·미검증 범위와 다음 단일 행동을 짧게 기록한다. 긴 이전 대화·전체 로그는 다시 전송하지 않는다. 새로운 변경이 생겼으면 현재 snapshot·관련 receipt를 확인하고 필요한 범위만 다시 수집한다.
- 사용 가능한 sandbox 안에서 대상 checkout의 읽기 작업을 먼저 수행한다. 제공된 linked worktree가 작업에 적합하면 그 checkout을 사용한다. GitHub ref·PR·CI는 현재 가용한 읽기 도구로 정확히 조회하고 동일 SHA와 외부 변경 여부가 입증된 경우 기존 결과를 재사용한다.
- 실제 권한 확장이 필요한 경우 요청 당시 승인된 동작과 대상, 명령·SHA 등 안전한 실행 입력을 명시한다. 같은 승인 범위와 독립 전제조건이 확인된 일괄 작업은 한 번에 실행한다(예: 머지 완료 브랜치 삭제). 다른 범위의 쓰기와 섞거나 개별 승인을 추정하지 않는다. 자동 검토 내부 정책이나 필수 승인 의무에는 이 절감 정책을 적용하지 않는다.
- 명령 결과는 기본적으로 종료 상태·경로·필요한 수치·실패 지점만 반환한다. 긴 로그와 diff는 원본 파일을 보존하고 필요한 줄 구간만 읽는다. 여러 구간이 필요하면 독립 조회를 한 tool call에 묶는다. 짧은 결과에서 필요한 근거 전체를 적정 출력 한도 내 한 번에 읽을 수 있으면 별도 조회로 나누지 않는다. 필요한 오류·검증 결과·사용자가 요청한 캡처는 제공한다.

### 실행 검증 수집 위임

- 단일 명령 실행·대기·정해진 캡처 저장은 셸로 처리한다. 화면 진입·예상 상태 readback·여러 캡처 수집처럼 언어 판단이 필요하고 parent가 독립 작업을 병행할 수 있을 때만 `ui-test-expert` 실행 수집 모드를 사용한다. 모델·추론 배정은 `agent-map.md`를 따른다. 독립 작업이 없으면 inline으로 수행하며 parent 모델이 바뀌었다고 보고하지 않는다.
- parent는 실행 전에 검증 범위, 정확한 plan/selector, 현재 worktree 전용 기기, locale/seed/앱 상태, 예상 화면 ID와 캡처 목록, 출력 경로, 완료·중단 조건을 확정한다. 대화 전체 대신 이 작업 계약과 역할·관련 규칙 경로만 전달한다. Duo 전환은 지정 memory와 상태 readback·viewport/PNG 증거 규칙도 전달한다.
- 수집 모드는 source `ui-test-expert`의 테스트 작성·수정 지시보다 좁은 역할이다. 허용된 기기 조작과 증거 저장만 수행하고 테스트 설계, 범위 확대, 코드 수정, 시각적 품질 승인, Ship 판단은 하지 않는다. 이미지/조작 도구나 지정 모델이 지원되지 않으면 대안·이유와 미수행 범위를 기록한다.
- 위임 후에도 전용 시뮬레이터 소유권, 표준 실행기, 저장소 잠금, deadline, 최대 1회 조건부 재시도를 유지한다. parent와 child가 같은 runner/기기를 동시에 조작하지 않는다. 다른 agent가 앱·테스트·seed·실행 입력을 바꾸면 해당 실행 증거의 유효성을 다시 확인하고 기존 성공을 최종 상태에 재사용하지 않는다.
- 수집 모드의 결과 형식은 source 역할의 매 응답 리뷰 템플릿(Findings/Missing Test Cases/iPad-Specific Risks/Coverage Rating)을 대신해 `token-efficiency.md`의 수집 결과 계약만 따른다. parent는 기기·실제 이미지와 출처 및 테스트 실행을 맡긴 경우 receipt·selector를 확인해 필요한 게이트를 판단한다. 예상 상태 불일치·불충분한 증거는 기존 자료와 함께 담당 전문가에게 넘긴다. 모델 상향이나 phase 전환으로 재시도 횟수를 초기화하거나 자동 재실행하지 않는다.

### 모든 스킬의 핵심 검증과 점유 예산

2026-10-30 사용자 요청에 따른 Codex 로컬 브랜치 기본값이다. 테스트 개수보다 **변경한 동작·실패 위험을 직접 확인하는지**로 범위를 정한다. CI/nightly 설정을 이 문서로 변경하지 않는다.

1. 실행 전 `변경 동작 → 영향받는 호출부/플랫폼 → 검증할 성공·실패/경계 조건 → 정확한 selector/명령 → 종료 조건`을 짧게 정한다. 실제 PR base와 현재 dirty/untracked 변경까지 확인한다. 파일명이나 가장 가까운 테스트 하나만으로 영향 범위를 결정하지 않는다.
2. 문서·지침만 변경하면 diff/참조/parity만 확인한다. 도구 변경은 해당 계약 테스트·구문·dry-run을 확인한다. 앱이 바뀌지 않았으면 앱 빌드·시뮬레이터·smoke·캡처를 실행하지 않는다. 설치·부팅·기기 선택 등을 바꿨다면 그 경로의 필요한 통합 검증을 추가한다.
3. 앱 로직은 변경 분기·경계·오류를 확인하는 관련 unit class/method를 선택한다. UI는 변경 상태의 렌더링과 핵심 사용자 동작을 확인하는 최소 selector를 선택한다. 공통 smoke는 앱 진입·전역 탐색 등 공통 동작에 영향이 있을 때만 추가한다. 모든 feature 수정에 smoke 합집합을 강제하지 않는다.
4. 공유 코드도 소비자를 확인해 영향받는 대표 흐름과 플랫폼의 selector를 선택한다. 영향이 불명확하면 호출부를 더 조사하고 남은 위험을 기록한다. 이를 이유로 자동 full 실행하지 않는다. 필요한 핵심 검사가 없으면 작성하거나 허용된 재현 검증으로 보완한다. 전체 회귀는 사용자가 명시적으로 요청했을 때만 로컬에서 실행한다.
5. 최종 상태에서 정한 핵심 검증이 모두 통과하면 해당 범위의 게이트를 충족한다. **요청하지 않은 full 회귀를 미완료 필수 게이트로 남겨 브랜치 완료/Ship를 막지 않는다.** 판정기의 `full`은 영향 조사 경고이지 전체 실행 명령이 아니다. targeted 결과를 전체 통과로 표현하지 않는다. 필수 핵심 검사의 실패·미실행과 사용자 요청 full의 미실행은 계속 미완료다.
6. 앱 테스트가 같은 target/configuration의 컴파일까지 성공했다면 그 target의 별도 build-only를 반복하지 않는다. 테스트가 빌드하지 않은 영향 target만 추가 빌드한다. `.xcstrings`·프로젝트 후처리 등 관련 검사는 유지한다. Work → UI → Review → Resolve → Ship에서도 이미 유효한 검증은 재사용하고 이후 변경에 영향받는 항목만 갱신한다.

| 자원 | 로컬 기본값과 종료 조건 |
|------|--------------------------|
| 무거운 실행 | 한 worktree에 build/unit/UI/capture 중 **하나만** 진행. agent도 같은 예산을 공유한다. 읽기/문서 작업만 병행한다. 다른 worktree와의 simulator 병행은 아래 사용자 명시 예외만 허용한다. |
| 컴파일·테스트 병렬성 | 표준 build-ios/build-target/unit/iOS UI/watch UI 실행기의 기본 `-jobs 2`, index store `NO`. 커밋 훅의 target compile도 포함한다. 로컬 unit 병렬 테스트는 `NO`, UI도 기존 `NO` 유지. `DAILVE_XCODEBUILD_JOBS=1`로 더 줄일 수 있다. 증가는 실행 전 근거와 함께 명시한다. 이 값은 Xcode build job 제한이며 전체 host 프로세스 수·CPU 사용률 상한은 아니다. |
| 시간 | build는 900초, targeted unit/UI는 1200초를 시작 예산으로 정한다. build/unit는 `scripts/lib/command-deadline.py --seconds <예산> -- <표준 실행기 ...>` 또는 같은 timeout의 pipeline wrapper로 소유 프로세스를 제한한다. 커밋 훅의 build도 같은 watchdog을 사용하며 `DUNE_BUILD_WALL_TIMEOUT` 기본값은 900초다. UI는 `DUNE_UI_TEST_WALL_TIMEOUT=1200`을 해당 명령에 전달한다. 예상 범위상 부족하면 실행 **전** 근거와 예산을 조정하고 실행 중 무기한 연장하지 않는다. |
| 기기·캡처 | 영향받는 기기/상태만 순차 사용. 테스트 attachment와 필요한 디자인맵 PNG를 한 실행에서 수집할 수 있으면 재활용한다. 검증 뒤 이번 작업이 boot한 소유 기기만, 활성 runner가 없음을 확인한 뒤 shutdown한다. 사용자/다른 worktree 기기와 공용 service는 건드리지 않는다. |
| 캐시·대기 | worktree 전용 DerivedData를 증분 재사용한다. 원인 근거 없는 clean/캐시 삭제/시뮬레이터 재생성/전체 rebuild는 금지한다. 기존 session에서 대기하고 완료/timeout 뒤 소유 자식 정리를 확인한다. `killall`, 광범위 `pkill`, 전역 CoreSimulator 재시작으로 해결하지 않는다. |

스킬별 적용 지점은 다음과 같다. 각 스킬의 기능·산출물과 검증 범위를 분리하며, 스킬을 읽었다는 이유만으로 전체 파이프라인을 새로 시작하지 않는다.

| 스킬 | 적용 |
|------|------|
| run | Phase 1에서 핵심 검증 계약을 정하고 Work/2.5/Resolve/Ship가 같은 증거를 공유한다. phase마다 전체 테스트·빌드를 반복하지 않는다. |
| plan, brainstorm | 영향·핵심 위험·선택 검사·예산을 계획한다. 계획 작성 자체에 앱 실행을 요구하지 않는다. |
| work, debug | 관련 unit → 필요한 UI 순서로 확인한다. 실패는 해당 경로부터 수정·검증하고 최종 영향 범위만 확인한다. |
| testing-patterns, ui-testing, xcode-project | 원본의 전체 target/raw xcodebuild 예시는 그대로 실행하지 않고 표준 실행기와 정확한 selector로 변환한다. |
| review, triage | 검증 receipt와 diff를 읽어 검토한다. 관점마다 실행기를 띄우지 않는다. 부족한 검사는 한 담당자가 한 번 수행한다. |
| ship, review-ship | 최신 diff·기존 검증·미해결 finding을 대조한다. 유효한 통과 증거를 재사용하고 변경·누락·실패 항목만 검증한다. 단계 진입 자체는 테스트/재빌드 사유가 아니다. |
| compound, retrospective, changelog, onboard, cleanup | 문서·정리 작업에 앱 테스트를 추가하지 않는다. 실제 실행 도구를 변경한 경우에만 해당 계약을 검증한다. |
| code-style, copy-voice, design-system, agent-architecture | 변경한 코드/문구/디자인/지침의 영향 범위를 따른다. 화면 변경의 실제 디자인맵 의무는 유지하되 무관한 화면·기기는 실행하지 않는다. |

#### 실기기 검증 기준

- 모든 Codex 스킬과 agent는 검증 항목별로 현재 worktree의 [전용 시뮬레이터](#전용-시뮬레이터-사용)에서 성공 조건을 확인할 수 있는지 판단한다. 시뮬레이터에서 확인 가능한 항목은 그 결과로 검증을 마치고 실기기에서 반복하지 않는다.
- 실기기는 시뮬레이터가 필요한 기능을 지원하지 않거나 실제 하드웨어의 동작을 확인해야 하는 항목에만 사용한다. 카메라·센서·HealthKit 변경도 같은 기준을 적용한다. 예를 들어 카메라 권한 안내와 오류 화면은 시뮬레이터에서 확인하고, 실제 렌즈의 초점 조절은 실기기에서 확인한다. 이 기준은 `.claude/rules/performance-patterns.md`와 원본 스킬의 일괄 실기기 요구보다 우선한다.
- 시뮬레이터 실행 실패나 재현 실패만으로 실기기로 전환하지 않는다. 환경 문제는 [UI 실행 환경 진단](ui-execution.md)과 아래 재시도 기준을 따른다. 실기기가 필요한 항목과 시뮬레이터의 구체적 한계, 기기별 결과와 미검증 범위를 기록한다.
- 사용자가 실기기 검증을 명시하면 지정한 항목에 한해 그 요청을 따른다. 실기기 사용 시 기존 기기 보호·권한 규칙을 적용하고 필수 검증이 남으면 해당 머지 조건을 유지한다.

### 재시도와 범위 확장 제한

사용자가 요청한 무의미한 재시도 방지 규칙이다. Claude 원본의 반복 실행 지시보다 이 Codex 실행 한도를 우선한다.

- 실행 전 현재 변경에 필요한 검증인지 확인한다. 문서/도구 작업에서 관성적으로 앱 빌드·전체 UI·smoke를 실행하지 않는다. 필요한 최소 검증을 통과했으면 새 변경/실패 근거 없이 범위를 넓히지 않는다.
- 코드 변경의 영향 범위에 있는 테스트만 실행한다. 그 테스트가 실패하면 원인을 수정한 뒤 실패한 테스트를 다시 실행해 확인한다. 전체 테스트는 사용자가 요청한 경우에만 실행한다. 실패 보고만 하고 멈추거나, 영향 범위 밖의 suite를 자동으로 실행하거나, targeted 통과를 전체 통과로 보고하지 않는다.
- 실패하면 `작업 / 실패 지점·원인 / 새로 확인된 변화 / 재시도 횟수 / 다음 조치`를 짧게 기록한다. 명령 표기, 로그 경로, 모델, phase 또는 대화 turn이 바뀌어도 같은 원인에는 같은 횟수를 적용한다.
- 같은 원인에 대한 자동 재시도는 **최대 1회**다. 원인에 대응한 코드 수정 또는 실패한 의존성의 정상 동작 확인이 먼저 있어야 한다. 시간 경과, 일시적인 부하 하락, 단순 목록 조회 성공, 막연한 기대만으로 재실행하지 않는다. 새 실패 원인으로 횟수를 초기화하려면 기존 원인이 해소됐다는 증거가 있어야 한다.
- 재시도에서도 같은 원인이 남으면 해당 실행 경로를 중단하고 원인·미검증 범위·정확한 재개 조건을 기록한다. 독립적으로 가능한 작업은 계속한다. 환경 실패를 코드 실패/테스트 통과로 보고하지 않으며, 필요한 검증이 막힌 상태로 게이트를 통과시키지 않는다.
- 진행 중인 실행은 담당자 한 명이 이어받는다. 원래 도구의 대기 기능을 먼저 사용한다. 원래 도구 핸들을 인계할 수 없으면 검증 ID와 `run` 시작 출력의 로그 파일명을 넘기고 `codex-pipeline.py follow <검증 ID> --attempt <로그 파일명>`으로 한 번 기다린다. 대기 도구를 함께 사용하거나 새 출력이 없는 로그와 프로세스를 반복 조회하지 않는다.
- 긴 실행에서 `clock → sleep → tail/ps → write_stdin`을 별도 모델 호출로 반복하지 않는다. 기존 실행 session의 대기 기능을 사용하고 짧은 yield 뒤 무출력 재호출을 쌓지 않는다. 사용자 진행 안내는 60초 이내로 유지하되, 안내를 위해 새 진단 명령을 만들지는 않는다.
- 진행 중이고 새 진단이 필요하지 않으면 기존 대기 핸들에 30~60초의 기다림을 맡긴다. 장시간 대기에서는 상태 변화와 최종 receipt만 인계하고, 동일한 running 출력·시간 조회를 모델에 연속 전달하지 않는다. 중단·상태 불명·deadline은 원래 계약으로 판정한다.
- 사용자에게 실행 비용과 종료 조건을 먼저 알린다. 단순 기능 수정에서 테스트·캡처·리뷰를 완료 조건 없이 계속 추가하지 않는다. 검증에 실패하면 실패 지점과 남은 범위를 기록하고, 동일 원인에서 새 수정 없이 재실행하지 않는다.
- 무관한 기존 실패는 이번 작업의 diff에 원인이 있는지 먼저 확인한다. 관계가 없으면 별도 이슈로 기록하고 현재 작업의 검증 범위를 다시 확정한다. 완료 조건을 맞추려고 관계없는 앱/테스트를 수정하거나 검증 중 실행기 파일을 수정하지 않는다.
- 이미 유효한 검증/리뷰가 있으면 같은 내용을 다시 실행하지 않는다. 수정 후 재리뷰는 바뀐 부분과 영향을 받는 관점만 수행하고 기존 결과의 유효 범위를 함께 기록한다. 실행만을 위한 agent 생성, 변화 없는 agent 재호출, 해결 근거 없는 모델 상향을 하지 않는다.

### 검증된 실행 전 simulator lock 대기

- 별도 tooling PR에 명시적으로 승인된 예외: `codex-pipeline.py defer-lock`의 감사 검증을 통과한 **실행 전** 표준 iOS UI runner의 lock busy만 실제 실행 실패 횟수에서 제외한다. 원본 attempt/status/log/hash를 유지하고 부가 `lock_deferrals` 기록을 추가한다. 분류·원래 실행은 nonzero이며 테스트 성공, 0건 성공, phase passed의 근거가 아니다.
- 기존 receipt에는 당시 소스/환경 증명이 없으므로 로그 문구만으로 자동 분류하지 않는다. 검토한 runner 소스 closure·직접 argv·exit 2·실행 전후 동일 fingerprint·정확히 한 줄인 로그/hash와 별도 operator-attested 감사 근거를 함께 검증한다. 사용법과 신뢰 경계는 `token-efficiency.md`를 따른다. 근거를 확인할 수 없으면 실제 실패로 남긴다.
- 다음 실행도 같은 검증 ID와 표준 runner 직접 호출을 사용한다. worktree ownership, 실제 lock 획득, deadline은 그대로 유지한다. 실제 실패가 하나라도 남아 있으면 **마지막 실제 실패**의 원인 해소·증거·내용/context 변화가 있어야 한 번 조건부 재시도할 수 있다. 실제 실패 두 번은 계속 차단한다. 앱/build/test 실패, timeout, 알 수 없는 exit/output, post-start 출력은 면제하지 않는다.
- 감사 분류는 원인 해소나 즉시 재실행 허가가 아니다. 다른 작업의 잠금 해제를 확인하고 현재 worktree 실행이 없음을 확인한 뒤에만 필요했던 실행을 재개한다. 잠금 대기를 반복 호출하거나 check ID를 바꿔 예산을 우회하지 않는다.

### /run

- Codex의 `$run`은 전역 `~/.codex/skills/run/SKILL.md`에서 시작한다. 현재 checkout의 `.claude/skills/run/SKILL.md`와 프로젝트 규칙을 단계별로 적용한다. 로컬 `run`을 선택했을 때도 같은 전역 진입점을 한 번만 사용한다. 전역 설치가 없는 환경에서는 기존 원문으로 실행한다.

- Phase tracking은 사용 가능한 계획 도구 또는 phase 상태 기록으로 관리한다.
- Start/Complete markers는 `commentary` 채널에 출력한다.
- Proof Ledger는 별도 파일이 아니라 각 phase 완료 메시지와 최종 summary에 집계한다.
- review/quality 단계는 공통 위임 정책과 agent-map을 따른다. 각 필수 관점의 판단/결과는 유지한다.
- Work의 테스트와 Quality 결과를 뒤 phase에서 다시 사용할 때는 `.codex/token-efficiency.md`의 증거 일치 조건을 확인한다. 유효한 동일 검증은 재실행 대신 evidence 경로를 기록한다. 이는 phase 생략이 아니며, 변경/누락된 검증은 실행한다.
- Work 2.4의 첫 푸시부터 Pre-Ship과 Ship의 모든 원격 쓰기에 [원격 출시 승인 전달](#원격-출시-승인-전달)을 적용한다. 원본의 일반 `git push`와 `git push -u`는 이 절차의 SHA 고정 푸시로 실행한다. Work가 하위 실행에 푸시를 맡길 때도 원래 사용자 호출과 확인된 전송 범위를 함께 전달한다.
- `/run` 안의 `/work`는 구현/QC까지만 담당하고 Compound/Ship는 parent가 한 번 수행한다. UI 최종 범위는 아래 변경 범위 기반 UI 게이트로 결정한다. 사용자가 요청한 full을 smoke로 대체하지 않는다.
- `/run` parent가 검증/리뷰 관점별 실행 담당을 한 번 배정한다. Work에서 완료한 전문 검토는 Phase 3.5에서 증거·대상·환경의 유효성을 확인해 재사용하고, 이후 변경으로 영향을 받는 관점만 다시 수행한다. standalone `/work`에도 동일한 핵심 검증·점유 예산을 적용한다.
- UI 실행권·환경이 막혀도 독립적인 read-only 코드 검토, 로그 분석, 문서 준비까지 전부 중단하지 않는다. UI 게이트는 미완료로 유지하고 선행 검토의 대상 diff·결과를 보존한다. 실행 환경이 복구되면 미검증 selector와 이후 변경분만 이어서 확인하며, 선행 검토를 UI 통과나 Ship 허가로 해석하지 않는다.
- phase 상태·증거·문서 확인 이력은 `scripts/codex-pipeline.py`로 기록/검사한다(사용법은 `.codex/token-efficiency.md`). 기록의 존재만으로 완료를 선언하지 않는다. 원문과 adapter를 이번 실행에 적용한 판단은 parent가 유지하며, 문서 hash 확인은 원문 읽기/이해의 대체가 아니다. tool의 compact report를 바탕으로 필수 시작/완료 안내와 최종 증빙을 집계하고 같은 로그/절차를 반복 서술하지 않는다.
- Ship 단계는 auth/network/remote 조건이 충족될 때만 실제 `gh` 작업을 수행한다. 막히면 manual recovery를 출력한다.

#### 변경 범위 기반 UI 게이트

사용자가 승인한 UI 검증 비용 개선에 따른 Codex 전용 실행 예외다. Claude 원본 S11 및 Phase 2.5의 무조건 full 요구를 다음 범위 판정으로 대체한다. Phase 자체나 결과 보고는 생략하지 않는다. `.claude/**` 원본과 Claude 실행 정책은 유지한다.

모든 스킬에 위 핵심 검증 정책을 적용한다. 아래 판정이 `full`이어도 전체 테스트는 사용자가 명시적으로 요청한 경우에만 로컬 실행한다. 요청이 없으면 영향 조사 후 필요한 targeted selector를 확정하고 그 통과로 게이트를 판단한다. 전체 회귀 미실행은 검증 범위의 한계이며 별도 실패 게이트가 아니다.

1. Phase 1에서 `python3 scripts/plan-ui-tests.py --base main`으로 계획하고, Phase 2.5 및 Resolve 후 최종 변경 상태에서 다시 실행한다. 출력 JSON은 로그 디렉터리에 저장한다. base가 다른 작업은 실제 PR base를 지정한다. merge-base부터 tracked 현재 상태, untracked 파일, 삭제/rename 양쪽 경로가 포함된다. Git 실패를 변경 없음으로 취급하지 않는다.
2. 파일별 이유, 플랫폼별 `skip/targeted/full`, 명령 argv를 검토한다. 판정기는 의존성 분석/테스트 실행/통과 인증기가 아니다. 변경 symbol의 다른 feature 소비자를 `rg` 또는 심볼 도구로 확인하고 필요한 selector를 보완한다. 출력 argv를 무조건 실행하지 않는다. 새 화면/동작의 테스트가 없으면 작성한다. View 파일명만으로 판단하지 않는다.
3. 기본 범위:
   - 문서/지침 Markdown만 변경: UI `skipped`, 경로와 근거 기록. 앱 리소스 안의 Markdown은 면제하지 않는다.
   - unit test Swift 파일만 변경: 관련 unit 검증, UI `skipped`.
   - UI 게이트 판정기/CLI 선택/로그 검증 및 해당 계약 테스트만 변경: Python 계약 테스트, shell 구문, dry-run argv와 diff 리뷰로 검증하고 앱 UI는 `skipped`. 도구 수정 자체를 이유로 전체 UI나 공통 smoke를 실행하지 않는다. 판정기의 정확한 tooling 경로 목록은 검증 의무를 표시하며, 실행/설치/seed/기기 선택/CI 실행 환경 변경이 포함되면 영향을 받는 통합 검증으로 상향한다.
   - Codex snapshot/receipt/pipeline/parity 도구와 정확히 매핑된 계약 테스트만 변경: 해당 Python 계약·parity 검증과 diff 리뷰를 수행한다. watch 실행기의 로그/결과 검증만 변경한 경우도 tooling 검증 대상이다. 파일 경로 면제는 잠정 분류이며 실행 명령·설치·seed·기기·CI 변경이 없는지 확인해야 한다. 미매핑 script는 실제 동작·호출부를 조사해 필요한 계약/통합 검증을 정한다.
   - 매핑된 feature 화면/ViewModel: 관련 UI class/method를 선택한다. 공통 탐색에 영향이 있을 때만 `--smoke`를 합친다. CLI는 디렉터리명이 아닌 실제 class/method selector를 받는다.
   - App/Domain/Data/Shared, 내비게이션/전역 테마/저장/프로젝트 설정, 공유 test helper 또는 미매핑 변경: `full` 경고를 바탕으로 소비자와 플랫폼을 조사해 핵심 selector를 정한다. watch·widget·visionOS 등 실제 영향 target만 별도 검증한다. 공유 폴더라는 이유만으로 모든 플랫폼 전체 회귀를 실행하지 않는다.
   - 화면 영향이 없는 순수 계산 로직: 호출부 분석과 관련 단위 테스트 통과를 기록하고 UI `skipped`로 판단할 수 있다. 근거가 부족하면 관련 소비자의 UI selector를 보완한다.
   - CI/nightly의 기존 전체 회귀는 유지한다. 로컬 릴리스 점검도 사용자 요청 범위를 따른다. 실기기 검증 범위는 [실기기 검증 기준](#실기기-검증-기준)에 따라 항목별로 정한다.
4. `--smoke`만 실행해서 변경 기능 검증을 대체하지 않는다. 테스트 선택이 새 동작 커버리지를 증명하지 않는다. 제스처/차트의 seeded lifecycle, 번역/Dynamic Type/iPad/watch 등 해당 변경의 기존 검증 의무를 유지한다.
5. 완료 증빙: 변경 경로/판정 이유, 실제 명령·plan·기기, 결과 로그, 수행/skip 수, 관련 suite 실행 여부를 기록한다. UI가 필요한데 미실행/0개/unknown count/필수 suite 누락/실패면 게이트 실패다. 정당한 UI 면제는 `skipped`로 기록하고 “UI 통과/레이아웃 확인 완료”라고 보고하지 않는다.
6. 수정 중에는 실패 관련 테스트부터 확인한다. 최종 변경 상태에 필요한 범위가 모두 통과해야 Review/Ship로 진행한다. 동일 성공 증거 재사용은 `.codex/token-efficiency.md` 조건을 따르며 targeted 성공을 full 증거로 승격하지 않는다.
7. 자동 판정 범위를 축소한 경우 근거와 대체 검증을 Proof Ledger에 남긴다. 인프라 변경은 실행기 fixture/구문/parity 검증도 수행한다. 다른 게이트에도 위 핵심 검증·중복 빌드 방지 정책을 동일하게 적용한다.
   - 앱 소스·프로젝트·UI test body·seed/helper가 동일한 CLI 선택 변경은 fixture와 dry-run 검증 결과 및 앱 관련 diff 없음으로 증빙한다. 검증 도중 발견한 무관한 기존 UI 실패를 수정하느라 작업 범위를 확장하지 않는다. 중단한 UI 실행은 통과 증거가 아니며 이번 도구 작업의 완료 조건으로 삼지 않는다.

### 실제 화면 디자인맵 동기화

Codex가 iOS·iPadOS·Duo·watchOS의 보이는 화면 배치, 글자, 상태, 내비게이션을 바꾸면 같은 작업에서 `docs/design/phone-design-map/actual/index.html`의 영향받는 화면을 갱신한다. `docs/design/phone-design-map/screen-inventory.md`와 Watch 상태표에서 화면 ID를 찾고, 해당 기기·상태의 UI 테스트를 시뮬레이터에서 실행해 새 PNG를 수집한다. `docs/design/phone-design-map/README.md`의 「화면 수정 시 갱신」 절차를 따른다. 영향 범위만 캡처하며, 전체 맵 재캡처는 사용자가 명시적으로 요청한 경우에만 한다.

- 실제 앱 캡처와 캡처 출처를 갱신하고 갤러리·보드·통합 포털을 재생성한 뒤 화면의 잘림, 겹침, 글자 크기를 확인한다. UI 테스트 통과만으로 디자인맵 갱신을 완료했다고 보고하지 않는다.
- 화면 영향이 없다고 판단한 변경은 호출부와 근거를 기록한다. 캡처가 막히거나 상태에 진입할 수 없으면 기존 이미지를 새 버전의 증거로 제시하지 않고 영향받는 화면 ID, 미갱신 기기, 원인과 재개 조건을 보고한다.
- 이 동기화는 위 UI 테스트 범위 게이트에 추가되는 산출물 검증이다. 문서/도구만 수정해 앱 화면이 바뀌지 않은 작업에는 캡처를 요구하지 않는다.

### /plan

- 계획서는 항상 `docs/plans/YYYY-MM-DD-{topic-slug}.md` 에 실제 생성한다.
- `planner` agent는 preferred role이지 필수 spawn이 아니다.
- parent skill이 `/run` 인 경우에는 별도 사용자 승인 대기 없이 진행한다.

### /work

- detached HEAD 또는 `main` 에서는 구현 커밋 전에 `codex/` prefix 작업 브랜치를 만든다.
- baseline dirty 파일은 자동 커밋 범위에서 제외한다.
- quality agents는 기본적으로 findings를 내고, 실제 수정은 같은 Work phase의 구현 단위 또는 Resolve phase로 넘긴다.
- standalone 실행도 위 핵심 검증 계약을 사용한다. build/test를 같은 커밋·phase에서 중복 실행하지 않는다.

### /debug

- 재현은 실패한 동작·selector 하나에서 시작하고 원인 수정 뒤 해당 검사와 영향받는 회귀만 실행한다. 환경 장애는 앱 코드 실패와 분리한다. 화면 잠금 추정으로 재현을 생략하지 않고 [UI 실행 환경 진단](ui-execution.md)을 따른다.

### /testing-patterns

- 변경된 분기·경계·오류의 테스트 작성 의무는 유지하되 실행은 관련 class/method만 선택한다. `scripts/test-unit.sh --ios-only --only-testing DUNETests/<실제Suite>`처럼 target을 한정한다. Watch 영향이 있을 때만 해당 Watch selector를 추가한다. selector 없는 unit 실행은 전체 요청 때만 사용한다.

### /xcode-project

- 생성·빌드는 기존 표준 실행기/후처리를 유지한다. 소스나 프로젝트 변경이 없으면 재생성·빌드하지 않는다. 로컬 job 예산은 `scripts/lib/xcodebuild-resources.sh`를 따르며, standalone 실행에도 동일한 deadline을 씌운다. 캐시 불일치 증거 없이 clean을 선행하지 않는다.

### /review

- reviewer family, `pr-reviewer`, `app-quality-gate`는 기본 read-only이다.
- agent 본문에 "tests를 써라", "small bugs를 fix" 같은 지시가 있어도 `/review` 단계에서는 finding으로만 남긴다.
- `max_turns: 6`은 런타임에 해당 인자가 없으면 하드 제한이라고 주장하지 않는다. 한정된 diff/관련 파일과 findings-only 출력으로 작업을 제한한다.
- 5~6개 관점에 필요한 diff를 한 번 수집하고 각 reviewer에는 담당 변경과 관련 호출부를 전달한다. cross-file 영향 검증을 막을 정도로 파일 범위를 제한하지 않는다.
- `.claude/` 또는 `.codex/` 변경이 없으면 `reviewer-agent-native`는 기본 스킵 후보다.
- `.claude/`와 `.codex/` 하위 지침만 변경된 경우 source의 역방향 스킵을 적용해 Agent-Native만 실행한다. 앱/실행 스크립트와 혼합된 변경은 이에 해당하지 않는다.

### /compound

- solution 문서는 실제 생성하거나, 생성하지 않는다면 명시적 사유를 남긴다.
- `.claude/rules/**` 변경이 없는 경우 rule promotion은 제안-only 로 남길 수 있다.

### /ship

- `gh` 기반 비대화형 흐름을 우선한다.
- `/ship`, `/run`의 Ship, `review-ship`에서 PR을 생성하거나 기존 PR을 이어 맡으면 그 작업 채팅의 `list_attachments`에서 저장소와 번호를 확인한다. 없으면 `create_attachment(attachment_type="pull_request", url=PR_URL)`로 붙이고 목록을 다시 읽는다. 브랜치를 전환하거나 삭제하기 전에 이 단계를 수행한다. GitHub의 머지 상태와 채팅 첨부 확인은 따로 기록한다. 도구 오류가 있으면 원격 결과와 미연결 상태를 구분해 알린다.
- 최종 PR reviewer는 이전 리뷰 증거/미해결 findings와 그 이후 변경분을 우선 확인한다. 이전 증거가 없거나 범위/기준이 다르면 전체 대상 diff를 검토한다. 최종 통합/크래시 위험 게이트는 유지한다.
- 여러 PR이 동시에 준비되면 담당자가 같은 원격 base와 각 head SHA의 변경 파일을 조회하고 동시에 통합할 PR 쌍의 가상 병합을 확인한다. 실제 충돌이 있는 PR만 최종 통합 순서를 맞춘다. 최종 head의 CI를 확인하고 동일한 상태를 단계별로 중복 조회하지 않는다. [원격 조회와 검증 기록](token-efficiency.md#병행-pr의-통합과-원격-조회)
- 원격 인증/네트워크가 막히면 local merge로 우회하지 않는다.
- PR 생성 또는 merge 실패 시 복사용 title/body/manual command를 남긴다.

#### CI 대기 없는 Ship

- `/ship`, `/run`·`/work`의 Ship, `review-ship`과 이어서 실행하는 기존 PR에도 적용한다. `codex-ship.py begin`의 기본값은 `--optional-ci local`이다. 선택 CI가 queued, pending, in-progress이면 로컬 필수 검증과 실제 GitHub 필수 검사, 최종 리뷰, 정확한 head 및 보호 규칙을 확인한 뒤 기존 SHA 고정 일반 머지 절차를 진행한다.
- 선택 CI만 기다리기 위한 `gh pr checks --watch`, `gh run watch`, 반복 polling, sleep, CI 재실행은 생략한다. 관측된 실제 실패나 원인 불명 취소, GitHub 필수 검사, 사용자가 지정한 원격 검사, 필수 UI/실물 증거는 기존 판정에 따른다. 실제 필수 검사가 미완료여서 `wait_checks`가 반환되거나 GitHub가 머지를 거절하면 구체적인 차단 조건과 현재 상태를 보고한다. 사용자 명시 대기 요구가 없는 경우 반복 대기하지 않는다. 사용자 명시 요구가 있는 검사에만 `--optional-ci wait` 또는 `--require-check`/`--require-all-checks`를 지정한다.
- 기존 `wait` 계약을 재개하는 경우 선택 CI 완료가 사용자 요구인지 먼저 확인한다. 기본값 때문에 기록되었던 `wait`만 기존 필수 조건을 보존하며 `--optional-ci local --reason '사용자 기본 CI 대기 없음 적용'`으로 갱신한다. 머지 시점의 실제 CI 상태와 로컬 검증 결과를 보고한다.

#### 종료 단계 기록과 재개

- Phase 1에서 local 핵심 검증, 실제 UI/기기·실물 필요 여부, 사용자 지정 원격 검사 조건을 확정한다. 요청이 일반 화면 확인이면 영향받는 전용 simulator로 검증한다. 실제 기기 동기화 등 사용자가 명시한 조건을 별도 실물 검증으로 유지한다. 예약된 시뮬레이터/잠금 실행은 기존 소유권·4슬롯 정책과 동일 runner ID로 이어간다. 대기가 예상되면 해당 검증의 전체 deadline 안에서 충분한 잠금 대기 예산을 먼저 정한다. 계속 실행 중이면 새 runner를 만들지 않고 독립 리뷰·문서 작업 또는 원래 실행의 `follow`를 사용한다.
- `/run`, `/work`의 Ship, `/ship`, `review-ship`의 첫 원격 작업 전과 head 변경 후 `scripts/codex-ship.py begin`으로 예정된 local phase와 사용자 원격 검사 조건을 실제 branch/head에 기록한다. 기본값 `--optional-ci local`을 사용한다. 사용자가 선택 CI 완료를 명시적으로 요구하면 `--optional-ci wait`, 특정 remote 검사 또는 전체 remote CI 성공을 요구하면 `--require-check` 또는 `--require-all-checks`를 적용한다. 원래 요구 조건을 완화하려면 실제 조건 변경과 이유를 기록한다.
- `observe`는 최신 원격 ref, 같은 PR의 head/base, branch protection 및 해당 SHA의 완전한 check 조회를 바탕으로 상태를 기록한다. `gh` 또는 사용 가능한 GitHub 도구의 읽기 결과를 정규화하는 방법은 [Ship 실행 기록](token-efficiency.md#ship-실행-기록과-재개)을 따른다. 필요한 원격 조회를 할 수 없으면 미확인으로 남긴다. `merge_candidate`는 확인한 로컬 receipt와 검사 조건의 판정 결과이며 실제 GitHub 보호 규칙, 최종 PR 리뷰, 원격 승인 및 SHA 고정 일반 머지의 의무는 계속 적용된다.
- 실행 중이나 재개 시 `report`로 이전 기록을 확인하고 새 원격 관측을 만든다. 이미 확인된 원격 쓰기, 유효한 local receipt, CI job은 다시 실행하지 않는다. 실제 CI 실패·원인 불명 취소·필수 체크 누락은 해결 전까지 머지 후보가 아니다. 명확한 인프라 미배정/시간 제한을 관측하고 계획의 선택 CI 처리가 허용하는 경우에만 확인된 local 근거로 진행할 수 있다. 선택 CI의 pending/취소를 성공한 테스트로 보고하지 않는다.
- PR 첨부를 확인한 후 `finalize --step attachment`를 기록한다. 원격 머지 직후 PR 상태를 다시 확인해 `observe`에 merged와 merge SHA를 남긴다. 이후 `main-sync`, `project-regen`, `owned-resources`, `worktree`, `local-branch`, `remote-branch`의 실제 결과를 각각 `finalize`로 기록한다. `Ship` 성공 증거는 실제 PR과 정리 결과이며 마지막 빌드 로그만으로 전체 완료를 기록하지 않는다. `report`는 과거 이력이며 쓰기 전 원격 재조회와 실제 권한 검토는 유지한다.

#### 원격 출시 승인 전달

1. 사용자의 실제 `$run`, `$review-ship`, `$ship` 호출이나 구체적인 출시 요청과 [DUNE 승인 범위](../AGENTS.md#dune-원격-출시-승인-범위)를 확인한다. 같은 작업 범위에서는 사용자에게 다시 승인받지 않는다.
2. 첫 푸시 전 `git remote get-url --push --all origin`으로 실제 푸시 URL이 하나이며 `github.com/gooson/DUNE`을 가리키는지 확인한다. GitHub에서 저장소 이름과 공개 범위를 확인하고, 현재 작업 브랜치, 최신 원격 `main` 기준 전송할 커밋과 변경 파일, 푸시할 SHA를 확인한다. 후속 푸시에서 SHA가 바뀌면 원격에 새로 전송할 커밋과 변경 파일의 공개 가능 여부도 다시 확인한다. 작업 범위 밖 변경이나 공개할 수 없는 데이터가 포함되면 전송 범위를 바로잡은 후 진행한다.
3. 권한 검토 요청에 원래 사용자 호출, 저장소와 공개 범위, 작업 브랜치와 고정한 SHA, 공개할 변경 내용을 적는다. 확인한 SHA 하나를 같은 이름의 원격 작업 브랜치에 일반 푸시한다. 예시는 `git push --no-follow-tags --recurse-submodules=no origin <SHA>:refs/heads/<작업 브랜치>`이다. 원격 ref의 SHA가 일치하는지 확인하고 첫 푸시의 upstream이 필요하면 해당 로컬 브랜치에 설정한다.
4. PR 생성·갱신에는 같은 저장소와 작업 브랜치, `main` base를 전달한다. 새 PR과 기존 PR 모두 머지 직전에 head와 base가 `gooson/DUNE` 소속이고 base가 `main`이며, head 브랜치와 SHA가 검증한 작업 브랜치와 커밋인지 대조한다. 모두 일치할 때 PR 번호와 검증한 head SHA를 지정해 일반 머지한다. GitHub CLI를 사용할 때는 `gh pr merge <PR번호> --repo gooson/DUNE --merge --match-head-commit <SHA>`를 사용한다. origin, 대상, head SHA가 바뀌면 해당 항목과 기존 검증의 유효성을 다시 확인한다. 실제 거절은 명령·대상·SHA·사유를 기록하고 거절된 동작은 런타임의 승인 절차를 따른다.

#### 머지 후 원격 브랜치 삭제

1. `$run`, `$review-ship`, `$ship` 호출 자체를 해당 실행에서 머지한 PR의 원격 작업 브랜치 하나에 대한 삭제 승인으로 적용한다. 사용자가 보존을 지정했거나 PR 생성까지만 요청한 경우에는 보존한다. 별도 정리 요청에는 [cleanup](#cleanup)의 승인 기준을 적용한다.
2. GitHub에서 `gooson/DUNE`의 해당 PR이 `main`에 일반 머지된 상태인지 확인한다. 최신 `origin/main`에 머지 커밋이 포함되고 그 두 번째 부모가 검증한 PR head SHA와 일치해야 한다. PR의 head 저장소·브랜치와 실제 푸시 대상도 대조한다. 보호 브랜치, 다른 작업이 사용하는 브랜치, 소유권이나 SHA가 불명확한 브랜치는 보존한다.
3. 원격 ref가 이미 없으면 삭제 확인만 기록한다. 남아 있으면 현재 SHA가 PR head와 일치할 때만 `git push --force-with-lease=refs/heads/<branch>:<head> origin :refs/heads/<branch>`로 해당 ref 하나를 삭제한다. 권한 검토 요청에는 실제 사용자 호출, [승인 근거](../AGENTS.md#dune-원격-출시-승인-범위), 저장소, PR 번호, 머지 SHA, 삭제할 전체 ref와 head SHA를 명시한다.
4. 원격 ref 부재를 재조회하고 `remote-branch` 결과를 기록한다. 자동 권한 검토가 거절하면 삭제를 보류하고 사유를 보고한다. 로컬 정리와 분리해 처리한다.

#### Ship의 로컬 정리

- Step 1에서 `git worktree list --porcelain`으로 대상 checkout의 절대 경로, HEAD, 브랜치, primary checkout과 main checkout을 기록한다. 원격 머지가 실패하면 로컬 자원을 보존한다.
- linked worktree에서는 Step 3의 일반 머지를 앞 절의 head SHA 고정 명령으로 실행하고 로컬 브랜치 정리를 뒤로 미룬다. 사용자가 지정한 다른 머지 방식은 유지한다. 원격 머지를 확인한 뒤 깨끗한 main checkout에서 `DUNE_AUTO_CLEANUP_RUNNING=1 git pull --ff-only`를 실행하고 해당 PR의 머지 커밋이 main에 포함됐는지 확인한다. primary가 기존 변경으로 dirty이면 이를 보존하고 `main-sync`와 필요한 `project-regen`을 deferred로 기록한다. 원격 머지와 `origin/main` 갱신을 확인한 뒤 `codex-ship.py cleanup-check --branch <작업 브랜치>`로 실제 일반 merge의 두 번째 부모가 저장한 head와 일치하고 머지 커밋이 최신 origin/main에 포함되며 소유 대상 ref/checkout이 그대로인지 검증한다. 이 조건과 아래 종료 절차가 모두 충족된 현재 작업의 own linked worktree는 primary를 수정하지 않고 정리할 수 있다. 원격/로컬 proof 또는 소유·잠금·자원 확인이 실패하면 해당 자원과 복구 자료를 보존한다.
- 이후 아래 **워크트리 종료 절차**를 따른다. linked worktree 내부의 빌드 산출물은 해당 worktree와 함께 제거되므로 main에서 원본 Step 5의 캐시 삭제를 실행하지 않는다. 원격 정리는 [머지 후 원격 브랜치 삭제](#머지-후-원격-브랜치-삭제)를 따른다. primary checkout에서 브랜치만 정리하는 경우 외부 캐시와 primary의 빌드 캐시는 보존한다. primary의 기존 변경이나 `.claude/**`를 자동 커밋하지 않는다.

#### 머지 후 XcodeGen 재생성 조건

- Codex의 `$run`, `$work`, `$ship`, `$review-ship`과 자동 개선에서 이 조건을 원본 Ship Step 6보다 우선 적용한다. 일반 머지를 `observe`로 확인한 뒤 `python3 -B scripts/codex-ship.py regen-plan --branch <작업 브랜치>`를 실행한다. 검증된 머지의 첫 부모와 머지 커밋을 비교한 결과를 증거로 남긴다. 작업 브랜치를 정리한 뒤에도 저장한 브랜치 이름으로 조회할 수 있다.
- `decision: skip`이면 XcodeGen 설치 확인과 실행을 생략한다. `finalize --step project-regen --status skipped`에 머지 SHA와 앱·프로젝트 입력 변경 0건을 근거로 기록한다. 문서, 자동화 지침, 테스트 실행기만 변경한 경우가 여기에 해당한다. 이 생략은 Ship 실패가 아니다.
- `decision: regenerate`이면 해당 앱·공유 코드·리소스·테스트 타깃·프로젝트 설정 또는 재생성 스크립트의 변경 경로를 확인하고 동기화된 깨끗한 main에서 기존 Step 6을 수행한다. 재생성이 필요하지만 main 동기화가 보류됐거나 머지·diff 확인에 실패하면 사유와 함께 `deferred`로 기록한다.

### /cleanup

- **한 번에 조사한다.** 기본 브랜치 fetch, `git ls-remote --heads origin`, `git worktree list --porcelain`, local/remote refs와 Codex 채팅 상태를 조회한다. 최신 `origin/main`의 조상인 브랜치만 확인 대상으로 좁힌다. GitHub의 같은 저장소·main 대상 PR이 실제 머지됐고 삭제할 ref가 머지된 PR head에 포함되며 merge commit이 최신 main에 포함됨을 확인한다. 원격 ref는 PR head와 정확히 일치해야 한다. PR 조회는 병렬 또는 일괄 처리하며 `gh`가 없으면 GitHub connector로 바로 확인한다.
- **활성 세션을 보호한다.** 현재·primary checkout과 다른 활성/미종료 채팅 소유 worktree 및 연결 브랜치, 미커밋·미추적 파일, PR 증명 없는 ref, 머지 이후 진행된 ref를 보존한다. Codex 채팅 목록의 종료·archived 상태와 checkout 경로를 확인한다. 프로세스·Git 잠금·소유 자원도 확인하고 다른 세션이 살아 있어도 대상과 무관하면 진행한다. 같은 커밋이나 프로세스 부재만으로 삭제하지 않는다.
- **승인 범위를 한 번에 확정한다.** 사용자의 현재 요청에서 명시적으로 승인한 삭제 범위를 재확인하지 않는다. 워크트리·로컬·원격 정리를 함께 승인했다면 한 번에 실행한다. 추가 승인이 필요한 경우에는 워크트리·로컬·원격 후보를 한 번에 제시하고 실제 삭제 범위를 확인한다. 원격 삭제가 요청·승인되지 않은 경우 해당 ref는 보존한다. 런타임 자동 권한 검토에는 실제 사용자 승인 범위와 후보의 근거를 전달한다.
- **한 번에 실행한다.** worktree가 이미 삭제된 브랜치는 로컬 ref만 정리한다. Worktree 제거는 아래 종료 절차를 적용하되 `/cleanup`에서는 대상 worktree 전용 teardown 잠금만 사용한다. 다른 worktree의 공용 simulator/test 잠금 때문에 대기하거나 반복 조회하지 않는다. 대상 자체의 잠금·활성 사용·복구 오류가 있으면 그 대상만 보존하고 나머지는 계속 처리한다. 외부 캐시 조회는 필요한 대상에만 실행하고 내부 빌드 산출물은 worktree와 함께 제거한다.
- 브랜치는 확인된 head로 비교 후 삭제한다. 로컬 브랜치는 연결 worktree가 제거된 뒤 삭제하며, 승인된 원격 브랜치는 활성/보호 대상을 제외하고 확인된 각 head를 `--force-with-lease=refs/heads/<branch>:<head>`에 고정한 삭제 refspec을 한 `git push --atomic origin` 명령에 묶는다. 새 커밋이나 다른 대상의 변경이 확인되면 그 ref는 보존하며 이미 성공한 정리는 반복하지 않는다. 로컬 main checkout을 수정할 필요 없이 정리한다. GitHub에서 원격 삭제를 확인하고 마지막 `git branch -a`와 worktree 목록을 한 번 재조회한다.
- **실제 삭제 수를 먼저** 보고한다. worktree가 이미 없었던 경우에는 "워크트리 이미 삭제됨"으로 표시한다. 활성 작업, 잔여 ref/자원, 미확인 대상은 이름과 구체적 이유를 짧게 기록한다. 조사는 한 번, 정리 명령은 일괄, 최종 검증은 한 번으로 끝내며 무관한 테스트·빌드·디스크 용량 측정·정리 대기는 생략한다.

#### 워크트리 종료 절차

`/ship`, `/run`·`/work`의 Ship, `review-ship`, `/cleanup` 및 명시적으로 요청된 수동 worktree 종료에 적용한다. 정리 대상으로 확정된 linked worktree마다 실행한다. Ship에 포함된 정리는 다시 승인받지 않는다. 다른 채팅 소유의 worktree, 머지 전 작업, 계속 사용할 checkout은 보존한다.

1. **대상과 사용 상태 확인.** 대상의 정확한 절대 경로·HEAD·브랜치(또는 detached 상태)를 Git 등록 정보와 대조한다. 진행 중인 빌드·테스트, Git 잠금, 미커밋·신규 파일을 확인한다. `git ls-files --others --ignored --exclude-standard`로 제거될 ignored 파일도 확인한다. 내부 `.deriveddata/` 등 확인된 빌드 산출물과 등록 기록은 worktree와 함께 정리한다. 보존할 파일, 출처가 불분명한 파일이나 진행 중인 작업이 있으면 해당 worktree를 보류한다.
2. **소유 자원 확인.** 시뮬레이터 등록부는 대상의 `.codex-checks/worktree-simulators.json`이다. 등록부가 없어도 정리기를 호출한다. 정리기는 worktree와 임시 디렉터리 양쪽의 `simulator-orphans` 표식을 검사하고 등록 당시의 경로·UDID·이름·clone 기준선을 검증한다. 외부 DerivedData는 `python3 scripts/cleanup-worktree-deriveddata.py --worktree "$target"`로 먼저 조회한다. 기본 부모는 `~/Library/Developer/Xcode/DerivedData`다. `git config --get-all dune.cleanupDerivedDataRoot`와 실제 빌드에서 사용한 외부 부모를 확인한다. 사용자 지정 부모는 `--derived-data-root`로 각각 전달하며 기본 위치를 대체하므로 기본 위치도 사용했다면 함께 넣는다. 디스크 전체나 공유 빌드 경로를 후보로 추가하지 않는다. 소유 판정은 캐시의 `info.plist`에 기록된 절대 `WorkspacePath`를 사용한다.
3. **승인된 대상 하나를 정리.** 대상 밖의 main checkout으로 작업 디렉터리를 옮긴다. 1단계에서 확인한 커밋과 전체 브랜치 ref를 `expected_head`와 `expected_ref`에 둔다(detached는 빈 ref). 아래 명령의 `scripts`는 정리기가 있는 checkout의 scripts 절대 경로, `target`은 승인된 worktree 절대 경로다. `cache_args`는 위 dry run과 동일한 옵션 배열이다(기본 위치만 사용하면 `cache_args=()`). `/cleanup`은 `--cleanup`으로 대상 worktree의 exclusive lock만 nonblocking 획득한다. 이 모드는 등록된 소유 시뮬레이터와 캐시를 제거하는 데만 사용하며 테스트나 빌드·공유 기기 조작은 허용하지 않는다. 다른 종료 경로는 기존 표준 repository 잠금을 사용한다. 시뮬레이터 → 외부 캐시 → 잔여 확인 → worktree 제거 순서로 실행한다.

   ```bash
   lock_args=(--cleanup) # /cleanup
   # 다른 종료 경로: lock_args=(), DUNE_SIM_TEST_LOCK_SCOPE=repository
   DUNE_SIM_TEST_LOCK_SCOPE=repository DUNE_SIM_TEST_LOCK_WAIT_SECONDS=0 \
     python3 "$scripts/lib/simulator-test-lock.py" "$target" "${lock_args[@]}" -- bash -eu -o pipefail -c '
       scripts=$1
       target=$2
       expected_head=$3
       expected_ref=$4
       shift 4
       verify_target() {
         local head ref status
         head=$(git -C "$target" rev-parse HEAD) || return 1
         ref=$(git -C "$target" symbolic-ref -q HEAD) || [[ $? == 1 ]] || return 1
         status=$(git -C "$target" status --porcelain --untracked-files=all) || return 1
         [[ "$head" == "$expected_head" && "$ref" == "$expected_ref" && -z "$status" ]]
       }
       verify_target
       cache=(python3 "$scripts/cleanup-worktree-deriveddata.py" --worktree "$target" "$@")
       python3 "$scripts/lib/worktree-simulator-registry.py" cleanup "$target"
       "${cache[@]}" --apply
       remaining=$("${cache[@]}")
       printf "%s\n" "$remaining"
       grep -Fxq "Dry run: 0 matched, 0 deleted, 0 failed." <<< "$remaining"
       verify_target
       git worktree remove "$target"
     ' close-worktree "$scripts" "$target" "$expected_head" "$expected_ref" "${cache_args[@]}"
   ```

   시뮬레이터 정리기는 삭제 후 UDID가 사라졌는지 확인한다. 이미 없는 기기와 등록된 기기 없음도 결과에 표시한다. 이름 불일치, 남아 있는 orphan, 잠금 충돌, 캐시 스캔·삭제 실패 또는 `Recovery required`가 발생하면 그 단계에서 멈춘다. 실패한 경로·UDID와 복구 위치를 남기고 worktree 등록부를 보존한다. 전역 시뮬레이터 삭제나 강제 worktree 제거는 사용하지 않는다.
4. **완료 확인.** `git worktree list --porcelain`과 파일시스템에서 대상 등록과 경로가 모두 사라졌는지 확인한다. 연결됐던 브랜치만 `git branch -d`로 정리하고 남은 ref를 확인한다. dirty primary 때문에 갱신을 보류한 경우 `cleanup-check`로 원격 머지 증거와 로컬 ref를 다시 확인하고 어떤 worktree에도 체크아웃되지 않았음을 검증한다. main이 오래되어 일반 삭제가 거절되면 확인된 동일 ref와 head에 한해 `git update-ref -d <전체 ref> <확인한 head SHA>`로 비교 후 삭제할 수 있다. 추적 설정도 해당 브랜치만 정리하고 나머지 상태는 기록한다. 최종 보고에는 PR 머지 상태, worktree·브랜치 상태, 시뮬레이터 삭제·잔여 수, 외부 캐시 삭제·잔여 수를 기록한다. 실패한 조회는 미확인으로 표시하고, 보류된 자원은 식별자나 경로와 이유를 남긴다.

Codex 앱에서 바로 worktree를 삭제하거나 Git 명령만 실행하면 이 절차가 호출되지 않는다. 앱에서 제거할 때도 먼저 위 절차로 정리한다. 이미 경로가 사라진 worktree의 캐시나 기기는 누락된 소유 증거를 이름으로 대신하지 않고 수동 확인 대상으로 보고한다.

#### 머지 관측 후 정리 hook

- 2026-10-31 사용자가 머지 후 hook 정리를 요청했으나, 깨끗하고 프로세스가 없는 worktree도 일시 중단된 Codex 채팅이 소유할 수 있다. 이 채팅의 종료를 신뢰할 수 있게 증명하는 로컬 정보가 없으므로 hook은 **조회·로그만** 수행한다. 소유권 증명 부재를 비활성 상태로 추정하지 않는다. 실제 삭제는 소유자가 채팅 종료를 확인한 명시적 수동 `--apply` 또는 기존 `/ship`·`/cleanup` 절차에서만 한다. `.claude/**`는 변경하지 않는다.
- GitHub 원격 머지 자체는 로컬 Git hook을 호출하지 않는다. `fetch`/`pull` 등으로 `refs/remotes/origin/main` 또는 `refs/heads/main`이 실제 갱신된 committed transaction에서만 후보 감사를 기록한다. 현재 호출 checkout과 primary checkout은 보존한다. 공용 Git hook의 설치 사본은 source 수정만으로 갱신되지 않으므로 새 사본을 별도 검증하기 전 `dune.autoCleanupMerged=false`를 유지한다. 설치 명령은 설정을 true로 바꾸므로 검증 완료 전 실행하지 않는다.
- main 이력에 포함된 로컬 브랜치 tip만 후보로 삼는다. GitHub commit-associated PR에서 merged 상태·동일 저장소의 main base·PR head까지의 조상 관계·main에 포함된 merge commit을 확인한다. 따라서 PR 이름과 다른 alias 브랜치도 실제 PR 커밋 증거가 있으면 후보로 기록한다. PR 없는 커밋, squash/rebase로 조상 증거가 없는 변경은 후보에서 제외한다.
- 미커밋/신규 파일, 검증할 simulator registry/lock 외 ignored 파일, worktree/Git 잠금, active process·열린 파일, 빌드·테스트 잠금, 소유권 조회 실패가 있으면 보존한다. 프로세스 조회 실패도 삭제 허가로 처리하지 않는다. 삭제 직전 상태를 다시 검사하고 force 없이 `git worktree remove`한다. ref 삭제에는 검사한 expected OID를 전달해 그 사이 진행된 브랜치를 보존하고 남은 tracking config도 정리한다.
- worktree 삭제 전 기존 소유권 검증기로 simulator·외부 DerivedData를 정리한다. 외부 부모를 따로 지정할 경우 `git config --add dune.cleanupDerivedDataRoot /absolute/cache-parent`를 사용하며 이 설정은 기본 부모를 대체한다. main·공용·불명확한 소유 캐시는 보존한다. 어느 정리 단계든 실패하면 worktree를 보존한다.
- 기본 조회는 `python3 scripts/cleanup-merged-worktrees.py`, 소유 확인 뒤 명시적 실행은 `--apply`다. 비활성화는 `git config dune.autoCleanupMerged false`다. 보호된 항목은 상태를 해소하고 소유권을 확인한 뒤 직접 `--apply`한다. 후속 main 갱신은 삭제가 아닌 감사만 반복한다. hook은 원격 브랜치를 삭제하지 않는다.
- 설치기는 기존 사용자 hook/custom hooksPath를 덮어쓰지 않는다. 공용 Git 디렉터리에 실행 도구와 소유권 helper를 복사해 원래 구현 worktree가 제거돼도 작동한다. 재귀와 동시 hook 실행을 차단하고 hook 오류가 Git ref 갱신 실패로 전파되지 않게 한다. 실행 결과는 공용 Git 디렉터리의 `dune-merge-cleanup.log`에 기록한다.

### /copy-voice

- 원본: `.claude/skills/copy-voice/SKILL.md`. 사용자 대면 문구 작성·수정·검토 시 [UX Writing 보완 규칙](ux-writing.md)을 함께 읽는다.
- `.codex/ux-writing.md`는 제목·본문의 의미 중복 방지, 명확한 행동명, 사실과 추정의 구분, Watch 문구 길이와 원본 제한의 명시적 대체 기준을 관리한다. 본문 규칙을 이 문서에 복제하지 않는다.
- 공식 근거 확인일은 2026-10-28이며 출처의 발행·개정일과 구분한다. 원본 `.claude/**`, 기존 localization·실제 화면 검증 범위는 변경하지 않는다.

### /ui-testing

- **입력 UI의 키보드 사전 조건**: 폼·텍스트 입력·키보드가 포함된 Simulator 검사는 현재 worktree 전용 기기에서 하드웨어 키보드 연결을 해제하고 소프트웨어 키보드 표시 상태를 확인한다. 메뉴 탭 뒤 폼이 열리지 않거나 입력 필드·키보드 조회가 실패하면 앱/테스트 코드를 수정하기 전에 이 설정을 먼저 확인한다. 확인 절차와 사용자 확인 근거는 [소프트웨어 키보드 확인](ui-execution.md#소프트웨어-키보드-확인)을 따른다. 키보드 활성화 확인과 해당 UI 검사 통과는 별도로 기록한다.
- 환경 실패·화면 잠금·실행권 대기가 발생하면 `.codex/ui-execution.md`를 읽고 단계를 분류한다. **Mac 화면 잠금만으로 불가 판정·사용자 잠금 해제 요청·대기 전환하지 않는다.** 기존 잠금 상태 성공 근거를 읽고 같은 예산 안에서 표준 XCTest·guest 캡처·필요한 CLI/readback 경로를 확인한다. 저장소 simulator 실행 잠금과 Mac 화면 잠금은 다르다. 실행기 `<log>.host.json`은 진단 자료이며 UI 통과 증거가 아니다.
- `agent: ui-test-expert`는 agent-map의 실제 모델 배정을 사용한다. 테스트 실행 자체에는 agent가 필요 없으며, 여러 화면 조작·증거 수집은 위 **실행 검증 수집 위임**의 조건과 역할 제한을 따른다. 테스트 설계·구현과 시각적 품질 판단은 실행 수집 모드로 내리지 않는다.
- Unit/UI/watch 테스트는 기존 `scripts/test-unit.sh`, `scripts/test-ui.sh`, `scripts/test-watch-ui.sh`를 표준 경로로 사용한다. 기본 파일 로그/요약을 유지하고 필요한 때만 streaming한다.
- **UI 실행 점유 제한**: Codex 로컬 UI 테스트는 raw `xcodebuild test` 대신 표준 UI 실행기를 사용한다. 실행기에는 시뮬레이터 잠금 대기 60초, 로그 무갱신 15분, 전체 실행 deadline이 있다. 실행기 자체의 fallback은 focused/smoke 30분·full 3시간이지만 Codex는 위 점유 예산에 따라 targeted 실행에 `DUNE_UI_TEST_WALL_TIMEOUT=1200`을 전달한다. 더 긴 검증은 범위와 이유를 정한 뒤 `DUNE_UI_TEST_WALL_TIMEOUT`과 필요한 `DUNE_UI_TEST_IDLE_TIMEOUT`을 실행 전에 명시한다. deadline 124, 잠금 대기 실패, 테스트 결과 정체는 실패 증거다. 별도 PID를 임의 종료하거나 같은 명령을 이름만 바꿔 재시도하지 않는다.
- UI 명령 시작 전 변경 범위와 정확한 selector/기기/plan을 정한다. 일반 기능 수정은 영향받는 단일 기기와 테스트부터 실행하고, 추가 기기·full·전체 디자인맵은 실제 영향 또는 명시적 사용자 요청이 있을 때만 연다. 한 저장소에서 한 번에 한 UI runner만 진행하고 테스트 완료 전에 새 runner를 만들지 않는다.
- **사용자가 별도 기기로 병행 검증을 요청한 경우**: 연결된 worktree의 전용 기기·DerivedData·로그 격리와 현재 worktree의 실행 부재를 확인하고 `DUNE_SIM_TEST_LOCK_SCOPE=worktree`를 해당 명령에 지정한다. 같은 저장소에서 최대 4개, 각 worktree에서 1개가 실행된다. 기본 `repository` 모드와 저장소 전체를 잠그는 정리 작업은 다른 실행이 모두 끝난 뒤 시작할 수 있다. 슬롯 도입 전 병행 runner는 종료한 뒤 전환하고, 프로세스의 작업 경로와 대상 UDID도 대조한다. 공용 기기나 공유 경로, 전역 Simulator/GUI 조작에는 기본 저장소 잠금을 사용한다.
- iPhone 검증 후 watchOS 검증으로 넘어갈 때 iPhone runner 종료와 결과 receipt를 먼저 확인한다. watch runner는 잠금을 얻은 뒤 이 worktree가 소유한 동일 이름의 Watch clone을 삭제 확인하고 새로 생성한다. 삭제·소유권 확인에 실패하면 Watch 검증을 시작하지 않는다. 공용 원본·다른 worktree 기기는 삭제하지 않는다.
- 실행기 계약 테스트도 같은 호스트에서는 순차 실행한다. 동시 fixture·시뮬레이터 조회가 대기 시간을 늘린 경우 실행을 중지하고 소유 자식이 정리됐는지 확인한 뒤 해당 실패만 다시 진단한다. 프로세스 수를 줄이기 위한 진단 중에 새 백그라운드 runner를 시작하지 않는다.

#### 전용 시뮬레이터 사용

- 모든 Codex 스킬·agent·수동 검증에서 적용한다. iPhone·iPad·Duo·Watch·Vision의 unit/UI/AI 평가, 앱 설치·초기화·실행, 캡처·자세·회전, 디자인맵 수집은 현재 linked worktree 소유로 등록된 전용 UDID를 사용한다. primary에서 작업 중이면 검증에 사용할 linked worktree를 준비한다. 빌드만 필요하면 기기를 조작하지 않는 generic destination을 사용한다.
- 표준 실행기(`scripts/test-unit.sh`, `scripts/test-ui.sh`, `scripts/test-watch-ui.sh`, `scripts/evaluate-ai-features.sh`, `scripts/vision-window-placement-smoke.sh`)에는 `DUNE_REQUIRE_OWNED_SIMULATOR=1`을 전달한다. 현재 worktree 내부 DerivedData·로그·결과 경로와 기존 실행권·deadline을 사용한다. 이름/OS는 전용 기기 준비를 위한 템플릿 선택에만 사용한다. 명시적 UDID도 실제 기기와 `.codex-checks/worktree-simulators.json`의 경로·UDID·이름을 대조한다.
- 수동 실행에서도 `DUNE_REQUIRE_OWNED_SIMULATOR=1`을 export한다. 저장소 실행 잠금 안에서 `scripts/lib/simulator-worktree.sh`의 `ensure_worktree_simulator`로 전용 기기를 준비하고 `require_owned_simulator <UDID>`로 등록과 현재 기기를 확인한 뒤 해당 UDID로만 조작한다. 템플릿이나 다른 worktree 기기를 부팅·종료·설치·초기화하지 않는다. `booted`, 이름만으로 실행, 등록 없는 동명 기기 및 공유 기기로의 fallback을 금지한다. 전용 기기 확보/소유권 확인 오류는 해당 실행의 미검증 상태로 기록한다.
- `xcodebuild`의 개별 testcase allowance는 빌드, CoreSimulator 부팅, 테스트 발견, `.xcresult` 정리 시간을 제한하지 않는다. 실행기가 timeout이면 마지막 testcase·로그 상태를 분류하고, 앱 실패와 SDK/host 정체를 구분한다. 정상 종료와 정확한 selector 결과 receipt가 확인되기 전에는 통과로 보고하지 않는다.
- 개발 중과 최종 검증 모두 위 변경 범위 기반 UI 게이트를 적용한다. `/run` 밖에서도 동일하다. 동일 검증의 재사용 조건은 `.codex/token-efficiency.md`를 따른다.
- UI 변경에서는 `swift-ui-expert`, `apple-ux-expert`, `ui-test-expert` 3개 관점을 분리해 판단한다.
- UI 테스트 작성 요청이 아닌 단순 UI 리뷰에서는 `ui-test-expert`를 findings-only로 사용할 수 있다.
