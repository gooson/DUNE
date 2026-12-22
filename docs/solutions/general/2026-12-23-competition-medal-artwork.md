---
tags: [competition, badge, artwork, asset-catalog, swiftui]
category: general
date: 2026-12-23
severity: minor
related_files:
  - DUNE/Presentation/Activity/Competition/CompetitionComponents.swift
  - DUNE/Resources/Assets.xcassets/CompetitionMedals
  - DUNETests/CompetitionMedalAssetTests.swift
related_solutions:
  - docs/solutions/architecture/2026-12-22-competition-engagement-reminders.md
---

# 운동 리그 메달을 승인 원화로 렌더링

## Problem

주간 활동과 5K의 기존 배지는 같은 원형 Canvas와 중앙 SF Symbol으로 그려졌다. 배지 컬렉션의 입체 금속·법랑 원화에 비해 명암과 장식이 단조롭고 두 종목의 인상이 비슷했다.

## Solution

| 파일 | 변경 |
|---|---|
| `CompetitionComponents.swift` | `CompetitionMedal`에서 종목별 이미지 이름을 exhaustive switch로 선택하고 원래 56·64·86·116pt 프레임에 원본 색으로 렌더링한다. 장식용 접근성 숨김을 유지한다. |
| `CompetitionMedals` | 주간 활동 트로피·5K 결승기의 승인된 1254px 투명 원화를 480px로 변환해 namespaced 이미지 세트에 등록한다. |
| `CompetitionMedalAssetTests` | 모든 종목의 서로 다른 이름, 실제 번들 디코딩, 해상도, 알파 채널을 검사한다. |

[승인 원화와 비교](../../design/layout-map/competition-medals-proposal.html) 및 [실제 앱 캡처](../../design/phone-design-map/actual/competition-medals-2026-12-23/index.html)를 보존한다. 최대 116pt @3x에 충분한 원화를 공유하며 점수·동의·순위의 저장 및 제출 로직에는 손대지 않는다.

## Prevention

- 공통 엠블럼의 원화는 모든 호출부가 같은 종목 매핑을 사용하도록 관리한다. 실제 획득 보상과 리그 종목을 나타내는 그림은 기존 각 기능의 의미에 맞춰 표시한다.
- 원화 승인 후 alpha 및 최종 번들 해상도를 점검하고 실제 사용 크기의 라이트·다크와 좁은 레이아웃에서 화면을 확인한다. 신규 단위 테스트는 번들 누락을 확인하고 기존 생산 경로 XCTest는 실제 표시와 사용자 동작을 증명한다.
- 렌더러가 공유되는 기기만 선택 UI로 검증한다. 캡처에 사용된 합성 데이터와 실제 계정 검증 범위를 구분한다.

## Lessons Learned

기존 Canvas의 각인·심볼 합성을 정적 원화로 교체하면 매 프레임 장식 경로 생성을 줄이고, 화면 전체 크기나 내비게이션 동작에 개입하지 않고 수집형 원화의 시각적 밀도를 높일 수 있다. 480px 리소스 두 장은 합계 약 900KB이다.

## Validation

빌드와 단위 검사 결과, 실제 화면의 기기별 실행과 캡처는 디자인맵의 출처 인덱스에 기록했다. 기존 리그의 이미지 품질 보완이므로 기능 공지 대상에서 제외한다.

- 빌드 성공, 번들 단위 1/1, 선택 UI 21/21 통과 및 실제 캡처 42장.
- 초기 공용 잠금 대기 실패는 사용자 승인 전용 기기 병행 정책으로 복구했고, Duo 펼침 초기 판독의 지연은 내부 LCD-1 재판독을 통해 해소했다.
