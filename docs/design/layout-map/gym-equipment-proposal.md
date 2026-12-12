---
tags: [design, gymkit, healthkit, watchos]
date: 2026-12-12
category: plan
status: implemented
---

# GymKit 운동 기구 연결

[시스템 감지와 운동 출처 시안](../theme-map/themes/dune-gym-equipment.html)

| 화면 | 배치와 동작 |
|---|---|
| 활동 → 운동 메뉴 · iPhone·iPad·Duo | 최근 운동 인접 행에서 GymKit 안내를 연다. iPhone의 감지 설정과 계속·운동 선택, Watch의 감지 설정과 연결 피드백, 기구에서 시작하는 공통 순서가 한 열로 이어진다. |
| 운동 메뉴 · Apple Watch | 운동 섹션의 GymKit을 열면 설정, 리더기, 운동 시작 순서를 스크롤해서 읽을 수 있다. |
| W28 · 건강 앱 운동 상세 | GymKit 근거가 확인되면 운동 제목·날짜 아래에 ‘GymKit 운동 기록’을 표시한다. 층수와 출처는 각각 독립적으로 표시한다. 큰 글씨는 기존 세로 헤더 배치를 따른다. |

GymKit의 근접 감지와 연결은 iPhone 피트니스 또는 Apple Watch 운동 시스템이 맡는다. DUNE은 운동 종료 후 Apple 건강의 운동을 기존 경로로 읽는다. 기구 출처를 확인할 수 없는 운동에도 기록된 수치를 보여 준다. 시안의 시스템 연결 카드와 Bluetooth FTMS 비교는 브라우저 예시다.

[iPhone 피트니스 기구 연결](https://support.apple.com/ko-kr/guide/iphone/ajr140mppfx5/ios) · [Apple Watch 기구 연결](https://support.apple.com/ko-kr/guide/watch/apd15b0268fd/27/watchos/27)
