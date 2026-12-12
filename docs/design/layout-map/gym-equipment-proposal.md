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

GymKit의 근접 감지와 연결은 iPhone 피트니스 또는 Apple Watch 운동 시스템이 맡는다. DUNE은 운동 종료 후 Apple 건강의 운동을 기존 경로로 읽는다. 기구 출처를 확인할 수 없는 운동에도 기록된 수치를 보여 준다. 시안의 시스템 연결 카드와 출처별 예시는 브라우저에서 확인할 수 있다.

[iPhone 피트니스 기구 연결](https://support.apple.com/ko-kr/guide/iphone/ajr140mppfx5/ios) · [Apple Watch 기구 연결](https://support.apple.com/ko-kr/guide/watch/apd15b0268fd/27/watchos/27)

## Bluetooth FTMS와 기록 보충

[원본 조작 시안](../theme-map/themes/dune-gym-equipment-ftms-proposal.html)에서 GymKit과 Bluetooth의 상태를 비교한다.

- **W23** 운동 메뉴에서 Bluetooth 운동 기구를 열거나 천국의 계단 시작 설정에서 기구를 검색한다. 연결한 뒤 iPhone 또는 Watch 운동을 선택한다. 기구 없이 시작하는 경로도 같은 화면에 둔다.
- **W24 · Watch C10** 기존 운동 시간·심박을 계속 표시한다. 기구 층수 수신 대기, 현재 기구 층수, 마지막 수신 층수를 구분하고 연결 중단 상태에서 다시 연결한다.
- **GymKit 안내 · W28** 다시 확인에서 확인된 최신 GymKit 운동을 열 수 있다. 가져온 계단 운동에 층수 표본이 없으면 계기판 값을 보충한다. 실측값이 들어오면 원본을 우선한다.
