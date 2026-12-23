---
tags: [swiftui, sharelink, imagerenderer, period-history, chart, viewport, privacy, accessibility]
category: architecture
date: 2026-12-24
severity: important
related_files: [DUNE/Presentation/Shared/HeroShare/PeriodShareSnapshot.swift, DUNE/Presentation/Shared/HeroShare/PeriodShareChart.swift, DUNE/Presentation/Shared/HeroShare/PeriodSharePoster.swift, DUNE/Presentation/Shared/HeroShare/HeroSharePreview.swift, DUNE/Presentation/Shared/Detail/MetricDetailViewModel.swift, DUNETests/PeriodShareTests.swift, DUNEUITests/Visual/PeriodHistoryShareUITests.swift]
related_solutions: [2026-12-18-unified-share-cards, 2026-12-21-share-poster-visual-redesign, 2026-12-15-hero-share-images]
---

# 기간별 기록의 공유 이미지

## Problem

건강 지표의 날짜 범위와 그래프, 현재 구간의 요약 통계만 한 장으로 공유할 수 없었다. 화면을 그대로 캡처하면 기간 변경 버튼, 내비게이션과 관계없는 다른 건강 정보가 함께 담긴다. 스크롤 가능한 차트는 화면 앞뒤에 데이터 조회용 구간을 보관하므로 전체 배열을 공유용으로 전달하면 다른 기간이 포함될 수 있다.

## Solution

[승인 시안](../../design/layout-map/period-share.html)과 [계획서](../../plans/2026-12-24-period-history-sharing.md)를 바탕으로 기존 공유 미리보기를 확장했다.

| 영역 | 구현 |
|---|---|
| 공유 입력 | `PeriodShareSnapshot`은 현재 구간과 실제 표시 값, 관측점·범위·추세, 요약·비교 및 출처를 고정한다. 반열린 날짜 구간으로 조회 버퍼를 제거한다. |
| 공유 레이아웃 | A 기록 전체가 기본값이며 B 그래프 중심을 선택할 수 있다. 피드·스토리, 테마·밝기와 출처·QR 옵션은 동일한 렌더 요청과 이미지에 반영한다. |
| 건강 지표와 점수 | 공통 지표별 단위를 유지하고, 실제 관측값의 0과 빈 기록을 구분한다. 월간 구간 평균 비교는 완료된 날짜만 공유하며 수면 차이는 기존 시간 표시 형식을 사용한다. 점수의 통계는 현재 표시 구간을 따르도록 맞춘다. |
| 운동 기록 | 일별 통계, 종목 상세, 누적 시간 막대, 훈련 부하·RPE, 개인 기록과 근육별 운동량은 해당 차트의 선택 기간을 사용한다. 집계 이미지에서 수동 운동 이름을 일반화하며 선택한 운동 상세 제목은 유지한다. |
| 신체·생활·영양 | 신체 지표의 선택 기간과 출처, 습관 완료율 집계, 수분의 관측 공백과 카페인 기록, 에너지·영양 요약과 혈당 관측점을 각각 이미지로 공유한다. 식사 시각을 표시하되 음식 이름과 원본 기록은 전달하지 않는다. |

QR 및 출처는 기본 활성화된다. 날짜 범위와 부분 기록 안내는 내용을 해석하는 데 필요하므로 항상 표시한다. 원본 데이터를 추가 조회하거나 액션 시점에 재저장하지 않는 공유 기능이다.

## Prevention

- 화면의 지표, 실제 표시 단위, 구간 시작과 종료, 조회 완료 여부를 스냅샷에 함께 담는다. 미수신 데이터로 합계나 평균을 만들지 않는다.
- 시각적으로 다른 기록 전체와 그래프 중심은 동일한 기간 데이터를 사용한다. 표시 방식은 렌더 요청에 포함해 가장 최근 요청의 PNG만 공유 가능하게 한다.
- 서로 다른 의미의 관측점과 막대·범위·누적 막대를 구분하며, 원래 차트가 기록의 공백을 연결하지 않는 경우 공유에서도 구간을 나눈다.
- 이전 기간 데이터가 충분할 때만 기존 비교 값을 사용한다. 부분 기록 안내는 출처를 숨겨도 표시한다.
- 테스트는 합성 기록을 사용한다. 건강 기록 첨부 원본은 저장소에 보존하지 않는다. 앱 디자인맵에는 실제 실행에서 생성한 캡처만 등록한다.

## Lessons learned

기간을 이동하는 건강 차트의 표시용 배열에는 인접한 기간과 빈 날짜 보정값이 포함될 수 있다. 스냅샷은 현재 표시 범위로 제한하고 요약은 관측된 원본으로 계산해야 한다. 기간 평균 비교는 완료일 기준으로 맞춰야 하며, 그래프와 대표값의 기준이 다르면 공유 이미지가 실제 기록보다 크게 보일 수 있다. 조회 범위 시작보다 앞선 비교 구간을 다 조회하지 못한 경우 비교 변화율을 생략하고, 미관측 훈련 부하 일자 전후의 이동 평균도 별도 선으로 표현한다. 다섯 개 이상의 범례는 행으로 나누며 운동량 요약에는 일별 평균·최소·최대를 제공한다.

## Review

- Security/Data Integrity: 공유 범위와 집계용 이름, 실제 관측값/결측 표시, 날짜 고정 및 출처 옵션을 검토했다. 오래된 구간의 불완전한 이전 기록 비교를 억제했다.
- Architecture/Simplicity: 기존 공유 미리보기, 포스터 렌더 요청, 기간별 카드의 선택 상태를 재사용한다. 원본 기록 저장이나 스키마를 변경하지 않는다.
- Performance: 화면 밖 조회 버퍼를 제외하고 실제 선택 범위의 데이터를 렌더링한다. 데이터 집계형 카드의 스냅샷 생성 비용은 별도 계측하지 않았다.
- SwiftUI/Apple UX: iPhone·iPad·Duo의 실제 A/B 미리보기와 접근성, 옵션·공유 시트의 대표 조작을 확인했다. A06 다중 범례 잘림과 A07 접근성 식별자 상속 문제는 수정 후 재검사했다.
- 최종 PR 소스 리뷰에서 확인한 P2 두 건(이전 기간 조회 경계, 훈련 부하 이동 평균의 누락 구간 연결)을 해결했으며, 추가 A06 UI 보완도 재리뷰를 통과했다. 열린 P1/P2는 없다. Agent-Native 검토는 에이전트 설정 변경이 없어 생략했다.

## Verification

최종 iOS 빌드와 공유 렌더러·지표·운동·점수 관련 단위 테스트 6개 스위트 84개가 통과했다. 실제 UI는 전용 iOS/iPadOS 27.3 시뮬레이터에서 진행했다.

| 기기 | 통과한 고유 경로 | 캡처 |
|---|---:|---:|
| iPhone 18 Pro | 20 | 43 |
| iPad Pro 13형 | 2 | 6 |
| Duo 접힘 (LCD 1) | 1 | 3 |
| Duo 펼침 (LCD-1 3) | 1 | 3 |

[실제 화면 55장](../../design/phone-design-map/actual/period-history-share-2026-12-24/index.html)과 [검증 출처](../../design/phone-design-map/actual/period-history-share-2026-12-24/verification.json)를 보존했다. 캡처는 합성 기록이고 영어 로케일이다. iPhone에서 A 기본 선택, B 전환, 이전 구간 이동, 피드/스토리, 테마, 라이트/다크, 출처, QR, 확대, 시스템 공유 시트 표시 및 닫기를 확인했다.

첫 iPhone 실행의 HRV/PR/일별 통계 세 경로는 fixture와 표시값 검사를 보정 후 재실행했고, 추가 종목 상세 검사는 실제 버튼의 접근성 식별자 오류를 수정 후 재실행했다. Duo 첫 실행은 비활성 패널 캡처 오류로 중단되어 전용 호스트 캡처로 두 자세를 검증했다. 활성 디스플레이 및 네이티브 PNG의 크기도 확인했다. 실제 기기, 외부 공유 앱, 모든 지표·기간·테마·언어 조합은 미검증이다.

## 새로운 기능 공지 후보

- ID `period-history-sharing`, 대상 버전 미배정.
- 제목 **기록을 한 장으로 공유하기**. 원하는 날짜 범위를 선택하고 그래프 카드 아래 공유 버튼을 누르세요. 기록 전체 또는 그래프 중심, 이미지 비율과 테마를 선택할 수 있어요.
- 시작 경로 Today → 활동 → 걸음 수 → 기록 카드 → 공유 아이콘. Activity·Wellness·Life 기간 상세에서도 각 기록 카드에서 시작한다.
- 실제 시작 화면과 A/B 미리보기 캡처는 [실제 디자인맵](../../design/phone-design-map/actual/period-history-share-2026-12-24/index.html)에 등록했다. 버전이 정해지면 공지에 연결한다.
- 캡션: 첫 장은 기록 카드의 공유 아이콘을 선택하는 화면, 두 번째는 선택한 기간의 전체 통계, 세 번째는 그래프 중심 이미지를 보여 준다. 대체 텍스트는 각각 선택 기간·공유 아이콘, 해당 기간 그래프·합계·평균, 같은 구간의 확대된 그래프를 설명한다.
