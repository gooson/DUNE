---
topic: 원형·사선 항해 테마의 앱 적용
tags: [theme, motion, localization, accessibility]
category: plan
date: 2026-12-01
status: approved
confidence: high
related_solutions: [2026-11-14-theme-native-evidence-and-contrast]
related_brainstorms: [2026-12-01-pressure-line-theme]
---

# 두 항해 테마 적용 계획

설정에서 붉은 항적과 정적을 가르는 손을 각각 선택하고 재실행해도 선택한 테마를 유지한다. 인물 없는 선박의 원형과 선실의 사선은 승인된 독립 원화를 사용한다. 건강 수치의 의미색과 가독성을 보존한다.

## 영향 파일

| 영역 | 변경 및 검증 |
|---|---|
| AppTheme, AppTheme+View, Settings, Watch·Widget·Vision 테마 소비자, 앱 아이콘 | 영속 식별자와 표시 이름, 아이콘 및 색상 해석의 일관성 |
| ArtistEditions 리소스, 공통 배경과 테마 색상 | 고화질 포스터·무음 단발 영상, 다크·라이트 표면, 전경 대비 |
| Shared·Watch Localizable, 기존 테마 테스트 | 영·한·일 명칭, 이전 선택값 보존 및 새 선택값 왕복 |
| ArtistThemeNativeUITests, 실제 디자인맵, 테마맵 | 두 테마의 선택·루트 화면·기기별 영향 및 실행 증거 |

## 단계

1. 기존 아홉 테마의 식별자·기본값을 보존하고 두 새 항목과 소비자를 연결한다.
2. 제목 뒤의 제한된 폭·높이에 원화 초점을 맞춘다. 새 테마는 단발로 움직이고 동작 줄이기·저전력·정지 화면에서 포스터를 사용한다.
3. 설정 진입과 전환, 저장 및 번들 리소스를 검사하고 네이티브 화면을 캡처한다.
4. 변경 diff 리뷰와 품질 검토를 거쳐 발견사항을 수정한다. 검증 범위와 원본·실제 캡처의 차이를 지도와 최종 기록에 남긴다.

## 테스트 전략과 리스크

AppThemeTests, ArtistThemeEditionTests, AppIconStyleTests와 테마 설정 UI의 새 두 선택자를 우선한다. 기기 소유권을 확인하고 빌드·테스트·캡처를 순차 실행한다. 실제 장면에서 제목 가독성, 수면 파형과 선실 손 잘림, 탭·시트의 재생 수명과 정지 상태를 확인한다. 플랫폼에 없는 리소스와 기존 백업 복원 시의 식별자 정규화도 확인한다. 외부 앱 설치·업로드 및 사용 중인 기기 조작은 범위 밖이다.
