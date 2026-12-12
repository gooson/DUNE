---
tags: [artist-theme, widgetkit, watchos, avplayerlooper, reduce-motion, tab-artwork]
category: architecture
date: 2026-12-12
severity: important
status: reviewed
related_files: [DUNE/Presentation/Shared/Components/ArtistThemeEdition.swift, DUNE/Presentation/Shared/Components/ArtistThemeBackground.swift, DUNEWidget/DesignSystem.swift, DUNEWatch/Views/WatchWaveBackground.swift]
---

# 탭별 원화를 반복하는 붉은 호흡

## 문제

작가 테마는 하나의 정지 원화와 영상을 여러 화면에서 공유했다. 붉은 호흡에는 네 탭마다 별도 원화가 필요했다. 앱에는 실행 중 계속 반복되는 장면과 상세의 정지 장면이 둘 다 필요했다. WidgetKit과 Watch에서는 건강 수치와 운동 조작을 읽을 수 있도록 정지 원화와 테마 표면을 적용했다.

## 해결

| 경로 | 변경 |
|---|---|
| `ArtistThemeEdition` | 탭의 `WavePreset`과 화면 밝기로 JPEG·MP4 쌍을 고른다. 빠진 영상은 현재 탭의 포스터로 표시한다. |
| `ArtistThemeBackground` | 기존 무음 `AVPlayerLooper`를 재사용한다. 보이는 활성 루트에서만 재생하고, 푸시·모달·백그라운드·동작 줄이기·저전력에서는 포스터를 표시한다. 상세와 시트는 현재 탭 원화를 이어 쓴다. |
| `DUNEWidget` · `DUNEWatch` | 위젯의 수치와 추세에 중성 색을 쓰고 운동표에 얇은 주홍 경계를 넣는다. Watch 홈·전체 운동에는 정지 원화, 운동 중에는 검은 바탕과 테두리를 적용한다. |
| `scripts/generate-red-breath-media.swift` | 원화를 1000×400, 24fps, 무음 영상 8개와 정지 포스터로 출력한다. |

미디어를 바꿀 때는 쓰기 가능한 별도 출력 폴더에서 다음 명령을 실행하고 결과를 검토한 뒤 앱 번들에 복사한다.

```sh
swift scripts/generate-red-breath-media.swift \
  docs/design/theme-map/themes/assets/red-breath/artwork \
  /absolute/path/to/staging
```

## 검증

조건 점검과 자산 로드, 테마·아이콘·복구 저장을 포함한 iOS 단위 테스트 53건이 통과했다. 재생 테스트에서는 실제 플레이어가 첫 항목을 넘어가며 다음 항목의 시간도 전진했다. [기기별 검증과 원본](../../design/phone-design-map/actual/red-breath-2026-12-12/index.html)에 앱 화면과 WidgetKit 시스템 갤러리의 출처가 있다.

## 재발 방지

- 유지된 탭이나 모달 밑의 뷰는 화면에 보이는 상태와 별개다. 새 모달을 추가할 때 기반 뷰의 재생 조건을 확인한다.
- 번들에는 라이트·다크와 탭을 조합한 자산 8쌍이 있어야 한다. 첫 프레임 표시만으로 연속 재생을 판단하지 않는다.
- WidgetKit 갤러리 스냅샷과 홈 설치를 별도 동작으로 판단한다. 정지 시안은 실제 화면의 캡처 출처를 대신하지 않는다.

## 캡처 범위

iPhone·iPad·Duo 접힘·Duo 펼침·Watch 40mm·Watch 46mm·WidgetKit에서 선택 UI 14건을 통과했고 원본 64장을 기록했다. Duo의 힌지 각도 숫자는 SDK에서 조회할 수 없었다. 테스트 전후 활성 패널과 펼침 앱의 가로 viewport를 확인했다. 위젯은 시스템 갤러리의 생산용 확장 스냅샷이며 홈 화면 설치와 실제 기기 상태는 이 검증 범위 밖이다.

visionOS에서 테마 파일은 Xcode 27.2 SDK 타입 검사를 통과했다. 전체 대상 빌드는 이 브랜치와 기준 `dad3a5126`에서 모두 HealthKit 서비스가 `WidgetSurfaceMetric`을 찾지 못해 중단됐다.
