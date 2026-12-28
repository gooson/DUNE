---
topic: Nacre
date: 2026-12-29
status: approved
confidence: high
related_solutions: [2026-12-12-red-breath-tab-artwork]
related_brainstorms: [2026-12-28-theme-ideas]
---

# 자개 테마 구현

## 목표

[승인한 시안](../design/theme-map/themes/nacre-direction.html)의 흑칠과 백자색 원화, 금선 링, 청록 추세를 앱에서 선택하고 저장한다. T03은 달과 까치, A01은 비상, H01은 잠든 새, L01은 둥지를 사용한다. 제목과 측정값의 가독성을 유지하며 실제 건강 데이터를 표시한다.

## 구현

1. AppTheme, AppTheme+View, AppOwnedBackup, VisionThemePalette, 공유 색상 및 문자열 카탈로그에 nacre를 등록한다. 위젯 DesignSystem과 WatchWaveBackground는 정지 원화를 사용한다. 앱 아이콘은 별도 선택을 유지한다.
2. ArtistThemeEdition과 ArtistThemeBackground에서 탭별 포스터를 공유한다. 시안의 두 원화에서 8장을 추출하고 SwiftUI 마스크로 7초간 빛을 이동시킨다. 영상 6개를 추가하는 방식보다 번들 용량을 줄이고 정지 상태를 일관되게 유지한다. 웰니스, 상세, 시트, 비활성 탭, 저전력과 동작 줄이기는 정지한다.
3. ProgressRingView, GlassCard, ThemePickerSection과 점수 표면에 자개 조각과 금선, 밝기별 색을 적용한다. 낮은 대비, 원화 잘림, 미등록 자산, 빈 기록과 큰 글씨를 점검한다.
4. ArtistThemeEditionTests, AppOwnedBackupTests와 ArtistThemeNativeUITests로 자산, 대비, 저장 및 재진입, 미리보기와 네 탭을 검증한다. 전용 기기에서 밝기별 화면을 확인하고 S01·T03·A01·H01·L01 및 영향받는 상세·기기별 실제 디자인맵을 갱신한다. Watch와 위젯은 각각 정지 배경과 숫자 대비를 확인한다.
5. 테마 맵과 공지 초안을 동기화한다. 새 기능 공지 대상으로 설정의 테마 선택 경로와 실제 캡처를 연결한다. 검증 증거와 리뷰를 확인한 뒤 일반 머지한다.
