---
title: "Unified Badge Universe"
date: 2026-12-21
status: approved
---

# DUNE 전체 배지 도감과 자동 달성

사용자가 승인한 Astra 시안의 7,182개 단계, 1,374개 시리즈, 기존 72개 시즌 이벤트를 같은 도감에서 탐색한다. 실제 운동/건강/생활 기록이 도착하면 최초 달성 날짜와 측정값을 갱신하고 현재 최고 기록을 별도로 표시한다. 원래의 PR, 보상, 시즌 미션, 공유를 보존한다.

## 변경 단계 및 파일

1. `Domain/Models/BadgeUniverse.swift`, `Domain/UseCases/BadgeUniverseEvaluator.swift`, `Resources/BadgeUniverseCatalog.json`에 고정 ID·수치·원화 버전·시리즈를 등록. 기존 16개 누적 목표 및 구형 운동 milestone ID의 호환 관계를 유지한다. 실제 근거가 없는 조건은 확인 대기. 분할 구간 제한은 낮을수록 우수. 연간 ID에는 실제 측정 연도 포함.
2. `Data/Services/BadgeUniverseWorkoutEvidence.swift`에서 기존 HealthKit/local workout dedup, 완료 세트, 운동 종목, 거리/시간/층수·누적 기록을 날짜순으로 평가한다. 체감 레벨/거리 환산이나 예정 세트는 제외한다.
3. `Data/Services/BadgeUniverseHealthEvidence.swift`에서 확정된 수면·컨디션·레디니스·웰니스 및 실제 Life/생체 기록으로 날짜별 점수와 목표 집계를 구성한다. 과거 목표/권고, 상세 구간 등 이력이 충분하지 않은 규칙은 확인 대기로 표시한다. 점수의 하루 최대값 대신 확정된 일별 원천을 사용한다.
4. `Data/Persistence/BadgeUniverseStore.swift`, `Presentation/Life/BadgeUniverseModel.swift`에서 coalesced 자동 갱신과 durable 최초 획득 기록. 기존 award/date는 근거 없는 재계산으로 삭제하지 않는다. 과거 근거가 늦게 동기화되면 실제 더 이른 최초 날짜로 보강. 원천/값·단위·평가 버전 저장. 기존 운동/건강 기록에 쓰지 않는다.
5. `Resources/Assets.xcassets/BadgeUniverse`에 Astra의 110개 대표 판본을 넣고 공통 금속/에나멜 양식에서 실제 숫자·단위를 표시하는 다른 티어의 원화 템플릿을 제공. `Presentation/Life/BadgeUniverseViews.swift`, `SeasonalMissionHubView.swift`, `BadgeCollectionShare.swift`, 실제 탭/기록 상세 진입점에 전체 도감, 검색·영역·획득/진행/잠김/확인대기·연간, 시리즈 티어, 상세, Feed/Story 공유를 연결한다. 기존 세계·국가 미션 내비게이션도 유지한다.
6. DUNETests의 정의/원천/회복/달성/중복/날짜/공유 검증, DUNEUITests의 실제 앱 진입/도감 탐색/티어/상세/공유/원장 재열기 검증. iPad 전용 시뮬레이터 및 접근 가능한 승인된 실제 기기 범위에서 검사하고 스크린샷을 기록한다.

## 리스크 및 경계

- 누적/단일 세션/구간을 구분한다. HealthKit와 로컬 중복은 실제 linked ID로 제거한다. 미래/음수/NaN/미완료 값은 제외하고 과거 목표 이력 없이는 추측하지 않는다. 건강 원시값을 경쟁 조건으로 확대하지 않는다.
- 기존 보상 포인트, 유저 데이터, CloudKit 동기화 권한은 변경하지 않는다. 새 원장은 별도 버전/ID. 개인 건강 공유는 값·날짜 공개 선택에 따르고 raw 기록 ID와 원시 세트는 내보내지 않는다.
- 많은 단계는 시리즈별 그룹·필터·lazy layout·검색 결과 제한으로 성능 유지. 모든 7,182개 조건의 등록/탐색을 확인하고 측정 증거가 필요한 조건은 실제 데이터 수집 가능 여부를 표시한다.
- 이전 종목의 PR/시즌상은 기존 계층에서 보존. legacy milestone/cumulative 키의 의미를 대조해 중복 소장 방지.
- App 통합 화면 디자인맵과 실제 iPad 캡처 갱신. App 내 발표 후보: 운동과 건강 배지를 한곳에서 보고 기록과 함께 공유하기.

## 참고

- docs/solutions/architecture/2026-12-21-unified-badge-collection-and-sharing.md
- docs/solutions/architecture/2026-12-20-seasonal-mission-calendar-and-immutable-awards.md
- docs/solutions/architecture/2026-03-13-hourly-score-snapshot-system.md
- docs/solutions/architecture/2026-12-16-training-readiness-factor-evidence.md
- docs/brainstorms/2026-12-15-social-share-cards.md
