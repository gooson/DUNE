---
topic: Workout share editions
date: 2026-12-12
status: approved
confidence: high
related_solutions: [2026-10-29-cardio-atlas-real-location-and-achievements, 2026-03-08-share-image-renderer-proposed-size, 2026-10-30-cardio-share-modal-background-and-drag]
related_brainstorms: [2026-10-29-running-map-sharing-achievements]
---

# 완료 운동 이미지 공유

## Context
W27·W28의 완료 운동 상세에서 승인된 카드 두 종류를 고른다. 비교 갤러리와 합성 기록은 브라우저 시안 전용이다.

## Requirements
- 기록 카드와 경로 포스터에 각각 Dune·Contour 원화와 색을 적용한다. 지도에는 테마에 맞는 바탕과 대비되는 경로를 표시한다.
- 운동 당시 날씨·페이스는 데이터가 있을 때 기본 표시한다. 심박과 위치는 기본 비공개다. 장소와 경로 양 끝 300m 보호는 Atlas 정책을 따른다.
- 설정 다음 미리보기 화면에서 같은 이미지로 PNG 저장과 시스템 공유를 제공한다. 기존 Atlas의 공유 기능을 보존한다.
- 동적 글자 크기·작은 화면에서도 조작할 수 있어야 한다. 원본 좌표를 내보내거나 현재 날씨로 대체하지 않는다.

## Approach
기존 Atlas 섹션의 경로 조회와 모달을 재사용한다. 지도와 원화를 합성해 ImageRenderer에 고정 크기로 전달한다. SwiftUI Map을 직접 캡처하면 지도 레이어가 비거나 잘릴 수 있다. PNG 파일 내보내기로 사진 접근 권한을 추가하지 않는다.

## Affected Files
- docs/design/layout-map, theme-map, phone-design-map/actual
- DUNE/Presentation/Exercise/CardioAtlas/CardioAtlasSection.swift, CardioEditionCard.swift, CardioEditionMap.swift, CardioShareMetrics.swift, CardioEditionShareView.swift
- ExerciseSessionDetailView.swift, HealthKitWorkoutDetailView.swift, Shared/Resources/Localizable.xcstrings, 색상 리소스
- DUNETests/CardioEditionTests.swift, DUNEUITests/Visual/CardioEditionUITests.swift

## Implementation Steps
1. 시안 보존·배치 계약을 연결하고 theme-map --check로 확인한다.
2. 표시 가능한 값과 보호된 경로를 결정하고 두 상세의 공유 버튼을 연결한다. 누락·비공개 검사를 추가한다.
3. 두 레이아웃과 테마별 지도 합성을 구현하고 비공개 상태, 출력 크기와 네 조합을 검증한다.
4. 설정과 최종 저장·공유 화면을 연결하고 번역 카탈로그와 빌드를 검증한다.
5. 실행 화면과 시안을 대조하고 실제 화면 맵을 갱신한다.

## Risks and Edge Cases
사용자 입력 제목, 짧은 경로, 누락된 날씨·심박, 0 거리, 유효하지 않은 수치, 스냅숏 실패·지연, 설정 변경 후 오래된 이미지 재사용을 점검한다. 지도 실패 시 원본 경로로 재시도하지 않는다.

## Testing Strategy
선택한 단위 테스트로 가림, 누락값, 출력 렌더링을 확인한다. 전용 시뮬레이터에서 W27·W28 진입, 기본값, 선택, 뒤로 가기, 미리보기, 저장·공유 진입을 검증한다. iPhone·iPad·Duo 양 자세에서 영향 화면을 새로 캡처한다. Watch 변경은 없다.

## Confidence
기존 Atlas 위치 처리와 모달을 재사용한다. 지도 타일의 네트워크 의존성과 작은 화면의 가독성은 실측한다.
