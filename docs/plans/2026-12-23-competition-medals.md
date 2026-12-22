---
topic: 운동 리그 메달 원화 적용
date: 2026-12-23
status: implemented
confidence: high
related_solutions:
  - docs/solutions/architecture/2026-12-22-competition-engagement-reminders.md
related_brainstorms: []
---

# 운동 리그 메달 원화 적용

## 목표와 범위

승인된 [Astra 시안](../design/layout-map/competition-medals-proposal.html)의 주간 활동·5K 원화를 공통 `CompetitionMedal`에 사용한다. 공통 메달을 소비하는 T03 Today, A01 Activity, A25 연결, A28 점수 근거, A29 공개 설정, A30 참여 동의, W10 운동 완료에 같은 원화를 적용한다. 종목과 표시 크기 및 기존 동작을 보존한다.

## 계획

1. 승인 원본 PNG 두 장과 비교 보드를 디자인 맵에 보존한다. 앱에는 최대 116pt @3x에 충분한 480px 투명 PNG를 기존 `BadgeUniverse`와 같은 방식으로 등록한다.
2. `DUNE/Presentation/Activity/Competition/CompetitionComponents.swift`의 합성 메달을 원본 이미지 렌더링으로 바꾼다. 종목별 이미지 이름을 exhaustive switch로 선택하고 기존 프레임과 accessibilityHidden을 유지한다.
3. 새 `CompetitionMedals` asset namespace와 두 이미지 세트, 기존 레이아웃 맵 및 실제 캡처를 갱신한다. `DUNETests/CompetitionMedalAssetTests.swift`에서 두 이미지의 번들 해상도를 검증한다.
4. 기존 `CompetitionUITests` 및 `CompetitionEngagementUITests`의 생산 경로를 재사용해 진입·연결·동의·점수 상세·Today 순위·운동 완료 화면을 선택 실행한다. 라이트/다크, 56/64/86/116pt, iPhone과 영향받는 iPad·Duo 상태의 새 캡처를 수집한다. Watch에는 이 컴포넌트의 소비자가 없다. 순위·Game Center의 실제 서버와 물리 기기 확인은 별도 범위다.
5. 변경된 리소스는 순수 표시 변경이므로 새 기능 공지 대상에 해당하지 않는다. 검증된 최종 head를 리뷰 후 일반 머지한다.

## 검증 전략 및 리스크

- 이미지 누락·템플릿 렌더링·알파 배경·종목 혼동·작은 크기 잘림을 이미지 등록 검사, 실제 빌드 및 선택 UI 캡처로 확인한다.
- 변경 범위 판정은 `scripts/plan-ui-tests.py --base origin/main`으로 기록한다. 테스트로 컴파일한 동일 대상은 중복 빌드하지 않는다.
- 기존 UI 테스트의 연결·순위·운동 완료 동작을 유지하고, 접근성 트리에 장식 이미지가 추가되지 않도록 한다. 별도 사용자 데이터 변경이 없으므로 합성 fixture를 사용한다.
- 원본과 앱 번들 이미지의 해상도·비율·알파를 비교하고 이미지에 대한 추가 메모리/다운로드 비용을 제한한다. 파일 이름과 asset namespace를 실제 테스트로 확인한다.
- Simulator는 전용 worktree 기기, 표준 실행기, 핵심 selector 및 1200초 deadline을 사용한다. 환경·권한·기기 제한으로 새 캡처가 없는 경우 실제 디자인맵에 미갱신 범위를 기록하고 필수 UI 게이트는 보류한다.

## 참고

- [운동 리그 참여 및 주간 알림](../solutions/architecture/2026-12-22-competition-engagement-reminders.md)
- [Game Center 공개 점수 설계](../solutions/architecture/2026-12-21-game-center-competition-publication.md)

## 실행 결과

- iOS Simulator 빌드 성공, `CompetitionMedalAssetTests` 1/1 통과.
- iPhone 6/6, iPad 3/3, Duo 접힘 6/6, Duo 펼침 6/6의 선택 UI를 통과했다. 합성 기록의 [실제 PNG 42장과 검사 출처](../design/phone-design-map/actual/competition-medals-2026-12-23/index.html)를 보존했다.
- 보안·성능·아키텍처·데이터 정합성·단순성 및 SwiftUI·Apple UX 검토에서 P1/P2는 0건이었다. P3 비교 보드 링크 누락은 추가했다.
