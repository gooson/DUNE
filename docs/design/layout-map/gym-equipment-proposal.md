---
tags: [design, gymkit, healthkit, bluetooth, stairs, watchos]
date: 2026-12-12
category: plan
status: draft
---

# 운동 기구 연결

[iPhone·Watch 시안 열기](../theme-map/themes/dune-gym-equipment.html)

GymKit으로 운동을 기록하고 DUNE에서 확인하는 흐름과 DUNE이 Bluetooth FTMS 기구의 값을 받는 흐름을 천국의 계단 예시로 보여 준다. 층수가 기록된 기구 모델을 가정했다. 계기판 숫자와 시간·심박·칼로리는 예시 데이터다.

| 경로와 화면 | 배치와 동작 |
|---|---|
| 근접 감지 · iPhone | iOS 27 피트니스에서 운동 기구 감지가 켜져 있으면 리더기 가까이에서 시스템 안내가 열린다. ‘계속’과 운동 선택을 거쳐 기구의 시작 버튼을 누른다. 잠금 화면에서 시작할 때는 잠금 해제가 필요할 수 있다. |
| 근접 감지 · Apple Watch | 운동 설정의 운동 기구 감지를 켜고 리더기 가까이에 워치를 댄다. 진동과 알림음으로 페어링을 확인한 뒤 기구의 시작 버튼을 누른다. |
| DUNE 연결 안내 | 어떤 Apple 기기로 운동을 기록했든 운동 종료 후 Apple 건강에서 가져온다. 근접 감지 화면의 예시는 피트니스 및 Apple Watch 시스템 단계를 설명한다. |
| 운동 기록 · W28 | 운동 제목 아래 Apple 건강을 출처로 표시한다. 기구 연동이 확인된 운동에는 ‘GymKit 운동 기록’을 표시한다. 층수를 먼저 두고 운동 시간·평균 심박수·칼로리를 이어 배치한다. 운동을 받기 전에는 ‘기록 대기 중’과 ‘다시 확인’을 제공한다. 운동은 들어왔지만 층수가 없으면 ‘기록 없음’과 ‘층수 입력’을 표시한다. 입력한 값은 ‘계기판 직접 입력’으로 남긴다. |
| Bluetooth 연결 · W23 | 운동 시작 전 기구 이름과 연결 방식을 표시한다. 기구를 골라 연결하거나 ‘기구 없이 시작’을 누른다. Watch에는 iPhone에서 선택하도록 안내한다. |
| 실시간 운동 · W24, Watch C10 | 층수 수신이 확인된 기구에서는 큰 층수 아래 연결 상태를 둔다. 연결이 끊기면 ‘마지막 수신값’이라는 출처를 표시한 채 시간과 Watch 심박 기록을 이어간다. ‘다시 연결’로 세션을 유지하며 재접속을 시도한다. |

GymKit은 사용자 허용 범위 안에서 HealthKit의 저장 운동을 읽는다. ‘GymKit 운동 기록’은 Apple 건강에 저장된 운동의 출처를 설명한다. GymKit 전용 메타데이터와 신뢰할 수 있는 기록 출처를 확인한 경우에만 이 표시를 쓴다. 운동이 저장됐지만 기구 출처를 확인할 수 없으면 Apple 건강으로 표시하고, 층수 데이터의 존재만으로 연결 여부를 판정하지 않는다. 기록 대기 화면은 안내에서 돌아왔거나 사용자가 다시 확인한 경우에만 제공한다. 기구가 층수를 전송하지 않는 경우는 0 대신 기록 없음 또는 기존 [운동 지표 기록 기준](workout-metric-recording-proposal.md)의 출처가 표시된 추정치를 사용한다. FTMS는 iPhone이 수신하고 DUNE의 Watch 세션에 전달하는 배치를 가정한다. [iPhone 피트니스 기구 연결](https://support.apple.com/ko-kr/guide/iphone/ajr140mppfx5/ios) · [Apple Watch 기구 연결](https://support.apple.com/ko-kr/guide/watch/apd15b0268fd/27/watchos/27) · [HealthKit 운동 메타데이터](https://developer.apple.com/documentation/healthkit/workout-metadata-keys) · [Bluetooth FTMS 표준](https://www.bluetooth.com/specifications/specs/fitness-machine-service-1-0-1/)

브라우저에서는 넓은 폭에서 iPhone과 Watch를 나란히, 좁은 폭에서 한 열로 배치한다. 연결 상태는 글로 표시하며 층수 입력에는 레이블과 숫자 키패드를 사용한다. 네이티브 앱 구현과 기구 연결 실측은 별도다.
