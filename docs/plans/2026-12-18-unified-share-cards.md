---
topic: unified-share-cards
date: 2026-12-18
status: implemented
confidence: high
related_solutions: [2026-12-15-hero-share-images, 2026-03-08-share-image-renderer-proposed-size, 2026-03-30-pr-share-card-sparkline-tap]
related_brainstorms: [2026-12-15-social-share-cards]
---

# 통합 공유 카드 구현 계획

## Context

승인된 [14종 공유 시안](../design/layout-map/social-share-cards.html)의 하단 아이콘 전용 진입점과 공통 이미지 미리보기를 적용한다. 기존 HeroShare 5종에 6종을 확장하고 운동 기록·개인 기록·유산소 아틀라스의 공유 흐름도 정렬한다. 기준 원격 main은 `fe43b256bd34ec3f644b20b963865419e84e6eae`다.

## Requirements

- Today: 에너지 잔량, 컨디션, 오늘의 인사이트, 하루 타임라인, 회복과 수면. Activity: 레디니스, 오늘 운동량. Wellness: 웰니스, 오늘 밤 수면, 신체 나이. Life: 오늘의 습관. 운동: 운동 기록, 개인 기록, 아틀라스.
- 상세 진입과 공유는 독립적이고 공유 아이콘은 카드 하단의 44pt 이상 조작 영역에 둔다. 미리보기·공유 파일은 동일한 포스터를 쓰고 기존 선택 항목을 유지한다.
- 12개 테마, 라이트·다크, 피드 1080×1350, 스토리 1080×1920, 날짜 기본 숨김. 타임라인 세부 시각은 별도 동의 시만 포함하며 사용자 정의 이름은 제외한다. 신체 나이는 Beta 추정값과 부분 상태를 유지하고 생년월일·만 나이를 내보내지 않는다. 운동 전용 옵션과 실제 경로 숨김 계약 유지.

## Approach

기존 `HeroShareSnapshot`과 `HeroSharePreview`/`HeroSharePoster`를 확장한다. 생성 시점의 화면 요약을 값으로 고정하고 렌더 완료된 요청의 PNG만 내보낸다. 기존 운동 전용 렌더러의 레이아웃과 정보 공개 옵션은 재사용한다. 화면 전체 캡처는 민감 기록이나 탐색 요소가 포함될 수 있어 채택하지 않는다.

## Affected Files

| File | Change |
| --- | --- |
| Presentation/Shared/HeroShare/* | 스냅샷과 형식·증거, 공통 아이콘/미리보기·포스터 |
| Presentation/Dashboard/* 및 Components/* | 기존·신규 Today 공유 진입점과 snapshot factory |
| Presentation/Activity/ActivityView.swift, DailyWorkoutLoadView.swift | 준비도와 운동량 |
| Presentation/Wellness/WellnessView.swift, Components/*, WellnessRecordCoverageView.swift | 웰니스, 오늘 밤 수면, 신체 나이 |
| Presentation/Life/LifeHabitHeroView.swift | 습관 공유 |
| Presentation/Exercise/*, Activity/PersonalRecords/* | 운동·PR·아틀라스 기존 공유 흐름 정렬 |
| Shared/Resources/Localizable.xcstrings | 영어 키 및 한국어·일본어 번역 |
| DUNETests/HeroShareTests.swift, DUNEUITests/Visual/HeroShareUITests.swift | 스냅샷·PNG·접근성/공유 경로 검증 |
| docs/design/layout-map, docs/design/phone-design-map/actual | 승인 시안 및 실제 합성 데이터 캡처 등록 |

## Implementation Steps

1. 공통 스냅샷에 타입별 안전한 요약, 시각 옵션, 상태·단위 표시를 추가한다. 기존 호출과 테스트를 보존한다.
2. 각 탭에서 현재 화면의 값으로 스냅샷을 생성하고 상세 링크 바깥에 하단 버튼을 둔다. 정상, 일부 데이터, 0, 누락·조회 중 분기를 검증한다.
3. 기존 운동/PR/아틀라스 공유 옵션과 이미지 전문 렌더링을 보존하며 아이콘, 미리보기 구성과 액션을 통일한다.
4. 문자열 카탈로그 포맷/수동 상태, targeted unit, 영향을 받은 iPhone/iPad/Duo의 targeted UI, 실제 화면 캡처 및 맵을 검증한다.
5. 리뷰·해결·compound·Ship. 원격 CI는 로컬 핵심 검증 및 GitHub 보호 조건 기준으로 평가한다.

## Edge Cases and Risks

- 기록 누락은 0이 아니며 유효한 0 점수·운동량·완료 수는 공유할 수 있다. 수면 예측 신뢰도, 에너지 추정값, 부분 계산, 신체 나이 Beta 표시를 그대로 내보낸다.
- 비동기 조회와 날짜 변경에서 스냅샷을 열 때 고정한다. 새로운 옵션으로 변경 중에는 과거 결과 공유를 잠근다. 렌더 실패 후 선택을 보존하고 다시 시도한다.
- NavigationLink 내부에 버튼을 중첩하지 않는다. 다국어/접근성 크기에서 독립적인 아이콘 및 상세 경로를 검증한다.
- 타임라인 시각·운동의 위치·심박은 기본 숨김이며 실제 공유 파일에서 확인한다. 누락된 시각은 부여하지 않는다.

## Testing Strategy

- HeroShareTests와 영향받은 WorkoutShareServiceTests, PRShareServiceTests, CardioAtlasShareRenderingTests의 정확한 selector. 앱 테스트가 동일 구성 컴파일하면 별도 빌드는 재사용한다.
- HeroShareUITests의 기존 경로 및 새 공유 추가 경로, 날짜·시각·피드/스토리·상태를 seed 기반으로 확인한다. 전용 simulator 및 표준 runner를 사용하고 iPhone/iPad/Duo 접힘·펼침 영향 화면을 캡처한다. Watch/visionOS 공유 presentation은 변경 범위 밖이다.
- `swift scripts/format-xcstrings.swift --check --check-manual`, `git diff --check` 및 디자인맵 링크·화면 ID·PNG provenance 검증.
- 대상 TODO 154는 PR 공유 기존 구현 및 이번 통합 적용 검증 후 상태를 검토한다.

## Implementation Result

- 승인된 14종의 네이티브 공유 기능을 구현했다. [실제 화면 144장](../design/phone-design-map/actual/unified-share-2026-12-18/index.html)을 등록했다.
- iPhone 12개, iPad 9개, Duo 접힘·펼침 각각 7개의 선택 UI 검증 경로가 통과했다. 초기 실패와 수정 결과는 캡처 manifest에서 구분한다.
- [공유 이미지 구현 및 공지 후보](../solutions/architecture/2026-12-18-unified-share-cards.md)를 문서화했다.
