---
tags: [watchos, running, audio-routing, airpods, watchconnectivity]
category: architecture
date: 2026-12-12
related_files:
  - DUNEWatch/Managers/WatchRunningVoiceSpeaker.swift
  - DUNE/Data/WatchConnectivity/WatchSessionManager.swift
  - Shared/AVRunningVoiceSpeaker.swift
---

# 워치 러닝 거리 안내를 아이폰의 헤드폰으로 재생

## Problem

워치를 무음으로 두고 러닝을 기록하면서 아이폰의 음악을 AirPods로 들으면, 1km 진동은 오지만 음성 안내는 들리지 않았다. 진동과 거리 계산은 워치에서 실행되고, 기존 음성 재생도 워치의 오디오 세션을 사용했다. 아이폰이 선택한 AirPods 출력은 별도의 오디오 경로다.

## Solution

워치가 헤드폰으로 미디어를 재생 중이면 워치에서 읽는다. 그 외에는 거리 안내를 WatchConnectivity 즉시 메시지로 보내고, 아이폰이 미디어를 재생 중이며 안내 오디오 세션에 헤드폰 출력이 잡혔을 때만 아이폰이 발화한다. 아이폰이 요청을 거절하거나 연결할 수 없으면 유효 시간 안에 워치에서 재생한다. 이전 안내가 늦게 재생되지 않도록 전송 시각을 검증하고, 운동 중 상태 전환이나 음성 안내 비활성화 시 요청 ID로 발화를 취소한다.

워치는 아이폰의 발화 완료 응답까지 다음 안내를 보류한다. 아이폰의 발화와 워치의 응답 대기에는 각각 제한 시간이 있다. 기기 간 전송 결과가 불명확하면 같은 안내를 중복 재생하지 않는다. 아이폰은 발화 중 헤드폰 경로가 사라지면 재생을 중단하고 오디오 세션을 해제한다.

## Prevention

실기기에서는 워치 무음 모드와 아이폰 잠금을 유지하고, 아이폰에서 재생 중인 음악과 AirPods가 연결된 상태로 1km를 통과한다. 안내 중 음악이 작아지고 끝나면 원래 음량으로 돌아오는지 확인한다. 워치에 직접 연결한 헤드폰과 아이폰 연결이 끊긴 상황도 확인한다.

## Verification

- Xcode 프로젝트를 다시 생성한 뒤 아이폰과 워치 앱을 빌드했다. macOS 호스트에서 거리 경계, 메시지 유효기간, 중첩 취소와 기존 페이스 계산을 포함한 20개 테스트가 통과했다.
- 워치 XCTest는 저장소 시뮬레이터 잠금 대기 시간이 지나 실행되지 않았다. 무음 모드 및 아이폰 잠금 상태에서 AirPods로 재생되는지는 실기기 확인이 필요하다.

## Lessons Learned

거리 진동이 울렸다는 사실은 거리 경계를 넘었다는 증거다. 헤드폰 출력을 검증할 때는 미디어를 실제로 재생하는 기기까지 확인해야 한다.
