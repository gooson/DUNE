---
topic: exercise-sf-symbols
date: 2026-12-21
status: implemented
confidence: high
related_solutions:
  - general/2026-02-23-equipment-svg-asset-migration.md
  - architecture/2026-02-27-watch-equipment-icon-patterns.md
  - general/2026-03-08-invalid-sf-symbol-figure-rowing.md
related_brainstorms:
  - 2026-02-23-equipment-svg-images.md
---

# 운동 및 기구 심볼 통합

## Context

사용자가 검토한 Astra 단색 벡터 시안은 기본 운동 133개, HealthKit 종목 82개, 등록 기구 25개와 부속 5개(245개 항목)를 커버한다. 실제 SF Symbols가 적합한 117개 항목은 시스템 심볼을 사용하고, 나머지 128개 항목은 승인된 원안을 사용한다. 고유 원안 108개에는 27.3 신규 시스템 심볼의 하위 OS 대체 원안도 포함된다. 기존 운동 화면에서 바벨·덤벨 기구 아이콘이 여러 동작에 반복돼 개별 운동이 식별되지 않는 문제를 해결한다.

## Requirements

- 운동 ID, 종목 enum, 기구 rawValue에 대한 승인 매핑을 iOS/watchOS 공용 표시 계약으로 유지한다.
- 해당하는 기존 SF Symbols는 플랫폼 기본 심볼로 직접 렌더링한다. 27.3 신규 심볼은 iOS/watchOS/visionOS 27.0~27.2에서 검증된 원안으로 대체한다.
- 개별 운동 아이콘이 필요한 목록/상세/시작/진행/루틴에 안정적인 운동 ID를 우선 사용하고, 기구 필터와 기구 정보는 기구 아이콘 사용을 유지한다.
- 기존 운동 ID·기구 rawValue, DB, WatchConnectivity, CloudKit 계약과 화면 내 동작·텍스트·테마를 유지한다.
- 원안은 투명 SVG 템플릿 벡터로 단일 리소스에 보존한다. 사진은 설계 비교에만 쓰였으므로 앱 패키지에 넣지 않는다.

## Approach

공용 Presentation의 타입 안전한 심볼 정의는 시스템 이름 또는 벡터 에셋, 버전별 대체를 표현한다. 승인된 매핑을 정적 사전으로 작성해 렌더링별 JSON 파싱/검색을 피하고, 공용 SwiftUI 뷰는 원안과 SF Symbol의 기존 크기·색상 계약을 유지한다. ID가 알려지면 지정 심볼, 모르는 운동에서는 기존 종목/기구 정보로 안전한 대체를 선택한다. 종목의 문자열 전용 소비자(직렬화, 시스템 API)는 유효한 SF Symbol 이름을 유지하고 운동 화면은 커스텀 심볼 포함 타입을 사용한다.

| 대안 | 장점 | 제약 | 결정 |
|---|---|---|---|
| 모든 운동 SVG | 세부 표현 | 시스템 심볼 중복, 플랫폼 가용성 이점 상실 | 제외 |
| 기존 기구 PNG 유지 | 변경 최소 | 운동별 구분 실패 및 중복 리소스 | 제외 |
| SF Symbols + 공유 SVG 템플릿 | 가독성, 저장소 단일 소스, 버전별 대체 | 커스텀 원안 정식 SF 템플릿 등록은 별개 | 채택 |

Apple SF Symbols HIG 및 27.3 시스템 메타데이터의 교차 플랫폼 가용성 확인을 기반으로 한다.

## Affected Files

- `DUNE/Presentation/Shared/Components/WorkoutSymbolView.swift`, `DUNE/Presentation/Shared/Extensions/WorkoutSymbolCatalog.swift`, `WorkoutActivityType+Icon.swift`, `Equipment+View.swift`
- `Shared/Resources/WorkoutSymbols.xcassets/`, `DUNE/project.yml`
- iOS 운동 목록·상세·픽커·시작·세션·전환·루틴·기록·설정·활동 요약의 관련 View, Watch의 운동 카드·픽커·루틴·메트릭·미리보기·요약, visionOS 기구 표시 소비자
- `DUNETests/WorkoutSymbolCatalogTests.swift`; 실제 시스템/에셋 해상도 및 전수 매핑 검증
- 실제 화면 맵 및 솔루션 문서

## Steps

1. Shared 벡터 108개 에셋과 245개 매핑을 승인된 디자인 데이터에서 생성하고, 시스템 가용성 구간과 이전 대체 계약을 단위 테스트로 확인한다.
2. iOS 및 Watch의 운동 표시 진입점에 공용 표시 뷰를 연결한다. 기구 정보와 운동 식별을 분리한다. 문자열만 받는 기존 종목 소비자의 유효한 SF Symbol 계약을 살린다. visionOS의 공유 기구 표현도 연결한다.
3. 일반 운동 추가/시작/기록·Watch 카드/진행의 기존 seeded UI 동작을 검증한다. 영향받은 아이콘 스케일, 텍스트 옆 정렬, tint, 라이트/다크 및 캡처 PNG를 검토한다.
4. 코드/리소스/호출부 검토, 실제 화면 디자인맵과 변경 기록, PR 리뷰 및 일반 머지.

## Edge Cases / Risks

| 케이스 | 처리 |
|---|---|
| iOS/watchOS 27.0~27.2 | 27.3 신규 심볼을 커스텀 원안으로 해석 |
| 과거 운동, user-created ID | 안전한 종목·기구 대체 (ID 기반 운동 데이터 수정 없음) |
| nil/unknown equipment | 기본 근력/종목 심볼, 정상 other는 기타 심볼 |
| Grip/tempo/hold 변형 | 승인된 동작 공유 심볼과 기존 운동명 유지 |
| 기구와 운동 아이콘 구분 | 필터·기구 정보만 기구를 사용, 주요 운동 카드는 ID 매핑 |
| SVG 복잡성/미지원 요소 | asset compiler 및 실제 UIImage nil/투명/실제 화면 검증 |
| Watch/iOS, visionOS | 같은 SVG asset catalog, 공개 API 문자열은 안전한 시스템 이름 |

## Testing Strategy

- `python3 scripts/plan-ui-tests.py --base origin/main` 실행 후 파일 및 소비자 기반 targeted selector 확정.
- 관련 유닛: 승인 exercise ID 전수, Equipment/WorkoutActivityType CaseIterable 전수, 27.3 미지원 강제 해석, 유효한 UIImage 시스템/에셋 해상도, unknown/legacy 데이터, 두 운동의 구분; 기존 관련 symbol tests.
- iOS: `scripts/test-unit.sh --ios-only --only-testing DUNETests/WorkoutSymbolCatalogTests` 와 관련 기존 suite, iPhone picker/detail/start/history 실제 UI. Watch: 기존 home/cards/strength flow와 discovery 대상. 영향 visionOS/Watch 빌드는 표준 build runner에 포함 또는 필요한 target만 보완.
- 실제 디자인맵: 운동 히스토리 W01, 픽커 W02, 상세 W03, 시작 W05, 운동 세션/루틴·활동/설정 중 새 심볼 소비 상태; Watch 홈 H01~H03, 검색/전체 운동, 미리보기/운동 진행에 해당하는 스크린샷 수집. iPhone/iPad/Duo/Watch의 실제 영향 상태 조사 및 전용 기기에서 필요한 캡처를 재사용한다. 접근할 수 없는 상태·기기와 캡처 누락은 별도 기록한다.
- 한 번에 한 simulator runner, 증분 소유 DerivedData, jobs 2, 관련 테스트만 수행. GUI 포그라운드 사용 없음.
- 원격: 지정된 local 핵심 검증과 필수 GitHub check 결과를 확인 후 원격 head SHA 고정 merge.

## Confidence

High — 승인된 SVG 원본과 실제 시스템 심볼 메타데이터가 확보되어 있고 기존 앱의 ID 및 공용 표시 컴포넌트를 재사용할 수 있다.

## Implementation and verification

- 245개 승인 매핑과 108개 공용 벡터가 원본과 일치한다. iOS·Watch·visionOS 빌드에서 네임스페이스와 템플릿 리소스를 확인했다.
- 통합 main 소스에서 관련 3개 단위 스위트 25/25 통과. iPhone 4개, iPad 2개, Duo 외부/내부 각 2개, Watch 2개 UI 경로 통과. 후속 main 운동 평가 통합 뒤 겹치는 iPhone 운동 시작·세트 진행 1회 추가 통과.
- 일반 iPhone·iPad·Duo 접힘/펼침 W01·W02·W03·W05·W06·W31, iPhone A20 및 Watch H01·H02·H03·D01·P01·S04·S01 실제 캡처 32장을 통합 실제 화면 지도에 반영했다. 다른 아이콘 소비 화면은 이번 핵심 경로 검증에서 다시 촬영하지 않았다.
- 27.3 기기에서 가용성 분기와 대체 이미지를 단위 테스트했다. 구형 OS 실제 실행, 실물 기기 및 visionOS 실제 UI는 미검증이다.
- 결과와 적용 원칙은 [운동·기구 심볼 단일 카탈로그](../solutions/architecture/2026-12-21-exercise-workout-symbol-catalog.md) 참조.
