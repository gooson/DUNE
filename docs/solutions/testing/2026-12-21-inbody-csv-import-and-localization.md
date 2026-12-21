---
tags: [inbody, csv, swiftdata, localization, korean, date-matching, ui-testing]
category: testing
date: 2026-12-21
severity: important
related_files:
  - DUNE/Data/Services/InBodyReportParser.swift
  - DUNE/Data/Persistence/InBodyImportStore.swift
  - DUNE/Presentation/BodyComposition/BodyCompositionFormSheet.swift
  - DUNE/Presentation/BodyComposition/InBodyImportSheet.swift
related_solutions:
  - docs/solutions/testing/2026-12-21-inbody-balanced-grid-reimport.md
---

# 인바디 CSV 여러 날짜 가져오기와 한국어 입력 화면

## Problem

인바디 입력의 뒤로 이동 버튼이 근육 부위 `Back`의 공용 번역 `등`을 사용했다. 수동 신체 기록의 취소·저장은 하단에 따로 배치되어 취소 위치가 다른 인바디 입력과 달랐고 다크 테마에서 비활성화된 저장 문구를 읽기 어려웠다. 인바디 앱 CSV는 여러 날짜의 전체 측정 결과가 한 파일에 담겨 있지만 기존 파일 입력은 PDF에 한정됐다.

## Solution

- `Back`의 근육 부위 의미는 유지하고 입력 단계 뒤로 이동에는 방향 아이콘과 `Go Back` 접근성 문구를 사용한다. 수동 입력에는 상단 왼쪽 취소와 하단 전체 너비 저장을 배치한다.
- CSV는 실제 앱 내보내기 형식의 UTF-8 BOM, 14자리 측정 시각, 열 이름, `-` 누락 표시, 따옴표와 줄바꿈을 처리한다. 등록된 핵심 값과 추가 지표, 부위별 수치, 측정 장비를 구조화하여 저장한다. 제지방량은 체중과 체지방량으로 계산할 수 있을 때 채운다.
- 검토할 모든 측정 행을 기본 선택한다. CSV에서 제공된 값은 동일 측정 분의 기존 인바디 상세 및 연결된 신체 기록에서 갱신한다. 하루에 기존 인바디 상세와 선택한 CSV 측정이 각각 하나뿐이면 측정 시각도 CSV의 값으로 교정한다. 하루에 여러 측정이 있는 경우 각각의 시각을 구분한다.
- CSV에 없는 수치, 부위별 판정, 메모와 레코드 ID를 보존한다. 새 측정은 추가하며, 덮어쓰기와 추가 수를 따로 보여 준다. Health App 쓰기는 별도 선택으로 처리한다. 이미 동기화한 지원 측정값의 로컬 값이 변경된 경우 필요한 재동기화 상태를 표시한다.

## Verification and prevention

- 사용자가 첨부한 실제 CSV를 Foundation 기반 파서로 직접 검증했다. 원본의 119개 측정 행, 고유 시각 119개, 모든 행의 유효성과 부위별 수치가 포함된 두 행을 확인했다. 개인 데이터를 저장소에 포함하지 않는다.
- 합성 CSV는 `scripts/fixtures/inbody-csv/first.csv` 및 `overwrite.csv`에 보존했다. XCTest의 실제 Files 선택 검증 시 현재 worktree 전용 시뮬레이터의 로컬 Files provider에 각각 `DUNE InBody CSV A.csv` 및 `DUNE InBody CSV B.csv`라는 이름으로 배치한다. 두 번째 파일은 첫 번째 파일의 날짜 한 건을 변경하고 날짜 한 건을 추가한다.
- `InBodyImportStoreTests` 및 `InBodyReportParserTests`의 대상 테스트에서 날짜 중복, 선택한 기존 시각의 갱신, 미기록 필드, 신체 기록의 링크와 메모, 기기와 수치 유효성을 검증한다.
- UI는 한국어 다크 테마에서 이동 버튼의 실제 문구와 동작, 수동 기록의 취소·저장 위치 및 저장, 시스템 Files CSV 선택에서 여러 날짜 저장과 기존 날짜 갱신 후 이력·상세 조회까지 검증한다.

## Actual results

- 관련 단위 테스트 26개 통과. 최종 기기명 정규화는 첨부 CSV 119건과 두 합성 CSV에서 호스트 직접 파서 실행으로 추가 확인했다.
- 한국어 Red Breath 다크 iPhone 18 Pro Max iOS 27.3 시뮬레이터의 실제 UI 두 경로 통과, 실패·스킵 0개. 수동 XCTest에서 키보드 진입 시 프레임 경고 하나가 기록됐으며 시스템 로그에는 입력 중 세 차례 발생했다. 해당 동작에서 입력·저장·취소가 통과했다. 경고의 발원 코드는 검증 결과에 제공되지 않았다.
- [실제 화면과 테스트 증거](../../design/phone-design-map/actual/inbody-csv-import-2026-12-21/index.html)를 등록했다.
- 새 기능 공지 대상: Wellness → 신체 변화 → 인바디 결과 가져오기 → CSV 가져오기. 여러 날짜를 선택하고 추가·덮어쓰기 개수를 확인해 저장하는 기능을 다음 릴리스 공지에 포함할 수 있다.
