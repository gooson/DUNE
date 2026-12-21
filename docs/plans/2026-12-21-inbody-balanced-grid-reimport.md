---
topic: InBody balanced grid and assessment repair
date: 2026-12-21
status: approved
confidence: high
related_solutions:
  - docs/solutions/architecture/2026-12-19-inbody-report-import-unified-history.md
  - docs/solutions/testing/2026-12-21-inbody-report-assessments.md
---

# 신체 변화 카드 및 인바디 판정 보완

## 요구사항

- 승인된 Astra 1안처럼 2열 지표 카드의 값과 날짜를 정렬하고 최근 인바디 결과, 한 줄 저장 안내, 나란한 입력 버튼을 표시한다.
- 다시 가져온 동일 측정 기록의 미기록 판정만 채운다. 기존 판정, 수치, 연결된 신체 기록 및 HealthKit 상태를 유지한다.
- 기존 상세 이동, 수동 입력, 사진/PDF 입력과 큰 글씨 동작을 유지한다.

## 영향 파일 및 구현

- WellnessBodySummaryCard.swift 및 필요한 Wellness metric 표시 컴포넌트: 고른 행 높이, 테마 색, 기존 추세 데이터와 날짜, 네비게이션 및 입력 동작.
- InBodyImportStore.swift, InBodyReport.swift, InBodyImportSheet.swift: 같은 측정 분과 일치하는 공유 주요 수치를 사용하여 대상 확인. 비어 있는 판정만 원래 상세 payload에 채우고 id와 동기화 상태 유지. 중복·충돌·이미 완료·과거 축약 기록은 기존 보호 유지. 검토와 저장 전 동일한 조건을 평가하고 갱신 결과 안내.
- InBodyImportStoreTests, InBodyImportUITests 및 Wellness 관련 UI 테스트: 저장/재가져오기, 충돌 및 멱등성, 실제 버튼 이동, 레이아웃과 최근 기록.
- 문자열 카탈로그 및 H01/H20 배치와 실제 화면 증빙.

## 검증과 위험

실제 iOS 빌드 및 관련 단위 테스트, 전용 시뮬레이터에서 합성 데이터로 변경된 UI 이동과 재가져오기 검증을 수행한다. 실기기 개인정보는 변경하지 않는다. 겹치는 시각의 서로 다른 검사, 값 불일치, 기존 판정 덮어쓰기 및 HealthKit 중복 쓰기를 방지한다. 큰 글씨와 데이터 없는 상태에서 버튼과 카드가 넘치지 않는지 확인한다. 디자인 원본은 사용자 승인 Astra 균형 그리드 시안이다.
