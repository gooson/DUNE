---
topic: Hero card share images
date: 2026-12-15
status: implemented
confidence: medium
related_solutions:
  - docs/solutions/general/2026-03-08-share-image-renderer-proposed-size.md
  - docs/solutions/architecture/2026-12-12-workout-share-editions.md
related_brainstorms:
  - docs/brainstorms/2026-12-15-social-share-cards.md
---

# 히어로 카드 이미지 공유

## Context

원격 `main`의 `432b3470489117c0d4085ad463d98348dbced33b`를 기준으로 [기록 중심 시안](../design/layout-map/social-share-cards.html)을 iOS에 적용한다. Today의 에너지 잔량과 컨디션, Activity 운동 준비도, Wellness 점수, Life의 오늘 습관을 각 기록의 요약 이미지로 공유한다. 현재 앱의 계산값과 테마가 출처다.

## Requirements and approach

- 카드의 공유 버튼을 상세 진입 동작과 분리한다. 값이 있는 카드에서 미리보기 시점의 값·추세·기록일을 고정한다. 에너지는 실제 추정점과 구간을 사용하고 정확한 시각이나 이벤트 이름을 출력하지 않는다. 컨디션은 확인된 최근 점수, 준비도와 웰니스는 해당 결과에 존재하는 구성 이름, 습관은 완료와 대상 개수를 출력한다.
- 선택된 앱 테마와 밝기로 시작하고 미리보기에서 공유 이미지의 테마와 밝기를 바꾼다. 실제 테마 원화를 사용한다. 피드 `1080 × 1350`, 스토리 `1080 × 1920`, 기본 날짜 숨김, 작은 DUNE 이름과 App Store QR을 적용한다. 흐름은 SwiftUI로 구현하며 테마 원화는 정지 이미지를 사용한다.
- 기존 운동 이미지 흐름처럼 명시적 `frame`과 `ImageRenderer.proposedSize`로 렌더한다. 같은 PNG를 화면과 시스템 공유에 사용하고, 주소 복사를 제공한다. 건강 기록용 네트워크 요청과 별도 기록 저장은 추가하지 않는다. [ImageRenderer](https://developer.apple.com/documentation/swiftui/imagerenderer) · [ShareLink](https://developer.apple.com/documentation/swiftui/sharelink) · [CIQRCodeGenerator](https://developer.apple.com/documentation/coreimage/ciqrcodegenerator)
- 카드 캡처 전체를 내보내는 방식은 화면에 있는 원본 건강 값과 불필요한 UI가 함께 노출될 수 있다. 선택된 요약값만 별도 모델로 만들어 동일 크기의 포스터를 렌더한다.

## Affected files

| Path | Change |
| --- | --- |
| `DUNE/Presentation/Shared/HeroShare/` | 공개용 스냅샷, 테마 포스터, 렌더링, 미리보기와 공유 버튼 |
| `DUNE/Presentation/{Dashboard,Activity,Wellness,Life}/` | 에너지·컨디션·준비도·웰니스·습관 진입점과 해당 화면에서 읽은 값 |
| `DUNE/Resources/Assets.xcassets/`, `Shared/Resources/Localizable.xcstrings` | 내보내기에 쓰는 기본 아이콘과 en·ko·ja 문구 |
| `DUNETests/`, `DUNEUITests/` | 요약 경계값과 렌더링 크기, 주요 진입과 공유 UI |
| `docs/design/layout-map/`, `docs/design/phone-design-map/actual/` | 시안·앱의 화면 ID, 영향받는 기기의 실제 캡처 |

## Implementation steps

1. 공개 가능한 필드만 담는 스냅샷과 포스터를 만든다. 값과 QR, 앱의 출발 탭에 맞는 원화, 스토리 안전 영역을 검증한다.
2. 미리보기에서 형식·테마·밝기·날짜 선택과 렌더 실패 후 다시 시도, PNG 공유, 주소 복사를 구현한다.
3. 다섯 진입점을 연결하고 en·ko·ja 카탈로그를 갱신한다. 썸네일이나 현재 기록이 늦게 수신돼도 열린 미리보기의 값은 고정한다.
4. 선택한 단위·UI 검사와 디자인맵 캡처를 실행하고, 변경 검토 후 일반 머지한다.

## Risks and edge cases

| Case | Handling |
| --- | --- |
| 점수 0, 습관 0/5 | 유효한 값으로 공유한다. |
| 계산 중, 결과 없음, 대상 습관 0개 | 공유 버튼을 노출하지 않는다. 가짜 점수나 가짜 선을 만들지 않는다. |
| 추세의 누락 구간, 한 점만 있는 추정 | 누락을 잇지 않는다. 한 점이면 숫자를 유지한다. |
| 느린 렌더 또는 설정 연타 | 현재 옵션의 결과만 공유 버튼에 연결한다. 실패하면 선택을 유지한다. |
| 큰 글씨, iPad·Duo | 미리보기 조작은 스크롤할 수 있고 출력 크기는 고정한다. |

## Testing strategy

- `scripts/test-unit.sh --ios-only --only-testing DUNETests/HeroShareTests`로 스냅샷 경계, QR과 두 출력 해상도를 확인한다. iOS 테스트 빌드 결과를 Work 컴파일 증빙으로 재사용한다.
- `scripts/test-ui.sh --only-testing DUNEUITests/HeroShareUITests`로 실제 진입, 미리보기·형식·날짜·테마·시스템 시트를 확인한다. 전용 iPhone에서 시작하고, 공용 시트에 영향받는 iPad·Duo의 필요한 화면을 순차 확인한다. Watch와 visionOS 타깃에는 iOS Presentation 기능을 추가하지 않는다.
- 화면 `T03`·`T21`·`A01`·`H01`·`L01`과 공통 미리보기의 변경 영향과 실제 PNG를 확인한다. `python3 scripts/plan-ui-tests.py --base main` 결과의 full 경고는 공유 경로의 소비자를 조사한 뒤 대상 검사로 한정한다. build 900초, unit·UI 1200초를 적용하며 한 번에 하나만 실행한다.
- 문자열 카탈로그 포맷 전후 검사, 디자인맵 링크·diff 검사, 이후 PR head의 필수 원격 검사를 확인한다.

새로운 기능 공지 대상이다. 검증한 실제 미리보기와 진입 경로를 공지 초안에 사용한다.
