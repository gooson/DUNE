---
topic: exercise-form-coach
date: 2026-12-21
status: approved
confidence: medium
related_solutions:
  - docs/solutions/architecture/2026-03-16-realtime-dual-pipeline-posture.md
  - docs/solutions/architecture/2026-03-16-posture-orientation-coordinate-contract.md
  - docs/solutions/performance/2026-03-16-cvpixelbuffer-pool-starvation-fix.md
  - docs/solutions/performance/2026-03-16-avcapturesession-main-thread-fix.md
  - docs/solutions/general/2026-03-22-posture-realtime-3d-fallback-contract.md
related_brainstorms:
  - docs/brainstorms/2026-03-16-realtime-video-posture-analysis.md
---

# Implementation Plan: 운동 폼 코치

## Context

사용자가 승인한 [Astra 시안](../design/layout-map/exercise-form-coach-proposal.html)을 기반으로 기존 P02/P03 실시간 분석을 운동 세트의 촬영, 분석, 다시 보기 및 운동 기록 연결까지 확장한다. 기존 2D 관절·3D 자세 경로는 유지한다. 4B 계획과 TODO 142(4C)의 미완료 세트 녹화 및 리플레이 요구를 이어받는다.

## Requirements

- 정확한 반복 경계와 시간, 관절 각도·템포·가동 범위, 반복별 점수·누락 상태를 저장한다. 푸시 프레스와 오버헤드 프레스 구별 및 사용자 수정이 포함된다.
- 카메라 녹화와 앨범 비디오 가져오기, 취소·재시도·권한/가림/누락 상태를 제공한다. 실제 영상 분석은 온디바이스 Vision에서 수행하고 영상 재생과 스켈레톤을 시간 기준으로 동기화한다.
- 세트 요약, 선택 반복 재생, 구간 이동/스크럽, 운동별 체크포인트와 이전 세트 비교를 제공한다. 측정 불가 값은 비워 두고 추정값을 분명히 표현한다.
- 바벨 추적은 사용자 지정 바벨 영역과 실물 기준 길이에서 얻은 영상 평면 보정을 사용한다. 추적·보정이 없으면 실제 속도와 거리 단위를 표시하지 않는다. 단일 카메라 추정에 부상 위험/임상 판정을 부여하지 않는다.
- 사용자가 영상 보존 여부와 실제 운동 및 세트 연결을 선택한다. 보고서의 읽기·삭제 및 기존 기록으로부터 다시 열기를 지원한다. Watch 연결·요청 상태는 실제 연결 정보를 사용한다.
- 기존 테마·로컬라이제이션·SwiftUI 레이아웃 규칙, 단말 데이터 보호, 파일 수명 관리 및 이전 앱 데이터 호환성을 지킨다.

## Approach

| Approach | Pros | Cons | Decision |
|---|---|---|---|
| 기존 카메라 + 오프라인 타임스탬프 Vision | 라이브 경험 재사용, 반복 구간 재검토 가능 | 분석 지연과 파일 수명 관리 필요 | 선택 |
| 실시간 상태만 저장 | 구현 단순 | 시간·가림·재생 근거 부족 | 제외 |
| 별도 외부 모델/클라우드 영상 전송 | 추가 모델의 가능성 | 개인정보, 네트워크, 검증 부담 | 제외 |
| 로컬 보고서 패키지(JSON + 선택 영상) | 기존 SwiftData 마이그레이션 영향 제한, 영상 로컬 저장 | 다른 기기에서는 보고서 별도 접근 불가 | 선택 |

분석 결과는 시간순의 정규화된 관절 좌표를 보존하고 각도 계산에는 영상의 실제 종횡비를 적용한다. 추적 신뢰도와 유효 관측 수를 평가한다. 녹화 서비스는 기존 캡처 세션 큐에서 파일 출력을 관리하며, 비디오 분석은 카메라 프리뷰와 독립적으로 직렬 실행한다. 모델은 Foundation만 의존한다. 영상을 직접 읽는 Data 서비스와 Presentation의 AVPlayer를 분리한다. 저장 패키지는 안정적인 보고서/운동/세트 UUID를 사용한다.

## Affected Files

| File | Change | Description |
|---|---|---|
| DUNE/Domain/Services/ExerciseFormAnalyzer.swift, ExerciseFormVideoAnalyzer.swift | modify/new | 반복 상태, 시간, 운동 분류, 체크포인트·속도 |
| DUNE/Domain/Models/ExerciseFormRule.swift, ExerciseFormState.swift, ExerciseFormVideoReport.swift | modify/new | 푸시 프레스 규칙, 보고서, 프레임, 보정 |
| DUNE/Data/Services/PostureCaptureService.swift, RealtimePoseTracker.swift, ExerciseFormVideoService.swift | modify/new | 녹화, 회전, 분석·영상 가져오기, 바벨 추적, 라이브 정확도 |
| DUNE/Data/Persistence/ExerciseFormReportStore.swift | new | 로컬 원자적 파일 저장, 목록, 기존 운동 연결 |
| DUNE/Presentation/Posture/RealtimePostureView.swift, RealtimePostureViewModel.swift, ExerciseFormReportView.swift | modify/new | 카메라부터 보고서·반복·경로·재생·저장·비교 |
| DUNE/Presentation/Exercise/ExerciseSessionDetailView.swift and workout entry/WatchConnectivity files | modify | 기존 기록에서 분석 열기, Watch 연결 요청 |
| Shared/Resources/Localizable.xcstrings, DUNEWatch/Resources/Localizable.xcstrings, DUNE/project.yml as required | modify | 사용자 문구/새 대상 파일 |
| DUNETests and DUNEUITests | test | 순수 분석, 미디어·보존, 상태·탐색 검증 |
| docs/design/layout-map, docs/design/phone-design-map/actual, release notes | docs | 시안·구현 화면·공지 준비 |

## Implementation Steps

1. **Domain**: 시간순 프레임, 각도/단일 카운트, 프레스 변형 및 반복 상세/보정 모델을 만들고, 정확한 N회·가림·시간·불완전·미보정 분기를 단위 테스트한다.
2. **Media**: 녹화 파일 출력/정리 및 앨범 복사, 타임스탬프·회전·추적을 구현한다. 각 프레임의 원본 해상도 및 confidence를 보존하고 과도한 데이터 처리를 제한한다. 캡처를 멈추고 분석하며 취소와 실패를 복구한다.
3. **Report & integration**: 카메라의 새 행동, 결과 요약/상세/재생/보정/비교/저장 선택, 저장 결과 다시 열기를 연결한다. 기존 운동 기록과 세트 UUID로 연결하고 삭제·링크 누락 처리, Watch 요청 및 앱 연결 정보를 제공한다.
4. **Validation**: 시뮬레이터 전용 입력으로 정확한 반복·측정·저장 결과 테스트. 실제 iOS UI 경로에서 앨범·권한/카메라 누락·분석·선택/스크럽·보정 누락·저장 및 재진입을 확인하고 영향 화면을 iPhone·iPad·Duo 접힘/펼침에서 캡처한다. Watch 변경 경로는 전용 Watch UI selector를 확인한다. 물리 장치 카메라 및 실제 Watch↔iPhone은 시뮬레이터 검증과 별도로 기록한다.

## Edge Cases

| Case | Handling |
|---|---|
| 운동을 끝내지 않음, 관절 가림, 비연속 timestamp | 불완전 구간을 반복에 포함하지 않거나 특정 값을 측정 불가로 남김 |
| 수직/수평 영상, 전면 미러링, 회전 | 원본 트랙 transform 기준으로 좌표를 정규화하고 정확한 화면 rect로 오버레이 |
| 보정 없음, 기준 길이 오류, 추적 손실 | 상대 위치만 표시하거나 측정 불가, m/s 숨김 |
| 취소, 앱 백그라운드, 파일 실패 | 분석/녹화 중단 후 소유 임시 파일만 정리, 결과를 저장한 경우 유지 |
| 이전 기록 없음, 중복 저장, 운동 삭제/세트 변경 | 비교 없음 상태, 보고서 UUID로 원자적 저장, 잘못된 연결 방지 |
| Watch 미연결 | 연결 상태와 폰에서 시작할 수 있는 경로 표시 |

## Testing Strategy

- 영향 범위 계획 판정: `python3 scripts/plan-ui-tests.py --base main` 초기·최종·수정 후. 판정의 full 경고는 실제 호출부를 조사한 targeted 실행 범위로 확정한다.
- `scripts/test-unit.sh --ios-only --only-testing DUNETests/ExerciseFormAnalyzerTests --only-testing DUNETests/ExerciseFormVideoAnalyzerTests` 및 신규 store/media suite, 기존 RealtimePoseTracker·PostureCaptureService 소비자. Watch 영향 구현에 필요한 selector 추가.
- `scripts/test-ui.sh --only-testing DUNEUITests/ExerciseFormCoachUITests` 및 정확한 기존 진입/기록 회귀 selector. 실제 수집 화면은 P02/P03/W27 및 추가 결과 화면으로 연결. UI 결과·캡처는 대상 기기별 기록한다. 물리 카메라·실제 Watch 연결은 별도 조건으로 확인 가능한 경우 수행한다.
- 전용 worktree simulator, one runner, unit/build deadline 1200/900초, UI scoped 1200초. 핵심 검증 증거를 재사용한다. 일반 로컬 전체 회귀는 요청 범위 밖이다.
- 문자열 카탈로그 formatter/manual 확인 전후, project regeneration은 표준 스크립트. 최종 diff review 및 기록 상태 재확인. 보호 규칙에 따른 일반 merge, 선택 CI는 확인된 로컬 근거 정책으로 관측한다.

## Risks

| Risk | Mitigation |
|---|---|
| 카메라 세션/비전 버퍼 경합 | 소유 세션 큐, 캡처 종료 후 오프라인 분석, 보유 프레임 제한 |
| 단일 카메라에서 가림·거리 추정 오차 | 유효 프레임/추적 기준, 보정 없이 실측 단위 미표시, 추정 레이블 |
| 영상 메모리 및 파일 유출 | 순차 디코딩, 시간/크기 제한, 임시 파일 정리, 사용자 선택에 따른 영상 보존 |
| 로컬 보고서와 CloudKit 기록 연결 | UUID의 명시적 매칭, 누락 표시, SwiftData 스키마 유지 |
| Watch 연결 상태 불확실 | 실제 reachability/전송 응답을 바탕으로 표시 |

## Announcement

사용자에게 보이는 기능이므로 새 기능 공지 대상이다. 실제 앱 캡처와 시작 경로를 구현 검증에서 준비한다.
