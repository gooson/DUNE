---
tags: [ios, app-icon, theme, splash, settings]
date: 2026-11-16
category: plan
status: implemented
---

# 앱 아이콘 선택과 테마별 시작 화면

사용자가 승인한 형태82(인터리브)·71(오션글라스)·87(네거티브 플로)를 설정에서 선택한다. 세 형태는 기존 P04 코럴 × 샌드의 투명 로고와 배경색을 분리한 Icon Composer 파일로 제공한다. 홈 화면 색상·다크·틴트·투명 표현은 iOS의 홈 화면 사용자화 설정을 따른다. 앱 테마와 독립적으로 홈 아이콘 형태를 저장하며, 시작 화면은 기존처럼 선택된 앱 테마에 맞는 팔레트를 사용한다.

S08 진입은 설정 → 외관 → 앱 아이콘이다. 세 선택 항목은 실제 Icon Composer 기본 렌더의 72pt 미리보기·이름·선택 표시를 세로로 배치하고 Dynamic Type에 맞춰 높이가 늘어난다. 아래에는 220pt 시작 화면 미리보기와 해당 시작 화면의 현재 테마·팔레트를 표시한다.

| 시작 화면 테마 | 팔레트 |
|---|---|
| DUNE / desertWarm | P04 코럴 × 샌드 |
| OCEAN | P02 민트 × 페리윙클 |
| FOREST | P03 세이지 × 크림 |
| SAKURA | P07 로즈 × 플럼 |
| ARCTIC | P05 아이스 × 데님 |
| SOLAR | P11 울트라마린 × 코럴 |
| CONTOUR | P06 모스 × 제이드 |
| WATER LILIES | P13 바이올렛 × 민트 |

UIKit 아이콘 요청은 직렬화하고 진행 중에는 마지막 형태 선택을 유지한다. 포그라운드 진입 때 현재 설정과 다시 맞추며 실패하면 재시도 동작을 제공한다. 기본 AppIcon과 대체 아이콘 두 개, 기본 표현 미리보기 세 개, 테마별 투명 시작 로고 33개를 번들에 포함한다. Icon Composer는 로고 레이어와 배경색을 사용해 시스템 표현에 맞춰 그린다. 시작 화면은 기존 별도 투명 전경을 사용한다.

앱 프로세스 실행 전 iOS 정적 시작 화면(T01)과 앱의 SwiftUI 스플래시, S08의 시작 화면 미리보기는 같은 딥 차콜 배경(#111217)을 사용한다. SwiftUI 스플래시는 저장한 형태와 테마를 읽어 840px 원본 로고를 최대 280pt로 표시한다. 공통 배경을 유지해 전환 중 색이 바뀌지 않으며, 로고 색과 형태에서 테마를 알아볼 수 있다. [12개 테마 배경 비교](../theme-map/themes/launch-brand-background.html)에서 기존 배경과 개선 방향을 대조하고 [최종 실제 시작 화면 및 설정 미리보기](../phone-design-map/actual/splash-continuity-2026-12-24/index.html)에서 기기별 적용 상태를 확인한다.

영향 화면은 T01 시작, S01 설정의 외관 항목, 신규 S08 아이콘 선택이다. 관련 단위 검사는 승인 형태·기본값·저장·번들 자산 매핑을 확인한다. iPhone·iPad UI 검사는 선택·재실행·테마 전환·세 스플래시를 확인한다. 2026-12-18은 [Icon Composer 실제 화면 갤러리](../phone-design-map/actual/icon-composer-2026-12-18/index.html)에 iPhone·iPad·Duo 두 상태의 새 원본을 등록했다. 11월 16일 캡처는 [이전 실제 화면 갤러리](../phone-design-map/actual/app-icon-2026-11-16/index.html)에 보존한다.

Duo 접힘·펼침의 T01·S01·S08, 실물 기기 홈 화면과 시스템 아이콘 표현별 검증은 11월 16일 작업 범위에 포함하지 않았다. 12월 18일 Duo 접힘·펼침의 S01·S08을 확인했다. 11월 19일부터 Watch 배포 아이콘은 82/P04 원본을 사용하며 watchOS가 원형 마스크를 적용한다. 이번 컴파일에서도 Watch 아이콘은 동일하다.

관련 문서: [발전 과정](app-icon-development.md), [테마 맵](../theme-map/index.html), [실제 화면 맵](../phone-design-map/actual/index.html).
