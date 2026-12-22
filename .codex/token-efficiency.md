# 테스트 실행과 검증 재사용

모델 배정은 `agent-map.md`, 공통 위임은 `skill-compat.md`를 따른다. 이 문서는 테스트/검증 또는 사용자가 요청한 비용 감사에서만 읽는다.

## 실제 세션 사용량 감사

사용자가 비용·중단 분석을 요청했을 때 또는 등록한 주간 평가에서 실행한다. 일상 작업마다 전체 로그를 스캔하지 않는다.

```sh
python3 scripts/audit-agent-sessions.py --start 2026-10-04T08:55:00+00:00 --end 2026-10-25T08:55:00+00:00 --output .codex-checks/session-audit/usage.json
```

- 범위는 로컬 Codex 활성/보관/압축 rollout과 Claude projects다. 이벤트 시각으로 필터링하고 파일 읽기 실패·usage 누락을 보고한다. 원격 미동기화 세션이나 계정 전체 과금 기록까지 포함했다고 주장하지 않는다.
- Codex는 response별 usage를 우선하고 해당 turn의 누적 `token_count`를 다시 더하지 않는다. Claude는 message ID별 반복 block usage를 한 번만 반영한다. 입력 안의 cached read/cache write, 출력 안의 reasoning을 중복 합산하지 않는다.
- 이 우선순위는 집계 기간 경계에도 적용한다. 같은 turn의 response가 기간 밖에 있으면 기간 안의 누적 카운터로 대체하지 않는다. response 기록이 일부만 남은 turn의 누락분은 누적 카운터로 신뢰성 있게 복원할 수 없으므로 보충하지 않는다.
- `total`은 반복 입력을 포함한 관측 토큰이며 비용·유효 작업량·계정 한도가 아니다. `uncached`는 cache read/write를 모두 제외한 입력이다. 캐시 쓰기를 포함한 새 입력은 `input - cached`로 따로 확인한다.
- tool output bytes는 이미지 등 직렬화된 기록을 포함하는 proxy다. 토큰으로 환산하지 않는다. 키워드 출현과 compaction도 실패 횟수가 아니다. 명시적 interruption과 assistant의 환경 미완료 보고를 별도 검토한다.
- 요청/도구 본문·인증 정보는 보고서에 복사하지 않는다. 상세 세션 ID/로컬 경로는 ignored JSON에 보존하고, 공유 문서는 필요한 집계와 최소 근거만 남긴다. 감사 자체의 실행 구간은 비교 기간에서 제외한다.
- 개선 전후는 유사한 작업 범위·모델·검증 품질에서 새 입력/출력, 모델 호출 수, 중복 상태 조회, 실패 후 재시도와 미검증 잔여 항목을 비교한다. 캐시율만으로 절감률을 주장하지 않는다.
- 매주 월요일 09:00(Asia/Seoul)에 직전 월요일 00:00부터 이번 월요일 00:00까지와 그 직전 동일 기간을 비교한다. 같은 감사 버전과 이벤트 경계를 사용하며 감사 실행 자체는 제외한다. 상세 JSON은 primary checkout의 ignored `.codex-checks/session-audit/`에 보존한다. 이미 완결된 같은 기간의 유효한 파일은 재사용하고 새로운 기록이 동기화됐거나 감사 버전이 달라지면 다시 계측한다.
- 자동 검토는 부모 턴과 실제 승인 요청 근거를 사용한다. 같은 부모 턴의 동일 요청은 재사용 가능성을 조사할 후보이며 권한 생략이나 중복 비용으로 단정하지 않는다. 사용자 요청, 실제 승인 범위, 최신 원격 상태와 실행 결과가 확인된 읽기·일괄 실행만 최적화한다. 승인 요청 본문·명령·인증 정보는 집계 결과에 보존하지 않는다.
- 모델 비교 전 일반 Sol High/Medium 작업과 품질·필수 검증 기준을 사전 기록한다. 상향 및 재작업을 최초 배정군에 포함하고, 20쌍·중앙 절감률 15%·95% 구간 하한 양수·품질 악화 없음 기준은 기존 [실험 계획](../docs/plans/2026-12-12-session-efficiency-pilot.md)을 적용한다.

### 주간 비교와 자동 검토

```sh
python3 scripts/compare-session-windows.py --before .codex-checks/session-audit/prior.json \
  --after .codex-checks/session-audit/current.json --project DUNE --provider codex
```

매주 실행한 감사의 활성 턴 ID를 현재 채팅의 실제 task_started와 예약 요청으로 확인하고 primary의 ignored `.codex-checks/session-audit/excluded-audit-turns.json`에 기록한다. 이전 감사 턴과 현재 감사 턴을 포함하는 동일한 ID 목록을 감사 CLI에 `--exclude-codex-turn <ID>`로 각각 반복 전달한다. 같은 턴에 업무가 섞여 있거나 정확한 ID를 확인할 수 없으면 임의로 제외하지 않고 미확인으로 보고한다. 감사는 전용 턴에서 셸로 처리하고 하위 작업을 만들지 않는다. 비교 결과의 `audit_version_status`, `exclusion_mode_status`, `exclusion_selection_status`와 각 창의 `exclusion_coverage`를 확인한다. 감사 구현 SHA, 정확한 제외 선택 및 기록 범위가 맞지 않으면 집계 차이를 절감 효과로 확정하지 않는다.

기간은 동일한 길이로 겹치지 않게 설정한다. 결과에는 완료 턴당 사용량, 역할·실제 모델, 검토 요청과 대기, 집계 누락을 함께 기록한다. 완료 턴·머지 PR은 작업량의 관측 지표이며 동일 기능·품질의 작업량을 보장하지 않는다. 실제 승인 요청 근거가 없는 경우 요청 유형이나 반복 후보는 미확인으로 남긴다.

## 실행과 출력

- 지침 크기 진단: `python3 scripts/codex-context.py inventory`. 본문 없이 파일 수·총 bytes·상위 10개만 출력한다. 필수 문서를 생략하는 도구가 아니며, bytes를 토큰 절감률로 환산하지 않는다.
- 지침 원문 조회: `python3 scripts/codex-context.py instructions --index .codex/skill-compat.md`로 heading별 범위·크기를 확인한다. `python3 scripts/codex-context.py instructions '.codex/skill-compat.md::Core Rules' '.codex/skill-compat.md::/ship'`처럼 필요한 직속 heading 본문을 함께 읽는다. 하위 heading은 별도 선택하고 필수 skill 전체는 경로만 지정한다. 기본 출력은 16 KiB로 제한하며 필요하면 `--max-bytes`를 명시한다. 초과하면 원문을 부분 출력하지 않는다. 동일한 selector는 한 호출에서 병합한다.
- 리뷰 입력 수집: `python3 scripts/codex-context.py snapshot --base main`. 실제 PR base를 사용한다. 시스템 임시 디렉터리의 manifest와 branch/staged/unstaged patch를 공유하고 본문 전체를 채팅에 재출력하지 않는다. `check <디렉터리>`가 실패하면 기존 snapshot으로 리뷰 완료를 선언하지 않는다. untracked 내용은 manifest의 경로에서 별도로 읽는다. 더 이상 사용하지 않는 snapshot 디렉터리는 작업 종료 시 정리할 수 있다.

- 단계 인계: `python3 scripts/codex-context.py handoff <snapshot-directory> --phase <phase> --next-task <task> --evidence <검증 ID>`. 저장된 snapshot의 현재 상태를 다시 확인해 경로·fingerprint·증거 참조만 전달한다. 참조한 검증 ID의 성공과 범위는 기존 `codex-pipeline.py check`/phase 검증에서 별도로 확인한다.
- 오류 조사: 표준 실행기의 오류 요약을 먼저 읽고 필요하면 `python3 scripts/codex-context.py log-excerpt <log> --start-line <first> --end-line <last> --max-bytes 8192`로 실제 주요 구간만 조회한다. 결과의 잘린 범위와 원본 경로는 보존하며 추가 근거가 필요한 부분을 선택한다. 서로 독립적인 오류 위치·최종 요약·관련 줄 구간은 한 tool call로 묶고 모델 호출 수를 줄인다. 짧은 로그의 모든 관련 내용이 정해진 출력 한도 내에 있으면 한 번에 확인한다. 출력 bytes 감소만으로 효과를 판단하지 않는다.

- 명령 실행/대기는 셸 도구에 맡긴다. 실행만을 위한 모델이나 별도 agent를 생성하지 않는다. 언어 판단이 필요한 여러 화면 조작·캡처 수집은 `skill-compat.md`의 실행 검증 수집 위임 조건을 따른다.
- 표준 실행기: `scripts/test-unit.sh`, `scripts/test-ui.sh`, `scripts/test-watch-ui.sh`. 모든 Codex 로컬 실행 명령 앞에 `DUNE_REQUIRE_OWNED_SIMULATOR=1`을 지정한다. 기본 파일 로그와 요약을 사용하고, 로그 전체를 `cat`하지 않는다. CI streaming 기본 동작은 유지한다.
- UI runner의 전체 deadline에는 잠금·부팅·빌드·테스트·결과 정리가 포함되고 로그 무갱신 15분에도 종료된다. 같은 테스트를 raw `xcodebuild`, wrapper, 다른 로그 이름으로 중복 실행하지 않는다. `DUNE_UI_TEST_WALL_TIMEOUT`/`DUNE_UI_TEST_IDLE_TIMEOUT` 조정은 실행 전 예상 검증 범위와 근거가 있을 때만 한다.
- 정상 결과는 종료 상태·로그 경로·보고된 테스트 수만 확인한다. 실패 시 제한된 오류 요약 → 해당 로그 구간 → 관련 소스 순서로 읽는다. 요약에서 수를 알 수 없으면 unknown이며 0건 성공으로 간주하지 않는다.
- iOS/watch UI 실행은 `<log>.result.json`에 target, 실제 종료 코드, executed/passed/skipped/failed 수, 누락 selector, 실패 요약을 기록한다. 최초 오류와 최근의 서로 다른 오류를 제한된 길이로 보존한다. JSON의 `status`와 실행기 종료 상태를 함께 확인한다. unknown/0건/식별 가능한 passed case 없음/필수 selector 누락은 실패다. 이 결과는 명시한 선택 범위의 실행 증거이며 full 커버리지·시각적 레이아웃 인증은 아니다.
- 개발 중과 최종 검증 모두 `skill-compat.md`의 **모든 스킬의 핵심 검증과 점유 예산** 및 변경 범위 기반 UI 게이트를 적용한다. `test-ui.sh --only-testing <target/class/method>`로 변경 동작을 확인하고, 공통 흐름에도 영향이 있을 때만 `--smoke`를 합친다. 사용자 요청 full을 targeted로 대체하지 않으며, 요청하지 않은 full을 실패 게이트로 만들지 않는다. unit은 `test-unit.sh --ios-only --only-testing DUNETests/<실제Suite>`처럼 target과 selector를 명시한다. Watch 영향이 있으면 필요한 Watch selector만 추가한다.
- 표준 실행기의 로컬 기본값은 `-jobs 2`·index store `NO`·병렬 테스트 `NO`다. build/unit/UI/capture는 한 worktree에 하나만 실행한다. build/unit도 canonical 예산에 맞는 command-deadline 또는 pipeline timeout으로 감싸고, UI는 해당 명령에 `DUNE_UI_TEST_WALL_TIMEOUT=1200`을 전달한다. 동일 앱 target의 컴파일을 포함한 테스트 성공 뒤 별도 build-only를 반복하지 않는다. CI 기본값·기존 test 선택 동작은 유지한다.
- 화면 잠금/환경 오류가 의심되면 [UI 실행 환경 진단](ui-execution.md)을 읽는다. `host_locked=yes`는 실행 차단 조건이 아니며 Mac GUI 실패를 guest XCTest·캡처 실패로 일반화하지 않는다. 진단용 전체 테스트·별도 기기 실행을 추가하지 않고 필요한 selector에서 확인한다.
- 실패 분류, 최대 1회 조건부 재시도, polling/범위 확장 제한은 `skill-compat.md`의 **재시도와 범위 확장 제한**을 따른다. 실패 로그는 최초 원인과 변경된 부분만 읽고 같은 전체 로그를 다시 로드하지 않는다.
- 제스처/차트/레이아웃 관련 source 규칙의 seeded/mock 재현 의무는 유지한다. 요소 존재만으로 시각적 레이아웃 전체를 검증했다고 보고하지 않는다.

### 수집 결과 계약

- 수집 담당은 실제 사용 모델/추론과 모드, 수행 명령, 기기 UDID/runtime, locale/seed, 종료 상태와 로그 경로를 짧게 반환한다. 테스트 실행을 맡긴 경우 plan·selector, 수행/통과/실패/skip 수와 receipt 경로도 필수다. 이 경우 확인하지 못한 값은 `unknown`으로 두고 실패·미실행·0건·누락 selector를 테스트 성공으로 처리하지 않는다.
- 테스트 실행을 맡기지 않은 캡처 전용 작업은 테스트 plan·selector·건수·receipt를 `n/a`로 표시한다. 화면 상태 readback과 새 PNG 출처 및 요청한 캡처의 누락 여부로 수집 완료를 판단하며, 이 완료를 UI 테스트 게이트 통과로 바꾸지 않는다. 필수 테스트 실행이 누락된 작업에 `n/a`를 적용하지 않는다.
- 캡처마다 화면 ID·예상 상태와 실제 readback, 기기·viewport·방향/Duo 자세, 캡처 시각, 새 PNG 절대 경로와 출처를 남긴다. 캡처하지 못한 상태는 이유와 재개 조건을 기록한다. 기존 PNG를 새 실행의 증거로 사용하지 않는다.
- 정상 로그 전체·대화·이미지 전체를 parent 문맥에 반복 복사하지 않는다. 실패는 제한된 오류 요약과 해당 로그 구간을 전달하고, parent는 영향받는 상태의 실제 PNG를 열어 검토한다. 캡처 수집 완료와 시각적 품질 승인은 구분한다.
- parent는 증거와 현재 소스·환경·요구 범위를 확인한다. 유효한 동일 실행을 확인용으로 다시 돌리지 않으며, 결과 재사용은 아래 동일 검증 증거 조건을 따른다. 실제 화면 디자인맵 편집·갱신은 별도 담당이 수집 증거로 수행한다.

## 동일 검증 증거

새 `/run` 작업의 검증 진입점은 아래 `scripts/codex-pipeline.py`로 통일한다. `scripts/codex-check.py`는 기존 작업의 receipt 호환성과 공통 fingerprint 구현을 위해 유지한다. 두 CLI는 저장소가 다르므로 동일 검증을 양쪽에서 실행하지 않는다. 기존 receipt로 시작한 작업은 그 작업 동안 기존 도구로 마무리한다.

```sh
python3 scripts/codex-pipeline.py run parity --context 'adapter-check-v1' --scope adapter -- python3 scripts/check-codex-claude-parity.py
python3 scripts/codex-pipeline.py check parity --context 'adapter-check-v1' --scope adapter -- python3 scripts/check-codex-claude-parity.py
```

- 이름, 명령 argv, context, worktree/HEAD, tracked 및 nonignored untracked 파일 내용이 일치하고 성공 로그가 남아 있어야 한다. 실패/중단/실행 중 변경/증거 누락이면 재사용하지 않는다.
- 기본 모드는 HEAD/index도 비교한다. Git revision/index에 의존하지 않는 순수 빌드/테스트임을 확인한 경우에만 run/check 모두 `--content-only`를 명시해 내용이 동일한 commit 후에도 재사용한다. Git 기반 버전 생성, 변경분 검사 등은 기본 모드를 유지한다. 모드가 다르면 재사용하지 않는다.
- context는 같은 phase 이름이 아니라 **실행 환경 식별자**다. Xcode 검증은 Xcode/SDK 버전, simulator UDID/runtime, scheme/test plan, locale, launch/seed 조건, 관련 환경 변수의 안전한 식별자를 포함한다. 비밀 값은 기록하지 않는다.
- ignored 파일, 외부 의존성, simulator/app 데이터, 환경 변수는 worktree fingerprint만으로 보장되지 않는다. 재사용 직전에 그대로인지 확인하고 context를 갱신한다. 확인 불가, flaky 테스트, 권한/상태 변경이면 `run`으로 다시 실행한다.
- helper는 gate 범위를 판단하지 않는다. smoke/관련 테스트 증거를 full suite로, iPhone 증거를 iPad/watch 증거로 사용하지 않는다. 실행 전후 파일 변경이 있으면 명령 자체가 성공해도 재사용 증거로 인정하지 않는다.
- `check` 실패는 테스트 실패와 구분한다. 현재 요구 범위로 `run`을 수행하고 새 결과로 판단한다. 로그 저장소 `.codex-checks/`는 로컬 전용이며 수동 삭제하면 증거가 무효화된다.
- compiler/test runner가 일부 테스트만 수행했는지, skip/0 tests/예상 suite 누락이 없는지도 확인한다. 종료 코드 0만으로 요구 커버리지 충족을 선언하지 않는다.

## Review / Quality 재사용

- 이전 리뷰의 base/대상 diff, 관점, 결과/미해결 findings를 기록한다. 수정 후에는 delta와 영향을 받는 관점만 재검토하고 나머지 완료 결과의 유효성을 확인한다. 검증 범위가 변하거나 공유 영향이 생긴 경우에만 필요한 관점을 확대한다. `/run`에도 동일하게 적용하며, source의 기계적인 전체 재리뷰 대신 `skill-compat.md`의 재시도 제한을 따른다.
- 자동 테스트 receipt는 사람/agent의 리뷰를 증명하지 않는다. 리뷰 결과가 없으면 각 필수 관점을 수행한다. PR의 통합/크래시 검증은 이전 findings와 이후 diff를 함께 확인한다.
- 단계별 출력에는 수행 또는 재사용 여부와 실제 증거 경로를 한 줄로 남긴다. parent와 child가 같은 검증을 중복 수행하지 않게 소유자를 지정한다.

## Pipeline 상태와 중복 실행 방지

여러 phase에서 같은 검증을 사용하는 작업은 `scripts/codex-pipeline.py`를 사용한다. 위 `codex-check.py`의 fingerprint/원자적 저장/hash 구현을 공유하며, 상태는 ignored `.codex-checks/pipeline/`에 저장한다. 검증 ID는 작업과 검증을 식별하는 고정 이름으로 정하고 phase 이름 변경으로 새 ID를 만들지 않는다.

```sh
python3 scripts/codex-pipeline.py run tooling-contracts --context python-local --scope tooling --content-only --timeout 120 -- python3 -B -m unittest scripts.tests.test_unit_test_runner
python3 scripts/codex-pipeline.py check tooling-contracts --context python-local --scope tooling --content-only -- python3 -B -m unittest scripts.tests.test_unit_test_runner
python3 scripts/codex-pipeline.py phase Work/tooling-contracts passed --evidence tooling-contracts
python3 scripts/codex-pipeline.py doc remember .codex/skill-compat.md
python3 scripts/codex-pipeline.py doc check .codex/skill-compat.md
python3 scripts/codex-pipeline.py report
```

- `run`은 명령을 한 번 실행하고 파일 로그·짧은 결과를 반환한다. 기다리는 동안 원래 도구 session을 사용하며 별도 로그 polling을 하지 않는다. worktree lock으로 동시 실행을 거부한다. 이미 유효한 성공이 있으면 재실행도 거부하므로 `check`를 사용한다.
- 원래 도구 핸들을 이어받을 수 없으면 `run` 시작 출력의 검증 ID와 로그 파일명을 인계한다. `python3 scripts/codex-pipeline.py follow <검증 ID> --attempt <로그 파일명> --timeout <초>`를 한 번 실행한다. 같은 시도에서 상태가 바뀔 때만 JSON을 출력한다. `simulator_lock`은 대기 위치, runner 진입, 단계 진입까지의 경과 초, 병행 슬롯을 표시한다. `runner-starting` 이후 빌드와 XCTest 상태는 기존 runner 로그로 확인한다. `follow`의 timeout은 조회만 종료한다. 최종 증거 재사용 여부는 `check`로 확인한다.
- 병행 대기 예산이 60초를 넘어야 하면 시작 전에 `DUNE_SIM_TEST_LOCK_WAIT_SECONDS`를 정한다. 표준 watchdog의 전체 한도에는 대기가 포함되므로 두 값을 함께 산정한다. 슬롯 대기는 같은 명령에서 이어지며, 막힌 상태를 확인하려고 새 runner를 띄우지 않는다.
- `--timeout <초>`로 제한하고 timeout/interrupt를 성공과 구분한다. 자동 재시도는 하지 않는다. 실패 후 재실행에는 `--retry-cause`, `--remediation`, `--retry-evidence <worktree 내 파일>`과 내용 또는 context 변화가 필요하다. 스크립트가 원인 해소를 의미적으로 판단하지 않으므로 실행자가 근거를 확인한다. 같은 ID의 실패 이력을 phase/turn 전환으로 지우지 않는다.
- wrapper가 강제 종료되어 running이 남으면 실제 남은 프로세스를 확인한 뒤 `recover <ID> --reason <확인 근거>`로 interrupted 상태를 기록한다. 활성 lock 또는 기록된 process group이 살아 있거나 liveness를 확인할 수 없으면 복구를 거부한다. 이 명령은 알 수 없는 PID를 종료하지 않으며 성공 증거를 만들지 않는다.
- 해결되지 않은 실패는 최대 1회만 재시도한다. 성공으로 원인 해소가 확인된 뒤의 새 실패는 새 한도를 적용한다. HEAD/index/receipt 모드만 바뀐 것은 내용 변경 근거로 인정하지 않는다. 성공을 대체하는 새 성공이 저장되면 이전 성공 로그는 정리하되 실패 로그와 시도 메타데이터는 보존한다.
- `phase <이름> passed --evidence <ID>`는 현재 유효한 성공 증거를 참조한다. scope와 환경이 해당 phase의 필수 범위를 충족하는지는 실행자가 확인한다. 여러 의무가 있으면 검증 항목별 phase 이름으로 기록하고 일부 성공을 전체 완료로 보고하지 않는다.
- 전문가 결과는 `phase <관점> passed --review-file <파일> --source agent --context <기준-diff> --scope <관점> --content-only`로 보존한다. 실제 검토 후 findings/미해결 항목이 있는 파일만 등록한다. 도구는 파일 무결성과 소스 최신성을 검사하며 내용의 승인 여부를 판단하지 않는다. open P1/P2가 있으면 passed로 등록하지 않는다.
- `phase <이름> skipped --reason <근거>`는 정당한 면제 기록에만 사용한다. `report`/`status`에서 stale 증거는 재사용 불가다. 외부 상태·ignored 파일은 context와 별도 확인이 필요하다.
- fingerprint는 안전을 위해 worktree 전체를 포함한다. `--scope`는 설명/일치 조건이며 의존성 추론이나 부분 hash 옵션이 아니다. 문서만 추가해도 기존 증거는 stale이 된다. 리뷰의 영향 밖 변경이라면 기존 findings와 이후 diff를 사람이/agent가 재확인한 근거 파일을 작성하고 해당 관점의 review 기록을 새로 등록한다. 이 절차는 기존 검토를 다시 전부 수행하라는 뜻이 아니며, 오래된 자동 테스트 receipt를 임의로 갱신하는 데 사용하지 않는다.
- 문서 전체를 실제 읽은 뒤 `doc remember <경로>...`로 hash를 한 번에 기록한다. 같은 담당자의 컨텍스트에 내용이 남아 있을 때 `doc check <경로>...`로 재사용하며 변경·미등록 경로만 다시 읽는다. hash는 원문 이해를 증명하지 않는다. 다른 담당자나 compaction으로 내용이 사라졌다면 다시 읽는다. 별도의 원문 복제본이나 자동 축약본을 source of truth로 만들지 않는다.

## 병행 PR의 통합과 원격 조회

- 동시에 통합할 PR은 동일한 실제 원격 base와 각 PR의 head SHA를 고정한다. 담당자가 변경 파일을 조회하고 실제 로컬 커밋임을 확인한 뒤 각 PR 쌍에 `git merge-tree --write-tree --name-only --no-messages <head-a> <head-b>`를 실행한다. 경로 목록이 달라도 파일·디렉터리와 이름 변경이 충돌할 수 있다. 출력 첫 줄에 트리 OID가 있고 종료 0이면 충돌 없음, 종료 1이며 충돌 경로가 있으면 실제 충돌이다. 진단 오류나 트리 OID가 없는 결과는 판정 불가다. Git은 계산한 객체를 저장할 수 있으며, 가상 병합은 브랜치와 작업 트리를 갱신하지 않는다.
- 충돌이 재현된 PR은 먼저 들어갈 PR이 머지된 뒤 최신 base와 다음 PR head를 다시 대조한다. 최종 커밋에 필요한 검사만 실행하고, 이전 증거는 현재 소스와 환경에서 유효한 경우 재사용한다. 로컬 가상 병합 결과는 원격 머지 가능 상태나 CI 통과를 증명하지 않는다.
- 같은 단계의 원격 ref·PR 상태·검사 조회는 도구 권한 범위가 같은 경우에 묶는다. 기본 Ship에서는 선택 CI 완료를 기다리지 않으며 [CI 대기 없는 Ship](skill-compat.md#ci-대기-없는-ship)을 적용한다. 사용자 지정 원격 검사 대기 중에는 최종 head의 CI를 한 담당자가 이어서 관찰한다. 원격 base/head의 변경, 실제 쓰기 직전 검증, 권한 범위 차이는 새 조회의 근거다. 쓰기 승인과 거절 사유를 그대로 보존한다.

## 실행 전 lock 대기의 명시적 감사

`defer-lock`은 자동 로그 분류기가 아니다. legacy receipt는 당시 실행 소스·PATH·shell startup hook·Python import 환경을 보존하지 않았다. 실행 기록과 당시 clean source 확인을 검토한 담당자가 다음 JSON을 ignored 경로에 작성한다. 소스와 환경의 연결은 **operator attestation**이며 암호학적 런타임 증명이 아니다. 동일 사용자가 store·감사·코드를 함께 위조하는 공격을 막는 인증 시스템도 아니다.

```json
{
  "schema_version": 1,
  "check_id": "existing-ui-check",
  "worktree": "/absolute/current/worktree",
  "attempt_log": "check-<id hash>-<attempt uuid>.log",
  "attempt_hash": "<SHA256 of json.dumps(attempt, sort_keys=True, separators=(comma, colon))>",
  "source_revision": "<full 40-character executed source commit>",
  "provenance": {
    "kind": "operator-attested",
    "reviewer": "<reviewing operator/agent>",
    "source": "<how the executed clean runner and all sourced pre-lock helpers were established>",
    "environment": "<how direct invocation, trusted PATH/Python/shell, absent injected startup hooks and pre-start lock failure were established>"
  },
  "evidence": [
    {"file": ".codex-checks/lock-audit/provenance.md", "hash": "<file SHA256>"}
  ]
}
```

복구 대상 worktree의 루트에서 다음 읽기 전용 예시로 receipt 경로와 **마지막 시도**를 확인한다. `existing-ui-check`는 기존 ID로 바꾸며 새 ID를 만들지 않는다. 다른 시도를 감사하려면 그 시도의 로그를 명시적으로 선택하고 원본을 따로 확인한다.

```bash
python3 -B - <<'AUDIT_FIELDS'
import hashlib, json
from pathlib import Path
check_id = "existing-ui-check"
root = Path.cwd().resolve()
key = hashlib.sha256(check_id.encode()).hexdigest()[:24]
receipt = root / ".codex-checks/pipeline" / f"check-{key}.json"
record = json.loads(receipt.read_text())
assert record["id"] == check_id and record["worktree"] == str(root)
attempt = record["attempts"][-1]
print(json.dumps({
    "receipt": str(receipt), "check_id": check_id, "worktree": str(root),
    "attempt_log": attempt["log"],
    "attempt_hash": hashlib.sha256(json.dumps(
        attempt, sort_keys=True, separators=(",", ":")
    ).encode()).hexdigest(),
    "inspect_before_audit": {name: attempt.get(name) for name in
        ("status", "exit_code", "command", "context", "before", "after")}
}, ensure_ascii=False, indent=2))
AUDIT_FIELDS
shasum -a 256 .codex-checks/lock-audit/provenance.md
```

마지막 `shasum`은 담당자가 먼저 작성한 출처·환경 근거 파일의 hash를 제공한다. 위 출력은 감사 승인이나 실행 시작 증거가 아니다. `source_revision`은 당시 실행한 소스를 보존한 기록에서 확인한다. `git rev-parse HEAD`를 사용할 수 있는 경우는 **현재 HEAD가 검토한 당시 실행 소스와 같은 경우뿐**이며, 도구 적용 후의 새 HEAD를 과거 실행 소스로 대입하지 않는다.

- `attempt_hash`는 Python `hashlib.sha256(json.dumps(attempt, sort_keys=True, separators=(",", ":")).encode()).hexdigest()`다. 원본 record의 해당 attempt 전체를 사용한다. 감사 근거에는 실제 검토한 호출·환경·당시 소스와 exact 로그 판정을 남긴다. 확인하지 않은 항목에 단순히 “verified”를 넣지 않는다. 별도 근거 파일을 최소 한 개 연결한다.
- 허용되는 소스 묶음은 `scripts/codex-pipeline.py`의 `LOCK_SOURCE_PROFILES`에 커밋과 함께 기록한 `scripts/test-ui.sh`, sourced shell helpers, command deadline, simulator lock helper의 내용/mode다. 전체 source closure의 digest를 코드에 고정한다. historical revision과 현재 파일 모두 허용된 closure여야 한다. 새 runner 버전은 별도 검토 전까지 보수적으로 거부한다.
- 직접 `scripts/test-ui.sh` argv만 허용한다. shell/env wrapper, dry-run/cleanup, 다른 runner는 제외한다. exit 2와 동일한 before/after 및 content fingerprint, 정확히 한 줄인 `Simulator test lock: <scope> simulator test lock remained busy for <seconds>s` 출력과 원본 hash를 함께 확인한다. `scope`는 `repository`, `worktree`, 또는 병행 슬롯이 있는 것으로 검토된 소스의 `parallel slot`이다. 추가 출력, timeout/unknown exit, 누락·변조·symlink 로그나 source는 거부한다.

```sh
python3 scripts/codex-pipeline.py defer-lock existing-ui-check --audit-file .codex-checks/lock-audit/audit.json
python3 scripts/codex-pipeline.py status existing-ui-check
```

`defer-lock`의 **exit 1은 의도된 non-success**다. 출력에 `deferred (operator-attested; not test success)`가 있고 status에 `deferred`, `original_status: failed`, `test_success: false`가 있어야 분류가 저장된 것이다. 이 명령 뒤에 테스트를 셸 체인으로 자동 실행하지 않는다. `check`와 `phase passed`는 계속 거부한다.

원본 attempt와 로그는 분류 전후 그대로 유지한다. 부가 감사 파일·근거·attempt·log·source closure를 이후 run/status/check에서 다시 검증하고 변경되면 재사용/실행을 차단한다. 감사 이력이 있는 check는 후속 성공 때도 기존 성공 로그와 메타데이터를 정리하지 않는다. 감사 전 역사 기록을 보존하기 위해서다.

실제 실패가 없는 deferred-only 이력은 입력을 바꾸지 않고 다음 필요한 실행을 할 수 있다. 실제 실패가 남아 있으면 마지막 **실제 실패**를 기준으로 기존 `--retry-cause`, `--remediation`, `--retry-evidence`와 내용/context 변화를 요구한다. deferred 시도보다 이전 실패에 대한 원인 해소가 유효한지 실행자가 다시 확인한다. 실제 실패 두 번이면 중단한다. 분류된 ID의 다음 실행은 같은 표준 runner 직접 호출이며 lock을 정상적으로 다시 획득해야 한다. 잠금 해제 확인 없이 반복 재시도하지 않는다.

## 절감 효과 확인

- 대표 사례는 단순 테스트 추가, UI 테스트 실패 수정, 일반 기능 구현으로 나눈다. 기존 작업의 기록을 baseline으로 사용하며 비용 측정만을 위해 전체 파이프라인을 반복하지 않는다.
- 작업별 모델/추론, 입력·캐시·출력 토큰(도구가 제공할 때), 재시도/상향 횟수, 명령 실행/재사용 횟수, 테스트 결과와 발견된 오류를 기록한다. 제공되지 않는 지표는 unknown으로 남긴다.
- 토큰 수, API 비용, Codex 계정 사용 한도는 별도 지표다. 문자/로그 줄 수 감소를 토큰 또는 계정 사용량 절감률로 환산하지 않는다. 계정 사용량은 다른 작업의 영향을 받는다.
- 같은 범위와 품질의 완료 작업끼리 비교한다. 저비용 모델의 반복 실패나 누락이 늘면 그 작업 종류의 기본 모델을 상향한다. 검증 없이 고정 절감률을 주장하지 않는다.


## Ship 실행 기록과 재개

`codex-ship.py`는 원격 변경을 실행하지 않는다. 검증 계약과 원격 관측·후처리 결과의 최소 JSON을 Git 공용 디렉터리 `dune-ship/<branch hash>/`에 잠금 및 순번별 append 방식으로 남긴다. 작업트리를 제거한 뒤 같은 저장소의 다른 checkout에서도 조회할 수 있다. 원본 API 응답, 자격 증명, 로그 전체는 기록하지 않는다.

계획의 검증 phase 이름과 정책을 지정한다. 필요한 local phase는 기존 `codex-pipeline.py phase ... passed`의 유효한 실제 검증 증빙이어야 한다. head가 바뀌면 새 계약을 기록한다. `--optional-ci local`이 기본값이며 선택 CI 완료를 사용자가 명시적으로 요구할 때 `--optional-ci wait`를 사용한다. GitHub 필수 검사·사용자 지정 검사·관측된 실패 판정은 유지한다.

```bash
python3 -B scripts/codex-ship.py begin --branch codex/example \
  --local-phase Work/tooling-contracts --optional-ci local
python3 -B scripts/codex-ship.py report --branch codex/example
```

`report --history`는 전체 이력이 필요한 경우에만 사용한다. 계약이 변경된 경우 같은 head라도 새 관측이 필요하다. GitHub 조회를 완료한 뒤 아래 구조의 JSON을 ignored `.codex-checks/` 또는 임시 파일에 저장하거나 stdin에 넘긴다. 이 예시의 SHA/PR/검사 값은 placeholder이므로 실제 조회 값으로 교체한다. 원격 ref가 조회 성공 후 없으면 `remote_head`는 `null`, 해당 브랜치의 PR 부재가 확인되면 `pr`은 `null`이다. 조회 실패/불완전한 목록을 부재로 기록하지 않는다. 필수 검사 조회 실패는 `required_checks: null`, 완전한 check 조회가 아니면 `checks_complete: false`로 기록한다. GitHub에서 실제 필수 검사가 없음을 확인한 경우에만 빈 배열을 쓴다.

```json
{
  "repository": "gooson/DUNE",
  "branch": "codex/example",
  "base_head": "<현재 원격 main의 40자리 SHA>",
  "remote_head": "<40자리 head SHA>",
  "pr": {"number": 123, "head_repository": "gooson/DUNE", "base_repository": "gooson/DUNE",
         "head": "codex/example", "head_sha": "<40자리 head SHA>", "base": "main",
         "base_sha": "<40자리 base SHA>", "state": "open", "draft": false,
         "mergeable": true, "merge_sha": null},
  "required_checks": ["required check name"],
  "checks_complete": true,
  "checks": [{"name": "required check name", "sha": "<40자리 head SHA>",
              "result": "pass", "run_id": 12345, "job_id": 12346, "attempt": 1}]
}
```

`result`는 `pass`, `pending`, `infrastructure`, `fail`, `unknown`, `skipped`, `accepted_skip`이다. `infrastructure`는 로그와 실행 상태로 확인된 runner 미배정/환경 종료·시간 제한이고, 실제 테스트 실패는 `fail`, 취소 원인 불명은 `unknown`이다. GitHub가 필수 상태 검사에 대해 명시적으로 허용한 skip/neutral만 `accepted_skip`이며, 사용자 지정 검사 성공에는 사용할 수 없다. 동일 이름의 다중 결과는 해당 SHA에서 확인한 결과를 모두 제공한다. 가능한 CI ID를 기록한다. 사용자 지정 검사명을 일치시킨다. `state: merged`에는 GitHub 실제 merge SHA가 있어야 한다.

```bash
python3 -B scripts/codex-ship.py observe --branch codex/example --input "$snapshot"
python3 -B scripts/codex-ship.py finalize --branch codex/example --pr 123 \
  --head "$head_sha" --step attachment --status done --reason 'PR attachment list confirmed'
```

첨부 완료 영수증은 실제 `CODEX_THREAD_ID`에 귀속된다. 다른 채팅에서 재개할 때는 현재 `list_attachments` 결과로 새 `attachment` 기록을 남긴다. `observe`의 `decision`이 다음 미완 단계다. `merge_candidate`에 도달했어도 현재 PR head/base·GitHub 필수 검사와 보호 규칙·최종 검토·첨부·승인 범위를 실제로 다시 대조한다. 원격 상태 변경 후 새 관측을 기록한다. PR 생성·첨부·머지와 원격 브랜치 삭제는 기존 승인된 도구로 실행한다. 머지 후 `main-sync`, `project-regen`, `owned-resources`, `worktree`, `local-branch`, `remote-branch`는 `finalize --step`에 `done`/`deferred`/해당 없음 `skipped`와 확인 근거를 기록한다. `remote-branch`를 `done`으로 기록할 때는 제거 후 새 원격 ref 확인 결과를 `--input <snapshot>`으로 같은 호출에 전달한다. 주 체크아웃에 이전 변경이 있어 `main` 동기화가 지연되더라도 head/merge/ownership과 최신 origin/main을 확인한 `cleanup-check` 결과를 활용해 검증된 own 작업만 종료할 수 있다. `report` 단독 결과로 remote write나 삭제를 실행하지 않는다. 활성 프로세스/ignored 파일·소유 자원·잠금 점검은 기존 종료 절차를 적용한다.

CI unit workflow는 job 시작 시각부터 setup 경과를 차감하고 진단·artifact 시간을 남긴 deadline으로 표준 실행기를 호출한다. `.xcodebuild/unit-test-progress.json`은 마지막 관측 test, 단계 경과, 종료 이유를 제공한다. 이는 진단 자료이며 전체 유닛 테스트 통과 근거는 기존 실행기의 실제 결과로 판정한다. 동일 head의 완료된 job과 로컬 evidence는 재사용한다. 동작 검증이 모두 완료된 선택 CI의 인프라 취소는 선택 CI 정책에 따라 결정하고, 실패·누락·시간 초과를 성공으로 기록하지 않는다.
