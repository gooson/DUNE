---
topic: workout-share-live
date: 2026-12-24
status: implemented
confidence: high
related_solutions: [2026-12-12-workout-share-editions, 2026-12-21-share-poster-visual-redesign]
related_brainstorms: [2026-12-15-social-share-cards]
---

# 운동 이미지 공유 편집

## Context

W27·W28은 설정에서 미리보기로 이동한 뒤 다시 돌아와야 지표를 바꿀 수 있다. [승인 시안](../design/theme-map/themes/workout-share-live.html)의 오른쪽 편집 흐름과 최신 요청의 기본 ON을 적용한다.

## Requirements

첫 화면에 이미지, 비율, 테마, 밝기, 날짜, QR, 접을 수 있는 표시 항목, 저장·공유를 배치한다. 페이스·심박수·날씨·장소 이름·운동 경로는 값이 있을 때 켠다. 경로 양 끝은 각 300m씩 제외한다.

## Approach

HeroSharePreview의 편집 순서와 SharePosterImage를 재사용한다. 별도 설정 화면을 유지하면 확인과 수정 사이에 이동이 필요하다. 기존 CardioEditionPreview에서 필터링된 입력과 렌더 결과를 연결하고 지도가 같으면 재사용한다.

## Affected Files

| 파일 | 변경 |
|---|---|
| CardioAtlasSection, CardioEditionShareView, CardioEditionPreview | W27·W28 단일 편집 화면과 닫기 |
| CardioShareMetrics, CardioEditionCard | 공개 설정, 필터링, 접근성 요약 |
| Shared/Resources/Localizable.xcstrings | 한국어·영어·일본어 |
| CardioEditionTests, CardioEditionUITests | 공개 조합·화면·실제 공유 경로 |
| docs/design, docs/solutions | 시안, 실제 캡처, 검증 근거 |

## Implementation Steps

1. 독립적인 장소와 경로 선택을 추가하고 필터링 단위 테스트로 확인한다.
2. 기존 미리보기에서 실시간 편집을 제공하고 이전 결과의 저장·공유를 차단한다. 누락 및 지도 오류를 표시한다.
3. 선택 가능한 UI 경로와 새 캡처를 검증하고 맵을 등록한다. 기존 공유 편집 개선을 공지 후보로 등록한다.

## Edge Cases

장소만 있으면 경로 선택을 숨긴다. 짧은 경로와 지도 실패에는 원화를 사용한다. 측정값이 없으면 미기록으로 표시한다. 경로가 없거나 꺼져 있으면 지도 요청을 생략한다.

## Testing Strategy

CardioEditionTests의 PNG, 접근성, 공개 조합을 검증한다. 전용 시뮬레이터에서 CardioEditionUITests로 W27·W28, 공유·파일 선택 취소, 항목 선택 및 복귀를 검증한다. iPhone·iPad·Duo 접힘과 펼침에서 영향 화면을 확인한다.

## Risks

지도 요청이 늦게 끝나도 이전 이미지를 내보낼 수 없도록 입력과 렌더 결과를 대조한다. 작은 화면에서 항목이 밀릴 때 스크롤 및 닫기 동작을 검사한다.

## Confidence Assessment

높음. 기존 렌더러 및 보호 경로 계산을 유지한다. 지도 응답과 기기별 레이아웃은 실제 실행에서 확인한다.


## 구현 및 검증

[실제 화면과 접근성 정보](../design/phone-design-map/actual/workout-share-live-2026-12-24/index.html)에 기기·선택 상태별 PNG를 보관했다. iOS 빌드와 CardioEditionTests 7개를 통과했다. iPad Pro 및 Duo의 접힘·펼침에서 W27·W28 각각 2개 경로가 통과했다. iPhone에서는 날짜·QR, 비율·테마·밝기, 시스템 공유·저장 창 열기와 취소가 통과했다. 표시 항목의 식별자를 수정한 뒤 iPhone에서 실패했던 앱 기록, 건강 앱 기록, 장소만 있는 운동, 기록이 부족한 운동의 4개 경로가 모두 통과했다. 실제 전송이나 파일 기록은 수행하지 않았다.

공지 후보 제목은 ‘운동 이미지를 보면서 편집해요’다. Activity에서 운동 상세의 공유를 누르고 표시 항목을 펼친다. 장소 이름과 운동 경로를 각각 선택하고 이미지 하단에서 결과를 확인한다. 기기별 시작 화면과 편집 결과는 위 갤러리에서 확인할 수 있다. 대상 버전 확인 후 공개한다.
