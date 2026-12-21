---
tags: [inbody, healthkit, swiftdata, measurement-history, provenance, deduplication, charts]
category: architecture
date: 2026-12-21
severity: important
related_files:
  - DUNE/Data/HealthKit/InBodyUnifiedBodyHistory.swift
  - DUNE/Data/HealthKit/BodyCompositionWriteService.swift
  - DUNE/Presentation/BodyComposition/BodyCompositionViewModel.swift
  - DUNE/Presentation/BodyComposition/InBodyReportDetailView.swift
  - DUNE/Presentation/Wellness/BodyHistoryDetailView.swift
related_solutions:
  - docs/solutions/architecture/2026-12-19-inbody-report-import-unified-history.md
  - docs/solutions/testing/2026-12-21-inbody-csv-import-and-localization.md
---

# 인바디 통합 기록의 측정 단위와 출처 보존

## Problem

여러 날짜의 인바디 결과를 저장한 후 신체 변화 화면에서는 최근 건강 앱 측정이 우선 표시됐고, 과거 인바디 값이 지표별 추이에 일관되게 포함되지 않았다. 신체 기록 목록은 실제 검사 결과와 개별 건강 앱 지표를 유사하게 표현했고, 하루 단위로 합친 값에는 개별 측정 시각과 출처가 남지 않았다.

## Solution

- HealthKit 샘플의 UUID, 동기화 식별자·버전, 출처 이름·번들 식별자와 실제 측정 시각을 수집한다. 동일 UUID와 같은 출처의 동일 동기화 식별자를 정리한다. 로컬 인바디와 연결 가능한 동기화 식별자를 우선 사용하고, 외부 기록의 같은 분·일치 값을 각 로컬 측정에 한 번씩 연결한다. 다른 시각이나 값의 샘플은 개별 측정으로 보존한다.
- `BodyHistoryEvent`의 지표 값과 출처로 신체 기록과 차트 데이터를 생성한다. BMI·체중·제지방량·체지방률 및 인바디 전용 수치의 전체 기록에 동일한 조회 규칙을 적용한다. Wellness 요약은 동일한 통합 측정에서 최근 수치와 추이를 만든다.
- H06은 기록과 지표 탭, 출처·기간 필터, 개별 측정과 검사 상세를 제공한다. H21은 점수 링, 기준 범위, 기존 인체 지도, 체중 조절, 부위별 임피던스, 운동 열량과 기록 출처를 표시한다.
- 인바디 건강 앱 재동기화는 정확한 일치 샘플 재사용, 기존 DUNE 동기화 식별자 갱신, 이전에 저장한 DUNE 샘플 정리를 수행한다. 외부 앱 샘플의 소유권을 유지한다. CSV의 기존 날짜 단위 덮어쓰기 정책은 2026-12-21 승인된 가져오기 규칙에 따른다.

## Prevention

- 실제 검사 결과, 로컬 신체 기록, 개별 HealthKit 샘플을 날짜만으로 중복 처리하지 않는다. 동일 시각의 서로 다른 수치도 보존한다.
- 지표별 추이는 최신 보고서나 건강 앱 동기화 성공 여부에 의존하지 않는다. 개별 지표의 누락은 기록에서 제외한다.
- 실제 기기의 합성 119건 검증은 명시적 DEBUG XCTest 옵션과 인메모리 SwiftData를 사용한다. 테마와 앱 설정은 실기기에서 기존 값을 사용한다. 정상 저장소의 확인은 별도 읽기 전용 탐색으로 수행한다.

## Lessons Learned

HealthKit 동기화 성공 상태와 실제 조회 결과는 서로 다른 정보다. 지표의 원천 샘플과 로컬 검사 ID를 보존해야 요약 및 상세 화면에서 일관되게 중복을 제거할 수 있다.

실기기 접근성 계층에서 SwiftUI 컨테이너의 식별자가 내부 버튼의 식별자를 덮는 현상을 확인했다. 화면·섹션 확인에는 독립된 접근성 표시를 사용하고, 카드 링크에는 전체 터치 영역을 지정한다. 개별 버튼의 선택 상태와 실제 표시된 값을 검사한다. iPad 가로 모드에서는 앱 객체 스크린샷의 잘림을 확인했으며 전체 `XCUIScreen` 캡처로 화면을 보존한다. 인체도 전후면에는 기존 신체 방향 번역을 사용한다.

새 기능 공지 대상: Wellness의 신체 변화에서 신체 기록을 열면 출처별 실제 기록, 지표별 장기 추이와 인바디 상세를 탐색할 수 있다.

## Verification

- 실제 iPad Pro M4에서 정상 저장소의 출처 탐색, 격리된 119건의 신체 기록·BMI 추이, 인바디 상세 조작, 개별 건강 앱·직접 입력 상세를 확인했다. 인바디 119건과 독립 건강 앱 BMI 1건은 통합 120건으로 표시됐다.
- 전용 iPhone 18 Pro Max 시뮬레이터에서 출처별 기록과 지표, 인바디 상세, H22 추이 경로와 개별 측정 상세를 통과했다. 최종 인체도 문구와 캡처 위치도 재확인했다.
- BodyCompositionViewModel, BodyCompositionWriteInput, InBody local import, Unified InBody body history의 지정 단위 테스트 38건이 통과했다. 쓰기 전 기존 샘플 일치 및 갱신 판단을 검증했고 실제 개인 HealthKit 저장소는 읽기 전용으로 사용했다.
- [실제 화면과 검증 증거](../../design/phone-design-map/actual/inbody-visual-history-2026-12-21/index.html)에 33장을 등록했다. 기존 인벤토리 감사에는 이번 작업 이전부터 등록되지 않은 다른 화면 타입 15개가 남아 있다. H23·H24 신규 진입 화면은 인벤토리에 반영했다.
